"""需求：REQ-M13-INPUT   验收：ACC-M13-INPUT（C10 核对数据）
MENU.DAT 菜单文案外键与英文差异的生成式核对数据；合成输入，不需要原版文件或研究导出。
"""

import copy
import hashlib
import json
from pathlib import Path

import pytest

from tools.content import menu_text_check as mtc

ORACLE = (
    Path(__file__).resolve().parents[2] / "tests/oracles/text/menu_text_bindings.json"
)


def _sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _research():
    """两个菜单：菜单 0 两条、菜单 1 一条；菜单 0 是一个设施的两条命令。"""
    texts = [(0, 0, 0x10, "8a8b2020"), (0, 1, 0x17, "8c8d2020"), (1, 0, 0x20, "8e8f")]
    menus = [
        {"kind": "source-file", "resource_id": "MOD01:DOS-CH:FILE:MENU.DAT"},
        {
            "kind": "menu-width-count-record",
            "selector": {"menu": 0},
            "representation": {"entry_count": 2, "width_byte": 4},
        },
        {
            "kind": "menu-width-count-record",
            "selector": {"menu": 1},
            "representation": {"entry_count": 1, "width_byte": 2},
        },
    ]
    corpus = []
    for menu, entry, offset, raw in texts:
        text_id = f"dos-zh:MENU.DAT:byte:{offset:08X}"
        resource = f"MOD01:DOS:MENU.DAT:MENU:{menu}:TEXT:{entry}"
        menus.append(
            {
                "kind": "custom-byte-text-with-NUL",
                "resource_id": resource,
                "locator": {"offset": offset},
                "representation": {"text_id": text_id, "body_bytes": len(raw) // 2},
            }
        )
        corpus.append(
            {
                "text_id": text_id,
                "offset": offset,
                "raw_hex": raw,
                "resource_ids": [resource],
                "text": "不应出现",
                "uses": [
                    {"scene_id": None},
                    {"scene_id": f"dos-zh:menu-call:{offset:05X}"},
                    {"scene_id": f"dos-zh:menu-call:{offset:05X}"},
                ],
            }
        )
    commands = [
        {
            "parent_id": "MOD11:DOS-EN:PARENT:00",
            "selector": index,
            "native_table": {
                "stable_id": f"MOD06:DOS-EN:FACILITY:00:COMMAND:{index:02d}",
                "facility_id": 0,
                "menu_id": 0,
                "chinese_text_id": f"dos-zh:MENU.DAT:byte:{offset:08X}",
                "chinese_label": {
                    "index": index,
                    "file_offset": offset,
                    "raw_hex": raw + "00",
                },
                "english_label": {
                    "index": index,
                    "file_offset": 0x40 + index * 8,
                    "raw_hex": ("Buy" if index == 0 else "Sell").encode().hex() + "00",
                },
            },
        }
        for index, (_, _, offset, raw) in enumerate(texts[:2])
    ]
    supply = [
        {
            "stable_id": "MOD06:DOS-EN:SUPPLY-HARBOR:COMMAND:00",
            "menu_id": 1,
            "index": 0,
            "chinese_text_id": "dos-zh:MENU.DAT:byte:00000020",
            "chinese_menu_raw": {"index": 0, "file_offset": 0x20, "raw_hex": "8e8f00"},
            "english_menu_raw": {
                "index": 1,
                "file_offset": 0x60,
                "raw_hex": "5361696c00",
            },
        }
    ]
    return {"menus": menus, "texts": corpus, "commands": commands, "supply": supply}


def _built(research):
    entries = {
        row["text_id"]: {"source_sha256": _sha(bytes.fromhex(row["raw_hex"]))}
        for row in research["texts"]
    }
    return {locale: copy.deepcopy(entries) for locale in mtc.BUILT_LOCALES}


def _ui():
    entries = {
        "ui:facility.x.buy": {"text_id": "dos-zh:MENU.DAT:byte:00000010"},
        "ui:facility.x.sell": {"text_id": "dos-zh:MENU.DAT:byte:00000017"},
        "ui:supply_port.sail": {"text_id": "dos-zh:MENU.DAT:byte:00000020"},
        "ui:other": {"text_id": "dos-zh:MESSAGE.DAT:byte:00000001"},
        "ui:plain": {"text": "现代文案"},
    }
    return {locale: copy.deepcopy(entries) for locale in mtc.UI_LOCALES}


def test_binds_every_menu_entry_ui_key_and_english_position():
    research = _research()
    result = mtc.generate(research, _built(research), _ui())
    assert result["schema"] == "menu_text_bindings"
    assert [m["entry_count"] for m in result["menus"]] == [2, 1]
    first = result["menus"][0]["entries"][0]
    assert first["text_id"] == "dos-zh:MENU.DAT:byte:00000010"
    assert first["resource_id"] == "MOD01:DOS:MENU.DAT:MENU:0:TEXT:0"
    assert first["byte_length"] == 4
    assert first["raw_sha256"] == _sha(bytes.fromhex("8a8b2020"))
    assert first["scene_ids"] == ["dos-zh:menu-call:00010"]
    assert first["ui_keys"] == ["ui:facility.x.buy"]
    assert set(first["built"].values()) == {"ok"}
    supply = [c for c in result["commands"] if "SUPPLY" in c["stable_id"]][0]
    assert supply["index_differs"] is True
    assert supply["english"]["raw_sha256"] == _sha(b"Sail")
    summary = result["summary"]
    assert summary["menus"] == 2
    assert summary["texts"] == 3
    assert summary["texts_bound_to_ui"] == 3
    assert summary["ui_keys"] == 3
    assert summary["commands"] == 3
    assert summary["english_index_differences"] == 1
    assert summary["selector_differences"] == 0
    assert summary["problems"] == 0
    assert result["problems"] == []


def test_output_carries_no_original_text_or_raw_bytes():
    research = _research()
    text = json.dumps(
        mtc.generate(research, _built(research), _ui()), ensure_ascii=False
    )
    assert "不应出现" not in text
    assert "raw_hex" not in text
    assert "Sail" not in text and "Buy" not in text
    assert "8a8b2020" not in text


def test_output_is_deterministic_and_digest_covers_body():
    research = _research()
    a = mtc.generate(research, _built(research), _ui())
    b = mtc.generate(copy.deepcopy(research), _built(research), _ui())
    assert a == b
    body = {key: a[key] for key in ("menus", "commands", "problems")}
    digest = _sha(json.dumps(body, ensure_ascii=False, sort_keys=True).encode("utf-8"))
    assert a["summary"]["body_sha256"] == digest


def test_built_missing_and_sha_mismatch_are_reported_not_hidden():
    research = _research()
    built = _built(research)
    del built["zh_hans"]["dos-zh:MENU.DAT:byte:00000010"]
    built["zh_hant"]["dos-zh:MENU.DAT:byte:00000017"]["source_sha256"] = "0" * 64
    result = mtc.generate(research, built, _ui())
    kinds = sorted((p["kind"], p["locale"]) for p in result["problems"])
    assert kinds == [("built_missing", "zh_hans"), ("built_sha_mismatch", "zh_hant")]
    entry = result["menus"][0]["entries"][0]
    assert entry["built"]["zh_hans"] == "missing"
    assert result["summary"]["problems"] == 2


def test_ui_locale_mismatch_and_unknown_text_are_reported():
    research = _research()
    ui = _ui()
    ui["zh_hant"]["ui:facility.x.sell"]["text_id"] = "dos-zh:MENU.DAT:byte:00000010"
    ui["zh_hans"]["ui:ghost"] = {"text_id": "dos-zh:MENU.DAT:byte:000000FF"}
    ui["zh_hant"]["ui:ghost"] = {"text_id": "dos-zh:MENU.DAT:byte:000000FF"}
    result = mtc.generate(research, _built(research), ui)
    kinds = sorted(p["kind"] for p in result["problems"])
    assert kinds == ["ui_locale_mismatch", "ui_unknown_text"]


@pytest.mark.parametrize(
    "mutate,message",
    [
        (lambda r: r["menus"][1]["representation"].update(entry_count=3), "缺条目"),
        (lambda r: r["texts"].pop(), "集合不一致"),
        (lambda r: r["texts"][0].update(offset=0x11), "偏移"),
        (lambda r: r["texts"][0].update(raw_hex="8a8b20"), "长度"),
        (lambda r: r["texts"][0].update(resource_ids=["x"]), "资源 ID"),
        (
            lambda r: r["commands"][0]["native_table"]["chinese_label"].update(index=1),
            "菜单位置",
        ),
        (
            lambda r: r["commands"][0]["native_table"]["chinese_label"].update(
                raw_hex="9999202000"
            ),
            "字节",
        ),
        (
            lambda r: r["supply"][0].update(
                chinese_text_id="dos-zh:MENU.DAT:byte:00000099"
            ),
            "不在菜单文案",
        ),
    ],
)
def test_research_contract_breaks_are_rejected(mutate, message):
    research = _research()
    built = _built(research)
    mutate(research)
    with pytest.raises(ValueError, match=message):
        mtc.generate(research, built, _ui())


def test_committed_oracle_is_self_consistent_and_text_free():
    raw = ORACLE.read_bytes()
    assert all(b < 0x80 for b in raw), "核对数据不得含原版文案"
    oracle = json.loads(raw)
    assert oracle["schema"] == mtc.SCHEMA
    assert oracle["schema_version"] == mtc.SCHEMA_VERSION
    body = {key: oracle[key] for key in ("menus", "commands", "problems")}
    digest = _sha(json.dumps(body, ensure_ascii=False, sort_keys=True).encode("utf-8"))
    summary = oracle["summary"]
    assert summary["body_sha256"] == digest
    # 原版范围：MENU.DAT 61 个菜单、289 条文案；40 个普通设施命令 + 补给港 3 个。
    assert summary["menus"] == len(oracle["menus"]) == 61
    assert summary["texts"] == 289
    assert summary["commands"] == 43
    assert summary["problems"] == 0
    for path in mtc.DOCS.values():
        assert "exports/" + path in oracle["sources"]
