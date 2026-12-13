"""#17：事件层、寄存器层、PCM重复核验与OGG产物；原MML从不交给外部程序执行。"""

import json
import os
import subprocess
from pathlib import Path
from tools.build_music_tool import native_path
from .evidence import Evidence, destination, json_bytes
from .music_sequence import parse_events, tempo_increment
from .music_render import Sequencer
from .sources import sha
from .music_remaster import LICENSE, POOL, ROOT, validate_pool, validate_remaster


def copy_remaster(
    project: Path,
    repo: Path,
    protected: tuple[Path, ...],
    d2_mml: bytes | None = None,
) -> list[dict]:
    """先核验仓库自带音乐，开源模式下按需在本地由 D2.MML 合成 22+1 首交响曲。"""
    index, payloads = validate_remaster(repo)
    has_full_22 = (
        sum(
            1
            for row in index["tracks"]
            if row["id"].startswith("MOD01:DOS-CH:D2.MML:ROW:")
        )
        == 22
    )
    if not has_full_22 and d2_mml is not None:
        env_sf = os.environ.get("REMASTER_SOUNDFONT", "").strip()
        soundfont = Path(env_sf) if env_sf else None
        if soundfont is not None and soundfont.is_file():
            from .remaster.pipeline import synthesize_remaster

            dest_dir = destination(project, "data/music/remaster", protected)
            _, tracks = synthesize_remaster(d2_mml, soundfont, repo, dest_dir)
            return tracks
    tracks = []
    for row, raw in zip(index["tracks"], payloads, strict=True):
        relative = "music/remaster/" + row["file"]
        destination(project, "data/" + relative, protected).write_bytes(raw)
        if row["id"].startswith("MOD01:DOS-CH:D2.MML:ROW:"):
            tracks.append(
                {
                    key: row[key]
                    for key in (
                        "frames",
                        "loop_available",
                        "loop_start_frame",
                        "loop_end_frame",
                    )
                }
                | {"file": relative}
            )
    destination(project, "data/music/remaster/index.json", protected).write_bytes(
        json_bytes(index)
    )
    destination(project, "data/music/remaster/" + LICENSE, protected).write_bytes(
        (repo / ROOT / LICENSE).read_bytes()
    )
    # 原创配乐候选表（与原曲一起轮换）：原样复制，运行时按键查候选。
    pool = validate_pool(repo)
    if pool is not None:
        destination(project, "data/music/remaster/" + POOL, protected).write_bytes(pool)
    return tracks


def request_map(main: bytes, expected: list[dict]) -> list[dict]:
    if [r["request_ID"] for r in expected] != list(range(24)):
        raise ValueError("音乐请求表必须覆盖0..23")
    result = []
    for row in expected:
        value = main[row["table_file_offset"]]
        resource_row = value - 1 if value else None
        if (
            value != row["driver_AL"]
            or resource_row != row["resource_row"]
            or not 0 <= value <= 22
        ):
            raise ValueError("音乐请求表与源字节不一致")
        result.append(
            {
                **row,
                "no_op": value == 0,
                "track_id": f"MOD01:DOS-CH:D2.MML:ROW:{resource_row}"
                if value
                else None,
            }
        )
    if (
        sum(r["no_op"] for r in result) != 2
        or len({r["track_id"] for r in result if not r["no_op"]}) != 22
    ):
        raise ValueError("音乐请求未形成22资源+2no-op")
    return result


def loop_bounds(markers: list[dict]) -> tuple[int | None, int | None]:
    starts, ends = [], []
    for voice in range(4):
        terminations = [
            m for m in markers if m["slot"] == voice and m["kind"] == "conditional_end"
        ]
        if not terminations:
            continue
        end = terminations[0]
        restarts = [
            m["frame"]
            for m in markers
            if m["slot"] == voice
            and m["kind"] == "restart"
            and m["source_offset"] + 1 == end["restart_offset"]
        ]
        starts.append(min(restarts) if restarts else 0)
        ends.append(end["frame"])
    if len(set(starts)) != 1 or len(set(ends)) != 1:
        return None, None
    return starts[0], ends[0]


