"""需求：REQ-M02-TEXT   验收：ACC-M02-TEXT
DEC-TEXT-REVIEW：译名对照表抽取全部专名类别、保留人工字段；预审导出按批次生成且拒绝写入仓库。
"""

import json
import sys
from pathlib import Path

import pytest

from tools.text import export_review, glossary, review
from tools.text.approved_names import ApprovedNames


def _write(path: Path, value) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False), encoding="utf-8")


def _entry(text: str) -> dict:
    return {"text": text, "controls": [], "bindings": [], "review": "machine"}


def _data(tmp_path: Path) -> Path:
    data = tmp_path / "data"
    names = {
        "dos-zh:MAIN.EXE:byte:00000001": ("塞維爾", "塞维尔"),
        "dos-zh:MAIN.EXE:byte:00000002": ("約翰", "约翰"),
        "dos-zh:MAIN.EXE:byte:00000003": ("法雷爾", "法雷尔"),
        "dos-zh:MAIN.EXE:byte:00000004": ("執事", "执事"),
        "dos-zh:MAIN.EXE:byte:00000005": ("蘿拉", "萝拉"),
        "dos-zh:NAME.TBL:byte:00000000": ("約翰", "约翰"),
        "dos-zh:NAME.TBL:byte:0000000D": ("斯通", "斯通"),
        "dos-zh:COLONY.DAT:byte:00000000": ("金字塔", "金字塔"),
        "dos-zh:COLONY.DAT:byte:00000010": ("古代的墓。", "古代的墓。"),
        "dos-zh:MAIN.EXE:byte:00000006": ("匕首", "匕首"),
        "dos-zh:MAIN.EXE:byte:00000007": ("輕木帆船", "轻木帆船"),
        "dos-zh:MAIN.EXE:byte:00000008": ("丁香", "丁香"),
        "dos-zh:MAIN.EXE:byte:00000009": ("朗姆酒", "朗姆酒"),
        "dos-zh:MESSAGE.DAT:byte:00000010": ("約翰到塞維爾去。", "约翰到塞维尔去。"),
        **{
            f"dos-zh:MAIN.EXE:byte:{x:08X}": ("葡萄牙", "葡萄牙")
            for x in glossary.NATIONS
        },
        **{
            f"dos-zh:MESSAGE.DAT:byte:{x:08X}": ("地中海", "地中海")
            for x in glossary.REGIONS
        },
    }
    parts = [
        {
            "nation": 0,
            "candidate": 0,
            "first": "dos-zh:NAME.TBL:byte:00000000",
            "last": "dos-zh:NAME.TBL:byte:0000000D",
        }
    ]
    for locale, index in (("zh_hans", 1), ("zh_hant_original", 0)):
        _write(
            data / f"text/{locale}.json",
            {
                "entries": {k: _entry(v[index]) for k, v in names.items()},
                "name_parts": parts,
            },
        )
    _write(
        data / "text/ui/zh_hans.json",
        {"entries": {"ui:a": _entry("去塞维尔"), "ui:b": {"text_id": "x"}}},
    )
    _write(
        data / "initial_state.json",
        {
            "port_locations": [{"name_text_id": "dos-zh:MAIN.EXE:byte:00000001"}],
            "persons": [
                {
                    "first_name_text_id": "dos-zh:MAIN.EXE:byte:00000002",
                    "last_name_text_id": "dos-zh:MAIN.EXE:byte:00000003",
                }
            ],
            "notables": [{"name_text_id": "dos-zh:MAIN.EXE:byte:00000004"}],
            "pub_npcs": [{"name_text_id": "dos-zh:MAIN.EXE:byte:00000005"}],
        },
    )
    _write(data / "tables/discoveries.json", {"entries": [{}]})
    _write(
        data / "tables/items.json",
        {"entries": [{"name_text_id": "dos-zh:MAIN.EXE:byte:00000006"}]},
    )
    _write(
        data / "tables/ship_types.json",
        {"entries": [{"template_name_text_id": "dos-zh:MAIN.EXE:byte:00000007"}]},
    )
    _write(
        data / "tables/goods.json",
        {"entries": [{"name_text_id": "dos-zh:MAIN.EXE:byte:00000008"}]},
    )
    _write(
        data / "tables/facilities.json",
        {"drinks": [{"name_text_id": "dos-zh:MAIN.EXE:byte:00000009"}]},
    )
    return data


