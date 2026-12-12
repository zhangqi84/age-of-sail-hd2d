"""验收：无（TEXT-22：繁体界面文案按台湾用法统一用词，例如游戏手柄写“手把”）"""

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
# 简体用词 → 繁体（台湾）用词；只查仓库内的现代界面文本，原版文本不在这里。
TERMS = {"手柄": "手把"}


def _hant_files() -> list[Path]:
    return sorted(
        path
        for base in ("content/text", "content/text_supplements")
        for path in (ROOT / base).rglob("*.json")
        if "zh_hant" in path.name
    )


def test_hant_ui_text_uses_taiwan_terms():
    assert _hant_files(), "找不到繁体界面文本"
    bad = []
    for path in _hant_files():
        entries = json.loads(path.read_text(encoding="utf-8")).get("entries", {})
        for key, entry in entries.items():
            text = entry.get("text") if isinstance(entry, dict) else None
            for wrong, right in TERMS.items():
                if isinstance(text, str) and wrong in text:
                    bad.append(f"{path.relative_to(ROOT)} {key}：{wrong} → {right}")
    assert bad == []
