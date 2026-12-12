"""ACC-M13-INPUT-C10：MENU.DAT 菜单文案外键与英文差异的生成式核对数据。

输入（全部只读）：
- 研究导出（经 docs/inputs/research-exports.sha256 校验）：
  - presentation/dos-v1/families/ui/menu-resource-interfaces.json：61 个菜单的条目数与每条文案的资源 ID；
  - presentation/dos-v1/families/ui/all-menu-texts.json：289 条菜单文案的 text_id、原字节与调用场景；
  - application/dos-v1/families/commands/command-bindings.json：40 个普通设施命令的中英文菜单位置；
  - application/dos-v1/families/commands/supply-variants.json：补给港 3 个命令的中英文菜单位置。
- 内容构建产物 data/text/<locale>.json：核对每条菜单文案已导入且跨度 SHA 一致。
- 仓库 content/text/ui/<locale>.json：游戏菜单键（如 ui:facility.market.buy）引用的 text_id。

输出只含 ID、序号、字节长度与 SHA，不含原版中文或英文文案，可以入库。
"""

import argparse
import hashlib
import json
import sys
from collections import defaultdict
from pathlib import Path

DOCS = {
    "menus": "presentation/dos-v1/families/ui/menu-resource-interfaces.json",
    "texts": "presentation/dos-v1/families/ui/all-menu-texts.json",
    "commands": "application/dos-v1/families/commands/command-bindings.json",
    "supply": "application/dos-v1/families/commands/supply-variants.json",
}
BUILT_LOCALES = ("zh_hant_original", "zh_hant", "zh_hans")
UI_LOCALES = ("zh_hans", "zh_hant")
MENU_PREFIX = "dos-zh:MENU.DAT:byte:"
SCHEMA = "menu_text_bindings"
SCHEMA_VERSION = 1


def _sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _body(raw_hex: str) -> bytes:
    """菜单文案以 NUL 结尾；英文标签导出带结尾 NUL，中文正文导出不带。"""
    return bytes.fromhex(raw_hex).rstrip(b"\0")


def _menu_entry(resource_id: str) -> tuple[int, int]:
    parts = resource_id.split(":")
    if len(parts) != 7 or parts[:4] != ["MOD01", "DOS", "MENU.DAT", "MENU"]:
        raise ValueError(f"菜单资源 ID 格式不符：{resource_id}")
    if parts[5] != "TEXT":
        raise ValueError(f"菜单资源 ID 格式不符：{resource_id}")
    return int(parts[4]), int(parts[6])


def _menus(interfaces: list[dict]) -> dict[int, int]:
    counts = {}
    for row in interfaces:
        if row.get("kind") == "menu-width-count-record":
            menu = int(row["selector"]["menu"])
            if menu in counts:
                raise ValueError(f"菜单重复：{menu}")
            counts[menu] = int(row["representation"]["entry_count"])
    if sorted(counts) != list(range(len(counts))):
        raise ValueError("菜单编号不连续")
    return counts


def _texts(interfaces: list[dict], corpus: list[dict], counts: dict[int, int]):
    records = {}
    for row in interfaces:
        if row.get("kind") != "custom-byte-text-with-NUL":
            continue
        text_id = row["representation"]["text_id"]
        if text_id in records:
            raise ValueError(f"文案资源重复：{text_id}")
        records[text_id] = row
    by_id = {}
    for row in corpus:
        if row["text_id"] in by_id:
            raise ValueError(f"菜单文案重复：{row['text_id']}")
        by_id[row["text_id"]] = row
    if set(records) != set(by_id):
        raise ValueError("菜单资源与菜单文案集合不一致")
    entries = {}
    for text_id, record in records.items():
        row = by_id[text_id]
        if not text_id.startswith(MENU_PREFIX):
            raise ValueError(f"非 MENU.DAT 文案：{text_id}")
        if row["resource_ids"] != [record["resource_id"]]:
            raise ValueError(f"文案资源 ID 不一致：{text_id}")
        if int(text_id[len(MENU_PREFIX) :], 16) != int(row["offset"]):
            raise ValueError(f"文案偏移不一致：{text_id}")
        if record["locator"]["offset"] != row["offset"]:
            raise ValueError(f"文案定位不一致：{text_id}")
        menu, entry = _menu_entry(record["resource_id"])
        if menu not in counts or not 0 <= entry < counts[menu]:
            raise ValueError(f"文案超出菜单条目数：{text_id}")
        if (menu, entry) in entries:
            raise ValueError(f"菜单位置重复：{menu}:{entry}")
        body = _body(row["raw_hex"])
        if len(body) != int(record["representation"]["body_bytes"]):
            raise ValueError(f"文案长度不一致：{text_id}")
        scenes = sorted({u["scene_id"] for u in row["uses"] if u.get("scene_id")})
        entries[(menu, entry)] = {
            "text_id": text_id,
            "resource_id": record["resource_id"],
            "byte_length": len(body),
            "raw_sha256": _sha(body),
            "scene_ids": scenes,
        }
    for menu, count in counts.items():
        for entry in range(count):
            if (menu, entry) not in entries:
                raise ValueError(f"菜单缺条目：{menu}:{entry}")
    return entries