def test_glossary_extracts_every_category_and_counts_occurrences(tmp_path):
    document = glossary.build(_data(tmp_path))
    assert all(document["categories"][c] >= 1 for c in glossary.CATEGORIES)
    by_key = {(t["category"], t["original"]): t for t in document["terms"]}
    port = by_key[("港口名", "塞維爾")]
    assert port["current"] == "塞维尔" and port["status"] == "待定"
    # 名称自身 1 条 + 正文 1 条 + 界面自有文案 1 条；界面别名不计。
    assert port["occurrences"] == {"entries": 3, "total": 3}
    john = by_key[("人名", "約翰")]
    assert john["roles"] == ["人物名", "随机姓名·名"] and len(john["text_ids"]) == 2
    assert by_key[("地名", "葡萄牙")]["roles"] == ["国家"]
    assert ("发现物", "金字塔") in by_key and ("发现物", "古代的墓。") not in by_key
    assert by_key[("商品", "朗姆酒")]["roles"] == ["酒馆饮品"]


def test_glossary_keeps_human_fields_and_text_terms_on_regeneration(tmp_path):
    data = _data(tmp_path)
    first = glossary.build(data)
    for term in first["terms"]:
        if term["original"] == "塞維爾":
            term.update(suggested="塞维利亚", status="建议改", basis="通行译名")
            term.update(prereview="主导预审：建议改")
            term.update(review="user_approved", review_date="2026-10-18")
        if term["original"] == "約翰":
            term.update(
                status="待定",
                prereview="待用户选择",
                candidates=["若昂", "约翰"],
                per_text_id={x: "若昂" for x in term["text_ids"]},
            )
    first["terms"].append(
        {
            "category": "人名",
            "current": "约翰到",
            "original": "約翰到",
            "roles": ["正文"],
            "source": "text",
            "status": "待定",
            "suggested": "",
            "basis": "",
            "text_ids": [],
        }
    )
    second = glossary.build(data, first, {"dos-zh:MAIN.EXE:byte:00000006": "Dagger"})
    by_key = {(t["category"], t["original"]): t for t in second["terms"]}
    assert by_key[("港口名", "塞維爾")]["suggested"] == "塞维利亚"
    assert by_key[("港口名", "塞維爾")]["status"] == "建议改"
    assert by_key[("港口名", "塞維爾")]["review"] == "user_approved"
    assert by_key[("港口名", "塞維爾")]["review_date"] == "2026-10-18"
    assert by_key[("人名", "約翰到")]["occurrences"]["entries"] == 1
    assert by_key[("物品", "匕首")]["english"] == "Dagger"
    assert second["statuses"]["建议改"] == 1
    john = by_key[("人名", "約翰")]
    assert john["candidates"] == ["若昂", "约翰"] and len(john["per_text_id"]) == 2
    assert second["prereviews"] == {
        "主导预审：建议改": 1,
        "主导预审：保持": 0,
        "待用户选择": 1,
    }
    markdown = glossary.render_markdown(second)
    assert all(f"## {c}" in markdown for c in glossary.CATEGORIES)
    assert "| 塞維爾 | 塞维尔 | 塞维利亚 | 建议改 | 建议改 |" in markdown
    assert "候选：若昂 / 约翰" in markdown and "00000002→若昂" in markdown
    first["terms"][0]["prereview"] = "随便"
    with pytest.raises(ValueError, match="预审"):
        glossary.build(data, first)
    first["terms"][0]["status"] = "随便"
    with pytest.raises(ValueError, match="状态"):
        glossary.build(data, first)


