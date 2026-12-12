"""试听样编曲引擎：原旋律/低音音符不改，新增和声铺底、对位、配器、表情与结构。

用法：arrange.py <work> <track> <style> <out_dir>
产出：每个乐器分轨一个 .mid（480 ppq），以及 plan.json（供 mix.py 使用）。
"""

import json
import random
import sys
from pathlib import Path

import mido

SRC_PPQ, PPQ = 48, 480
K = PPQ // SRC_PPQ
NAMES = "C C# D D# E F F# G G# A A# B".split()
QUALITIES = {
    "": (0, 4, 7),
    "m": (0, 3, 7),
    "7": (0, 4, 7, 10),
    "maj7": (0, 4, 7, 11),
    "m7": (0, 3, 7, 10),
    "m7b5": (0, 3, 6, 10),
    "sus4": (0, 5, 7),
    "dim": (0, 3, 6),
    "add9": (0, 4, 7, 2),
}

# ---------- 分析 ----------


def detect_chords(notes, start, length, window, bass_voice, skip):
    chords = []
    for a in range(start, start + length, window):
        b = a + window
        weight = [0.0] * 12
        bass_pc = None
        for v, s, e, n, *_ in notes:
            if v in skip:
                continue
            ov = min(e, b) - max(s, a)
            if ov <= 0:
                continue
            weight[n % 12] += (
                ov * (2 if v == bass_voice else 1) * (0.7 if v == 0 else 1)
            )
            if v == bass_voice and s <= a + window // 4 < e:
                bass_pc = n % 12
        best = None
        for root in range(12):
            for q, iv in QUALITIES.items():
                tones = {(root + i) % 12 for i in iv}
                score = sum(weight[p] for p in tones) - 1.2 * sum(
                    weight[p] for p in range(12) if p not in tones
                )
                score -= 8 * len(iv)  # 简单和弦优先
                # 和弦里写了却没出现的音（五音除外）会和原曲打架，扣分
                score -= 30 * sum(
                    1 for i in iv if i != 7 and weight[(root + i) % 12] == 0
                )
                if bass_pc is not None:
                    score += (
                        90 if bass_pc == root else (10 if bass_pc in tones else -60)
                    )
                if best is None or score > best[0]:
                    best = (score, root, q)
        _, root, q = best
        chords.append(
            {
                "tick": a,
                "len": window,
                "root": root,
                "q": q,
                "bass": bass_pc if bass_pc is not None else root,
                "name": NAMES[root] + q,
            }
        )
    return chords


def voicing(ch, low=55, high=74, prev=None):
    """三到四音密集排列，尽量贴近上一和弦（共同音保持、就近进行）。"""
    pcs = [(ch["root"] + i) % 12 for i in QUALITIES[ch["q"]]]
    cands = []
    for base in range(low, high - 6):
        notes = []
        for pc in pcs:
            n = base + ((pc - base) % 12)
            notes.append(n)
        notes = sorted(set(notes))
        if notes[-1] <= high:
            cands.append(notes)
    if prev:
        cands.sort(key=lambda c: sum(min(abs(x - y) for y in prev) for x in c))
    else:
        mid = (low + high) / 2
        cands.sort(key=lambda c: abs(sum(c) / len(c) - mid))
    return cands[0]


# ---------- 输出 ----------


class Part:
    def __init__(self, name, program, bank=0, channel=0):
        self.name, self.program, self.bank, self.channel = name, program, bank, channel
        self.events = []  # (tick, order, msg)

    def note(self, t, dur, n, vel, jitter=0):
        if dur <= 0 or not 0 <= n <= 127:
            return
        t = max(0, int(t + random.uniform(-jitter, jitter)))
        vel = max(1, min(127, int(vel)))
        self.events.append((t, 1, mido.Message("note_on", note=n, velocity=vel)))
        self.events.append(
            (t + int(dur), 0, mido.Message("note_off", note=n, velocity=0))
        )

    def cc(self, t, num, val):
        self.events.append(
            (
                max(0, int(t)),
                -1,
                mido.Message(
                    "control_change", control=num, value=max(0, min(127, int(val)))
                ),
            )
        )

    def swell(self, t, dur, lo, hi, steps=12, shape="arch"):
        for i in range(steps + 1):
            x = i / steps
            y = (
                (1 - abs(2 * x - 1))
                if shape == "arch"
                else (x if shape == "up" else 1 - x)
            )
            self.cc(t + dur * x, 11, lo + (hi - lo) * y)

    def save(self, path, tempos):
        mid = mido.MidiFile(ticks_per_beat=PPQ)
        tr = mido.MidiTrack()
        mid.tracks.append(tr)
        head = [(t, -3, m) for t, m in tempos]
        head.append((0, -2, mido.Message("control_change", control=0, value=self.bank)))
        head.append((0, -2, mido.Message("program_change", program=self.program)))
        head.append((0, -2, mido.Message("control_change", control=7, value=100)))
        head.append((0, -2, mido.Message("control_change", control=11, value=110)))
        last = 0
        for t, _, m in sorted(head + self.events, key=lambda x: (x[0], x[1])):
            if not m.is_meta:
                m = m.copy(channel=self.channel)
            tr.append(m.copy(time=t - last))
            last = t
        tr.append(mido.MetaMessage("end_of_track", time=PPQ * 8))
        mid.save(path)