def _ui_bindings(ui: dict[str, dict], problems: list[dict]) -> dict[str, list[str]]:
    """返回 text_id → 引用它的游戏菜单键；各 UI 语言包的绑定必须一致。"""
    per_locale = {}
    for locale, entries in ui.items():
        per_locale[locale] = {
            key: value["text_id"]
            for key, value in entries.items()
            if isinstance(value, dict)
            and str(value.get("text_id", "")).startswith(MENU_PREFIX)
        }
    locales = sorted(per_locale)
    base = per_locale[locales[0]] if locales else {}
    for locale in locales[1:]:
        for key in sorted(set(base) | set(per_locale[locale])):
            if base.get(key) != per_locale[locale].get(key):
                problems.append(
                    {"kind": "ui_locale_mismatch", "key": key, "locale": locale}
                )
    keys = defaultdict(list)
    for key, text_id in base.items():
        keys[text_id].append(key)
    return {text_id: sorted(values) for text_id, values in keys.items()}


def _command_rows(commands: list[dict], supply: list[dict]) -> list[dict]:
    rows = []
    for row in commands:
        native = row["native_table"]
        rows.append(
            {
                "stable_id": native["stable_id"],
                "parent_id": row["parent_id"],
                "facility_id": int(native["facility_id"]),
                "menu": int(native["menu_id"]),
                "selector": int(row["selector"]),
                "chinese": native["chinese_label"],
                "chinese_text_id": native["chinese_text_id"],
                "english": native["english_label"],
            }
        )
    for row in supply:
        rows.append(
            {
                "stable_id": row["stable_id"],
                "parent_id": "MOD11:DOS-EN:SUPPLY-HARBOR",
                "facility_id": None,
                "menu": int(row["menu_id"]),
                "selector": int(row["index"]),
                "chinese": row["chinese_menu_raw"],
                "chinese_text_id": row["chinese_text_id"],
                "english": row["english_menu_raw"],
            }
        )
    return rows


