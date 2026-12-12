"""重建 content/art/hd2d/index.json：hd2d 美术套的稳定 ID → 文件或帧序列（hd2d.md §11.2）。

- 单图：设施挂牌 hd2d:city:sign:{key} → city/sign/{key}.png（键取 content/hd2d/city_signs.json）；
  城市材质、贴花、道具、植被，光照 LUT，海上标记与海面，海上与海战特效，海战格子贴花（battle/grid）、海战岸崖（battle/land/{set}，hd2d-battle-cliffs.md）、海战整张海岸绘制图（battle/coast/{biome}，hd2d-battle-coast-paintings.md）、单挑甲板舞台（duel/stage）、海港地图底图（harbor_map）取各子目录 manifest.json 的 assets
  （id → 子目录/file）；
- 帧序列：hero_sprite 的 original:person:{n}:{state}:{dir} →
  {"dir", "frames", "baseline_px", "pixels_per_meter", "distance_per_cycle_px"}，
  帧数与每循环移动像素取各主角 manifest.json（距离驱动动画，hd2d.md §5）；
  pixels_per_meter 为贴图密度（城市镜头 D 档起 32，tools/hd2d/halve_city_sprites.py），清单没写时按 64；
- 帧序列：城市 NPC 的 hd2d:npc:{r}:{role}:{state}:{dir} 取 npc/{r}/manifest.json 的 segments，
  鞋底基线按锚点行 + 1（与主角同一约定：锚点为鞋底着地行，基线为其下沿）；段落给了
  distance_per_cycle_px（每循环移动量，按每米 64 个单位计，与贴图密度无关）、frame_weights（每帧占一个周期的份额）、
  rest_frames（双脚着地帧）、frame_durations（各帧秒数）、motion（as_drawn：不加代码起伏、换帧不限循环）时一并登记；主角 timing_by_direction 同样；
  主角重做帧（tools/art/walk_redo）另登记 fps（固定帧率）、contact_frames（触地帧）、transition_frames（过渡帧），
  manifest 顶层的 gait 段（朝向偏置、播 run 的速度门槛、过渡帧停留秒数）原样带到该角色的每个条目；
- 索引色帧序列：单挑人物 duel/{slug}/manifest.json（stage 目录除外）的每个动作按 asset_key 登记
  {"dir", "frames", "manifest", "state"}（hd2d-battle.md §4.3），帧文件为 dir/000.png 起的 L8 PNG，
  帧数须与清单 frame_list 一致；
- 只登记仓库里实际存在的文件；新素材入库后重跑。人物行走帧打包后（tools/pack/art_frames.py）帧在包里，
  帧数按“散放帧 + 包里的条目”数（content/art/packs.json）。
用法：python3 tools/hd2d/build_art_index.py [--check]
"""

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "content/art/hd2d"
INDEX = ART / "index.json"
sys.path.insert(0, str(ROOT / "tools/pack"))
import art_frames  # noqa: E402


def frame_count(folder: str, packed: dict) -> int:
    """folder（相对 hd2d）下的 frame_*.png 数：散放的与包里的（同名只算一次）。"""
    names = {path.name for path in (ART / folder).glob("frame_*.png")}
    prefix = f"hd2d/{folder}/"
    for path in packed:
        rest = path[len(prefix) :] if path.startswith(prefix) else ""
        if rest.startswith("frame_") and rest.endswith(".png") and "/" not in rest:
            names.add(rest)
    return len(names)


