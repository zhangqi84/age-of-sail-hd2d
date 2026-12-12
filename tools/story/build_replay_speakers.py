"""RC-128：给 A 级演出描述的每个文本拍写上说话人（立绘头像号与窗口槽）。

回想重看不运行剧情 VM（#220），拿不到原版 CC/C0/C5/C3/C4 给的立绘；这里按事件脚本静态走一遍窗口栈，
记下每句 C8 台词出现时当前窗口与该窗口上的头像，写进描述的 ``speaker`` 字段：

    {"cue": "text", "text_id": "...", "speaker": {"face": 19, "window": 1}}

窗口 0 是旁白框（原版不接头像），没有头像或头像来自变量（CD）时不写 ``speaker``。
窗口栈语义同 core/rules/story/story_window_stack.gd；弹出窗口或全部关闭时清掉该窗口的头像，
同 StoryOverlay.pop_window / close_windows。分支按先到先得（A 级事件是线性的）。

用法（需要构建产物里的事件脚本）::

    python3 tools/story/build_replay_speakers.py --data <内容目录> [--check]

--check 只核对，不写文件；有出入时退出码 1。
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DIRECTORY = ROOT / "content/story/presentation"
SLOT_COUNT = 4
MAX_DEPTH = 2


class Windows:
    def __init__(self) -> None:
        self.current = -1
        self.stack: list[int] = []
        self.faces: dict[int, int] = {}

    def copy(self) -> "Windows":
        other = Windows()
        other.current = self.current
        other.stack = list(self.stack)
        other.faces = dict(self.faces)
        return other

    def open(self, slot: int) -> None:
        if not 0 <= slot < SLOT_COUNT:
            return
        self.current = slot
        if slot not in self.stack and len(self.stack) < MAX_DEPTH:
            self.stack.append(slot)

    def select(self, slot: int) -> None:
        if 0 <= slot < SLOT_COUNT and slot in self.stack:
            self.current = slot

    def pop(self) -> None:
        if not self.stack:
            self.current = -1
            return
        popped = self.stack.pop()
        if popped not in self.stack:
            self.faces.pop(popped, None)
        self.current = self.stack[-1] if self.stack else -1

    def close_all(self) -> None:
        self.stack.clear()
        self.current = -1
        self.faces.clear()


def _integer(value: object) -> int | None:
    if isinstance(value, bool):
        return None
    if isinstance(value, int):
        return value
    return None


def speakers_for(script: dict, entry: str) -> dict[str, dict]:
    """返回 text_id → {"face", "window"}；旁白或头像不明的台词不在结果里（但记为已见）。"""
    nodes = script["nodes"]
    start = next(row["start"] for row in script["entries"] if row["id"] == entry)
    result: dict[str, dict] = {}
    seen_text: set[str] = set()
    visited: set[str] = set()
    todo: list[tuple[str, Windows]] = [(start, Windows())]
    while todo:
        name, windows = todo.pop()
        if name in visited or name not in nodes:
            continue
        visited.add(name)
        node = nodes[name]
        command = node.get("command") if node.get("op") == "native" else None
        args = node.get("args", {})
        if command == "c0":
            windows.open(_integer(args.get("presentation")) or 0)
        elif command == "c5":
            windows.select(_integer(args.get("presentation")) or 0)
        elif command == "c3":
            windows.pop()
        elif command == "c4":
            windows.close_all()
        elif command == "cc":
            member = _integer(args.get("value"))
            if windows.current > 0 and member is not None:
                windows.faces[windows.current] = member & 0xFFFF
        elif command == "cd":
            # 头像号来自变量，静态定不下来：这一窗口按无头像处理。
            if windows.current > 0:
                windows.faces.pop(windows.current, None)
        elif command == "c8":
            text_id = args["text_id"]
            if text_id not in seen_text:
                seen_text.add(text_id)
                face = windows.faces.get(windows.current)
                if windows.current > 0 and face is not None:
                    result[text_id] = {"face": face, "window": windows.current}
        successors = node.get("successors", [])
        for index, successor in enumerate(reversed(successors)):
            todo.append(
                (successor, windows if index == len(successors) - 1 else windows.copy())
            )
    return result


def build(data: Path, check: bool) -> int:
    changed: list[str] = []
    scripts: dict[str, dict] = {}
    for path in sorted(DIRECTORY.glob("*.json")):
        description = json.loads(path.read_text(encoding="utf-8"))
        script_name, offset = description["event"].split(":")
        if script_name not in scripts:
            events = data / "events" / f"{script_name.lower()}.json"
            scripts[script_name] = json.loads(events.read_text(encoding="utf-8"))
        entry = f"dos-zh:{script_name}.DAT:event:{offset}"
        speakers = speakers_for(scripts[script_name], entry)
        for beat in description["beats"]:
            if beat.get("cue") != "text":
                continue
            found = speakers.get(beat["text_id"])
            if found is None:
                beat.pop("speaker", None)
            else:
                beat["speaker"] = found
        text = (
            json.dumps(description, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
        )
        if text != path.read_text(encoding="utf-8"):
            changed.append(path.name)
            if not check:
                path.write_text(text, encoding="utf-8")
    if check and changed:
        print("说话人与事件脚本不一致：" + "、".join(changed))
        return 1
    print(("核对" if check else "写入") + f"完成，{len(changed)} 个文件有变化")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument(
        "--data", required=True, type=Path, help="构建产物内容目录（含 events/）"
    )
    parser.add_argument("--check", action="store_true", help="只核对，不写文件")
    options = parser.parse_args(argv)
    return build(options.data, options.check)


if __name__ == "__main__":
    sys.exit(main())