def generate(
    research: dict[str, list],
    built: dict[str, dict],
    ui: dict[str, dict],
) -> dict:
    """纯函数：research 键见 DOCS；built、ui 为 locale → entries。"""
    counts = _menus(research["menus"])
    texts = _texts(research["menus"], research["texts"], counts)
    problems: list[dict] = []
    ui_keys = _ui_bindings(ui, problems)
    location = {value["text_id"]: key for key, value in texts.items()}
    for key, text_ids in sorted(ui_keys.items()):
        if key not in location:
            for ui_key in text_ids:
                problems.append(
                    {"kind": "ui_unknown_text", "key": ui_key, "text_id": key}
                )

    menus = []
    for menu in sorted(counts):
        rows = []
        for entry in range(counts[menu]):
            item = dict(texts[(menu, entry)])
            text_id = item["text_id"]
            imported = {}
            for locale in sorted(built):
                found = built[locale].get(text_id)
                status = "missing"
                if found is not None:
                    status = (
                        "ok"
                        if found.get("source_sha256") == item["raw_sha256"]
                        else "sha_mismatch"
                    )
                imported[locale] = status
                if status != "ok":
                    problems.append(
                        {
                            "kind": "built_" + status,
                            "locale": locale,
                            "text_id": text_id,
                        }
                    )
            item["built"] = imported
            item["ui_keys"] = ui_keys.get(text_id, [])
            rows.append({"entry": entry, **item})
        menus.append({"menu": menu, "entry_count": counts[menu], "entries": rows})

    commands = []
    for row in _command_rows(research["commands"], research["supply"]):
        chinese, english = row["chinese"], row["english"]
        position = location.get(row["chinese_text_id"])
        if position is None:
            raise ValueError(f"命令中文标签不在菜单文案中：{row['stable_id']}")
        if position != (row["menu"], int(chinese["index"])):
            raise ValueError(f"命令中文菜单位置不一致：{row['stable_id']}")
        if int(chinese["file_offset"]) != int(
            row["chinese_text_id"][len(MENU_PREFIX) :], 16
        ):
            raise ValueError(f"命令中文偏移不一致：{row['stable_id']}")
        if _sha(_body(chinese["raw_hex"])) != texts[position]["raw_sha256"]:
            raise ValueError(f"命令中文标签字节不一致：{row['stable_id']}")
        english_body = _body(english["raw_hex"])
        commands.append(
            {
                "stable_id": row["stable_id"],
                "parent_id": row["parent_id"],
                "facility_id": row["facility_id"],
                "menu": row["menu"],
                "selector": row["selector"],
                "chinese": {
                    "index": int(chinese["index"]),
                    "text_id": row["chinese_text_id"],
                },
                "english": {
                    "index": int(english["index"]),
                    "file_offset": int(english["file_offset"]),
                    "byte_length": len(english_body),
                    "raw_sha256": _sha(english_body),
                },
                "index_differs": int(chinese["index"]) != int(english["index"]),
                "selector_differs": row["selector"] != int(chinese["index"]),
                "ui_keys": ui_keys.get(row["chinese_text_id"], []),
            }
        )
    commands.sort(key=lambda r: r["stable_id"])

    body = {"menus": menus, "commands": commands, "problems": problems}
    digest = _sha(json.dumps(body, ensure_ascii=False, sort_keys=True).encode("utf-8"))
    all_texts = [e for m in menus for e in m["entries"]]
    summary = {
        "menus": len(menus),
        "texts": len(all_texts),
        "texts_bound_to_ui": sum(1 for e in all_texts if e["ui_keys"]),
        "ui_keys": sum(len(e["ui_keys"]) for e in all_texts),
        "menus_bound_to_ui": sum(
            1 for m in menus if any(e["ui_keys"] for e in m["entries"])
        ),
        "commands": len(commands),
        "commands_bound_to_ui": sum(1 for c in commands if c["ui_keys"]),
        "english_index_differences": sum(1 for c in commands if c["index_differs"]),
        "selector_differences": sum(1 for c in commands if c["selector_differs"]),
        "built_locales": sorted(built),
        "problems": len(problems),
        "body_sha256": digest,
    }
    return {
        "schema": SCHEMA,
        "schema_version": SCHEMA_VERSION,
        "summary": summary,
        **body,
    }


def load_inputs(research: Path, data: Path, repo: Path):
    from .evidence import Evidence

    # 只读取研究文档；原版文件目录不参与，传入不存在的路径防止误用。
    evidence = Evidence(Path("/nonexistent-original"), research, repo)
    docs = {name: evidence.document(path) for name, path in DOCS.items()}
    built = {}
    for locale in BUILT_LOCALES:
        path = data / "text" / f"{locale}.json"
        built[locale] = json.loads(path.read_text(encoding="utf-8"))["entries"]
    ui = {}
    for locale in UI_LOCALES:
        path = repo / "content/text/ui" / f"{locale}.json"
        document = json.loads(path.read_text(encoding="utf-8"))
        ui[locale] = document.get("entries", document)
    sources = {
        "exports/" + path: evidence.used["exports/" + path] for path in DOCS.values()
    }
    return docs, built, ui, sources


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument(
        "--research", type=Path, required=True, help="研究导出 exports 目录"
    )
    parser.add_argument(
        "--data", type=Path, required=True, help="内容构建产物 data 目录"
    )
    parser.add_argument("--output", type=Path, required=True, help="核对数据输出路径")
    parser.add_argument(
        "--repo", type=Path, default=Path(__file__).resolve().parents[2]
    )
    args = parser.parse_args(argv)
    docs, built, ui, sources = load_inputs(args.research, args.data, args.repo)
    result = generate(docs, built, ui)
    result["sources"] = sources
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(
        json.dumps(result, ensure_ascii=False, sort_keys=True, indent=2) + "\n",
        encoding="utf-8",
    )
    print(json.dumps(result["summary"], ensure_ascii=False, sort_keys=True))
    return 1 if result["problems"] else 0


if __name__ == "__main__":
    sys.exit(main())
