"""把选定的设施背景与店员立绘源图导出为运行时成品，写 manifest 并登记 content/art/shared/index.json。

用法：
    python3 tools/art/comfyui/export_facilities.py \
        --bg market_0=<源图.png>@day [...] \
        --clerk market:0=<源图.png>@image-left[!flip] [...]
例如：
    python3 tools/art/comfyui/export_facilities.py \
        --bg pub_0=art_source/facilities/20261018_batch1/raw/pub_0_night_d_s4112.png@night \
        --clerk pub:0=art_source/facilities/20261018_batch1/raw/clerk_pub_0_a_s4501.png@viewer
    补光照：--bg pub_0_day=<源图.png>@day（键带光照后缀，后缀须与 @光照 一致）
    寒带变体：--bg supply_port_3_cold_dusk=<源图.png>@dusk，--clerk supply_port:3_cold=<源图.png>@image-left
    文化区细分（RC-360）：--bg supply_port_3:china_night=<源图.png>@night，ID facility:supply_port_3:china_night，
    文件 supply_port_3_china_night.png；运行时先找 <底图>:<文化区>，没登记退回原底图

规格（docs/art/facilities.md §3、§4、§6；源图 2560×1440 沿用用户 2026-10-17 为结局插画定的规格）：
- 背景：成品 1920×1080 RGB PNG，Lanczos 缩放，放在 content/art/shared/facilities/<键>.png，ID 为 facility:<键>；
  键按 tools/art/release_inventory.json（主光照不带后缀，如 pub_0 是夜晚），光照记在 manifest。
- 店员：1024×1024 透明源图 → content/art/shared/portraits/clerk_<设施>_<图块组>/bust_512.png，
  ID 为 modern:clerk:<设施>:<图块组>。组 3 按文化区拆：--clerk <设施>:3:<区>=…，
  目录 clerk_<设施>_3_<区>，ID modern:clerk:<设施>:3:<区>；--alias 把 modern:clerk:<设施>:3 指向新大陆那张。
  Qwen-image-2.1 直出的 RGBA 背景里有 Alpha 1–7 的噪点、
  身体内部 Alpha 只有 192–254，导出前清理：<8 置 0，≥192 置 255，中间的过渡边保留。
  再按 Alpha 包围盒等比缩放到 504×504 以内，底边对齐 508、水平居中（与若昂立绘留边一致）。
源图旁边同名的 .json 来源记录（comfy_run.py 产出）一并写进 manifest。
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image

REPO = Path(__file__).resolve().parents[3]
SHARED = REPO / "content/art/shared"
BG_DIR = SHARED / "facilities"
SOURCE_SIZE = (2560, 1440)
RUNTIME_SIZE = (1920, 1080)
BUST = 512
BUST_BOX = 504
BUST_BOTTOM = 508
ALPHA_FLOOR = 8
ALPHA_SOLID = 192
LIGHTINGS = {"day", "dusk", "night"}
# 气候变体（RC-147，用户 2026-10-31）：同一图块组另配一套寒带画面，键在图块组号后加 _cold
CLIMATES = {"cold"}
# 文化区细分（RC-360，用户 2026-11-23 批准九张）：键写成 <底图>:<文化区>[_<光照>]，如 supply_port_3:china_dusk
CULTURES = {"china", "japan", "south_europe"}
GAZES = {"image-left", "image-right", "viewer"}
SAFE_AREA = {
    "phone_visible_vertical": [0.09, 0.91],
    "overlay_bottom": 0.28,
    "menu_left": 0.33,
    "clerk_right": 0.3,
    "note": "主体在纵向中间 82%；底部 28% 被对话框覆盖；左侧约 1/3 叠命令菜单、只放低细节内容；右侧约 1/3 为店员立绘位（facilities.md §3.1、§6）",
}


def _sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _rel(path: Path) -> str:
    return path.relative_to(REPO).as_posix()


def _record(source: Path) -> tuple[str | None, dict | None]:
    path = source.with_suffix(".json")
    if not path.exists():
        return None, None
    record = json.loads(path.read_text(encoding="utf-8"))
    generator = {
        "model": record["params"]["unet"],
        "seed": record["params"]["seed"],
        "workflow": record["workflow"],
        "comfyui": record.get("comfyui"),
    }
    return _rel(path), generator


def _split(arg: str, choices: set[str]) -> tuple[str, Path, str]:
    key, _, rest = arg.partition("=")
    source, _, tag = rest.rpartition("@")
    if not source or tag not in choices:
        raise SystemExit(f"参数应为 <键>=<源图>@<{'|'.join(sorted(choices))}>：{arg}")
    if key != key.lower() or not key.isascii():
        raise SystemExit(f"键必须是小写 ASCII：{key}")
    return key, (REPO / source).resolve(), tag


def export_background(key: str, source: Path, lighting: str) -> dict:
    image = Image.open(source)
    if image.size != SOURCE_SIZE:
        raise SystemExit(f"{key}：源图应为 {SOURCE_SIZE}，实际 {image.size}")
    # 键的四种形式（release_inventory）：<设施>_<图块组>、palace_<城市>、residence_<城市>（剧情府邸，RC-049）、
    # 子画面 g_table / f_table。
    # 补光照（第 6 批）在主键后加 _<光照>，如 pub_0_day，后缀须与 @光照 一致。
    base_key, _, region = key.partition(":")
    culture = {}
    if region:
        name, _, light = region.rpartition("_")
        if light not in LIGHTINGS:
            name = region
        elif light != lighting:
            raise SystemExit(f"{key}：键的光照后缀与 @{lighting} 不一致")
        if name not in CULTURES:
            raise SystemExit(f"{key}：未知文化区 {name}")
        culture = {"culture_region": name}
        key_for_parse = base_key
    else:
        key_for_parse = key
    head, _, tail = key_for_parse.rpartition("_")
    if tail in LIGHTINGS:
        if tail != lighting:
            raise SystemExit(f"{key}：键的光照后缀与 @{lighting} 不一致")
        head, _, tail = head.rpartition("_")
    climate = {}
    if tail in CLIMATES:  # 如 supply_port_3_cold、supply_port_3_cold_dusk
        climate = {"climate": tail}
        head, _, tail = head.rpartition("_")
    if key in ("g_table", "f_table"):
        extra = {
            "facility": "pub" if key == "g_table" else "fortune",
            "sub_screen": key,
        }
    elif head in ("palace", "residence"):
        extra = {"facility": head, "city": tail}
    else:
        extra = {"facility": head, "tileset_group": int(tail), **climate, **culture}
    target = BG_DIR / f"{key.replace(':', '_')}.png"
    image.convert("RGB").resize(RUNTIME_SIZE, Image.LANCZOS).save(target, optimize=True)
    record, generator = _record(source)
    return {
        "id": f"facility:{key}",
        **extra,
        "lighting": lighting,
        "file": target.name,
        "size": list(RUNTIME_SIZE),
        "sha256": _sha256(target),
        "source": {
            "file": _rel(source),
            "size": list(SOURCE_SIZE),
            "sha256": _sha256(source),
            "generation_record": record,
        },
        "generator": generator,
    }


def clean_alpha(image: Image.Image) -> Image.Image:
    image = image.convert("RGBA")
    alpha = image.getchannel("A").point(
        lambda a: 0 if a < ALPHA_FLOOR else 255 if a >= ALPHA_SOLID else a
    )
    image.putalpha(alpha)
    return image


def export_clerk(
    key: str, source: Path, gaze: str, flip: bool = False
) -> tuple[str, str]:
    # 组 3 按文化区拆（方案 C，主导 2026-10-22）：键写成 <设施>:3:<区>，目录 clerk_<设施>_3_<区>
    # 气候变体写成 <设施>:3_cold，目录 clerk_<设施>_3_cold，ID modern:clerk:<设施>:3_cold
    facility, _, group = key.partition(":")
    number, _, climate = group.partition(":")[0].partition("_")
    if climate and climate not in CLIMATES:
        raise SystemExit(f"{key}：未知气候变体 {climate}")
    slug = f"clerk_{facility}_{group.replace(':', '_')}"
    out = SHARED / "portraits" / slug
    out.mkdir(parents=True, exist_ok=True)
    raw = Image.open(source)
    if raw.size != (1024, 1024) or raw.mode != "RGBA":
        raise SystemExit(f"{key}：源图应为 1024×1024 RGBA，实际 {raw.size} {raw.mode}")
    image = clean_alpha(raw)
    if flip:  # 源图视线朝右时水平翻转，使视线朝左（无文字、无方向性饰物时才用）
        image = image.transpose(Image.FLIP_LEFT_RIGHT)
    box = image.getchannel("A").getbbox()
    trimmed = image.crop(box)
    scale = min(BUST_BOX / trimmed.width, BUST_BOX / trimmed.height)
    size = (round(trimmed.width * scale), round(trimmed.height * scale))
    resized = trimmed.resize(size, Image.LANCZOS)
    offset = ((BUST - size[0]) // 2, BUST_BOTTOM - size[1])
    canvas = Image.new("RGBA", (BUST, BUST), (0, 0, 0, 0))
    canvas.alpha_composite(resized, offset)
    target = out / "bust_512.png"
    canvas.save(target, optimize=True)
    record, generator = _record(source)
    entity = f"modern:clerk:{facility}:{group}"
    manifest = {
        "entity_key": entity,
        "slug": slug,
        "facility": facility,
        "tileset_group": int(number),
        **({"climate": climate} if climate else {}),
        **({"culture_region": group.partition(":")[2]} if ":" in group else {}),
        "spec": "docs/art/facilities.md",
        "source": {
            "file": _rel(source),
            "sha256": _sha256(source),
            "size": [1024, 1024],
            "path_basis": "repository_root",
            "generation_record": record,
        },
        "generator": generator,
        "alpha_cleanup": f"Alpha <{ALPHA_FLOOR} 置 0，≥{ALPHA_SOLID} 置 255，中间保留",
        "gaze": gaze,
        "source_flipped_horizontally": flip,
        "horizontal_flip_allowed": False,
        "asymmetric_accessories": True,
        "path_basis": "manifest_directory",
        "assets": {
            "bust": {
                "file": target.name,
                "sha256": _sha256(target),
                "canvas": [BUST, BUST],
                "format": "RGBA PNG",
                "transform": {
                    "trimmed_source_box": list(box),
                    "uniform_scale_nominal": scale,
                    "resized_size": list(size),
                    "destination_offset": list(offset),
                    "resampling": "Pillow LANCZOS",
                },
                "anchor_px": [BUST / 2, BUST],
                "content_bottom_y": BUST_BOTTOM,
            }
        },
    }
    (out / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    return entity, f"portraits/{slug}/{target.name}"


def _put(assets: dict, key: str, value: str) -> None:
    """已有键原地改值；新键插在与它前缀最长相同的已有键之后，不重排索引里已有的键。"""
    if key in assets or not assets:
        assets[key] = value
        return
    keys = list(assets)

    def common(k: str) -> int:
        n = 0
        while n < min(len(k), len(key)) and k[n] == key[n]:
            n += 1
        return n

    best = max(common(k) for k in keys)
    at = max(i for i, k in enumerate(keys) if common(k) == best) + 1
    items = list(assets.items())
    items.insert(at, (key, value))
    assets.clear()
    assets.update(items)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--bg", nargs="*", default=[], help="<键>=<源图>@<光照>")
    parser.add_argument(
        "--clerk", nargs="*", default=[], help="<设施>:<组>[:<区>]=<源图>@<视线>"
    )
    parser.add_argument(
        "--alias",
        nargs="*",
        default=[],
        help="<别名 ID>=<已登记的 ID>（索引里指向同一文件）",
    )
    args = parser.parse_args()

    index_path = SHARED / "index.json"
    index = json.loads(index_path.read_text(encoding="utf-8"))
    if args.bg:
        BG_DIR.mkdir(parents=True, exist_ok=True)
        manifest_path = BG_DIR / "manifest.json"
        manifest = (
            json.loads(manifest_path.read_text(encoding="utf-8"))
            if manifest_path.exists()
            else {
                "spec": "docs/art/facilities.md",
                "path_basis": "manifest_directory",
                "safe_area": SAFE_AREA,
                "assets": {},
            }
        )
        for arg in args.bg:
            key, source, lighting = _split(arg, LIGHTINGS)
            entry = export_background(key, source, lighting)
            manifest["assets"][key] = entry
            _put(index["assets"], entry["id"], f"facilities/{entry['file']}")
            print(f"[背景] {key}（{lighting}）→ {entry['sha256'][:12]}")
        manifest["assets"] = dict(sorted(manifest["assets"].items()))
        manifest_path.write_text(
            json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
        )
    for arg in args.clerk:
        flip = arg.endswith("!flip")
        key, source, gaze = _split(arg.removesuffix("!flip"), GAZES)
        entity, path = export_clerk(key, source, gaze, flip)
        _put(index["assets"], entity, path)
        print(f"[店员] {entity} → {path}")
    for arg in args.alias:
        alias, _, target = arg.partition("=")
        _put(index["assets"], alias, index["assets"][target])
        print(f"[别名] {alias} → {target}")
    index_path.write_text(
        json.dumps(index, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
