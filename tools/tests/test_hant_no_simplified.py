"""验收：无（RC-314 文本自检：繁体界面包与现代剧情包里不能有简体字，10-21 审计 TEXT-15）。

判定：CJK 统一汉字里，GB2312 收、Big5 不收的字只在简体里用（换、标、页、统……）。
"""

import json
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
PACKS = ("content/text/ui/zh_hant.json", "content/text/story_modern/zh_hant.json")


def _simplified_only(char: str) -> bool:
    if not "一" <= char <= "鿿":
        return False
    try:
        char.encode("gb2312")
    except UnicodeEncodeError:
        return False
    try:
        char.encode("big5")
    except UnicodeEncodeError:
        return True
    return False


@pytest.mark.parametrize("pack", PACKS)
def test_hant_pack_has_no_simplified_only_characters(pack: str) -> None:
    entries = json.loads((ROOT / pack).read_text(encoding="utf-8"))["entries"]
    found = {
        key: sorted({c for c in entry.get("text") or "" if _simplified_only(c)})
        for key, entry in entries.items()
    }
    assert {key: chars for key, chars in found.items() if chars} == {}


def test_rule_flags_simplified_and_spares_traditional() -> None:
    assert _simplified_only("换") and _simplified_only("页")
    assert not _simplified_only("換") and not _simplified_only("頁")
    assert not _simplified_only("～")