def test_glossary_render_only_rewrites_markdown_from_json(tmp_path, monkeypatch):
    docs = tmp_path / "docs"
    document = glossary.build(_data(tmp_path))
    _write(docs / "glossary.json", document)
    monkeypatch.setattr(
        sys, "argv", ["glossary.py", "--render-only", "--docs", str(docs)]
    )
    assert glossary.main() == 0
    markdown = (docs / "glossary.md").read_text(encoding="utf-8")
    assert markdown == glossary.render_markdown(document)


def test_regeneration_registers_known_scoped_body_ids_and_rejects_unknown_ids(tmp_path):
    data = _data(tmp_path)
    first = glossary.build(data)
    john = next(t for t in first["terms"] if t["original"] == "約翰")
    body_id = "dos-zh:MESSAGE.DAT:byte:00000010"
    john.update(
        suggested="若昂",
        status="建议改",
        review="user_approved",
        review_date="2026-10-18",
        per_text_id={body_id: "若昂"},
    )
    second = glossary.build(data, first)
    registered = next(t for t in second["terms"] if t["original"] == "約翰")
    assert registered["text_ids"] == sorted([*john["text_ids"], body_id])
    assert registered["per_text_id"] == {body_id: "若昂"}
    assert registered["current"] == "约翰"
    rules = ApprovedNames(second["terms"])
    assert (
        rules.apply(body_id, "zh_Hans", _entry("约翰到塞维尔去。"))[0]["text"]
        == "若昂到塞维尔去。"
    )
    for locale in ("zh_Hant", "zh_Hant_original"):
        original = _entry("約翰到塞維爾去。")
        assert rules.apply(body_id, locale, original) == (original, [])
    john["per_text_id"]["dos-zh:SNR3.DAT:byte:FFFFFFFF"] = "若昂"
    with pytest.raises(ValueError, match="不存在"):
        glossary.build(data, first)


def test_approved_glossary_regeneration_preserves_source_keys_and_scoped_outputs(
    tmp_path,
):
    data = _data(tmp_path)
    first = glossary.build(data)
    first["approval"] = {"date": "2026-10-18", "comment_id": 6247666317}
    for term in first["terms"]:
        if term["original"] in ("塞維爾", "約翰"):
            term.update(
                review="user_approved", review_date="2026-10-18", status="建议改"
            )
            term["suggested"] = "塞维利亚" if term["original"] == "塞維爾" else "若昂"
            if term["original"] == "約翰":
                term["per_text_id"] = {
                    "dos-zh:MAIN.EXE:byte:00000002": "若昂",
                    "dos-zh:NAME.TBL:byte:00000000": "约翰",
                }
    path = data / "text/zh_hans.json"
    document = json.loads(path.read_text(encoding="utf-8"))
    document["entries"]["dos-zh:MAIN.EXE:byte:00000001"]["text"] = "塞维利亚"
    document["entries"]["dos-zh:MAIN.EXE:byte:00000002"]["text"] = "若昂"
    _write(path, document)
    second = glossary.build(data, first)
    by_key = {(t["category"], t["original"]): t for t in second["terms"]}
    assert by_key[("港口名", "塞維爾")]["current"] == "塞维尔"
    assert by_key[("人名", "約翰")]["current"] == "约翰"
    assert by_key[("人名", "約翰")]["display_by_text_id"] == {
        "dos-zh:MAIN.EXE:byte:00000002": "若昂",
        "dos-zh:NAME.TBL:byte:00000000": "约翰",
    }
    assert second["approval"] == first["approval"]
    rules = ApprovedNames(second["terms"])
    assert rules.apply("port", "zh_Hans", _entry("塞维尔"))[0]["text"] == "塞维利亚"
    assert (
        rules.apply("dos-zh:MAIN.EXE:byte:00000002", "zh_Hans", _entry("约翰"))[0][
            "text"
        ]
        == "若昂"
    )