# ---------- 编曲 ----------


def arrange(info, cfg, style):
    random.seed(cfg.get("seed", 5))
    notes = [r for r in info["notes"]]
    mel_v, bass_v, inner_v = cfg["melody"], cfg["bass"], cfg["inner"]
    loop_start, end = cfg["loop_start"], info["ticks"]
    body = end - loop_start
    window = cfg["window"]
    chords = detect_chords(
        notes, loop_start, body, window, bass_v, set(cfg.get("skip", []))
    )
    bar = cfg["bar"]
    tonic = chords[0]

    # 结构：[律动前奏] + 拾音 + 第一遍(轻) + 第二遍(满) + 尾声
    # 律动前奏 = 主体开头 intro_bars 小节的伴奏（无旋律），拾音叠在前奏末尾进入
    mode = cfg.get("intro", "vamp")
    intro = cfg["intro_bars"] * bar if mode == "vamp" else 0
    p1 = intro - loop_start if mode == "vamp" else 0
    sections = [("pass1", p1, 0, loop_start + body)]  # 含拾音
    if mode == "vamp":
        sections.insert(0, ("vamp", 0, loop_start, loop_start + intro))
    p2 = p1 + loop_start + body
    sections.append(("pass2", p2, loop_start, end))
    outro_at = p2 + body
    total = outro_at + 2 * bar

    parts = {}

    def P(key, name, prog, bank=0, ch=0):
        if key not in parts:
            parts[key] = Part(name, prog, bank, ch)
        return parts[key]

    def place(sec_off, src_from):
        return lambda t: (sec_off + (t - src_from)) * K

    def melody_vel(n, idx, lo=70, hi=105):
        return lo + (hi - lo) * min(1, max(0, (n - 60) / 28)) + random.uniform(-6, 6)

    mel = sorted([r for r in notes if r[0] == mel_v], key=lambda r: r[1])
    bass = sorted([r for r in notes if r[0] == bass_v], key=lambda r: r[1])
    inner = sorted([r for r in notes if r[0] in inner_v], key=lambda r: r[1])

    def iter_sec(rows, src_from, src_to):
        for r in rows:
            if src_from <= r[1] < src_to:
                yield r

    S = style
    pad = P("pad", *S["pad"])

    for sec, off, a, b in sections:
        full = sec == "pass2"
        at = place(off, a)
        # 旋律（律动前奏不带旋律）
        lead = P(
            "lead1" if not full else "lead2",
            *(S["lead_light"] if not full else S["lead_full"]),
        )
        for _, s, e, n, *_ in iter_sec(mel, a, b) if sec != "vamp" else ():
            dur = (e - s) * K + (25 if S.get("legato") else -10)
            lead.note(at(s), dur, n, melody_vel(n, s) + (8 if full else 0), 6)
            if full and "lead_double" in S:
                dbl = P("lead_dbl", *S["lead_double"])
                dbl.note(at(s), dur, n - 12, melody_vel(n, s) - 10, 6)
        if full:
            lead.swell(at(a), (b - a) * K, 85, 120, steps=40)
        # 低音
        bs = P("bass", *S["bass"])
        for _, s, e, n, *_ in iter_sec(bass, a, b):
            nn = n + S.get("bass_shift", 0)
            bs.note(at(s), (e - s) * K - 20, nn, 92 if full else 78, 4)
            if full and "bass_oct" in S:
                P("bass_oct", *S["bass_oct"]).note(
                    at(s), (e - s) * K - 20, nn - 12, 80, 4
                )
        # 原版内声部（分解和弦）
        ip = P("inner", *(S["inner_light"] if not full else S["inner_full"]))
        for _, s, e, n, *_ in iter_sec(inner, a, b):
            ip.note(
                at(s),
                (e - s) * K,
                n,
                (62 if not full else 70) + random.uniform(-8, 8),
                10,
            )
        # 和声铺底（新增）
        prev = None
        for c in chords:
            if not a <= c["tick"] < b:
                continue
            vv = voicing(c, prev=prev)
            prev = vv
            t0 = at(c["tick"])
            for n in vv:
                pad.note(t0, c["len"] * K + 30, n, 55 if not full else 66)
            pad.swell(
                t0,
                c["len"] * K,
                70 if not full else 85,
                95 if not full else 115,
                steps=6,
            )
            if full and "pad2" in S:
                p2 = P("pad2", *S["pad2"])
                for n in vv:
                    p2.note(t0, c["len"] * K + 30, n + 12, 52)
            if full and "brass" in S and c["tick"] % bar == loop_start % bar:
                br = P("brass", *S["brass"])
                for n in (
                    c["bass"] + 48,
                    c["root"] + 55 if c["root"] + 55 < 67 else c["root"] + 43,
                ):
                    br.note(t0, bar * K - 40, n, 70)
                br.swell(t0, bar * K, 60, 100, steps=8)
            # 节奏型伴奏（吉他扫弦/钢琴分解）
            if "comp" in S and (full or S.get("comp_both")):
                cp = P("comp", *S["comp"])
                pattern = S["comp_pattern"]
                step = c["len"] // len(pattern)
                for i, kind in enumerate(pattern):
                    if kind == ".":
                        continue
                    tt = t0 + i * step * K
                    if kind == "s":  # 扫弦
                        for j, n in enumerate(sorted(vv + [vv[0] + 12])):
                            cp.note(
                                tt + j * 18,
                                step * K * 2,
                                n - 12 + 12 * (j > 1),
                                70 - j * 3,
                                3,
                            )
                    else:
                        idx = int(kind)
                        cp.note(tt, step * K * 2, sorted(vv + [vv[0] + 12])[idx], 60, 5)
        # 打击乐
        if "drums" in S:
            dr = P("drums", "drums", 0, 0, 9)
            pat = S["drums"]["full" if full else "light"]
            beat = bar // 4
            for bt in range((b - max(a, loop_start)) // beat):
                t0 = at(max(a, loop_start) + bt * beat)
                for n, hits in pat.items():
                    for h, vel in hits.get(bt % 4, []):
                        dr.note(
                            t0 + h * beat * K, 100, n, vel + random.uniform(-6, 6), 4
                        )
        if "timpani" in S and full:
            tp = P("timpani", "timpani", 47, 0, 3)
            for c in chords:
                if a <= c["tick"] < b and c["tick"] % (bar * 4) == loop_start % (
                    bar * 4
                ):
                    tp.note(
                        at(c["tick"]),
                        PPQ,
                        c["bass"] + 36 if c["bass"] + 36 >= 40 else c["bass"] + 48,
                        90,
                    )
        # 段落衔接：第一遍末尾渐强
        if sec == "pass1":
            sw = P("swell", *S["transition"])
            tt = at(b) - bar * K
            for n in voicing(chords[-1]):
                sw.note(tt, bar * K, n + 12, 70)
            sw.swell(tt, bar * K, 20, 120, shape="up")

    # --- 尾声：回到主和弦，延长 ---
    t0 = outro_at * K
    vv = voicing(tonic)
    for n in vv + [vv[0] + 12]:
        pad.note(t0, 2 * bar * K, n, 70)
    pad.swell(t0, 2 * bar * K, 110, 0, shape="down")
    P("bass", *S["bass"]).note(
        t0, 2 * bar * K, tonic["root"] + 36 + S.get("bass_shift", 0), 85
    )
    fin = P("lead2", *S["lead_full"])
    fin.note(t0, 2 * bar * K, vv[-1] + 12, 85)
    fin.swell(t0, 2 * bar * K, 110, 0, shape="down")
    if "intro_arp" in S:
        arp = P("arp", *S["intro_arp"])
        pat = sorted(vv + [vv[0] + 12, vv[1] + 12, vv[2] + 12])
        for i, n in enumerate(pat):
            arp.note(t0 + i * 60, 2 * bar * K, n, 60)
    if "timpani" in S:
        P("timpani", "timpani", 47, 0, 3).note(t0, PPQ * 2, tonic["root"] + 36, 80)

    # 速度：沿用原版，尾声渐慢
    bpm = info["bpm"][-1]
    tempos = [(0, mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(bpm)))]
    for i in range(8):
        tempos.append(
            (
                (outro_at - bar) * K + i * bar * K // 8,
                mido.MetaMessage(
                    "set_tempo", tempo=mido.bpm2tempo(bpm * (1 - 0.04 * (i + 1)))
                ),
            )
        )
    return parts, tempos, chords, total


