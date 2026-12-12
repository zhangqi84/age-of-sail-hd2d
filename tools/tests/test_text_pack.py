"""验收：无（文本包自检：tools/pack/pack_data.py 按语言打文本包，GDScript 用例读的样例数据目录）。

样例数据目录 tests/fixtures/nkp/text_data 入库，tests/unit/text/test_text_pack.gd 用 TextService 从包里读回。
内容或格式变了要重新生成：python tools/tests/test_text_pack.py
"""

from __future__ import annotations

import hashlib
import json
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/pack"))
import pack_data  # noqa: E402

FIXTURE = ROOT / "tests/fixtures/nkp/text_data"


def _package(locale: str, entries: dict) -> bytes:
    rows = {
        key: {"text": text, "controls": [], "review": "approved"}
        for key, text in entries.items()
    }
    return json.dumps(
        {"locale": locale, "entries": rows}, ensure_ascii=False, sort_keys=True
    ).encode("utf-8")


SOURCES = {
    "text/zh_hans.json": _package("zh_Hans", {"greeting": "你好{0:s}"}),
    "text/ui/zh_hans.json": _package("zh_Hans", {"ui:test.ok": "确定"}),
    "text/story_modern/zh_hans.json": _package("zh_Hans", {"story:test.title": "序章"}),
    "text/zh_hant.json": _package("zh_Hant", {"greeting": "你好{0:s}"}),
    "text/ui/zh_hant.json": _package("zh_Hant", {"ui:test.ok": "確定"}),
    "text/zh_hant_original.json": _package(
        "zh_Hant_original", {"greeting": "你好{0:s}", "only_original": "原版"}
    ),
    "text/index.json": b'{"counts": {}}',
}


def build_fixture(folder: Path) -> None:
    if folder.exists():
        shutil.rmtree(folder)
    for relative, content in SOURCES.items():
        path = folder / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content)
    manifest = {
        "files": [
            {"path": relative, "sha256": hashlib.sha256(content).hexdigest()}
            for relative, content in SOURCES.items()
        ]
    }
    (folder / "manifest.json").write_text(
        json.dumps(manifest, indent=2) + "\n", encoding="utf-8"
    )
    pack_data.pack(folder)


def test_fixture_is_current(tmp_path):
    build_fixture(tmp_path / "text_data")
    built = sorted(
        p.relative_to(tmp_path / "text_data").as_posix()
        for p in (tmp_path / "text_data").rglob("*")
        if p.is_file()
    )
    kept = sorted(
        p.relative_to(FIXTURE).as_posix() for p in FIXTURE.rglob("*") if p.is_file()
    )
    assert built == kept
    for relative in built:
        assert (FIXTURE / relative).read_bytes() == (
            tmp_path / "text_data" / relative
        ).read_bytes(), relative


def test_text_packs_round_trip(tmp_path):
    folder = tmp_path / "data"
    build_fixture(folder)
    for relative, content in SOURCES.items():
        assert pack_data.read_bytes(folder, relative) == content, relative


if __name__ == "__main__":
    build_fixture(FIXTURE)
    for path in sorted(FIXTURE.rglob("*")):
        if path.is_file():
            print(
                path.relative_to(FIXTURE), hashlib.sha256(path.read_bytes()).hexdigest()
            )
