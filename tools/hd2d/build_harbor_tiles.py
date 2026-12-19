"""生成海港地图底图 content/art/hd2d/harbor_map（原版派生素材，DEC-ORIGINAL-ASSETS）。

情报第 9 项海港地图按城市图块拼整张城图。原版图块集在 data/maps/tilesets，发布包不含也不读
（art_resolver 严格模式）；这里按图块组取出城市地图实际用到的图块，其余格留透明，版式不变，
走现代美术路径进包。原版图像不入库，所以素材只在图块集或城市地图变化时重跑。

用法：python3 tools/hd2d/build_harbor_tiles.py --data <含 maps/ 的数据目录>
重跑后再跑 tools/art/art_manifest.py、tools/hd2d/build_art_index.py、tools/hd2d/build_desc_index.py。

轻度清理（用户 2026-11-08 定：原版画风＋轻度清理，版式与图块不变）：
1. 去抖动：2×2 棋盘格抖动的像素换成所在 2×2 块的平均色（图块内按 16 像素周期回绕取邻居）；
2. 配色调柔：饱和度高于 0.55 的颜色把超出部分减半（原版那种很艳的蓝、绿），明度不动。
"""

import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "content/art/hd2d/harbor_map"
TILE = 16
SOURCE = "maps/tilesets/mod01_dos-ch_portchip_lzw_m%03d.png"


SAT_KNEE = 0.55


def _tile_roll(a: np.ndarray, dy: int, dx: int) -> np.ndarray:
    """在每个 16×16 图块内循环平移（原版抖动在图块边界上是连续的）。"""
    h, w = a.shape[:2]
    t = a.reshape(h // TILE, TILE, w // TILE, TILE, *a.shape[2:])
    return np.roll(np.roll(t, dy, axis=1), dx, axis=3).reshape(a.shape)


def dedither(rgb: np.ndarray) -> np.ndarray:
    """棋盘格抖动换成 2×2 平均色。"""
    a = rgb.astype(int)
    right, right2 = _tile_roll(a, 0, -1), _tile_roll(a, 0, -2)
    down, down2 = _tile_roll(a, -1, 0), _tile_roll(a, -2, 0)
    diag = _tile_roll(a, -1, -1)
    differ = lambda x, y: (x != y).any(-1)  # noqa: E731
    same = lambda x, y: (x == y).all(-1)  # noqa: E731
    board = (
        differ(a, right)
        & same(a, right2)
        & differ(a, down)
        & same(a, down2)
        & same(a, diag)
    )
    mask = (
        board
        | _tile_roll(board, 0, 1)
        | _tile_roll(board, 1, 0)
        | _tile_roll(board, 1, 1)
    )
    return np.where(mask[..., None], (a + right + down + diag) / 4, a)


def soften(rgb: np.ndarray) -> np.ndarray:
    """饱和度高于 SAT_KNEE 的部分减半，明度（最大分量）不变。"""
    a = rgb.astype(float) / 255
    top = a.max(-1)
    sat = np.where(top > 0, (top - a.min(-1)) / np.maximum(top, 1e-6), 0)
    k = np.where(
        sat > SAT_KNEE, (SAT_KNEE + (sat - SAT_KNEE) * 0.5) / np.maximum(sat, 1e-6), 1.0
    )
    return np.clip((top[..., None] - (top[..., None] - a) * k[..., None]) * 255, 0, 255)


def clean(image: Image.Image) -> Image.Image:
    """整张图块集做轻度清理，透明度不变。"""
    a = np.asarray(image.convert("RGBA")).copy()
    h, w = a.shape[0] // TILE * TILE, a.shape[1] // TILE * TILE
    a[:h, :w, :3] = soften(dedither(a[:h, :w, :3])).round().astype(np.uint8)
    return Image.fromarray(a)


def used_tiles(data: Path) -> dict[int, set[int]]:
    """各图块组在全部城市地图（含运行期 city_patches 覆盖）里用到的图块号。"""
    used: dict[int, set[int]] = {}
    for path in sorted((data / "maps/city").glob("*.json")):
        city = json.loads(path.read_text(encoding="utf-8"))
        used.setdefault(city["tileset_id"], set()).update(city["tiles"])
    patches_path = ROOT / "content/maps/city_patches.json"
    if patches_path.exists():
        document = json.loads(patches_path.read_text(encoding="utf-8"))
        for patch in document.get("patches", []):
            tileset = patch.get("tileset_id")
            if not isinstance(tileset, int):
                continue
            bucket = used.setdefault(tileset, set())
            for fill in patch.get("fill", []):
                if isinstance(fill, list) and len(fill) == 5:
                    bucket.add(int(fill[4]))
    return used


def sheet(source: Image.Image, keep: set[int]) -> Image.Image:
    """只留 keep 里的图块，其余格透明，图块位置与原图一致。"""
    result = Image.new("RGBA", source.size, (0, 0, 0, 0))
    columns = source.width // TILE
    for index in sorted(keep):
        x = index % columns * TILE
        y = index // columns * TILE
        box = (x, y, x + TILE, y + TILE)
        result.paste(source.crop(box), box)
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data", type=Path, required=True)
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    assets: dict = {}
    for tileset, keep in sorted(used_tiles(args.data).items()):
        source = clean(Image.open(args.data / (SOURCE % (tileset * 2))))
        name = f"tileset_{tileset}.png"
        sheet(source, keep).save(OUT / name, optimize=True)
        key = f"hd2d:harbor_map:tileset_{tileset}"
        assets[key] = {
            "id": key,
            "file": name,
            "size": list(source.size),
            "tiles": len(keep),
            "sha256": hashlib.sha256((OUT / name).read_bytes()).hexdigest(),
        }
    manifest = {
        "spec": "docs/art/hd2d-city.md",
        "generator": "tools/hd2d/build_harbor_tiles.py",
        "path_basis": "manifest_directory",
        "tile_px": TILE,
        "assets": assets,
    }
    (OUT / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
