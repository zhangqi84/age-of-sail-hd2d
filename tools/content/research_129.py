"""#129 中文 DOS 选字器范围表与海战选格静态补证；不执行原程序。

独立研究导出，不改公共内容版本。输出目录必须不存在，不能位于输入树内。
"""

import argparse
import hashlib
import json
import struct
from pathlib import Path

from .font import glyph_address
from .evidence import Evidence


MAIN_SHA = "5854c3fc79c53e7cdb7c6ed70ed5eb01d251786a886060c6846d468453a499bc"
DS_FILE_BASE = 0x3D350
PAGE_SIZE = 60
CODE_SPANS = (
    (
        0x10B16,
        0x10C28,
        "12589222c61aed82f6be6b1dd2a1384142eb014cc2ff523210f5caace8f9a9a5",
    ),
    (
        0x10C28,
        0x10EA4,
        "d6d04851e2a0ce3576b1b7b9c5053247e6ad284ea26eb545b2cc7d4dbbbae0de",
    ),
    (
        0x34FBC,
        0x35148,
        "269750ca5b8341ae6f4aa27080d5a0242835210c49179b61e637e5886aa18edb",
    ),
    (
        0x3543C,
        0x354F6,
        "a42f074c04c9a00371152cf77580c9a49073dbfaca8828da674d2ed5da128c28",
    ),
    (
        0x356E6,
        0x358D2,
        "ce71f27b9a2eee4a4bf688423817151cb68a951233581e8ae5dca3413534aa34",
    ),
    (
        0x35935,
        0x359AF,
        "11e071aa0def998ac3c33ed44952ccb0450971e1d573b2b4c9b7a8be2b16147a",
    ),
)


def digest(raw: bytes) -> str:
    return hashlib.sha256(raw).hexdigest()


def encode(value: object) -> bytes:
    return (
        json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + "\n"
    ).encode()


def candidate_codes(start: int, end: int, jump_from: int, jump_to: int) -> list[int]:
    """3547E基础步进；不包含35782的绘制器额外跳段，不能直接切页。

    34FBC的2228是无效码哨兵。不能当CP932/Big5解码，也不能排序去重。
    """
    result, seen = [], set()
    code = start
    while code < end:
        if code in seen:
            raise ValueError("候选步进出现循环")
        seen.add(code)
        address = glyph_address(code)
        if address is not None and address[1] != 0x2228:
            result.append(code)
        code = jump_to if code == jump_from else code + 1
    return result


def selector_code_valid(code: int) -> bool:
    """34FBC仅判字码形式；D8C4..D8FD仍有效，尽管已超出2.PAT。

    分页辅助会走过end再由调用者拒绝翻页，所以不能用字形文件边界过滤。
    """
    lead, trail = divmod(code, 256)
    if lead == 0x82:
        return 0xA0 <= trail <= 0xF3
    return 0x81 <= lead <= 0xD8 and any(
        low <= trail <= high
        for low, high in ((0x30, 0x39), (0x41, 0x5A), (0x61, 0x7A), (0x80, 0xFD))
    )


def page_step(code: int, jump_from: int, jump_to: int, direction: int) -> int:
    """35496/354C6：先步进再过滤，累计60个有效码，不在helper内判end。"""
    source, target = (jump_from, jump_to) if direction == 1 else (jump_to, jump_from)
    count = 0
    for _ in range(65536 * PAGE_SIZE):
        code = target if code == source else (code + direction) & 65535
        if selector_code_valid(code):
            count += 1
        if count == PAGE_SIZE:
            return code
    raise ValueError("分页步进无有效字码")


def rendered_page(
    current: int, start: int, end: int, jump_from: int, jump_to: int
) -> list[int]:
    """356E6，35782额外跳段发生在基础步进后、下一格绘制前。"""
    result = []
    for _ in range(65536):
        if selector_code_valid(current):
            result.append(current)
        current = jump_to if current == jump_from else (current + 1) & 65535
        if current == jump_from and start != jump_to:
            current = jump_to
        if current >= end or len(result) == PAGE_SIZE:
            return result
    raise ValueError("绘制页未终止")


