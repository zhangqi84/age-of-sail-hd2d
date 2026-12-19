"""城市人物帧减半：每米 64 像素的 128×128 帧原地转成每米 32 像素的 66×66 帧（64×64 加 1 像素透明边）（城市镜头 D 档，用户 2026-10-25 选定）。

D 档镜头拉到 27 米、人物贴图减半，每个贴图像素在 720p 低档仍占约 1.18 个屏幕像素，描边不丢（hd2d.md §5）。
本工具只减半 content/art/hd2d 下 characters/*（旧版主角）与 npc/*（九区路人）的每米 64 像素母版。
原生高清主角（hd_movement.idle_version ≥ 2）须为每米 96 像素、198×198、锚点 (98.5, 173)，
符合三项规格即跳过。路人仍须符合减半规格，单挑人物（duel/）不动。旧母版入库产线为：
出 64 母版 → check_npc.py 检查 64 母版 → 本脚本 → 美术索引三件套（各加 --check）→ 入库（hd2d.md §5）。

缩小方法（美术 10-25 建议的 B 方案：面积平均，隔行取样会把剑等斜细线打成断点、1 像素的眼睛逐帧随机丢失，走路时闪）：
- 2×2 面积平均：颜色按预乘 alpha 平均，四格里至少两格不透明（平均 alpha ≥ 127.5）算不透明；
- 颜色量化回这一帧原图里出现过的颜色（最近的 RGB），不引入新颜色；
- 按清单记录的描边色重画 1 像素内描边（8 邻域里有透明像素的不透明像素）；
- 四周加 1 像素透明边（画布 66×66），线性过滤取样时贴图边缘不卷入对边颜色（原型里头顶出现的暗线）；
- 坐标按像素中心换算 (x + 0.5) / 2 − 0.5 再加边宽 1：锚点 (63.5, 112) → (32.5, 57)，
  鞋底着地行 112 → 57，着地下沿 113 → 58；
- distance_per_cycle_px 等运动参数不改：它是“每米 64 个单位”的距离量，与贴图密度无关（hd2d.md §5、
  hd2d_character.gd）。

清单里记录的画布、锚点、每米像素与各帧 sha256 一并改写；已符合成品规格的清单跳过，可重复运行。
改完后重跑 tools/art/art_manifest.py、tools/hd2d/build_art_index.py、tools/hd2d/build_desc_index.py。
用法：python3 tools/hd2d/halve_city_sprites.py [--check]（--check 只报告未减半或规格不符的清单，有则退出 1）
"""

import hashlib
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "content/art/hd2d"
SOURCE_PPM = 64
TARGET_PPM = 32
SOURCE_CANVAS = [128, 128]
PAD = 1
TARGET_CANVAS = [66, 66]
SOURCE_ANCHOR = [63.5, 112]
TARGET_ANCHOR = [32.5, 57]
HD_PPM = 96
HD_CANVAS = [198, 198]
HD_ANCHOR = [98.5, 173]
METHOD = (
    "2×2 预乘 alpha 面积平均（四格至少两格不透明）+ 量化回原帧颜色 + 按 outline 色重画 1 像素 8 邻域内描边"
    " + 四周 1 像素透明边（tools/hd2d/halve_city_sprites.py）"
)


def halve(
    image: Image.Image, outline: tuple[int, int, int], redraw_outline: bool = True
) -> Image.Image:
    """一帧减半；redraw_outline 为假时跳过重画描边（只用于对比图）。"""
    pixels = np.array(image.convert("RGBA")).astype(np.int64)
    height, width = pixels.shape[0] // 2, pixels.shape[1] // 2
    alpha = pixels[..., 3]
    blocks = (pixels[..., :3] * alpha[..., None]).reshape(height, 2, width, 2, 3)
    color_sum = blocks.sum(axis=(1, 3))
    alpha_sum = alpha.reshape(height, 2, width, 2).sum(axis=(1, 3))
    # 四格里至少两格不透明（平均 alpha ≥ 127.5）：半格覆盖的鞋底行（112 与透明的 113 同一格）保留下来。
    opaque = alpha_sum >= 2 * 255
    average = color_sum / np.maximum(alpha_sum, 1)[..., None]
    # 量化回原帧颜色：每个不透明像素取原图不透明像素颜色里最近的一种。
    palette = np.unique(pixels[alpha > 127][:, :3], axis=0)
    small = np.zeros((height, width, 4), np.uint8)
    if palette.size:
        wanted = average[opaque]
        distance = ((wanted[:, None, :] - palette[None, :, :]) ** 2).sum(axis=2)
        small[opaque, :3] = palette[distance.argmin(axis=1)]
    small[opaque, 3] = 255
    padded = np.pad(opaque, 1)
    inner = np.ones_like(opaque)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            inner &= padded[1 + dy : 1 + dy + height, 1 + dx : 1 + dx + width]
    if redraw_outline:
        small[opaque & ~inner, :3] = outline
    return Image.fromarray(np.pad(small, ((PAD, PAD), (PAD, PAD), (0, 0))))


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def convert_frames(folder: Path, outline: tuple[int, int, int]) -> dict[str, str]:
    """把 folder 下全部 frame_*.png 原地减半，返回 仓库相对路径 → 新 sha256。"""
    digests: dict[str, str] = {}
    for path in sorted(folder.rglob("frame_*.png")):
        with Image.open(path) as source:
            if list(source.size) != SOURCE_CANVAS:
                raise ValueError(f"画布不是 128×128: {path.relative_to(ROOT)}")
            result = halve(source, outline)
        result.save(path, optimize=True)
        digests[path.relative_to(ROOT).as_posix()] = sha256(path)
    return digests