def build() -> dict:
    packed = art_frames.packed_entries(ART.parent)
    assets: dict = {}
    signs = json.loads(
        (ROOT / "content/hd2d/city_signs.json").read_text(encoding="utf-8")
    )
    for key in sorted(signs["keys"]):
        relative = f"city/sign/{key}.png"
        if (ART / relative).is_file():
            assets[f"hd2d:city:sign:{key}"] = relative
    land = sorted(
        path.parent.relative_to(ART).as_posix()
        for path in [
            *(ART / "battle/land").glob("*/manifest.json"),
            *(ART / "battle/coast").glob("*/manifest.json"),
        ]
    )
    for folder in (
        "city",
        "light",
        "sea",
        "fx",
        "fx/particles",
        "battle/grid",
        "duel/stage",
        "harbor_map",
        *land,
    ):
        path = ART / folder / "manifest.json"
        if not path.is_file():
            continue
        listed = json.loads(path.read_text(encoding="utf-8"))["assets"]
        for key, row in sorted(listed.items()):
            relative = f"{folder}/{row['file']}"
            if (ART / relative).is_file():
                assets[row.get("id", key)] = relative
    for manifest_path in sorted((ART / "characters").glob("*/manifest.json")):
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        slug = manifest["slug"]
        person = manifest["person_id"]
        # 鞋底着地行的下沿（不含）：公告板把这条线放在脚底着地点。
        baseline = manifest["anchor_convention"]["grounded_exclusive_bottom_edge_y"]
        density = manifest.get("pixels_per_meter", 64)
        gait = manifest.get("gait")
        for state, spec in sorted(manifest["states"].items()):
            timing = spec.get("timing_by_direction", {})
            # 8 方向名（行走重启 2026-11-22）：斜向文件夹没有帧时跳过，现有 4 方向人物的索引不变。
            for direction in (
                "down",
                "down_left",
                "down_right",
                "left",
                "right",
                "up",
                "up_left",
                "up_right",
            ):
                folder = f"characters/{slug}/{state}/{direction}"
                frames = frame_count(folder, packed)
                if frames == 0:
                    continue
                entry: dict = {
                    "dir": folder,
                    "frames": frames,
                    "baseline_px": baseline,
                    "pixels_per_meter": density,
                }
                per_cycle = timing.get(direction, {}).get("distance_per_cycle_px")
                if per_cycle:
                    entry["distance_per_cycle_px"] = per_cycle
                for key in (
                    "frame_weights",
                    "rest_frames",
                    "frame_durations",
                    "fps",
                    "contact_frames",
                    "transition_frames",
                    "motion",
                ):
                    if timing.get(direction, {}).get(key):
                        entry[key] = timing[direction][key]
                if gait:
                    entry["gait"] = gait
                assets[f"original:person:{person}:{state}:{direction}"] = entry
    for manifest_path in sorted((ART / "npc").glob("*/manifest.json")):
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        baseline = int(manifest["anchor"][1]) + 1
        density = manifest.get("pixels_per_meter", 64)
        region_dir = manifest_path.parent.relative_to(ART).as_posix()
        for segment_id, spec in sorted(manifest["segments"].items()):
            folder = f"{region_dir}/{spec['dir']}"
            frames = frame_count(folder, packed)
            if frames == 0:
                continue
            entry = {
                "dir": folder,
                "frames": frames,
                "baseline_px": baseline,
                "pixels_per_meter": density,
            }
            # 选填的动画参数原样进索引：每循环像素、双脚着地帧、待机各帧秒数（hd2d_character.gd）。
            for key in (
                "distance_per_cycle_px",
                "frame_weights",
                "rest_frames",
                "frame_durations",
                "motion",
            ):
                if spec.get(key):
                    entry[key] = spec[key]
            assets[segment_id] = entry
    for manifest_path in sorted((ART / "duel").glob("*/manifest.json")):
        if manifest_path.parent.name == "stage":
            continue
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        person_dir = manifest_path.parent.relative_to(ART).as_posix()
        for state, spec in sorted(manifest["states"].items()):
            # 动作包（duel_pack.py）：一个 <state>.nkp，帧数记在清单；dir 沿用动作键，索引形状与逐帧时相同。
            folder = f"{person_dir}/{spec.get('dir', state)}"
            if "pack" in spec:
                frames = (
                    spec["frames"]
                    if (manifest_path.parent / spec["pack"]).exists()
                    else 0
                )
            else:
                frames = len(sorted((ART / folder).glob("[0-9][0-9][0-9].png")))
                if frames != len(spec["frame_list"]):
                    continue
            if frames == 0:
                continue
            assets[spec["asset_key"]] = {
                "dir": folder,
                "frames": frames,
                "manifest": f"{person_dir}/manifest.json",
                "state": state,
            }
    return {"assets": dict(sorted(assets.items()))}


def main() -> int:
    text = json.dumps(build(), ensure_ascii=False, indent=2) + "\n"
    if "--check" in sys.argv[1:]:
        current = INDEX.read_text(encoding="utf-8") if INDEX.exists() else ""
        if current != text:
            print(
                "content/art/hd2d/index.json 已过期，请运行 tools/hd2d/build_art_index.py"
            )
            return 1
        return 0
    INDEX.write_text(text, encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