def grid_rect(column: int, row: int, camera_column: int) -> list[int]:
    """中文10B16；奇数世界列向下16px，与CombatGeometry邻接一致。"""
    x = column * 32
    y = row * 32 + ((camera_column + column) & 1) * 16
    return [x, y, x + 32, y + 32]


def unicode_candidates(rows: list[dict], source_getter) -> tuple[dict, set]:
    """仅复用逐字可对齐的既有已核转录；有冲突则禁用该码。"""
    found, conflicts, source_hashes = {}, set(), {}
    for row in rows:
        if not row.get("raw_hex") or not row.get("verified_transcription_text"):
            continue
        raw = bytes.fromhex(row["raw_hex"])
        pairs = raw.removesuffix(b"\0")
        text = row["verified_transcription_text"]
        if (
            row.get("source_verified") is not True
            or row["control_token_ids"]
            or len(pairs) != 2 * len(text)
            or "\ufffd" in text
            or any(not char.isprintable() for char in text)
            or any(pairs[n] < 0x81 for n in range(0, len(pairs), 2))
        ):
            continue
        source = source_getter(row["source"])
        if row["source"] not in source_hashes:
            source_hashes[row["source"]] = digest(source)
        at = row["offset"]
        if (
            source_hashes[row["source"]] != row["source_file_sha256"]
            or digest(raw) != row["span_sha256"]
            or source[at : at + len(raw)] != raw
        ):
            raise ValueError("Unicode复用转录原件跨度不一致")
        for index, char in enumerate(text):
            pair = pairs[index * 2 : index * 2 + 2]
            code = int.from_bytes(pair, "big")
            if code in found and found[code]["unicode"] != char:
                conflicts.add(code)
            found.setdefault(
                code,
                {
                    "unicode": char,
                    "source": {
                        "text_id": row["text_id"],
                        "source_file": row["source"],
                        "source_file_sha256": row["source_file_sha256"],
                        "text_span_file_offset": at,
                        "text_span_bytes": len(raw),
                        "text_span_sha256": row["span_sha256"],
                        "character_index": index,
                        "code_file_offset": at + 2 * index,
                        "code_span_sha256": digest(pair),
                    },
                },
            )
    return {
        code: value for code, value in found.items() if code not in conflicts
    }, conflicts


