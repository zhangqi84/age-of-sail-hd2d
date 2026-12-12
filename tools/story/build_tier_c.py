"""重建 content/story/tier_c.json：C 级事件键清单（STORY-22，DEC-STORY-MODERN）。

来源是 docs/story/presentation-tiers.md 第 4 节“全部事件”各表的“级”列。运行时 StoryDirector
按它把 C 级事件交给演出层用标准对话框版式（不压暗、不推镜）；不在清单里、也没有 A 级描述的事件按 B 级。
用法：python3 tools/story/build_tier_c.py [--check]
"""

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DOC = ROOT / "docs" / "story" / "presentation-tiers.md"
OUT = ROOT / "content" / "story" / "tier_c.json"
ROW = re.compile(r"^\| (SNR[0-9]:[0-9A-F]{8}) \|(.*)\|\s*$")


def c_events(text: str) -> list[str]:
    section = text.split("## 4. 全部事件")[1].split("\n## 5.")[0]
    events = []
    for line in section.splitlines():
        match = ROW.match(line)
        if not match:
            continue
        cells = [cell.strip() for cell in match.group(2).split("|")]
        # 列：章.节、触发场所、出场人物、插图、级、概要。
        if len(cells) >= 6 and cells[4] == "C":
            events.append(match.group(1))
    return sorted(set(events))


def build() -> dict:
    return {
        "format": 1,
        "note": "C 级事件键（由 tools/story/build_tier_c.py 按 docs/story/presentation-tiers.md 第 4 节生成，勿手改）",
        "events": c_events(DOC.read_text(encoding="utf-8")),
    }


def main() -> int:
    text = json.dumps(build(), ensure_ascii=False, indent=2) + "\n"
    if "--check" in sys.argv[1:]:
        current = OUT.read_text(encoding="utf-8") if OUT.exists() else ""
        if current != text:
            print(
                f"{OUT} 与分级清单不一致，请运行 tools/story/build_tier_c.py",
                file=sys.stderr,
            )
            return 1
        return 0
    OUT.write_text(text, encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
