"""将 nb3 高清八向待机、走跑交付目录装入六名主角的现有包。

用法：python3 tools/art/walk_redo/install_hd.py <nb3目录> <空暂存目录> [--install]
默认只生成暂存目录下的 content/art，指定 --install 才写回项目。
待机必须提供 idle/delivery/hi/<slug>/<方向>.png，缺图时停止，不从旧包补帧。
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import shutil
import sys
from io import BytesIO
from pathlib import Path
from tempfile import TemporaryDirectory

from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
ART = ROOT / "content/art"
CHAR = Path("hd2d/characters")
HEROES = ("joao", "otto", "ali", "pietro", "catalina", "ernst")
DIRS = "up up_right right down_right down down_left left up_left".split()
sys.path.insert(0, str(ROOT / "tools/hd2d"))
import build_art_index  # noqa: E402
from art_frames import pack  # noqa: E402


def read(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def write(path: Path, data: dict, *, sort_keys: bool = False) -> None:
    text = json.dumps(data, ensure_ascii=False, indent=2, sort_keys=sort_keys)
    path.write_text(text + "\n", encoding="utf-8")


def source(slug: str, state: str) -> Path:
    if state == "idle":
        return Path("idle/delivery/hi") / slug
    if slug != "joao":
        return Path("five/delivery/heroes-hd") / slug / "hi" / state
    folder = "compass/stability/compasshd" if state == "walk" else "run"
    return Path("joao") / folder / "delivery" / f"joao-{state}-hd" / "hi"


def check_frame(data: bytes, state: str, label: str) -> None:
    with Image.open(BytesIO(data)) as image:
        if image.format != "PNG" or image.size != (198, 198) or image.mode != "RGBA":
            raise ValueError(f"{label} 应为 198 方 RGBA PNG")
        # 忽略极弱的抗锯齿像素。画幅四边至少留一格，脚底下沿不得越过基线。
        bounds = image.getchannel("A").point(lambda a: 255 if a >= 32 else 0).getbbox()
        if bounds is None:
            raise ValueError(f"{label} 无可见像素")
        left, top, right, bottom = bounds
        if min(left, top) < 1 or max(right, bottom) >= 198:
            raise ValueError(f"{label} 透明边界不足 {bounds}")
        # 防止把旧包解出的三倍图误放进高清交付目录。
        if state == "idle":
            pixels = image.load()
            if all(
                pixels[x, y] == pixels[x - x % 3, y - y % 3]
                for y in range(top, bottom)
                for x in range(left, right)
            ):
                raise ValueError(f"{label} 疑似旧版三倍最近邻待机，请提供高清站立定稿")
        # 定稿在不同朝向有透视落差，跑步腾空最多比基线高 9 像素。
        gap = {"idle": 4, "walk": 4, "run": 9}[state]
        if not 174 - gap <= bottom <= 174:
            raise ValueError(f"{label} 可见下沿 {bottom} 超出 {174 - gap}–174")


def legacy_history(manifest: dict) -> dict:
    history = manifest.get("hd_movement", {}).get("history")
    if not isinstance(history, dict):
        history = {}
    # 旧版验收只描述旧图，不可当成此次正式游戏实拍验收。
    keys = (
        "sprite_outline",
        "acceptance_status",
        "user_visual_acceptance",
        "strict_contact_numeric_pass",
        "exceptions",
        "source_final_visual_acceptance",
        "engineering_defaults",
        "generated_calls",
        "image_transformations",
        "source_set_manifest",
        "source_acceptance_record",
        "source_readback_audit",
        "source_review_status",
        "prior_runtime_snapshot",
        "downscale",
        "revision_44deg",
        "walk_d_route",
        "run_d_route",
    )
    for key in keys:
        if key in manifest:
            history.setdefault(key, manifest.pop(key))
    # 记录交付版本的区别，不按画幅推断当前包里是哪一版待机。
    history["idle_v1"] = "高清走跑首版沿用旧包八向待机，最近邻放大三倍，已停用。"
    return history


def stage_hero(src: Path, stage: Path, slug: str, cycles: dict[str, float]) -> None:
    folder = CHAR / slug
    manifest = read(ART / folder / "manifest.json")
    manifest.update(
        canvas=[198, 198],
        pixels_per_meter=96,
        pixel_size=1 / 96,
        anchor=[98.5, 173],
        anchor_convention={
            "x": "像素中心坐标，画幅中心为 98.5",
            "y": "着地基准行的像素中心为 173",
            "grounded_last_opaque_y": 173,
            "grounded_exclusive_bottom_edge_y": 174,
            "airborne": "保留腾空和各向透视造成的脚底差异",
        },
        palette_status="旧色板仅供追溯，高清待机、走跑按原图保留颜色",
        hd_movement={
            "walk": source(slug, "walk").as_posix(),
            "run": source(slug, "run").as_posix(),
            "idle": source(slug, "idle").as_posix(),
            "idle_version": 2,
            "note": "八向待机直接使用高清站立定稿。旧版制作与验收记录仅供追溯，现行帧以 states 为准。正式游戏视觉另行验收。",
            "history": legacy_history(manifest),
        },
    )
    manifest.setdefault("gait", {}).update(motion_drive=True, eight_directions=True)
    if slug == "joao":
        manifest["gait"]["map_outline"] = True
    for state, spec in manifest["states"].items():
        count = 1 if state == "idle" else 8
        rows = []
        timing = {}
        for direction in DIRS:
            row = {"frame_count": count}
            if state != "idle":
                # MoveBody 满速每格 0.3 秒，城市步行半速。每米 64 位移单位，与贴图密度无关。
                seconds = 0.6 if state == "walk" else 0.3
                fps = round(64 * count / (seconds * cycles[state]), 6)
                row.update(
                    fps=int(fps) if fps.is_integer() else fps,
                    distance_per_cycle_px=cycles[state],
                    contact_frames=[0, 4],
                    transition_frames=[2, 6],
                )
            timing[direction] = row
            dest = stage / folder / state / direction
            dest.mkdir(parents=True)
            for index in range(count):
                name = f"frame_{index:03}.png"
                key = f"{state}/{direction}/{name}"
                directory = src / source(slug, state)
                path = (
                    directory / f"{direction}.png"
                    if state == "idle"
                    else directory / direction / f"{index + 1:02}.png"
                )
                data = path.read_bytes()
                check_frame(data, state, f"{slug}/{key}")
                (dest / name).write_bytes(data)
                rows.append(
                    {
                        "asset_key": f"{manifest['entity_key']}:{state}:{direction}",
                        "file": f"content/art/{folder.as_posix()}/{key}",
                        "package_file": key,
                        "sha256": hashlib.sha256(data).hexdigest(),
                        "direction": direction,
                        "frame_index": index,
                        "frame_count": count,
                        "anchor": manifest["anchor"],
                        "canvas": manifest["canvas"],
                    }
                )
        spec.update(
            frames_per_direction=count,
            frame_count=len(rows),
            playback_driver="time" if state == "idle" else "distance",
            timing_by_direction=timing,
            directions=rows,
        )
        manifest["state_counts"][state] = len(rows)
    manifest["frame_count"] = sum(manifest["state_counts"].values())
    write(stage / folder / "manifest.json", manifest)


def merge(stage: Path, rows: list[dict]) -> None:
    # 只在暂存区取新角色索引，避免重建其他正在编辑的资源。
    original_art = build_art_index.ART
    try:
        build_art_index.ART = stage / "hd2d"
        assets = build_art_index.build()["assets"]
    finally:
        build_art_index.ART = original_art
    index = read(ART / "hd2d/index.json")
    catalog = read(ART / "packs.json")
    exports = read(ART / "export_manifest.json")
    by_path = {item["path"]: item for item in exports["files"]}
    by_pack = {item["file"]: item for item in catalog["packs"]}
    if (
        len(assets) != len(HEROES) * len(DIRS) * 3
        or not assets.keys() <= index["assets"].keys()
    ):
        raise ValueError("角色索引与原有角色不匹配")
    index["assets"].update(assets)
    write(stage / "hd2d/index.json", index)
    for row in rows:
        by_pack[row["file"]].update(row)
    write(stage / "packs.json", catalog)
    for path in stage.rglob("*"):
        if path.is_file():
            by_path[path.relative_to(stage).as_posix()].update(
                size=path.stat().st_size,
                sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
            )
    write(stage / "export_manifest.json", exports, sort_keys=True)


def install(stage: Path) -> None:
    # 所有副本与原件同卷，先准备完毕再逐个替换；最后更新导出哈希。
    paths = sorted(path for path in stage.rglob("*") if path.is_file())
    paths.sort(key=lambda path: path.name == "export_manifest.json")
    with TemporaryDirectory(prefix=".install-hd-", dir=ART.parent) as scratch:
        changes = []
        for index, path in enumerate(paths):
            target = ART / path.relative_to(stage)
            if target.read_bytes() == path.read_bytes():
                continue
            backup = Path(scratch) / f"{index}.old"
            replacement = Path(scratch) / f"{index}.new"
            shutil.copy2(target, backup)
            shutil.copyfile(path, replacement)
            changes.append((target, backup, replacement))
        applied = []
        try:
            for target, backup, replacement in changes:
                if target.read_bytes() != backup.read_bytes():
                    raise RuntimeError(f"安装期间文件已变化 {target}")
                replacement.replace(target)
                applied.append((target, backup))
        except BaseException:
            for target, backup in reversed(applied):
                backup.replace(target)
            raise
        for target, _ in applied:
            print("已更新", target.relative_to(ROOT))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("stage", type=Path)
    parser.add_argument(
        "--walk-cycle-px", type=float, default=48.0, help="步行一轮位移，每米 64 单位"
    )
    parser.add_argument(
        "--run-cycle-px",
        type=float,
        default=121.904762,
        help="跑步一轮位移，每米 64 单位",
    )
    parser.add_argument("--install", action="store_true")
    args = parser.parse_args()
    cycles = {"walk": args.walk_cycle_px, "run": args.run_cycle_px}
    if any(not math.isfinite(px) or px <= 0 for px in cycles.values()):
        parser.error("循环位移须为有限正数")
    stage = args.stage / "content/art"
    stage.mkdir(parents=True, exist_ok=False)
    for slug in HEROES:
        stage_hero(args.source, stage, slug, cycles)
    rows = pack(stage)
    merge(stage, rows)
    if args.install:
        install(stage)
    for row in rows:
        print(row["file"], row["entries"], row["size"])


if __name__ == "__main__":
    main()