def test_review_export_writes_one_page_per_batch_and_refuses_repo_paths(
    tmp_path, monkeypatch
):
    data = _data(tmp_path)
    for locale in ("zh_hant",):
        source = json.loads(
            (data / "text/zh_hant_original.json").read_text(encoding="utf-8")
        )
        _write(data / f"text/{locale}.json", source)
    _write(
        data / "text/ui/zh_hant.json",
        {"entries": {"ui:a": _entry("去塞維爾"), "ui:b": {"text_id": "x"}}},
    )
    repo = tmp_path / "repo"
    hans = json.loads((data / "text/zh_hans.json").read_text(encoding="utf-8"))[
        "entries"
    ]
    ids = sorted([*hans, "ui:a"])
    by_source = {}
    for text_id in ids:
        by_source.setdefault(review.source_key(text_id), []).append(text_id)
    batches = []
    for index, (source, members) in enumerate(sorted(by_source.items()), 1):
        batches.append(
            {
                "count": len(members),
                "first": members[0],
                "id": f"{index:02d}-{source.lower().replace('.', '-')}-1",
                "ids_sha256": review._ids_sha(members),
                "last": members[-1],
                "sources": [source],
                "title": source,
            }
        )
    _write(
        repo / "content/text/review/batches.json",
        {
            "schema": review.BATCHES_SCHEMA,
            "version": review.SCHEMA_VERSION,
            "batches": batches,
        },
    )
    report = {
        "data_version": "v",
        "issues": [
            {
                "check": "font_missing",
                "detail": {"codepoints": ["U+4E19"]},
                "locale": "zh_hans",
                "severity": "error",
                "text_id": "ui:a",
            }
        ],
        "summary": {
            "by_check": {
                "font_missing": {"entries": 1, "issues": 1, "severity": "error"}
            }
        },
    }
    out = tmp_path / "export"
    result = export_review.export(data, out, repo, report)
    assert result["batches"] == len(batches)
    pages = sorted(p.name for p in out.glob("*.html"))
    assert "index.html" in pages and len(pages) == len(batches) + 1
    new_copy = next(out.glob("*-ui-1.html")).read_text(encoding="utf-8")
    assert "去塞維爾" in new_copy and "font_missing" in new_copy and "丙" in new_copy
    monkeypatch.setattr(
        sys,
        "argv",
        [
            "export_review.py",
            "--data",
            str(data),
            "--out",
            str(repo / "docs/x"),
            "--repo",
            str(repo),
        ],
    )
    with pytest.raises(SystemExit) as stopped:
        export_review.main()
    assert stopped.value.code == 1


@pytest.mark.parametrize(
    "folder,text",
    [
        (None, "另一个人物"),
        ("ui", "另一个人物"),
        ("story_modern", "另一个人物"),
        (None, "{0:约翰}"),
    ],
)
def test_scoped_body_ids_require_the_registered_name_in_the_body(
    tmp_path, folder, text
):
    data = _data(tmp_path)
    first = glossary.build(data)
    john = next(t for t in first["terms"] if t["original"] == "約翰")
    identifier = "dos-zh:MESSAGE.DAT:byte:00000010" if folder is None else "scoped:body"
    path = (
        data / "text" / ("zh_hans.json" if folder is None else folder + "/zh_hans.json")
    )
    document = (
        json.loads(path.read_text(encoding="utf-8"))
        if path.is_file()
        else {"entries": {}}
    )
    document["entries"][identifier] = _entry(text)
    _write(path, document)
    john.update(review="user_approved", per_text_id={identifier: "若昂"})
    with pytest.raises(ValueError, match="正文.*名字"):
        glossary.build(data, first)


@pytest.mark.parametrize("text", ["约翰出航", "若昂出航"])
def test_scoped_body_accepts_source_or_already_approved_name(tmp_path, text):
    data = _data(tmp_path)
    first = glossary.build(data)
    john = next(t for t in first["terms"] if t["original"] == "約翰")
    identifier = "dos-zh:MESSAGE.DAT:byte:00000010"
    path = data / "text/zh_hans.json"
    document = json.loads(path.read_text(encoding="utf-8"))
    document["entries"][identifier] = _entry(text)
    _write(path, document)
    john.update(review="user_approved", per_text_id={identifier: "若昂"})
    glossary.build(data, first)
