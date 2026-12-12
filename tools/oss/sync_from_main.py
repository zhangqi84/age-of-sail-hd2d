"""从私有主线 main 合并到 oss/main 后的自动合规同步脚本。

用法（在 oss/main 分支执行 `git merge main` 之后运行）：
    python3 tools/oss/sync_from_main.py
"""

import json
import shutil
import subprocess
import sys
from pathlib import Path

if not __package__:
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from tools.oss.audit import audit  # noqa: E402
from tools.oss.policy import FORBIDDEN_FILES, FORBIDDEN_PREFIXES  # noqa: E402


def sync(root: Path) -> None:
    for rel in FORBIDDEN_FILES:
        path = root / rel
        if path.exists():
            path.unlink()
            print(f"removed file: {rel}")
    for prefix in FORBIDDEN_PREFIXES:
        if prefix.endswith("/"):
            folder = root / prefix.rstrip("/")
            if folder.exists():
                shutil.rmtree(folder)
                print(f"removed dir: {prefix}")
        elif prefix.endswith("-"):
            parent = root / Path(prefix).parent
            stem = Path(prefix).name
            if parent.is_dir():
                for candidate in parent.iterdir():
                    if candidate.name.startswith(stem):
                        if candidate.is_dir():
                            shutil.rmtree(candidate)
                        else:
                            candidate.unlink()
                        print(f"removed match: {candidate.relative_to(root)}")
        else:
            path = root / prefix
            if path.exists():
                path.unlink()
                print(f"removed file: {prefix}")

    # 确保 music/remaster 索引与候选池不含原版/母带条目
    idx_path = root / "content/music/remaster/index.json"
    if idx_path.is_file():
        idx = json.loads(idx_path.read_text(encoding="utf-8"))
        idx["tracks"] = [
            row
            for row in idx.get("tracks", [])
            if str(row.get("id", "")).startswith("ORIG:")
            and row.get("id") != "ORIG:empty_eyes"
        ]
        idx_path.write_text(
            json.dumps(idx, ensure_ascii=False, indent=1) + "\n", encoding="utf-8"
        )

    pool_path = root / "content/music/remaster/pool.json"
    if pool_path.is_file():
        pool = json.loads(pool_path.read_text(encoding="utf-8"))
        for key, ids in list(pool.get("scenes", {}).items()):
            pool["scenes"][key] = [x for x in ids if x != "ORIG:empty_eyes"]
        pool_path.write_text(
            json.dumps(pool, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
        )

    # 重建美术导出清单以反映移除项
    subprocess.run(
        [sys.executable, str(root / "tools/art/art_manifest.py")],
        cwd=root,
        check=True,
    )


def main() -> int:
    root = Path(__file__).resolve().parents[2]
    sync(root)
    errors = audit(root, public_mode=False)
    if errors:
        for err in errors:
            print(err, file=sys.stderr)
        return 1
    print("SYNC & AUDIT OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