def build_music(
    project: Path, original: Path, research: Path | None, verify: bool, repo: Path
) -> dict:
    evidence = Evidence(original, research, repo)
    source = evidence.source("D2.MML")
    driver = evidence.source("FMDRV.COM")
    if research is not None:
        id_map = evidence.document(
            "presentation/dos-v1/families/audio/music-ID-map.json"
        )
        layout = evidence.supplement("mod01-dos-mml-sequence", "whole-file-layout.json")
        expected = evidence.supplement("mod01-dos-mml-sequence", "selected-events.json")
        evidence.supplement(
            "mod01-dos-mml-parameters", "v1-opcode-narrative-precision-overlay.json"
        )
        evidence.supplement(
            "mod01-dos-mml-parameters", "register-clock-parameter-contract.json"
        )
        tables = evidence.supplement(
            "mod01-dos-mml-parameters", "shared-LUT-and-waveform-contracts.json"
        )["tables"]
        tempos = evidence.supplement(
            "mod01-dos-mml-parameters", "sequence-tempo-input-domain512.json"
        )
        parameters = evidence.supplement(
            "mod01-dos-mml-parameters", "selected-instrument-parameter-values.json"
        )
    else:
        id_map = json.loads(
            (repo / "tools/content/specs/music_id_map.json").read_text(encoding="utf-8")
        )
        tables = json.loads(
            (repo / "tools/content/specs/opl_lut.json").read_text(encoding="utf-8")
        )["tables"]
        layout = expected = tempos = parameters = None
    requests = request_map(evidence.source("MAIN.EXE"), id_map)
    if driver[0x4D0:0x4D2] != bytes.fromhex("7d03"):
        raise ValueError("驱动初始调制seed不一致")
    nodes, errors, tracks, exceptions = [], [], [], []
    if layout is not None:
        for row in layout["sequences"]:
            start, length = row["offset"], row["length"]
            if verify and sha(source[start : start + length]) != row["sha256"]:
                raise ValueError("MML序列源SHA不一致")
            nodes.extend(parse_events(source, start, start + length))
        by_offset = {node["offset"]: node for node in nodes}
        if verify:
            if len(nodes) != len(expected):
                raise ValueError("MML源事件数量不一致")
            for row in expected:
                node = by_offset[row["source_offset"]]
                if (
                    node["raw_hex"] != row["raw_hex"]
                    or node["length"] != row["length"]
                    or node.get("instrument") != row.get("instrument_source_offset")
                ):
                    raise ValueError("MML事件与研究不一致")
            for row in tempos:
                value = tempo_increment(row["opcode"] - 0xF0, row["operand"], 123)
                if value != (
                    123
                    if row["zero_preserves_existing_increment"]
                    else row["sequence_increment_WORD"]
                ):
                    raise ValueError("MML速度模板不一致")
            for row in parameters:
                if sha(source[row["offset"] : row["offset"] + 22]) != row["raw_SHA"]:
                    raise ValueError("MML乐器参数不一致")
    lock_path = repo / "tools/content/music-tools.lock.json"
    lock = json.loads(lock_path.read_text(encoding="utf-8"))
    configured = os.environ.get("MUSIC_TOOL", "").strip()
    command = None
    metadata = None
    wsl = ""
    if configured:
        tool = Path(configured)
        metadata = json.loads(tool.with_suffix(".json").read_text(encoding="utf-8"))
        if (
            metadata["binary_sha256"] != sha(tool.read_bytes())
            or metadata["wrapper_sha256"]
            != sha((repo / "tools/content/opl_render.c").read_bytes())
            or metadata["lock_sha256"] != sha(lock_path.read_bytes())
        ):
            raise ValueError("音乐工具或构建锁已变化，请重新编译")
        wsl = metadata["wsl"]
        prefix = ["wsl", "-d", wsl, "--exec"] if wsl else []
        command = prefix + [native_path(tool, wsl)]
    elif research is not None:
        raise ValueError("请先build_music_tool.py编译，MUSIC_TOOL指向本机离线工具")
    protected = tuple(p for p in (original, research) if p is not None)
    remaster = copy_remaster(project, repo, protected, d2_mml=source)
    if nodes:
        destination(project, "build/music/source-events.json", protected).write_bytes(
            json_bytes(nodes)
        )
    for number in range(22):
        # 十字节目录中的五个偏移均相对本行；研究表只作期望，不代替源解析。
        base = number * 10
        offsets = [
            int.from_bytes(source[base + i * 2 : base + i * 2 + 2], "little")
            for i in range(5)
        ]
        starts = [base + offset if offset else None for offset in offsets]
        if (
            verify
            and layout is not None
            and starts != layout["headers"][number]["slot_source_offsets"]
        ):
            raise ValueError("曲目目录与研究不一致")
        if starts[4] is not None:
            raise ValueError("本源合同外的第五声部")
        if command is None:
            remaster_entry = remaster[number] if number < len(remaster) else {}
            tracks.append(
                {
                    "remaster": remaster_entry,
                    "id": f"MOD01:DOS-CH:D2.MML:ROW:{number}",
                    "file": remaster_entry.get("file", ""),
                    "frames": remaster_entry.get("frames", 0),
                    "loop_start_frame": remaster_entry.get("loop_start_frame"),
                    "loop_end_frame": remaster_entry.get("loop_end_frame"),
                    "loop_available": bool(remaster_entry.get("loop_available", False)),
                    "loop_condition": "external_loop_enabled",
                    "one_shot_tail_frames": 96000,
                }
            )
            continue
        result = Sequencer(source, starts, tables, lock["pit_input_hz"]).run()
        if verify:
            repeat = Sequencer(source, starts, tables, lock["pit_input_hz"]).run()
            if result != repeat:
                raise ValueError("寄存器事件重复生成不一致")
        event_path = destination(
            project, f"build/music/track_{number:02d}.events", protected
        )
        event_path.write_text(
            str(result["frames"])
            + "\n"
            + "\n".join(
                f"{frame} {register} {value}"
                for frame, register, value in result["events"]
            )
            + "\n",
            encoding="ascii",
            newline="\n",
        )
        pcm_path = destination(
            project, f"build/music/track_{number:02d}.pcm", protected
        )
        stats = json.loads(
            subprocess.check_output(
                command
                + ["render", native_path(event_path, wsl), native_path(pcm_path, wsl)],
                text=True,
            )
        )
        pcm_sha = sha(pcm_path.read_bytes())
        if pcm_path.stat().st_size != result["frames"] * 2 or not stats["peak"]:
            raise ValueError("PCM长度错误或全曲静音")
        if stats["saturated_source_samples"]:
            exceptions.append(
                {
                    "id": number,
                    "reason": "opl_source_saturation",
                    "samples": stats["saturated_source_samples"],
                }
            )
        if verify:
            repeat_path = destination(
                project, f"build/music/track_{number:02d}.repeat.pcm", protected
            )
            subprocess.run(
                command
                + [
                    "render",
                    native_path(event_path, wsl),
                    native_path(repeat_path, wsl),
                ],
                check=True,
                capture_output=True,
            )
            if sha(repeat_path.read_bytes()) != pcm_sha:
                raise ValueError("PCM重复渲染不一致")
        ogg_path = destination(project, f"data/music/track_{number:02d}.ogg", protected)
        subprocess.run(
            command
            + ["encode", native_path(pcm_path, wsl), native_path(ogg_path, wsl)],
            check=True,
        )
        # FE重复执行不改变同一源地址的含义；音频循环取该地址首次到达的位置。
        loop_start, loop_end = loop_bounds(result["markers"])
        if loop_end is None:
            # TODO(needs-research): 不同步声部不能表示为单条混音循环，保留单次播放。
            exceptions.append(
                {
                    "id": number,
                    "reason": "voice_loop_bounds_differ",
                    "markers": result["markers"],
                }
            )
        remaster_entry = (
            remaster[number]
            if number < len(remaster)
            else {
                "file": f"music/track_{number:02d}.ogg",
                "frames": result["frames"],
                "loop_available": loop_end is not None,
                "loop_start_frame": loop_start,
                "loop_end_frame": loop_end,
            }
        )
        entry = {
            "remaster": remaster_entry,
            "id": f"MOD01:DOS-CH:D2.MML:ROW:{number}",
            "file": f"music/track_{number:02d}.ogg",
            "pcm_sha256": pcm_sha,
            "ogg_sha256": sha(ogg_path.read_bytes()),
            "event_sha256": sha(event_path.read_bytes()),
            "frames": result["frames"],
            "loop_start_frame": loop_start,
            "loop_end_frame": loop_end,
            "loop_available": loop_end is not None,
            "loop_condition": "external_loop_enabled",
            "one_shot_tail_frames": 96000,
            "markers": result["markers"],
            "stats": stats,
        }
        tracks.append(entry)
    report = {
        "verified": verify and not errors,
        "counts": {
            "tracks": len(tracks),
            "instruments": len(parameters) if parameters is not None else 0,
            "source_events": len(nodes),
            "tempo_templates": len(tempos) if tempos is not None else 0,
        },
        "tracks": tracks,
        "requests": requests,
        "errors": errors,
        "exceptions": exceptions,
        "sources": evidence.used,
        "configuration": lock,
        "tool": metadata,
        "verification": "开源本地构建（未配置 MUSIC_TOOL，使用交响/纯原创配乐）"
        if command is None
        else "源事件/乐器/速度对照研究；寄存器事件和PCM全曲重复一致；未运行原版、未作原机听感等价声明",
    }
    destination(project, "data/music/.gdignore", protected).write_bytes(b"")
    destination(project, "data/music/index.json", protected).write_bytes(
        json_bytes(report)
    )
    return report
