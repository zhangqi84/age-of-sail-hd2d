"""开源本地交响重编流水线：由玩家本地原版 D2.MML 合成 22+1 首交响曲与片头配乐分轨。

用法（可独立运行，亦由 tools/content/music.py 自动调用）：
  python -m tools.content.remaster.pipeline \
      --original <DOS原版目录> \
      --soundfont <MuseScore_General.sf3> \
      --project <项目根目录>
"""

import argparse
import hashlib
import json
import os
import shutil
import tempfile
from pathlib import Path

from tools.content.music_remaster import (
    LICENSE,
    POOL,
    ROOT as REMASTER_ROOT,
    ogg_info,
    validate_pool,
    validate_remaster,
)

OPENING_MUSIC_END_SEC = 60.36
OPENING_TOTAL_SEC = 65.20
SR = 48000


def _sha256(raw: bytes) -> str:
    return hashlib.sha256(raw).hexdigest()


def resolve_soundfont(explicit: Path | None = None) -> Path | None:
    candidates = []
    if explicit is not None:
        candidates.append(explicit)
    env_sf = os.environ.get("REMASTER_SOUNDFONT", "").strip()
    if env_sf:
        candidates.append(Path(env_sf))
    for path in candidates:
        if path.is_file():
            return path
    return None


def _build_opening_music(track_17_ogg: Path, out_ogg: Path) -> None:
    """从本地生成的 track_17.ogg 切出片头配乐分轨（0–60.36s + 淡出尾音至 65.20s）。"""
    ffmpeg = os.environ.get("FFMPEG_BIN") or shutil.which("ffmpeg")
    if not ffmpeg:
        return
    import subprocess

    fade_start = OPENING_MUSIC_END_SEC
    fade_dur = max(0.5, OPENING_TOTAL_SEC - OPENING_MUSIC_END_SEC)
    af = (
        f"atrim=0:{OPENING_TOTAL_SEC:.2f},asetpts=PTS-STARTPTS,"
        f"afade=t=out:st={fade_start:.2f}:d={fade_dur:.2f}"
    )
    subprocess.run(
        [
            ffmpeg,
            "-v",
            "error",
            "-y",
            "-i",
            str(track_17_ogg),
            "-af",
            af,
            "-ar",
            str(SR),
            "-ac",
            "2",
            "-c:a",
            "libvorbis",
            "-q:a",
            "5",
            str(out_ogg),
        ],
        check=True,
    )