def build(
    original: Path, research: Path | None, output: Path, verify: bool = False
) -> dict:
    original, output = original.resolve(), output.resolve()
    research = research.resolve() if research is not None else None
    for protected in (original, research):
        if protected is not None and (
            output == protected or protected in output.parents
        ):
            raise ValueError("输出不能进入只读输入树")
    if output.exists():
        raise ValueError("输出目录必须不存在")
    main = (original / "MAIN.EXE").read_bytes()
    if digest(main) != MAIN_SHA:
        raise ValueError("中文MAIN SHA不匹配")
    inputs = {"MAIN.EXE": digest(main)}
    lock_path = (
        Path(__file__).resolve().parents[2] / "docs/inputs/original-files.sha256"
    )
    locked = {}
    for line in lock_path.read_text(encoding="utf-8-sig").splitlines():
        if line and not line.startswith("#"):
            expected, name = line.split(maxsplit=1)
            locked[Path(name.lstrip("*")).name] = expected
    fonts = {}
    for name in ("1.PAT", "2.PAT", "NAME.TBL"):
        raw = (original / name).read_bytes()
        inputs[name] = digest(raw)
        if inputs[name] != locked.get(name):
            raise ValueError("原件SHA清单不匹配：" + name)
        fonts[name] = raw
    repo_root = Path(__file__).resolve().parents[2]
    if research is not None:
        # 复用K03稳定ID；全目录不复制到输出。
        catalog_path = research / "resource-catalog/dos-v1/catalog.json"
        catalog_raw = catalog_path.read_bytes()
        inputs["resource-catalog/dos-v1/catalog.json"] = digest(catalog_raw)
        research_lock = lock_path.with_name("research-exports.sha256")
        expected_catalog = next(
            line.split()[0]
            for line in research_lock.read_text(encoding="utf-8-sig").splitlines()
            if line.endswith("exports/resource-catalog/dos-v1/catalog.json")
        )
        if digest(catalog_raw) != expected_catalog:
            raise ValueError("K03目录SHA清单不匹配")
        glyphs = {
            (r["file"], r["selector"]["glyph_index"]): r
            for r in json.loads(catalog_raw)["resources"]
            if r["kind"] == "glyph-original-bitmap"
        }
        evidence = Evidence(original, research, repo_root)
        text_rows = evidence.document("text-catalog/dos-v1/texts.json")
        cache = {}

        def source_getter(name: str) -> bytes:
            if name not in cache:
                cache[name] = evidence.source(name)
            return cache[name]

        unicode_map, unicode_conflicts = unicode_candidates(text_rows, source_getter)
        inputs.update(evidence.used)
    else:
        glyphs = None
        charset = json.loads(
            (repo_root / "tools/content/specs/dos_charset.json").read_text(
                encoding="utf-8"
            )
        )
        unicode_map = {
            int(code_hex, 16): {"unicode": ch, "source": "specs/dos_charset.json"}
            for code_hex, ch in charset.items()
            if len(ch) == 1
        }
        unicode_conflicts: set[int] = set()
    spans = []
    for lo, hi, expected in CODE_SPANS:
        raw = main[lo:hi]
        if digest(raw) != expected:
            raise ValueError("原码范围SHA不匹配")
        spans.append({"file_span": [lo, hi], "sha256": expected, "raw_hex": raw.hex()})

    def word(ds: int) -> int:
        return struct.unpack_from("<H", main, DS_FILE_BASE + ds)[0]

    def entry(selector: int, start: int, end: int, before: int, after: int) -> dict:
        starts, transitions = [start], []
        for current in starts:
            targets = []
            for direction in (1, -1):
                target = page_step(current, before, after, direction)
                if (direction == 1 and target >= end) or (
                    direction == -1 and target < start
                ):
                    target = current
                if target not in starts:
                    starts.append(target)
                targets.append(starts.index(target))
            transitions.append({"next": targets[0], "previous": targets[1]})

        def record(code: int) -> dict:
            name, slot, offset = glyph_address(code)
            raw = fonts[name][offset : offset + 28]
            if len(raw) != 28:
                raise ValueError("候选字形越界")
            if glyphs is not None:
                source = glyphs[(name, slot)]
                if verify and (
                    source["locator"]["offset"] != offset
                    or source["span_sha256"] != digest(raw)
                ):
                    raise ValueError("K03字形SHA或地址不一致")
                resource_id = source["resource_id"]
            else:
                resource_id = f"MOD01:DOS-CH:{name}:GLYPH:{slot:04d}"
            return {
                "code": code,
                "font_key": f"{name}:{slot}",
                "resource_id": resource_id,
                "glyph_sha256": digest(raw),
                "unicode": unicode_map.get(code, {}).get("unicode"),
                "unicode_source": unicode_map.get(code, {}).get("source"),
                "selectable": code in unicode_map,
            }

        pages = [
            [record(code) for code in rendered_page(current, start, end, before, after)]
            for current in starts
        ]
        return {
            "id": f"MOD13:DOS-CH:NAME-TABLE:{selector:02}",
            "selector": selector,
            "start": start,
            "end_exclusive": end,
            "jump_from_inclusive": before,
            "jump_to": after,
            "count": sum(len(page) for page in pages),
            "unique_codes": len({item["code"] for page in pages for item in page}),
            "page_size": PAGE_SIZE,
            "pages": pages,
            "page_starts": starts,
            "page_transitions": transitions,
        }

    tables = []
    for selector in range(10, 30):
        row = entry(
            selector,
            word(0xB65C + 2 * selector),
            word(0xB6D4 + 2 * selector),
            word(0xB6AC + 2 * selector),
            word(0xB684 + 2 * selector),
        )
        row["table_file_offsets"] = [
            DS_FILE_BASE + base + 2 * selector
            for base in (0xB65C, 0xB684, 0xB6AC, 0xB6D4)
        ]
        tables.append(row)
    # control1读取B70E/B710；跳段状态保持，但82xx范围内不会触发旧跳段。
    alternative = entry(1, word(0xB70E + 2), word(0xB710 + 2), 0xFFFF, 0xFFFF)
    calls = []
    for site in (0x10C63, 0x10D17, 0x10D87, 0x10DD9, 0x10E44):
        target = site + 3 + struct.unpack_from("<h", main, site + 1)[0]
        if main[site] != 0xE8 or target != 0x10B9C:
            raise ValueError("海战选格调用锚点不一致")
        calls.append(
            {
                "file_offset": site,
                "raw_hex": main[site : site + 3].hex(),
                "target": target,
            }
        )
    names = {
        "schema": 1,
        "main_sha256": MAIN_SHA,
        "ds_file_base": DS_FILE_BASE,
        "tables": tables,
        "common_alternative": alternative,
        "text_policy": "仅复用已核且逐源回读的Unicode；无映射者原字形预览但禁选；不猜编码",
        "candidate_buffer": {"ds": 0xB5DA, "entries": 60, "producer": 0x35771},
    }
    candidates = {
        item["code"]
        for row in tables + [alternative]
        for page in row["pages"]
        for item in page
    }
    names["unicode_coverage"] = {
        "candidate_unique": len(candidates),
        "mapped_unique": len(candidates & unicode_map.keys()),
        "unmapped_unique": len(candidates - unicode_map.keys()),
        "conflicting_codes": sorted(candidates & unicode_conflicts),
    }
    evidence = {
        "inputs": inputs,
        "original_execution": False,
        "code_spans": spans,
        "grid_calls": calls,
        "grid": {
            "columns": 13,
            "rows": 12,
            "tile_pixels": 32,
            "odd_world_column_y": 16,
            "world_stride": 52,
            "cancel": 65535,
        },
        "unknowns": [
            "资源族的中文场景色表绑定仍不足；不新增RGBA图像",
            "NAME.TBL已知1D7BA消费者为人名生成，非本选字器范围表",
            "未核全量间接调用、自然整战与设备显示",
        ],
    }
    artifacts = {
        "name-selector-tables.json": encode(names),
        "evidence.json": encode(evidence),
    }
    # 绑定工具/复用字库实现，版本名与正式内容包data_version分离。
    sources = {
        p.name: digest(p.read_bytes())
        for p in (Path(__file__), Path(__file__).with_name("font.py"))
    }
    version = digest(
        encode(
            {
                "inputs": inputs,
                "sources": sources,
                "outputs": {k: digest(v) for k, v in artifacts.items()},
            }
        )
    )
    report = {
        "verified": verify,
        "research_version": "m4c129-" + version[:24],
        "modifies_existing_content_package": False,
        "inputs": inputs,
        "sources": sources,
        "counts": {
            "categories": len(tables),
            "category_candidates": sum(r["count"] for r in tables),
            "category_pages": sum(len(r["pages"]) for r in tables),
            "alternative_candidates": alternative["count"],
        },
        "files": {k: digest(v) for k, v in artifacts.items()},
    }
    output.mkdir(parents=True)
    for name, raw in artifacts.items():
        (output / name).write_bytes(raw)
    (output / "report.json").write_bytes(encode(report))
    if verify:
        for name, expected in report["files"].items():
            if digest((output / name).read_bytes()) != expected:
                raise ValueError("输出回读SHA不一致")
    return report


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--original", type=Path, required=True)
    parser.add_argument("--research", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--verify", action="store_true")
    args = parser.parse_args()
    print(
        json.dumps(
            build(args.original, args.research, args.output, args.verify),
            ensure_ascii=False,
        )
    )


if __name__ == "__main__":
    main()
