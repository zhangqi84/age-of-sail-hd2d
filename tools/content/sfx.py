"""DEC-SFX：共用音乐整数调制与离线工具，统一导入八个原版效果音。"""

import json
import os
import re
import struct
import subprocess
from pathlib import Path
from tools.build_music_tool import native_path
from .evidence import Evidence, destination, json_bytes
from .music_render import Sequencer, Voice
from .sources import sha

APPROXIMATIONS = [
    {
        "key": "am_vib_depth",
        "reason": "全局BD固定为驱动初值0，未随当前乐曲改变AM/VIB深度",
    },
    {"key": "square_phase", "reason": "0C02/0C18方波调制初相的全局计数器固定为0"},
    {"key": "modulation_phase", "reason": "开始时调制IRQ相位固定为0"},
    {"key": "separate_mix", "reason": "音乐与效果音独立渲染后混音，不复现同片饱和"},
    {
        "key": "boarding_duration",
        "reason": "只计240 IRQ等待，省略随CPU变化的24帧绘制耗时",
    },
]


def wait_irqs(value: int) -> int:
    """0AB98的独立等待，每次从完整计数开始。"""
    if value < 0:
        raise ValueError("等待计数不可为负")
    return (value * 256 + 52) // 53


class SfxSequencer(Sequencer):
    def __init__(self, tables: dict, pit_hz: int = 1193182):
        super().__init__(b"", [], tables, pit_hz)
        self.voice = Voice(4, 9, 0, 0)
        self.voices = [self.voice]
        self.registers = {register: value for _, register, value in self.events}
        self.loop_states = []

    def write(self, register: int, value: int) -> None:
        super().write(register, value)
        if hasattr(self, "registers"):
            self.registers[register] = value & 255

    def mute(self) -> None:
        voice = self.voice
        voice.frequency, voice.key_on, voice.sounding = 0, False, False
        for register, value in [
            (0xA4, 0),
            (0xB4, 0),
            (0x89, 15),
            (0x8C, 15),
            (0x49, 63),
            (0x4C, 63),
        ]:
            self.write(register, value)

    def load(self, raw: bytes) -> None:
        if len(raw) != 22:
            raise ValueError("效果音色必须为22字节")
        # 共用载入器只接受音乐表内偏移；人工前缀适配接口，不改动音乐实现。
        self.source = bytes(220) + raw
        self.voice.volume = 0
        self.voice.articulation = True
        self.instrument(self.voice, 220)

    def play(self, pitch: int) -> None:
        if not 0 <= pitch <= 0x5F:
            raise ValueError("效果音音高越界")
        self.voice.legato = False
        self.voice.glide_pending = False
        self.note(self.voice, pitch)

    def clear(self) -> None:
        self.mute()
        self.key(self.voice, False)

    def advance(self, count: int) -> None:
        for _ in range(count):
            self.irq += 1
            self.frame = self.irq * 4096 * 48000 // self.pit_hz
            self.mod_phase += 54
            if self.mod_phase >= 256:
                self.mod_phase &= 255
                self.modulation_tick()

    def storm_loop(self) -> tuple[int, int]:
        # 以完整波形相位和方向返回为周期边界，避开音高量化造成的局部重复。
        # 起音保守预留8秒，再选首个完整周期边界；本合同首边界约15.28秒。
        origin = None
        boundaries = []
        for _ in range(self.pit_hz * 90 // 4096):
            before = self.global_counter
            self.advance(1)
            if self.global_counter == before:
                continue
            state = self.voice.wave_state
            signature = (state.phase, state.direction, self.voice.phase_state)
            if origin is None:
                origin = signature
            if signature != origin or self.frame < 48000 * 8:
                continue
            if boundaries and self.frame - boundaries[-1][0] < 48000:
                continue
            boundaries.append((self.frame, dict(self.registers)))
            if len(boundaries) == 2:
                self.loop_states = boundaries
                return matching_loop(boundaries)
        raise ValueError("暴风雨循环周期未收敛")


def matching_loop(boundaries: list[tuple[int, dict]]) -> tuple[int, int]:
    if (
        len(boundaries) != 2
        or boundaries[0][1] != boundaries[1][1]
        or boundaries[1][0] <= boundaries[0][0]
    ):
        raise ValueError("循环两端寄存器全状态不同")
    return boundaries[0][0], boundaries[1][0]


def silence_end(
    pcm: bytes, rate: int = 48000, quiet_seconds: float = 0.1, start: int = 0
) -> int:
    """保留首个连续阈值尾音窗；free整体最多四秒。"""
    if len(pcm) % 2:
        raise ValueError("PCM字节长度错误")
    quiet = 0
    required = int(rate * quiet_seconds)
    for frame, (sample,) in enumerate(struct.iter_unpack("<h", pcm)):
        if frame < start:
            continue
        quiet = quiet + 1 if abs(sample) <= 32 else 0
        if quiet >= required:
            return frame + 1
    raise ValueError("四秒预算内未达到连续无声阈值")


def sequence_effect(row: dict, voices: dict, tables: dict, pit_hz: int) -> dict:
    player = SfxSequencer(tables, pit_hz)
    loop_start = loop_end = None
    free_start = None
    for instruction in row["script"]:
        opcode, *args = instruction
        if opcode == "load":
            player.load(voices[args[0]])
        elif opcode == "play":
            player.play(int(args[0], 16))
        elif opcode == "clear":
            player.clear()
        elif opcode == "hold_irq":
            player.advance(args[0])
        elif opcode == "free":
            free_start = player.frame
            player.advance((pit_hz * 4 + 4095) // 4096)
        elif opcode == "hold_until_clear":
            loop_start, loop_end = player.storm_loop()
        else:
            raise ValueError("未知效果音指令：" + opcode)
    if free_start is None and loop_end is None:
        free_start = player.frame
        player.advance((pit_hz * 4 + 4095) // 4096)
    frames = player.frame + 1
    if free_start is not None:
        frames = min(frames, free_start + 192000)
    return {
        "events": [event for event in player.events if event[0] < frames],
        "frames": frames,
        "free_start": free_start,
        "loop_start_frame": loop_start,
        "loop_end_frame": loop_end,
        "loop_register_state": dict(player.registers) if loop_end is not None else None,
        "loop_boundary_states": player.loop_states,
    }


def event_bytes(result: dict) -> bytes:
    return (
        str(result["frames"])
        + "\n"
        + "\n".join(f"{f} {r} {v}" for f, r, v in result["events"])
        + "\n"
    ).encode("ascii")


def _sfx_contract_path(repo: Path) -> Path:
    spec_path = repo / "tools/content/specs/original-sfx.json"
    if spec_path.is_file():
        return spec_path
    return repo / "docs/research/sfx/original-sfx.json"


def _synthesize_sfx(
    project: Path,
    original: Path,
    research: Path | None,
    verify: bool,
    repo: Path,
) -> dict:
    contract_path = _sfx_contract_path(repo)
    contract = json.loads(contract_path.read_text(encoding="utf-8"))
    voices = {}
    used_sources: dict[str, str] = {}
    if research is not None:
        evidence = Evidence(original, research, repo)
        for name in ("MAIN.EXE", "FMDRV.COM"):
            raw = evidence.source(name)
            if sha(raw) != contract["source"][name + "_sha256"]:
                raise ValueError("效果音原件SHA不一致：" + name)
            if name == "MAIN.EXE":
                main = raw
        tables = evidence.supplement(
            "mod01-dos-mml-parameters", "shared-LUT-and-waveform-contracts.json"
        )["tables"]
        used_sources = evidence.used
    else:
        for name in ("MAIN.EXE", "FMDRV.COM"):
            raw = (original / name).read_bytes()
            digest = sha(raw)
            if digest != contract["source"][name + "_sha256"]:
                raise ValueError("效果音原件SHA不一致：" + name)
            used_sources[name] = digest
            if name == "MAIN.EXE":
                main = raw
        lut_path = repo / "tools/content/specs/opl_lut.json"
        tables = json.loads(lut_path.read_text(encoding="utf-8"))["tables"]
    if len(contract["voices"]) != 9 or [r["id"] for r in contract["sfx"]] != list(
        range(8)
    ):
        raise ValueError("效果音合同必须覆盖9音色及8编号")
    for voice in contract["voices"]:
        offset = int(voice["main_file_offset"], 16)
        raw = main[offset : offset + 22]
        if sha(raw) != voice["raw_sha256"] or raw.hex() != voice["raw_hex"]:
            raise ValueError("效果音色SHA不一致：" + voice["voice_id"])
        voices[voice["ds_near"]] = raw
    used_sources["sfx-contract"] = sha(contract_path.read_bytes())
    lock_path = repo / "tools/content/music-tools.lock.json"
    lock = json.loads(lock_path.read_text(encoding="utf-8"))
    if (
        lock["sample_rate"],
        lock["channels"],
        lock["gain_numerator"],
        lock["gain_denominator"],
        lock["vorbis_quality"],
    ) != (48000, 1, 1, 2, 0.4):
        raise ValueError("效果音构建参数违反合同")
    configured = os.environ.get("MUSIC_TOOL", "")
    if not configured:
        raise ValueError("请设置MUSIC_TOOL为已核验离线工具")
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
    command = (["wsl", "-d", wsl, "--exec"] if wsl else []) + [native_path(tool, wsl)]
    protected = tuple(p for p in (original, research) if p is not None)
    tracks, exceptions = (
        [],
        [dict(row, reason=row["note"]) for row in contract["other"]],
    )
    for row in contract["sfx"]:
        result = sequence_effect(row, voices, tables, lock["pit_input_hz"])
        if verify and result != sequence_effect(
            row, voices, tables, lock["pit_input_hz"]
        ):
            raise ValueError("效果音寄存器事件重复不一致")
        stem = f"sfx_{row['id']}"
        events = destination(project, f"build/sfx/{stem}.events", protected)
        pcm = destination(project, f"build/sfx/{stem}.pcm", protected)
        events.write_bytes(event_bytes(result))
        stats = json.loads(
            subprocess.check_output(
                command + ["render", native_path(events, wsl), native_path(pcm, wsl)],
                text=True,
            )
        )
        raw = pcm.read_bytes()
        if len(raw) != result["frames"] * 2 or not stats["peak"]:
            raise ValueError("效果音PCM长度错误或全静音")
        if result["free_start"] is not None:
            frames = silence_end(raw, start=result["free_start"])
            result["events"] = [
                event for event in result["events"] if event[0] < frames
            ]
            result["frames"] = frames
            events.write_bytes(event_bytes(result))
            stats = json.loads(
                subprocess.check_output(
                    command
                    + ["render", native_path(events, wsl), native_path(pcm, wsl)],
                    text=True,
                )
            )
            if pcm.read_bytes() != raw[: frames * 2]:
                raise ValueError("效果音尾音裁剪改变前缀PCM")
        if stats["saturated_source_samples"]:
            exceptions.append(
                {
                    "id": row["id"],
                    "reason": "opl_source_saturation",
                    "samples": stats["saturated_source_samples"],
                }
            )
        pcm_sha = sha(pcm.read_bytes())
        if verify:
            repeat_events = destination(
                project, f"build/sfx/{stem}.repeat.events", protected
            )
            repeat_events.write_bytes(event_bytes(result))
            repeat = destination(project, f"build/sfx/{stem}.repeat.pcm", protected)
            subprocess.run(
                command
                + ["render", native_path(repeat_events, wsl), native_path(repeat, wsl)],
                check=True,
                capture_output=True,
            )
            if sha(repeat.read_bytes()) != pcm_sha or sha(
                repeat_events.read_bytes()
            ) != sha(events.read_bytes()):
                raise ValueError("效果音PCM/事件重复渲染不一致")
        ogg = destination(project, f"build/sfx/{stem}.rendered.ogg", protected)
        subprocess.run(
            command + ["encode", native_path(pcm, wsl), native_path(ogg, wsl)],
            check=True,
        )
        voice_id = next(
            v["voice_id"] for v in contract["voices"] if v["ds_near"] == row["voice"]
        )
        tracks.append(
            {
                "id": row["id"],
                "key": row["key"],
                "voice_id": voice_id,
                "pitch": int(row["pitch"], 16),
                "script": row["script"],
                "file": f"sfx/{stem}.ogg",
                "pcm_sha256": pcm_sha,
                "ogg_sha256": sha(ogg.read_bytes()),
                "event_sha256": sha(events.read_bytes()),
                "frames": result["frames"],
                "loop_start_frame": result["loop_start_frame"],
                "loop_end_frame": result["loop_end_frame"],
                "loop_available": result["loop_end_frame"] is not None,
                "loop_register_state": result["loop_register_state"],
                "loop_boundary_states": result["loop_boundary_states"],
                "stats": stats,
                "approximations": APPROXIMATIONS,
            }
        )
    report = {
        "schema": "newkoukai2-sfx/v1",
        "verified": verify,
        "counts": {"sfx": len(tracks), "voices_validated": len(voices)},
        "tracks": tracks,
        "exceptions": exceptions,
        "errors": [],
        "sources": used_sources,
        "configuration": lock,
        "synthesis": {
            "free_max_frames": 192000,
            "silence_threshold": 32,
            "silence_window_frames": 4800,
            "loop_warmup_frames": 384000,
            "loop_boundary": "首个起音预留后完整波形周期边界，全部已写寄存器状态相同",
        },
        "tool": metadata,
        "approximations": APPROXIMATIONS,
        "verification": "静态合同与离线重复核验；未运行原版，未作原机听感等价声明",
    }
    return report


def _ogg_crc(raw: bytes) -> int:
    """OGG页使用非反射CRC32，不能用ZIP的反射CRC代替。"""
    crc = 0
    for value in raw:
        crc ^= value << 24
        for _ in range(8):
            crc = ((crc << 1) ^ (0x04C11DB7 if crc & 0x80000000 else 0)) & 0xFFFFFFFF
    return crc


def _validate_ogg(raw: bytes, frames: int, name: str) -> None:
    """检查完整页跨度、CRC、Vorbis单声道48k标识及末页样本数；不冒充解码试听。"""
    cursor, previous, serial = 0, -1, None
    ended = False
    while cursor < len(raw):
        header = raw[cursor : cursor + 27]
        if len(header) != 27 or header[:5] != b"OggS\x00" or ended:
            raise ValueError("OGG页头或终止位置无效：" + name)
        segments = raw[cursor + 27 : cursor + 27 + header[26]]
        if len(segments) != header[26]:
            raise ValueError("OGG段表截断：" + name)
        size = 27 + len(segments) + sum(segments)
        page = bytearray(raw[cursor : cursor + size])
        if len(page) != size:
            raise ValueError("OGG页内容截断：" + name)
        expected = int.from_bytes(page[22:26], "little")
        page[22:26] = bytes(4)
        if _ogg_crc(page) != expected:
            raise ValueError("OGG页CRC无效：" + name)
        current_serial = int.from_bytes(header[14:18], "little")
        number = int.from_bytes(header[18:22], "little")
        if serial is None:
            serial = current_serial
            body = raw[cursor + 27 + len(segments) : cursor + size]
            if (
                not (header[5] & 2)
                or len(body) < 30
                or body[:7] != b"\x01vorbis"
                or int.from_bytes(body[7:11], "little") != 0
                or body[11] != 1
                or int.from_bytes(body[12:16], "little") != 48000
            ):
                raise ValueError("OGG必须为48k单声道Vorbis：" + name)
        if current_serial != serial or number != previous + 1:
            raise ValueError("OGG页序号或流标识不一致：" + name)
        previous = number
        ended = bool(header[5] & 4)
        if ended and int.from_bytes(header[6:14], "little") != frames:
            raise ValueError("OGG末页帧数与index不一致：" + name)
        cursor += size
    if not ended:
        raise ValueError("OGG缺少结束页：" + name)


def _read_stored_pack(repo: Path) -> tuple[dict, bytes, dict[int, bytes]]:
    folder = repo.resolve() / "content/audio/sfx"
    index_path = folder / "index.json"
    if index_path.resolve() != index_path:
        raise ValueError("入库音效路径禁止链接")
    if not index_path.is_file():
        raise ValueError("缺少入库音效index：content/audio/sfx/index.json")
    index_bytes = index_path.read_bytes()
    if index_bytes.startswith(b"version https://git-lfs.github.com/spec/"):
        raise ValueError("入库index仍是Git LFS指针；请先执行git lfs pull")
    index = json.loads(index_bytes)
    contract_path = _sfx_contract_path(repo)
    contract = json.loads(contract_path.read_text(encoding="utf-8"))
    if index.get("schema") != "newkoukai2-sfx/v1":
        raise ValueError("入库音效index Schema无效")
    tracks = index.get("tracks", [])
    if (
        len(tracks) != 8
        or any(type(row.get("id")) is not int for row in tracks)
        or sorted(row["id"] for row in tracks) != list(range(8))
    ):
        raise ValueError("入库音效编号必须完整且唯一覆盖0..7")
    specs = {row["id"]: row for row in contract["sfx"]}
    voice_ids = {row["ds_near"]: row["voice_id"] for row in contract["voices"]}
    sources = index.get("sources", {})
    if sources.get("sfx-contract") != sha(contract_path.read_bytes()) or any(
        sources.get(name) != contract["source"][name + "_sha256"]
        for name in ("MAIN.EXE", "FMDRV.COM")
    ):
        raise ValueError("入库音效来源或合同SHA不一致")
    blobs = {}
    for row in tracks:
        identifier = row["id"]
        name = f"sfx_{identifier}.ogg"
        if row.get("file") != "sfx/" + name:
            raise ValueError("入库音效路径必须匹配编号：" + name)
        spec = specs[identifier]
        for field, value in {
            "key": spec["key"],
            "voice_id": voice_ids[spec["voice"]],
            "pitch": int(spec["pitch"], 16),
            "script": spec["script"],
        }.items():
            if row.get(field) != value:
                raise ValueError("入库音效合同字段不一致：" + field)
        for field in ("pcm_sha256", "ogg_sha256", "event_sha256"):
            if not isinstance(row.get(field), str) or not re.fullmatch(
                "[0-9a-f]{64}", row[field]
            ):
                raise ValueError("入库音效SHA无效：" + field)
        frames = row.get("frames")
        if type(frames) is not int or frames <= 0:
            raise ValueError("入库音效帧数无效：" + name)
        start, end = row.get("loop_start_frame"), row.get("loop_end_frame")
        if identifier == 4:
            if (
                row.get("loop_available") is not True
                or type(start) is not int
                or type(end) is not int
                or not 0 <= start < end <= frames
            ):
                raise ValueError("入库暴风雨循环帧范围无效")
            bounds = row.get("loop_boundary_states", [])
            if (
                len(bounds) != 2
                or [bound[0] for bound in bounds] != [start, end]
                or bounds[0][1] != bounds[1][1]
                or bounds[0][1] != row.get("loop_register_state")
            ):
                raise ValueError("入库暴风雨循环寄存器快照不一致")
        elif (
            start is not None
            or end is not None
            or row.get("loop_available") is not False
        ):
            raise ValueError("入库单次音效不能含循环：" + name)
        path = folder / name
        if path.resolve() != path:
            raise ValueError("入库音效路径禁止链接：" + name)
        if not path.is_file():
            raise ValueError("缺少入库音效：" + name)
        raw = path.read_bytes()
        if raw.startswith(b"version https://git-lfs.github.com/spec/"):
            raise ValueError("入库音效仍是Git LFS指针；请先执行git lfs pull：" + name)
        if sha(raw) != row["ogg_sha256"]:
            raise ValueError("入库音效OGG SHA不一致：" + name)
        _validate_ogg(raw, frames, name)
        blobs[identifier] = raw
    return index, index_bytes, blobs


def build_sfx(
    project: Path,
    original: Path | None,
    research: Path | None,
    verify: bool,
    repo: Path,
) -> dict:
    """无原件校验复制入库资产；原件齐全时重合成核对，运行时始终用入库原字节。"""
    if original is not None and not original.is_dir():
        raise ValueError("原件目录不存在或不是目录：" + str(original))
    present = [
        original is not None and (original / name).exists()
        for name in ("MAIN.EXE", "FMDRV.COM")
    ]
    if any(present) and not all(present):
        raise ValueError(
            "效果音原件不完整：MAIN.EXE与FMDRV.COM必须同时提供；不得回退入库复制"
        )
    stored_index = repo.resolve() / "content/audio/sfx/index.json"
    if not stored_index.is_file():
        if not all(present):
            raise ValueError(
                "开源仓库不含原版FM音效成品，请通过 --original 提供含 MAIN.EXE 与 FMDRV.COM 的目录以在本地合成"
            )
        protected = tuple(p for p in (original, research) if p is not None)
        if not os.environ.get("MUSIC_TOOL", "").strip():
            empty = {
                "schema": "newkoukai2-sfx/v1",
                "verified": verify,
                "build_mode": "skipped_no_music_tool",
                "counts": {"sfx": 0, "voices_validated": 0},
                "tracks": [],
                "exceptions": [],
                "errors": [],
                "sources": {},
                "verification": "未设置 MUSIC_TOOL，跳过原版 FM 音效离线合成；编译 tools/build_music_tool.py 后设置 MUSIC_TOOL 重跑 --only sfx 即可补全",
            }
            destination(project, "data/sfx/.gdignore", protected).write_bytes(b"")
            destination(project, "data/sfx/index.json", protected).write_bytes(
                json_bytes(empty)
            )
            return empty
        existing_index = project.resolve() / "data/sfx/index.json"
        if existing_index.is_file():
            existing_meta = json.loads(existing_index.read_text(encoding="utf-8"))
            if existing_meta.get("build_mode") == "skipped_no_music_tool":
                existing_index.unlink()
                existing_gdignore = project.resolve() / "data/sfx/.gdignore"
                if existing_gdignore.is_file():
                    existing_gdignore.unlink()
        rendered = _synthesize_sfx(project, original, research, verify, repo)
        for row in rendered["tracks"]:
            stem = f"sfx_{row['id']}"
            raw = (project.resolve() / f"build/sfx/{stem}.rendered.ogg").read_bytes()
            _validate_ogg(raw, row["frames"], stem + ".ogg")
            destination(project, "data/" + row["file"], protected).write_bytes(raw)
        destination(project, "data/sfx/.gdignore", protected).write_bytes(b"")
        destination(project, "data/sfx/index.json", protected).write_bytes(
            json_bytes(rendered)
        )
        rendered["build_mode"] = "synthesized_local"
        return rendered
    if all(present) and research is None:
        raise ValueError("原件齐全时必须提供research以重新合成核对")
    index, index_bytes, blobs = _read_stored_pack(repo)
    differences = []
    rendered = None
    if all(present):
        rendered = _synthesize_sfx(project, original, research, verify, repo)
        expected = {row["id"]: row for row in index["tracks"]}
        if len(rendered["tracks"]) != 8 or {
            row["id"] for row in rendered["tracks"]
        } != set(expected):
            raise ValueError("重新合成音效编号不完整")
        for row in rendered["tracks"]:
            stored = expected[row["id"]]
            fields = {
                "id",
                "key",
                "voice_id",
                "pitch",
                "script",
                "file",
                "pcm_sha256",
                "event_sha256",
                "frames",
            } | {key for key in stored.keys() | row.keys() if key.startswith("loop_")}
            for field in sorted(fields):
                # JSON归一化元组、寄存器整数字典键，与入库JSON的表示保持一致。
                if json.loads(json.dumps(row.get(field))) != stored.get(field):
                    raise ValueError(
                        f"重新合成音效{row['id']}与入库index不一致：{field}"
                    )
            if row["ogg_sha256"] != stored["ogg_sha256"]:
                differences.append(row["id"])
    protected = tuple(
        path
        for path in (original, research, repo / "content/audio/sfx")
        if path is not None
    )
    # 所有SHA与重合成对照通过后才发布运行时文件；两条路径的输出完全相同。
    for row in index["tracks"]:
        destination(project, "data/" + row["file"], protected).write_bytes(
            blobs[row["id"]]
        )
    destination(project, "data/sfx/.gdignore", protected).write_bytes(b"")
    destination(project, "data/sfx/index.json", protected).write_bytes(index_bytes)
    report = dict(index)
    report["verified"] = verify
    report["build_mode"] = (
        "resynthesized_checked" if rendered is not None else "stored_copy"
    )
    report["counts"] = {"sfx": 8, "voices_validated": 9 if rendered is not None else 0}
    report["verification_details"] = {
        "stored_ogg_sha_checked": True,
        "stored_ogg_pages_crc_and_frames_checked": True,
        "repeat_synthesis_performed": bool(rendered is not None and verify),
        "resynthesis_metadata_checked": rendered is not None,
        "runtime_ogg_source": "stored_asset",
        "different_encoded_ogg_ids": differences,
        "source_validation": rendered.get("sources", {}) if rendered else {},
        "current_tool": rendered.get("tool") if rendered else None,
        "note": "重合成核对PCM、寄存器事件、帧数与循环后采用入库OGG字节，编码差异不进入运行时产物"
        if rendered
        else "仅校验入库SHA、OGG页CRC/格式/帧数并复制；本次未读取原件、研究或执行重复合成",
    }
    report["verification"] = report["verification_details"]["note"]
    # sources参与content_version，必须沿用入库来源；本机重合成证据单独登记。
    return report
