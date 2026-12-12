"""把选定的造船厂船图源图导出为运行时成品，写 manifest 并登记 content/art/shared/index.json。

用法：
    python3 tools/art/comfyui/export_ship_cards.py <船型号>=<源图.png> [...]
例如：
    python3 tools/art/comfyui/export_ship_cards.py 10=art_source/ui/ship_cards/raw/ship_card_10_a_s25384.png
竖版（俘获敌船大事卡插画窗，主导 2026-11-03）：加 --vertical，成品 768×1024（3:4），放在 ship_cards/v/<船型号>.png，
稳定 ID original:ship_type:<船型号>:card_v，manifest 写 ship_cards/v/manifest.json。

规格（docs/art/ui-hd2d.md §6.6.1，RC-155、RC-156）：
- 成品 768×432 RGB PNG（16:9），源图 1664×928 先居中裁成 16:9 再 Lanczos 缩放，放在
  content/art/shared/ship_cards/<船型号>.png；界面按 720×405 显示，不再裁切。
- 稳定 ID original:ship_type:<船型号>:card；manifest 记录尺寸、成品与源图 SHA256、种子。
"""

from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from export_facilities import _put  # noqa: E402

REPO = Path(__file__).resolve().parents[3]
SHARED = REPO / "content/art/shared"
OUT_DIR = SHARED / "ship_cards"
SIZE = (768, 432)
VERTICAL = "--vertical" in sys.argv
if VERTICAL:
    OUT_DIR, SIZE = OUT_DIR / "v", (768, 1024)


def _sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def export_one(ship: int, source: Path) -> dict:
    image = Image.open(source).convert("RGB")
    w, h = image.size
    rw, rh = SIZE
    cw, ch = (w, round(w * rh / rw)) if w * rh <= h * rw else (round(h * rw / rh), h)
    x, y = (w - cw) // 2, (h - ch) // 2
    out = image.crop((x, y, x + cw, y + ch)).resize(SIZE, Image.LANCZOS)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    path = OUT_DIR / f"{ship}.png"
    out.save(path, optimize=True)
    record = source.with_suffix(".json")
    seed = (
        json.loads(record.read_text(encoding="utf-8"))["params"]["seed"]
        if record.exists()
        else None
    )
    return {
        "file": path.name,
        "id": f"original:ship_type:{ship}:card{'_v' if VERTICAL else ''}",
        "size": list(SIZE),
        "mode": "RGB",
        "sha256": _sha256(path),
        "source": {
            "file": source.relative_to(REPO).as_posix(),
            "sha256": _sha256(source),
            "seed": seed,
        },
    }


def main() -> int:
    manifest_path = OUT_DIR / "manifest.json"
    manifest = (
        json.loads(manifest_path.read_text(encoding="utf-8"))
        if manifest_path.exists()
        else {
            "spec": "docs/art/ui-hd2d.md §6.6.1",
            "path_basis": "manifest_directory",
            "decision": (
                "用户 2026-11-03 定：俘获敌船大事卡用 3:4 竖版船图，画风同横版船卡"
                if VERTICAL
                else "用户 2026-10-31 定画风（油画风）与炮口、桨孔整理；船型清单取内容数据 ship_types"
            ),
            "assets": {},
        }
    )
    index_path = SHARED / "index.json"
    index = json.loads(index_path.read_text(encoding="utf-8"))
    for arg in [a for a in sys.argv[1:] if a != "--vertical"]:
        key, _, src = arg.partition("=")
        entry = export_one(int(key), (REPO / src).resolve())
        manifest["assets"][key] = entry
        _put(
            index["assets"],
            entry["id"],
            f"ship_cards/{'v/' if VERTICAL else ''}{entry['file']}",
        )
        print(f"[船图] {entry['id']} → {entry['sha256'][:12]}")
    manifest["assets"] = dict(
        sorted(manifest["assets"].items(), key=lambda kv: int(kv[0]))
    )
    manifest_path.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    index_path.write_text(
        json.dumps(index, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