def _rewrite(node: object, digests: dict[str, str]) -> None:
    """改写主角清单里逐帧记录的画布、锚点与 sha256（file 指向 content/art 的帧）。"""
    if isinstance(node, dict):
        target = node.get("file")
        if isinstance(target, str) and target in digests and "sha256" in node:
            node["sha256"] = digests[target]
            if node.get("canvas") == SOURCE_CANVAS:
                node["canvas"] = TARGET_CANVAS
            if node.get("anchor") == SOURCE_ANCHOR:
                node["anchor"] = TARGET_ANCHOR
            if isinstance(node.get("anchor_convention"), str):
                node["anchor_convention"] = (
                    "pixel centers; actual grounded opaque row57, exclusive edge58"
                )
        for child in node.values():
            _rewrite(child, digests)
    elif isinstance(node, list):
        for child in node:
            _rewrite(child, digests)


def downscale_note() -> dict:
    return {
        "from_pixels_per_meter": SOURCE_PPM,
        "from_canvas": SOURCE_CANVAS,
        "method": METHOD,
    }


def convert_character(manifest_path: Path) -> None:
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    outline = tuple(manifest["sprite_outline"]["rgb"])
    digests = convert_frames(manifest_path.parent, outline)
    _rewrite(manifest, digests)
    manifest["canvas"] = TARGET_CANVAS
    manifest["pixels_per_meter"] = TARGET_PPM
    manifest["pixel_size"] = 1.0 / TARGET_PPM
    manifest["anchor"] = TARGET_ANCHOR
    convention = manifest["anchor_convention"]
    convention["x"] = "pixel-center coordinate; canvas geometric center32.5"
    convention["y"] = "pixel-center baseline on grounded last opaque row57"
    convention["grounded_last_opaque_y"] = 57
    convention["grounded_exclusive_bottom_edge_y"] = 58
    convention["airborne"] = "preserve source gaps; no paste to57"
    manifest["downscale"] = downscale_note()
    manifest_path.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )


def convert_npc(manifest_path: Path) -> None:
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    outline = tuple(manifest["outline_rgb"])
    region = manifest_path.parent
    digests = convert_frames(region, outline)
    for spec in manifest["segments"].values():
        folder = region / spec["dir"]
        frames = sorted(folder.glob("frame_*.png"))
        spec["sha256"] = [digests[path.relative_to(ROOT).as_posix()] for path in frames]
    manifest["canvas"] = TARGET_CANVAS
    manifest["anchor"] = TARGET_ANCHOR
    manifest["pixels_per_meter"] = TARGET_PPM
    manifest["downscale"] = downscale_note()
    manifest_path.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )


def _matches_output_spec(manifest: dict, kind: str) -> bool:
    spec = (
        manifest.get("pixels_per_meter"),
        manifest.get("canvas"),
        manifest.get("anchor"),
    )
    if kind == "characters":
        movement = manifest.get("hd_movement", {})
        if not isinstance(movement, dict):
            return False
        version = movement.get("idle_version", 0)
        if not isinstance(version, (int, float)):
            return False
        if version >= 2:
            return spec == (HD_PPM, HD_CANVAS, HD_ANCHOR)
    return spec == (TARGET_PPM, TARGET_CANVAS, TARGET_ANCHOR)


def pending() -> list[tuple[Path, str]]:
    result: list[tuple[Path, str]] = []
    for kind in ("characters", "npc"):
        for path in sorted((ART / kind).glob("*/manifest.json")):
            manifest = json.loads(path.read_text(encoding="utf-8"))
            if not _matches_output_spec(manifest, kind):
                result.append((path, kind))
    return result


def main() -> int:
    todo = pending()
    if "--check" in sys.argv[1:]:
        for path, _ in todo:
            print("未减半:", path.relative_to(ROOT).as_posix())
        return 1 if todo else 0
    for path, kind in todo:
        if kind == "characters":
            convert_character(path)
        else:
            convert_npc(path)
        print("已减半:", path.relative_to(ROOT).as_posix())
    return 0


if __name__ == "__main__":
    sys.exit(main())