STYLES = {
    # (name, program, bank, channel)
    "orchestral": {
        "pad": ("strings_pad", 49, 0, 1),
        "pad2": ("choir", 52, 0, 6),
        "intro_arp": ("harp", 46, 0, 2),
        "lead_light": ("flute", 73, 0, 0),
        "lead_full": ("violins", 48, 0, 0),
        "lead_double": ("horn", 60, 0, 5),
        "legato": True,
        "bass": ("cello", 42, 0, 4),
        "bass_oct": ("contrabass", 43, 0, 7),
        "inner_light": ("harp_inner", 46, 0, 2),
        "inner_full": ("pizz", 45, 0, 8),
        "brass": ("brass", 61, 0, 10),
        "timpani": True,
        "transition": ("trans", 48, 0, 11),
    },
    "modern": {
        "pad": ("warm_pad", 89, 0, 1),
        "pad2": ("strings", 49, 0, 6),
        "intro_arp": ("celesta", 8, 0, 2),
        "lead_light": ("piano_lead", 0, 0, 0),
        "lead_full": ("bell_lead", 11, 0, 5),
        "lead_double": ("piano_dbl", 0, 0, 0),
        "bass": ("fingered_bass", 33, 0, 4),
        "bass_shift": 0,
        "inner_light": ("epiano", 4, 0, 3),
        "inner_full": ("epiano", 4, 0, 3),
        "comp": ("guitar", 25, 0, 7),
        "comp_pattern": "s.ss",
        "comp_both": False,
        "transition": ("trans", 50, 0, 11),
        "drums": {
            "light": {
                42: {
                    0: [(0, 50), (0.5, 35)],
                    1: [(0, 45), (0.5, 35)],
                    2: [(0, 50), (0.5, 35)],
                    3: [(0, 45), (0.5, 35)],
                },
                36: {0: [(0, 70)]},
                37: {2: [(0, 55)]},
            },
            "full": {
                42: {i: [(0, 60), (0.5, 40)] for i in range(4)},
                36: {0: [(0, 95)], 2: [(0.5, 75)]},
                38: {1: [(0, 85)], 3: [(0, 85)]},
                82: {i: [(0.25, 30), (0.75, 30)] for i in range(4)},
            },
        },
    },
}

