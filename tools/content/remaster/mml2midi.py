"""原版 D2.MML → 音符级 MIDI（每声部一轨）与循环点提取。

复用 tools.content.music_render.Sequencer，只挂钩记录音符与标记，不改原规则。
"""

import json
import sys
from pathlib import Path

from tools.content.music_render import Sequencer

PIT = 1193182
PPQ = 48  # MML 默认长度 48 = 四分音符


class Recorder(Sequencer):
    def __init__(self, *args, **kwargs):
        self.tick = 0
        self.notes = []  # [voice, start_tick, end_tick, midi, velocity, instrument_offset]
        self.open = {}
        self.tempos = []
        self.inst_offset = {}
        super().__init__(*args, **kwargs)

    def _close(self, voice):
        row = self.open.pop(voice.channel, None)
        if row is not None:
            row[2] = self.tick
            if row[2] > row[1]:
                self.notes.append(row)

    def key(self, voice, on):
        if not on:
            self._close(voice)
        super().key(voice, on)

    def instrument(self, voice, offset):
        self._close(voice)
        self.inst_offset[voice.channel] = offset
        super().instrument(voice, offset)

    def note(self, voice, pitch):
        before_on, before_note = voice.key_on, voice.last_note
        super().note(voice, pitch)
        if (
            voice.key_on
            and voice.last_note != 255
            and (
                not before_on
                or voice.last_note != before_note
                or voice.channel not in self.open
            )
        ):
            self._close(voice)
            mult = voice.instrument[1] & 15
            shift = {
                0: -12,
                1: 0,
                2: 12,
                3: 19,
                4: 24,
                5: 28,
                6: 31,
                7: 34,
                8: 36,
            }.get(mult, 0)
            midi = voice.last_note + 12 + shift
            vel = max(20, 127 - min(127, voice.volume))
            self.open[voice.channel] = [
                voice.channel,
                self.tick,
                None,
                midi,
                vel,
                self.inst_offset.get(voice.channel),
            ]

    def next_note(self, voice):
        before = len(self.markers)
        super().next_note(voice)
        for marker in self.markers[before:]:
            marker["tick"] = self.tick

    def sequence_tick(self):
        self.tick += 1
        if not self.tempos or self.tempos[-1][1] != self.tempo:
            self.tempos.append((self.tick, self.tempo))
        super().sequence_tick()


def extract_loop(markers: list[dict], total_ticks: int, end_frame: int) -> dict:
    """从 MML 标记提取循环起止 tick 与帧，无需依赖外部静态表。"""
    starts: list[int | None] = []
    start_frames: list[int] = []
    end_ticks: list[int] = []
    end_frames: list[int] = []
    for voice in range(4):
        ends = [
            m for m in markers if m["slot"] == voice and m["kind"] == "conditional_end"
        ]
        if not ends:
            continue
        end = ends[0]
        restarts = [
            m
            for m in markers
            if m["slot"] == voice
            and m["kind"] == "restart"
            and m["source_offset"] + 1 == end["restart_offset"]
        ]
        if restarts:
            first = min(restarts, key=lambda item: item["tick"])
            starts.append(first["tick"])
            start_frames.append(first["frame"])
        else:
            starts.append(None)
            start_frames.append(0)
        end_ticks.append(end["tick"])
        end_frames.append(end["frame"])
    if len(set(starts)) == 1 and len(set(end_ticks)) == 1 and starts:
        return {
            "loop_available": True,
            "start_frame": start_frames[0],
            "end_frame": end_frames[0],
            "start_tick": starts[0],
            "end_tick": end_ticks[0],
            "ticks": total_ticks,
        }
    return {
        "loop_available": True,
        "start_frame": 0,
        "end_frame": end_frame,
        "start_tick": None,
        "end_tick": total_ticks,
        "ticks": total_ticks,
    }


def export(source: bytes, tables: dict, number: int, out: Path) -> tuple[dict, dict]:
    import mido

    base = number * 10
    offsets = [
        int.from_bytes(source[base + i * 2 : base + i * 2 + 2], "little")
        for i in range(5)
    ]
    starts = [base + offset if offset else None for offset in offsets]
    rec = Recorder(source, starts, tables, PIT)
    result = rec.run()
    for ch in list(rec.open):
        rec._close(rec.voices[ch])
    mid = mido.MidiFile(ticks_per_beat=PPQ)
    meta = mido.MidiTrack()
    mid.tracks.append(meta)
    last = 0
    for tick, inc in rec.tempos:
        ticks_per_sec = PIT / 4096 * inc / 65536
        bpm = ticks_per_sec * 60 / PPQ
        meta.append(
            mido.MetaMessage(
                "set_tempo", tempo=mido.bpm2tempo(bpm), time=tick - 1 - last
            )
        )
        last = tick - 1
    for ch in range(4):
        track = mido.MidiTrack()
        mid.tracks.append(track)
        track.append(mido.MetaMessage("track_name", name=f"voice{ch}"))
        evs = []
        for voice, start, end, note, vel, _inst in rec.notes:
            if voice == ch:
                evs.append((start - 1, 1, note, vel))
                evs.append((end - 1, 0, note, 0))
        evs.sort()
        t0 = 0
        for tick, kind, note, vel in evs:
            clamped = max(0, min(127, note))
            msg = "note_on" if kind else "note_off"
            track.append(
                mido.Message(
                    msg, channel=ch, note=clamped, velocity=vel, time=tick - t0
                )
            )
            t0 = tick
    out.parent.mkdir(parents=True, exist_ok=True)
    mid.save(out)
    restart = [m for m in result["markers"] if m["kind"] == "restart"]
    info = {
        "track": number,
        "ticks": rec.tick,
        "seconds": result["end_frame"] / 48000,
        "bpm": [round(PIT / 4096 * inc / 65536 * 60 / PPQ, 2) for _, inc in rec.tempos],
        "notes_per_voice": [
            sum(1 for row in rec.notes if row[0] == ch) for ch in range(4)
        ],
        "pitch_range": [
            [
                min((row[3] for row in rec.notes if row[0] == ch), default=None),
                max((row[3] for row in rec.notes if row[0] == ch), default=None),
            ]
            for ch in range(4)
        ],
        "instruments": sorted({row[5] for row in rec.notes if row[5] is not None}),
        "restart_frames": [m["frame"] for m in restart],
        "restart_ticks": [m["tick"] for m in restart],
        "notes": rec.notes,
    }
    loop_meta = extract_loop(result["markers"], rec.tick, result["end_frame"])
    return info, loop_meta


def main() -> int:
    if len(sys.argv) < 3:
        raise SystemExit(
            "用法：python -m tools.content.remaster.mml2midi <D2.MML> <work_dir>"
        )
    source = Path(sys.argv[1]).read_bytes()
    work = Path(sys.argv[2])
    lut_path = Path(__file__).resolve().parents[1] / "specs/opl_lut.json"
    tables = json.loads(lut_path.read_text(encoding="utf-8"))["tables"]
    (work / "midi").mkdir(parents=True, exist_ok=True)
    loops = {}
    for number in range(22):
        info, loop_meta = export(
            source, tables, number, work / f"midi/track_{number:02d}.mid"
        )
        (work / f"midi/track_{number:02d}.json").write_text(
            json.dumps(info), encoding="utf-8"
        )
        loops[str(number)] = loop_meta
    (work / "loops.json").write_text(
        json.dumps(loops, ensure_ascii=False, indent=1) + "\n", encoding="utf-8"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
