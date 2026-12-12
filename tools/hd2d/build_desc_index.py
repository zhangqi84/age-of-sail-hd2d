"""重建 content/hd2d/index.json：登记每个场景描述文件的 SHA-256（hd2d.md §11.2）。

视图只读登记过且 SHA 一致的文件；改动 content/hd2d/ 下的 JSON 后运行本脚本。
用法：python3 tools/hd2d/build_desc_index.py [--check]
"""

import hashlib
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "content" / "hd2d"
INDEX = ROOT / "index.json"


def build() -> dict:
    files = {}
    for path in sorted(ROOT.rglob("*.json")):
        if path == INDEX:
            continue
        relative = path.relative_to(ROOT).as_posix()
        files[relative] = hashlib.sha256(path.read_bytes()).hexdigest()
    return {"schema": 1, "files": files}


def main() -> int:
    text = json.dumps(build(), ensure_ascii=False, indent=2) + "\n"
    if "--check" in sys.argv[1:]:
        current = INDEX.read_text(encoding="utf-8") if INDEX.exists() else ""
        if current != text:
            print(
                "content/hd2d/index.json 已过期，请运行 tools/hd2d/build_desc_index.py"
            )
            return 1
        return 0
    INDEX.write_text(text, encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