TRACK_CFG = {
    5: {
        "melody": 0,
        "bass": 1,
        "inner": [2],
        "skip": [3],
        "loop_start": 35,
        "window": 96,
        "bar": 192,
        "intro_bars": 2,
        "intro": "none",
    },
}


def main():
    work, track, style, out = (
        Path(sys.argv[1]),
        int(sys.argv[2]),
        sys.argv[3],
        Path(sys.argv[4]),
    )
    cfg = dict(TRACK_CFG[track])
    if len(sys.argv) > 5:
        cfg["intro"] = sys.argv[5]
    out.mkdir(parents=True, exist_ok=True)
    info = json.loads((work / f"midi/track_{track:02d}.json").read_text())
    parts, tempos, chords, total = arrange(info, cfg, STYLES[style])
    for key, p in parts.items():
        p.save(out / f"{key}.mid", tempos)
    (out / "plan.json").write_text(
        json.dumps(
            {
                "parts": {
                    k: {
                        "name": p.name,
                        "program": p.program,
                        "notes": sum(1 for e in p.events if e[1] == 1),
                    }
                    for k, p in parts.items()
                },
                "chords": [c["name"] for c in chords],
            },
            ensure_ascii=False,
            indent=1,
        )
    )
    print(" ".join(c["name"] for c in chords))
    print({k: sum(1 for e in p.events if e[1] == 1) for k, p in parts.items()})


if __name__ == "__main__":
    main()
