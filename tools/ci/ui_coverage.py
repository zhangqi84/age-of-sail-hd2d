"""M4-A 界面键静态盘点；动态键由真实切片运行器双语格式化验收。"""

import argparse
from collections import Counter
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]
UI = re.compile(r'TextRef\.ui\(\s*&?"([^"\n]*)"\s*[,)]')
MENU = re.compile(r'MenuSpec\.make\(\s*&?"([^"\n]*)"\s*[,)]')


def report(root: Path, locale: str) -> dict:
    entries = json.loads(
        (root / f"content/text/ui/{locale}.json").read_text(encoding="utf-8")
    )["entries"]
    keys: dict[str, list[str]] = {}
    menus: dict[str, list[str]] = {}
    dynamic = []
    for path in sorted(
        [*(root / "core").rglob("*.gd"), *(root / "game").rglob("*.gd")]
    ):
        source = path.read_text(encoding="utf-8")
        relative = path.relative_to(root).as_posix()
        for pattern, target, prefix in ((UI, keys, "ui:"), (MENU, menus, "ui:menu.")):
            for key in pattern.findall(source):
                target.setdefault(prefix + key, []).append(relative)
        for call in re.finditer(r"TextRef\.ui\(|MenuSpec\.make\(", source):
            pattern = UI if call.group().startswith("TextRef") else MENU
            if not pattern.match(source, call.start()):
                dynamic.append(
                    {
                        "file": relative,
                        "line": source.count("\n", 0, call.start()) + 1,
                    }
                )
    return {
        "locale": locale,
        "format_errors": [
            key
            for key, entry in sorted(entries.items())
            if not isinstance(entry, dict)
            or entry.get("review") not in ("machine", "human")
        ],
        # DEC-TEXT-REVIEW：界面包源文件只标 machine/human；逐条 approved 记录在
        # content/text/review/records/，由内容构建合进 data/text/ui 并在 text 步骤统计。
        "review_counts": dict(
            sorted(
                Counter(
                    entry.get("review", "")
                    for entry in entries.values()
                    if isinstance(entry, dict)
                ).items()
            )
        ),
        "literal_ui_keys": len(keys),
        "missing": {
            key: files for key, files in sorted(keys.items()) if key not in entries
        },
        "literal_menu_titles": len(menus),
        "empty_titles": {
            key: files for key, files in sorted(menus.items()) if key not in entries
        },
        "dynamic_calls": dynamic,
        "note": "静态正文缺键与审校标记错误阻断CI；未绑定菜单标题单列。动态键与缺参由scenario_runner实际格式化验收。",
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    rows = [report(args.root, locale) for locale in ("zh_hans", "zh_hant")]
    text = json.dumps(rows, ensure_ascii=False, indent=2) + "\n"
    if args.output:
        args.output.write_text(text, encoding="utf-8")
    else:
        print(text, end="")
    if any(row["format_errors"] or row["missing"] for row in rows):
        raise SystemExit(1)


if __name__ == "__main__":
    main()
