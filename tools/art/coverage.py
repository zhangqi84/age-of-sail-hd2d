"""H1 #229：首发素材覆盖统计（DEC-ART-RELEASE）。

需求清单 tools/art/release_inventory.json 按稳定 ID 列出首发需要的画面素材，
来源为 docs/art/*.md 与代码里的 ArtResolver 调用点。本工具对照 content/art 的
导出清单逐项判定“已交付 / 缺失 / 未入清单”，输出 JSON 与 Markdown 报告。

判定规则：
- 先查该集 index.json 把 ID 映射到的文件。运行时 ArtResolver 只认 index.json，所以没有映射就记“缺失”；
  只有需求组写了 "lookup": "path"（代码按固定路径直接加载、不经 index，如海上区块、单挑甲板切图），
  才按需求条目的 file/dir 模板找文件（RC-329，2026-11-15）；
- 帧序列（dir 模板）要求目录里至少一帧，且每帧都在导出清单内；
- 文件存在且在导出清单中、SHA 一致才算已交付；LFS 指针按同路径对象 OID 匹配清单 SHA。
- 指针匹配只证明登记对象一致，不证明本机有真实载荷；发布检查仍由 export_check/check_lfs_real 负责。
- 文件存在但不在清单里记为“未入清单”。

用法：
    python tools/art/coverage.py --out <目录> [--strict]
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass, field
import hashlib
import itertools
import json
import re
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/pack"))
import art_frames  # noqa: E402

ART_ROOT = Path("content/art")
INVENTORY = Path("tools/art/release_inventory.json")
DELIVERED = "delivered"
MISSING = "missing"
UNPACKAGED = "unpackaged"


@dataclass
class Item:
    id: str
    group: str
    art_set: str
    status: str = MISSING
    files: list[str] = field(default_factory=list)


def expand(group: dict) -> list[dict]:
    """把 items 或 product 展开成模板参数；字符串与整数条目视为 {key: 值}。"""
    rows: list[dict] = []
    if "product" in group:
        axes = sorted(group["product"].items())
        for combo in itertools.product(*(values for _, values in axes)):
            row: dict = {}
            for (name, _), value in zip(axes, combo):
                row.update(value if isinstance(value, dict) else {name: value})
            rows.append(row)
    for value in group.get("items", []):
        rows.append(value if isinstance(value, dict) else {"key": value})
    if not rows:
        raise ValueError("需求组没有条目: " + group["group"])
    return rows


def _index(art_root: Path, art_set: str, cache: dict[str, dict]) -> dict:
    if art_set not in cache:
        path = art_root / art_set / "index.json"
        cache[art_set] = (
            json.loads(path.read_text(encoding="utf-8")).get("assets", {})
            if path.is_file()
            else {}
        )
    return cache[art_set]


def _status(
    art_root: Path,
    relatives: list[str],
    packaged: dict[str, str],
    packed: dict[str, tuple[str, str]] | None = None,
    pack_sha: dict[str, str] | None = None,
) -> str:
    if not relatives:
        return MISSING
    for relative in relatives:
        path = art_root / relative
        # 打进 .nkp 的帧（tools/pack/art_frames.py）：条目在包里、包文件以登记的 SHA 进了导出清单才算交付。
        if not path.is_file() and packed and relative in packed:
            pack_file, _digest = packed[relative]
            if packaged.get(pack_file) != (pack_sha or {}).get(pack_file):
                return UNPACKAGED
            continue
        if not path.is_file():
            return MISSING
        payload = path.read_bytes()
        # 覆盖报告在未拉取 LFS 的检出中按原对象 OID 匹配，仍要求路径在清单内。
        # 这里只证明登记对象一致；发布前实际载荷由 export_check / check_lfs_real 把关。
        pointer = re.fullmatch(
            rb"version https://git-lfs.github.com/spec/v1\r?\noid sha256:([0-9a-f]{64})\r?\nsize [0-9]+\r?\n?",
            payload,
        )
        digest = (
            pointer[1].decode("ascii")
            if pointer
            else hashlib.sha256(payload).hexdigest()
        )
        if packaged.get(relative) != digest:
            return UNPACKAGED
    return DELIVERED


def evaluate(
    root: Path, inventory: dict | None = None
) -> tuple[list[Item], list[dict]]:
    art_root = root / ART_ROOT
    if inventory is None:
        inventory = json.loads((root / INVENTORY).read_text(encoding="utf-8"))
    manifest_path = art_root / "export_manifest.json"
    packaged = (
        {
            row["path"]: row["sha256"]
            for row in json.loads(manifest_path.read_text(encoding="utf-8"))["files"]
        }
        if manifest_path.is_file()
        else {}
    )
    packed = art_frames.packed_entries(art_root)
    catalog = art_root / art_frames.CATALOG
    pack_sha = (
        {
            row["file"]: row["sha256"]
            for row in json.loads(catalog.read_text(encoding="utf-8"))["packs"]
        }
        if catalog.is_file()
        else {}
    )
    indexes: dict[str, dict] = {}
    items: list[Item] = []
    seen: set[str] = set()
    for group in inventory["groups"]:
        art_set = group["set"]
        for params in expand(group):
            item = Item(group["id"].format(**params), group["group"], art_set)
            if item.id in seen:
                raise ValueError("需求 ID 重复: " + item.id)
            seen.add(item.id)
            mapped = _index(art_root, art_set, indexes).get(item.id)
            if isinstance(mapped, str):
                item.files = [f"{art_set}/{mapped}"]
            elif mapped is None and group.get("lookup") != "path":
                # 运行时只查 index.json：文件即使按模板放好了，没登记映射也拿不到。
                item.files = []
            elif "dir" in group:
                folder = art_root / art_set / group["dir"].format(**params)
                # 单挑动作包（duel_pack.py）：逐帧目录换成同名 .nkp 一个文件。
                pack = folder.with_name(folder.name + ".nkp")
                # 人物行走帧打包后（art_frames.py）帧在 .nkp 里，按包的条目路径算。
                prefix = folder.relative_to(art_root).as_posix() + "/"
                item.files = (
                    [pack.relative_to(art_root).as_posix()]
                    if pack.is_file()
                    else sorted(
                        {
                            path.relative_to(art_root).as_posix()
                            for path in folder.glob("*.png")
                        }
                        | {
                            path
                            for path in packed
                            if path.startswith(prefix)
                            and "/" not in path[len(prefix) :]
                            and path.endswith(".png")
                        }
                    )
                )
            elif "file" in group:
                item.files = [f"{art_set}/" + group["file"].format(**params)]
            item.status = _status(art_root, item.files, packaged, packed, pack_sha)
            items.append(item)
    return items, inventory.get("pending", [])


def unlisted(root: Path, items: list[Item]) -> list[str]:
    """index.json 已登记但需求清单没有的 ID：提示补需求或删映射。"""
    known = {item.id for item in items}
    result: list[str] = []
    for index in sorted((root / ART_ROOT).glob("*/index.json")):
        assets = json.loads(index.read_text(encoding="utf-8")).get("assets", {})
        result.extend(sorted(key for key in assets if key not in known))
    return result


def summarize(items: list[Item]) -> dict:
    groups: dict[str, dict[str, int]] = {}
    for item in items:
        counts = groups.setdefault(
            item.group, {DELIVERED: 0, MISSING: 0, UNPACKAGED: 0}
        )
        counts[item.status] += 1
    total = {
        status: sum(counts[status] for counts in groups.values())
        for status in (DELIVERED, MISSING, UNPACKAGED)
    }
    total["required"] = len(items)
    return {"groups": groups, "total": total}


def report(root: Path, items: list[Item], pending: list[dict]) -> dict:
    summary = summarize(items)
    return {
        "generator": "tools/art/coverage.py",
        "groups": summary["groups"],
        "missing": [item.id for item in items if item.status == MISSING],
        "pending": pending,
        "total": summary["total"],
        "unlisted": unlisted(root, items),
        "unpackaged": [item.id for item in items if item.status == UNPACKAGED],
    }


def markdown(document: dict) -> str:
    total = document["total"]
    lines = [
        "# 首发素材覆盖报告",
        "",
        f"由 `{document['generator']}` 生成。需求 {total['required']} 项："
        f"已交付 {total[DELIVERED]}，缺失 {total[MISSING]}，未入导出清单 {total[UNPACKAGED]}。",
        "",
        "| 需求组 | 已交付 | 缺失 | 未入清单 |",
        "|---|---|---|---|",
    ]
    for name, counts in document["groups"].items():
        lines.append(
            f"| {name} | {counts[DELIVERED]} | {counts[MISSING]} | {counts[UNPACKAGED]} |"
        )
    lines += ["", "## 需求未定（不计入统计）", ""]
    lines += [f"- {row['group']}：{row['note']}" for row in document["pending"]]
    for title, key in (
        ("缺失", "missing"),
        ("未入导出清单", "unpackaged"),
        ("index.json 有映射但不在需求清单", "unlisted"),
    ):
        lines += ["", f"## {title}（{len(document[key])}）", ""]
        lines += [f"- `{value}`" for value in document[key]]
    return "\n".join(lines) + "\n"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT, help="仓库根目录")
    parser.add_argument("--out", type=Path, required=True, help="报告输出目录")
    parser.add_argument(
        "--strict", action="store_true", help="有缺失或未入清单时退出 1"
    )
    args = parser.parse_args(argv)
    try:
        items, pending = evaluate(args.root)
    except (ValueError, KeyError) as error:
        print(f"需求清单无效: {error}", file=sys.stderr)
        return 1
    document = report(args.root, items, pending)
    args.out.mkdir(parents=True, exist_ok=True)
    (args.out / "art_coverage.json").write_text(
        json.dumps(document, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )
    (args.out / "art_coverage.md").write_text(markdown(document), encoding="utf-8")
    total = document["total"]
    print(
        f"ART_COVERAGE required={total['required']} delivered={total[DELIVERED]}"
        f" missing={total[MISSING]} unpackaged={total[UNPACKAGED]}"
    )
    if args.strict and (total[MISSING] or total[UNPACKAGED]):
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