def synthesize_remaster(
    d2_mml: bytes,
    soundfont: Path,
    repo: Path,
    dest_dir: Path,
    work_dir: Path | None = None,
    tracks: list[int] | None = None,
) -> tuple[dict, list[dict]]:
    """在本地用 D2.MML + FluidSynth + SoundFont 合成 22+1 首交响曲，并合并仓库纯原创曲。"""
    from tools.content.remaster import arrange2, loopcut, mix, mml2midi

    lut_path = repo / "tools/content/specs/opl_lut.json"
    tables = json.loads(lut_path.read_text(encoding="utf-8"))["tables"]
    selected = list(range(22)) if tracks is None else list(tracks)

    managed_tmp = work_dir is None
    base_work = (
        Path(tempfile.mkdtemp(prefix="nk2_remaster_"))
        if managed_tmp
        else work_dir.resolve()
    )
    try:
        midi_dir = base_work / "midi"
        arr_root = base_work / "arr"
        mix_root = base_work / "mix"
        out_root = base_work / "out"
        midi_dir.mkdir(parents=True, exist_ok=True)
        dest_dir.mkdir(parents=True, exist_ok=True)

        midi_infos = {}
        loops = {}
        needed = set(selected)
        for cue in arrange2.CUES.values():
            if tracks is None or cue["source"] in needed:
                needed.add(cue["source"])
        for number in sorted(needed):
            info, loop_meta = mml2midi.export(
                d2_mml, tables, number, midi_dir / f"track_{number:02d}.mid"
            )
            midi_infos[number] = info
            loops[number] = loop_meta

        rows = []
        music_index_rows = []
        for number in selected:
            stem = f"track_{number:02d}"
            arr_dir = arr_root / stem
            arr_dir.mkdir(parents=True, exist_ok=True)
            parts, tempos, plan = arrange2.arrange(
                midi_infos[number], "auto", "loop", loops[number], None
            )
            for key, (part, _) in parts.items():
                part.save(arr_dir / f"{key}.mid", tempos)
            (arr_dir / "plan.json").write_text(
                json.dumps(plan, ensure_ascii=False, indent=1), encoding="utf-8"
            )
            wav = mix.mix_directory(arr_dir, soundfont, mix_root / stem)
            meta = loopcut.cut_and_encode(arr_dir, wav, out_root / stem)
            raw = (out_root / f"{stem}.ogg").read_bytes()
            _, _, actual_frames = ogg_info(raw)
            (dest_dir / f"{stem}.ogg").write_bytes(raw)
            loop_avail = bool(meta["loop_available"])
            loop_end = actual_frames if loop_avail else None
            loop_start = meta.get("loop_start_frame") if loop_avail else None
            row = {
                "id": f"MOD01:DOS-CH:D2.MML:ROW:{number}",
                "file": f"{stem}.ogg",
                "sha256": _sha256(raw),
                "frames": actual_frames,
                "loop_available": loop_avail,
                "loop_start_frame": loop_start,
                "loop_end_frame": loop_end,
                "scene": arrange2.SCENE[number],
                "scene_basis": "本地由玩家自备 D2.MML 开源重编生成",
            }
            rows.append(row)
            music_index_rows.append(
                {
                    "file": f"music/remaster/{stem}.ogg",
                    "frames": actual_frames,
                    "loop_available": loop_avail,
                    "loop_start_frame": loop_start,
                    "loop_end_frame": loop_end,
                }
            )
            if number == 17:
                _build_opening_music(
                    dest_dir / "track_17.ogg", dest_dir / "opening_music.ogg"
                )

        if tracks is None:
            for cue_name, cue_cfg in arrange2.CUES.items():
                cue = dict(cue_cfg, name=cue_name)
                src_num = cue["source"]
                arr_dir = arr_root / cue_name
                arr_dir.mkdir(parents=True, exist_ok=True)
                parts, tempos, plan = arrange2.arrange(
                    midi_infos[src_num], "auto", "loop", loops[src_num], cue
                )
                for key, (part, _) in parts.items():
                    part.save(arr_dir / f"{key}.mid", tempos)
                (arr_dir / "plan.json").write_text(
                    json.dumps(plan, ensure_ascii=False, indent=1), encoding="utf-8"
                )
                wav = mix.mix_directory(arr_dir, soundfont, mix_root / cue_name)
                meta = loopcut.cut_and_encode(arr_dir, wav, out_root / cue_name)
                raw = (out_root / f"{cue_name}.ogg").read_bytes()
                _, _, actual_frames = ogg_info(raw)
                (dest_dir / f"{cue_name}.ogg").write_bytes(raw)
                rows.append(
                    {
                        "id": "STORY:" + cue_name.removeprefix("story_"),
                        "file": f"{cue_name}.ogg",
                        "sha256": _sha256(raw),
                        "frames": actual_frames,
                        "loop_available": bool(meta["loop_available"]),
                        "loop_start_frame": meta.get("loop_start_frame"),
                        "loop_end_frame": actual_frames
                        if meta["loop_available"]
                        else None,
                        "scene": "story_cue",
                        "scene_basis": f"剧情提示键 story.{cue_name.removeprefix('story_')}",
                    }
                )

        # 合并仓库自带的 11 首纯原创曲
        repo_index, repo_payloads = validate_remaster(repo)
        for row, raw in zip(repo_index["tracks"], repo_payloads, strict=True):
            if row["id"].startswith("ORIG:"):
                (dest_dir / row["file"]).write_bytes(raw)
                rows.append(row)

        merged_index = {
            "format": "music-remaster-v1",
            "sample_rate": SR,
            "channels": 2,
            "loop_rule": "文件长度等于 loop_end_frame；播放到文件末尾跳回 loop_start_frame。loop_available=false 的曲目只播一次。",
            "source_rule": "22+1 首原版交响曲由玩家本地从 D2.MML 合成，11 首纯原创曲来自公开仓库。",
            "generator": {
                "soundfont": {
                    "name": soundfont.name,
                    "sha256": _sha256(soundfont.read_bytes()),
                },
                "mode": "local_synthesized",
            },
            "tracks": rows,
        }
        (dest_dir / "index.json").write_text(
            json.dumps(merged_index, ensure_ascii=False, indent=1) + "\n",
            encoding="utf-8",
        )
        license_dest = dest_dir / LICENSE
        license_dest.parent.mkdir(parents=True, exist_ok=True)
        license_dest.write_bytes((repo / REMASTER_ROOT / LICENSE).read_bytes())
        pool_bytes = validate_pool(repo)
        if pool_bytes is not None:
            (dest_dir / POOL).write_bytes(pool_bytes)
        return merged_index, music_index_rows
    finally:
        if managed_tmp:
            shutil.rmtree(base_work, ignore_errors=True)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--original", type=Path, required=True, help="含 D2.MML 的 DOS 原版目录"
    )
    parser.add_argument(
        "--soundfont", type=Path, required=True, help="MuseScore_General.sf3 路径"
    )
    parser.add_argument(
        "--project",
        type=Path,
        default=Path(__file__).resolve().parents[3],
        help="项目根目录（输出到 data/music/remaster/）",
    )
    parser.add_argument(
        "--tracks",
        help="可选：仅合成指定曲号（逗号分隔，如 0,17，用于快速冒烟）",
    )
    args = parser.parse_args()
    repo = Path(__file__).resolve().parents[3]
    d2_mml = (args.original / "D2.MML").read_bytes()
    track_list = (
        [int(x.strip()) for x in args.tracks.split(",") if x.strip()]
        if args.tracks
        else None
    )
    dest = args.project / "data/music/remaster"
    merged, music_index_rows = synthesize_remaster(
        d2_mml, args.soundfont, repo, dest, tracks=track_list
    )
    music_index_path = args.project / "data/music/index.json"
    if (
        music_index_path.is_file()
        and track_list is None
        and len(music_index_rows) == 22
    ):
        music_index = json.loads(music_index_path.read_text(encoding="utf-8"))
        for idx, row in enumerate(music_index.get("tracks", [])):
            if idx < len(music_index_rows):
                rem = music_index_rows[idx]
                row["remaster"] = rem
                if not row.get("file"):
                    row["file"] = rem["file"]
                    row["frames"] = rem["frames"]
                    row["loop_available"] = rem["loop_available"]
                    row["loop_start_frame"] = rem["loop_start_frame"]
                    row["loop_end_frame"] = rem["loop_end_frame"]
        music_index_path.write_text(
            json.dumps(music_index, ensure_ascii=False, sort_keys=True, indent=2)
            + "\n",
            encoding="utf-8",
        )
    if (args.project / "data/manifest.json").is_file():
        from tools.content.manifest import refresh_manifest

        refreshed = refresh_manifest(args.project)
        if refreshed is not None:
            print(f"已刷新 data/manifest.json（{refreshed['files']} 个文件）")
    print(f"本地交响合成完成：{len(merged['tracks'])} 首曲目已输出到 {dest}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
