"""把选定的结局插画源图导出为运行时成品，并更新 content/art/shared/endings/manifest.json。

用法：
    python3 tools/art/comfyui/export_endings.py <编号>=<源图.png> [...]
例如：
    python3 tools/art/comfyui/export_endings.py e0_bg=art_source/endings/20261017_style_r1/raw/e0_bg_b_s1002.png

规格（docs/art/endings.md §3、§5；源图 2560×1440 为用户 2026-10-17 决定）：
- 成品 1920×1080 RGB PNG，Lanczos 缩放，放在 content/art/shared/endings/<编号>.png；
- manifest 记录编号、尺寸、安全区、源图与成品 SHA256、生成记录。
源图旁边同名的 .json 来源记录（comfy_run.py 产出）会一并写进 manifest。
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image

REPO = Path(__file__).resolve().parents[3]
OUT_DIR = REPO / "content/art/shared/endings"
SOURCE_SIZE = (2560, 1440)
RUNTIME_SIZE = (1920, 1080)
SAFE_AREA = {
    "phone_visible_vertical": [0.09, 0.91],
    "push_pull_margin": 0.06,
    "overlay_bottom": 0.28,
    "note": "主体在纵向中间 82%；四周留 6% 推拉余量；底部 28% 被对话框或旁白覆盖，不放人脸",
}


def _sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def export_one(key: str, source: Path) -> dict:
    image = Image.open(source)
    if image.size != SOURCE_SIZE:
        raise SystemExit(f"{key}：源图应为 {SOURCE_SIZE}，实际 {image.size}")
    target = OUT_DIR / f"{key}.png"
    image.convert("RGB").resize(RUNTIME_SIZE, Image.LANCZOS).save(target, optimize=True)
    record_path = source.with_suffix(".json")
    record = (
        json.loads(record_path.read_text(encoding="utf-8"))
        if record_path.exists()
        else None
    )
    return {
        "id": key.upper().replace("_", "-"),
        "file": target.name,
        "size": list(RUNTIME_SIZE),
        "sha256": _sha256(target),
        "source": {
            "file": source.relative_to(REPO).as_posix(),
            "size": list(SOURCE_SIZE),
            "sha256": _sha256(source),
            "generation_record": record_path.relative_to(REPO).as_posix()
            if record
            else None,
        },
        "generator": {
            "model": record["params"]["unet"],
            "seed": record["params"]["seed"],
            "workflow": record["workflow"],
        }
        if record
        else None,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("pairs", nargs="+", help="<编号>=<源图路径（相对仓库根）>")
    args = parser.parse_args()

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    manifest_path = OUT_DIR / "manifest.json"
    manifest = (
        json.loads(manifest_path.read_text(encoding="utf-8"))
        if manifest_path.exists()
        else {
            "spec": "docs/art/endings.md",
            "path_basis": "manifest_directory",
            "safe_area": SAFE_AREA,
            "assets": {},
        }
    )
    for pair in args.pairs:
        key, _, source = pair.partition("=")
        if key != key.lower() or not key.isascii():
            raise SystemExit(f"编号必须是小写 ASCII：{key}")
        entry = export_one(key, (REPO / source).resolve())
        manifest["assets"][key] = entry
        print(f"[导出] {key} → {entry['file']} {entry['sha256'][:12]}")
    manifest["assets"] = dict(sorted(manifest["assets"].items()))
    manifest_path.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    print(
        f"清单：{manifest_path.relative_to(REPO).as_posix()}（{len(manifest['assets'])} 项）"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
