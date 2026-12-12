"""通用编曲引擎（交响冒险方向）：原版旋律/低音/内声部音符不改，按场景配器并新增铺底、加厚、打击乐。

用法：arrange2.py <work> <track> <out_dir> [intro=auto|none|vamp]
产出：每个乐器一个 .mid（480 ppq）与 plan.json。
"""

import json
import random
import zlib
import statistics as st
import sys
from pathlib import Path

import mido

try:
    from .arrange import QUALITIES, NAMES, voicing  # noqa: E402
except ImportError:
    sys.path.insert(0, str(Path(__file__).parent))
    from arrange import QUALITIES, NAMES, voicing  # noqa: E402

SRC_PPQ, PPQ = 48, 480
K = PPQ // SRC_PPQ

# 场景：由项目代码选曲调用点 + 研究资料请求号→D2行 对照得出（航海组为推测）
SCENE = {
    0: "port",
    1: "sea",
    2: "sea",
    3: "sea",
    4: "sea",
    5: "sea",
    6: "sea",
    7: "port",
    8: "port",
    9: "port",
    10: "port",
    11: "jingle",
    12: "port",
    13: "battle",
    14: "after_battle",
    15: "palace",
    16: "gameover",
    17: "title",
    18: "story",
    19: "pub",
    20: "story",
    21: "story",
}
# 前奏：长时间循环的航海/港口给律动前奏（主体开头伴奏，不带旋律），其余立即进入
INTRO_WINDOWS = {}  # 2026-10-18 用户要求：全部去掉前奏（原为 {"sea": 4, "port": 2}）

# FM 打击乐音色 → GM 打击乐键位（研究资料音色偏移）
PERC = {220: 36, 374: 41, 264: 42, 330: 42, 528: 49, 308: 54}

# 配器：(程序号, bank, 演奏法, 八度, 力度增量)；演奏法 legato/normal/stacc
I = lambda prog, bank=0, art="normal", octv=0, dv=0: (prog, bank, art, octv, dv)  # noqa: E731, E741
FLUTE, OBOE, CLAR, RECORDER = I(73), I(68), I(71), I(74)
VIOLINS, STR_SLOW, TREM = I(48, 0, "legato"), I(49, 17, "legato"), I(44)
HORN, TRUMPET, BRASS = I(60, 17, "legato"), I(56, 17, "legato"), I(61, 17, "legato")
HARP, PIZZ, CELLI_PIZZ = I(46), I(45, 0, "stacc"), I(45, 40, "stacc")
CELLO, CBASS, CHOIR = I(42, 0, "legato"), I(43, 0, "legato"), I(52, 17, "legato")

PALETTE = {
    "sea": {
        "light": {
            "melody": [FLUTE],
            "inner": [HARP],
            "bass": [CELLO],
            "pad": [STR_SLOW],
        },
        "full": {
            "melody": [VIOLINS, I(60, 17, "legato", -1, -12)],
            "inner": [PIZZ],
            "bass": [CELLO, I(43, 0, "legato", -1, -10)],
            "pad": [STR_SLOW, I(52, 17, "legato", 1, -14)],
            "brass": [BRASS],
            "timpani": True,
        },
    },
    "port": {
        "light": {
            "melody": [CLAR],
            "inner": [PIZZ],
            "bass": [CELLI_PIZZ],
            "pad": [STR_SLOW],
        },
        "full": {
            "melody": [VIOLINS, I(73, 0, "normal", 1, -14)],
            "inner": [HARP, PIZZ],
            "bass": [CELLO, I(43, 0, "legato", -1, -10)],
            "pad": [STR_SLOW, I(60, 17, "legato", 0, -18)],
        },
    },
    "battle": {
        "light": {
            "melody": [HORN, I(56, 17, "legato", 0, -10)],
            "inner": [I(48, 0, "stacc")],
            "bass": [I(42, 0, "stacc"), I(43, 0, "stacc", -1, -6)],
            "pad": [TREM],
            "perc": True,
            "timpani": True,
        },
        "full": {
            "melody": [TRUMPET, VIOLINS, I(60, 17, "legato", -1, -8)],
            "inner": [BRASS, I(48, 0, "stacc")],
            "bass": [
                I(42, 0, "stacc"),
                I(43, 0, "stacc", -1, -4),
                I(58, 17, "stacc", -1, -12),
            ],
            "pad": [TREM],
            "brass": [BRASS],
            "perc": True,
            "timpani": True,
        },
    },
    "palace": {
        "light": {
            "melody": [HORN],
            "inner": [HARP],
            "bass": [CELLO],
            "pad": [STR_SLOW],
        },
        "full": {
            "melody": [TRUMPET, VIOLINS],
            "inner": [I(48, 0, "normal")],
            "bass": [CELLO, CBASS],
            "pad": [STR_SLOW],
            "brass": [BRASS],
            "timpani": True,
        },
    },
    "pub": {
        "light": {
            "melody": [RECORDER],
            "inner": [I(24)],
            "bass": [I(32)],
            "pad": [],
            "perc": True,
        },
        "full": {
            "melody": [I(40), I(73, 0, "normal", 1, -16)],
            "inner": [I(24), PIZZ],
            "bass": [I(32)],
            "pad": [I(21, 0, "legato", 0, -20)],
            "perc": True,
        },
    },
    "jingle": {  # 号角式：小号+圆号低八度+钟琴高八度，铜管和声，弦乐快弓，结尾军鼓滚奏+镲+定音鼓
        "full": {
            "melody": [
                I(56, 17, "normal", 0, 6),
                I(60, 17, "normal", -1, -4),
                I(9, 0, "normal", 1, -18),
            ],
            "inner": [I(61, 17, "normal")],
            "bass": [I(58, 17, "normal", 0, -4), CBASS],
            "pad": [],
            "timpani": True,
            "fanfare": True,
        },  # 原版四声部已写全和声，不加铺底
    },
    "melancholy": {  # 淡淡忧伤：钢琴→大提琴低八度主奏，弦乐弱奏铺底，不用铜管/定音鼓/合唱
        "light": {
            "melody": [I(0, 0, "normal", 0, -6)],
            "inner": [I(0, 0, "normal", 0, -18)],
            "bass": [I(42, 0, "legato", 0, -14)],
            "pad": [I(49, 17, "legato", 0, -14)],
        },
        "full": {
            "melody": [I(42, 0, "legato", -1, 2), I(0, 0, "normal", 0, -20)],
            "inner": [I(0, 0, "normal", 0, -16)],
            "bass": [I(43, 0, "legato", 0, -12)],
            "pad": [I(49, 17, "legato", 0, -10)],
        },
    },
}

PALETTE["farewell"] = {
    # 离别：大提琴独奏原音区主奏，竖琴弹原版内声部，低音提琴托底，弦乐弱奏铺底
    "light": {
        "melody": [I(42, 0, "legato", 0, 2)],
        "inner": [I(46, 0, "normal", 0, -4)],
        "bass": [I(43, 0, "legato", 0, -12)],
        "pad": [I(49, 17, "legato", 0, -12)],
    },
    # 启程：升一个全音，小提琴高八度主奏、圆号原音区呼应，竖琴+弦乐，合唱轻衬，定音鼓轻滚
    "full": {
        "melody": [I(48, 0, "legato", 1, 0), I(60, 17, "legato", 0, -10)],
        "inner": [I(46, 0, "normal", 0, -2), I(48, 0, "normal", 0, -14)],
        "bass": [CELLO, I(43, 0, "legato", -1, -10)],
        "pad": [STR_SLOW, I(52, 17, "legato", 1, -18)],
        "timpani": True,
    },
}

# 剧情配乐：从原版曲目取材另行编排（提示键 → 配置）
CUES = {
    # RC-313：若昂篇开场“离别与启程”，以王宫曲 track_15 为主题；启程段升全音
    "story_joao_opening": {
        "source": 15,
        "scene": "story",
        "palette": "farewell",
        "tempo": 0.72,
        "transpose": {"full": 2},
        "high_shelf": -2,
    },
}

# 地域城市配器（2026-11-21）：民族乐器主奏，弦乐铺底与交响版一致；不用铜管与定音鼓
KOTO, SHAKU, FIDDLE = I(107), I(77, 0, "legato"), I(110, 0, "legato")
MARIMBA, KALIMBA, PANFLUTE, NYLON = I(12), I(108), I(75, 0, "legato"), I(24)
PALETTE["city_china"] = {
    "light": {
        "melody": [FLUTE],
        "inner": [KOTO],
        "bass": [I(42, 0, "legato", 0, -8)],
        "pad": [I(49, 17, "legato", 0, -10)],
    },
    "full": {
        "melody": [FIDDLE, I(73, 0, "normal", 1, -14)],
        "inner": [KOTO, I(46, 0, "normal", 0, -10)],
        "bass": [CELLO, I(43, 0, "legato", -1, -10)],
        "pad": [STR_SLOW, I(52, 17, "legato", 1, -20)],
    },
}
PALETTE["city_japan"] = {
    "light": {
        "melody": [SHAKU],
        "inner": [KOTO],
        "bass": [I(42, 0, "legato", 0, -18)],
        "pad": [I(49, 17, "legato", 0, -14)],
    },
    "full": {
        "melody": [SHAKU, I(48, 0, "legato", -1, -12)],
        "inner": [KOTO, I(46, 0, "normal", 0, -12)],
        "bass": [I(42, 0, "legato", 0, -10), I(43, 0, "legato", -1, -16)],
        "pad": [STR_SLOW, I(52, 17, "legato", 0, -20)],
    },
}
PALETTE["city_africa"] = {  # 马林巴衰减快，铺底要让开
    "light": {
        "melody": [I(12, 0, "normal", 0, 6)],
        "inner": [KALIMBA],
        "bass": [CELLI_PIZZ],
        "pad": [I(49, 17, "legato", 0, -22)],
    },
    "full": {
        "melody": [I(12, 0, "normal", 0, 6), I(73, 0, "normal", 1, -12)],
        "inner": [KALIMBA, I(45, 0, "stacc", 0, -8)],
        "bass": [CELLI_PIZZ, I(43, 0, "stacc", -1, -8)],
        "pad": [I(49, 17, "legato", 0, -16)],
    },
}
PALETTE["city_americas"] = {
    "light": {
        "melody": [PANFLUTE],
        "inner": [NYLON],
        "bass": [CELLI_PIZZ],
        "pad": [I(49, 17, "legato", 0, -12)],
    },
    "full": {
        "melody": [PANFLUTE, I(48, 0, "legato", -1, -12)],
        "inner": [NYLON, I(46, 0, "normal", 0, -10)],
        "bass": [CELLI_PIZZ, I(43, 0, "stacc", -1, -8)],
        "pad": [STR_SLOW],
    },
}

PALETTE[
    "city_india"
] = {  # 西塔琴主奏，桑图尔（扬琴音色）分解，大提琴长音如坦布拉持续音
    "light": {
        "melody": [I(104)],
        "inner": [I(15, 0, "normal", 0, -4)],
        "bass": [I(42, 0, "legato", 0, -16)],
        "pad": [I(49, 17, "legato", 0, -16)],
    },
    "full": {
        "melody": [I(104), I(73, 0, "legato", 0, -10)],
        "inner": [I(15), I(46, 0, "normal", 0, -12)],
        "bass": [I(42, 0, "legato", 0, -10), I(43, 0, "legato", -1, -16)],
        "pad": [I(49, 17, "legato", 0, -10)],
    },
}
PALETTE["city_mideast"] = {  # 长笛似奈伊笛，扬琴似卡农琴，尼龙吉他似乌德琴
    "light": {
        "melody": [I(73, 0, "legato")],
        "inner": [NYLON],
        "bass": [CELLI_PIZZ],
        "pad": [I(49, 17, "legato", 0, -14)],
    },
    "full": {
        "melody": [
            I(15, 0, "normal", 0, 4),
            I(73, 0, "legato", 0, -6),
            I(68, 0, "legato", -1, -14),
        ],
        "inner": [NYLON, I(45, 0, "stacc", 0, -8)],
        "bass": [CELLI_PIZZ, I(43, 0, "stacc", -1, -8)],
        "pad": [STR_SLOW],
    },
}

PALETTE[
    "city_seasia"
] = {  # 甘美兰近似：颤音琴（萨龙）、钢片琴与钟琴高八度（波囊交错），马林巴加厚
    "light": {
        "melody": [I(11)],
        "inner": [I(8, 0, "normal", 1, -10)],
        "bass": [I(42, 0, "legato", 0, -18)],
        "pad": [I(49, 17, "legato", 0, -18)],
    },
    "full": {
        "melody": [I(11), I(12, 0, "normal", 0, -6)],
        "inner": [I(8, 0, "normal", 1, -8), I(9, 0, "normal", 1, -16)],
        "bass": [I(42, 0, "legato", 0, -12), I(43, 0, "legato", -1, -16)],
        "pad": [I(49, 17, "legato", 0, -14)],
    },
}

# 原创曲目（2026-11-21 起）：乐谱由 compose.py 生成（work/midi/orig_*.json），和弦随谱给出
ORIGINALS = {
    "orig_sea_tailwind": {
        "scene": "sea",
        "roles": {"melody": 0, "bass": 1, "inner": [2], "dups": []},
    },
    "orig_sea_farwater": {
        "scene": "sea",
        "roles": {"melody": 0, "bass": 1, "inner": [2], "dups": []},
    },
    "orig_port_market": {
        "scene": "port",
        "roles": {"melody": 0, "bass": 1, "inner": [2], "dups": []},
    },
    "orig_port_outpost": {
        "scene": "port",
        "roles": {"melody": 0, "bass": 1, "inner": [2], "dups": []},
    },
}
for _n in ("china", "japan", "africa", "americas", "india", "mideast", "seasia"):
    ORIGINALS[f"orig_city_{_n}"] = {
        "scene": "port",
        "palette": f"city_{_n}",
        "roles": {"melody": 0, "bass": 1, "inner": [2], "dups": []},
    }

# 单曲覆盖（2026-10-18 用户试听反馈）
TRACK_OPT = {
    8: {"melody_fill": True},  # 旋律原版是短断音，改连奏（音符不变）
    9: {
        "fold_above": 84,
        "high_shelf": -3,  # 太尖：伴奏高于 C6 的降八度，整体压暗
        "roles": {"melody": 0, "bass": 1, "inner": [3], "dups": [2]},
    },
    14: {
        "roles": {"melody": 0, "bass": 1, "inner": [], "dups": [2, 3]}
    },  # 两个低声部互为八度，保留低的
    16: {"palette": "melancholy", "tempo": 0.94, "high_shelf": -6, "vel": -14},
}
for k in ("after_battle", "gameover", "title", "story"):
    PALETTE[k] = {
        "light": {
            "melody": [OBOE],
            "inner": [HARP],
            "bass": [CELLO],
            "pad": [STR_SLOW],
        },
        "full": {
            "melody": [VIOLINS, I(60, 17, "legato", -1, -12)],
            "inner": [I(48, 0, "normal")],
            "bass": [CELLO, I(43, 0, "legato", -1, -10)],
            "pad": [STR_SLOW, CHOIR],
            "timpani": True,
        },
    }


# ---------- 分析 ----------


def is_duplicate(a, b):
    """b 的音符是否基本是 a 的复制（同音或八度，起音差 ≤12 tick）。"""
    if not b:
        return True
    starts = {}
    for _, s, _, n, *_ in a:
        starts.setdefault(n % 12, []).append(s)
    hit = sum(
        1
        for _, s, _, n, *_ in b
        if any(abs(s - x) <= 12 for x in starts.get(n % 12, []))
    )
    return hit / len(b) >= 0.8


def roles(notes):
    tonal = [r for r in notes if r[5] not in PERC]
    perc = [r for r in notes if r[5] in PERC]
    voices = {
        v: sorted([r for r in tonal if r[0] == v], key=lambda r: r[1]) for v in range(4)
    }
    voices = {v: rows for v, rows in voices.items() if len(rows) >= 4}
    keep = []
    avg = {v: st.mean(r[3] for r in rows) for v, rows in voices.items()}
    for v in sorted(
        voices, key=lambda v: (-avg[v], v)
    ):  # 高的先保留，八度/同音复制丢低的
        if any(
            is_duplicate(voices[k], voices[v])
            for k in keep
            if len(voices[k]) >= len(voices[v]) * 0.9
        ):
            continue
        keep.append(v)
    keep.sort()
    mean = {v: st.mean(r[3] for r in voices[v]) for v in keep}
    # 旋律：音域跨 9 个半音以上的声部里平均音高最高的（排除窄音域的固定音型）
    wide = [
        v
        for v in keep
        if max(r[3] for r in voices[v]) - min(r[3] for r in voices[v]) >= 9
    ] or keep
    melody = max(wide, key=lambda v: mean[v])
    rest = [v for v in keep if v != melody]
    bass = min(rest, key=lambda v: mean[v]) if rest else None
    inner = [v for v in rest if v != bass]
    # 分解和弦式低音：又短又密（每 192 tick 至少 6 个音）
    arp_bass = False
    if bass is not None:
        rows = voices[bass]
        span = max(1, rows[-1][2] - rows[0][1])
        arp_bass = (
            st.median(r[2] - r[1] for r in rows) < 30 and len(rows) * 192 / span >= 6
        )
    return (
        voices,
        melody,
        bass,
        inner,
        perc,
        arp_bass,
        [v for v in voices if v not in keep],
    )


def windows_from_bass(bass_rows, end, arp):
    if not bass_rows:
        return [(t, min(192, end - t)) for t in range(1, end, 192)]
    if arp:
        # 半小节格子；只有出现新的低音（不高于当前窗口最低音+4 半音）才开新窗口，最长 192
        start = bass_rows[0][1]
        out, cur, cur_low = [], None, None
        for t in range(start, end, 96):
            ns = [n for _, s, e, n, *_ in bass_rows if t <= s < t + 96]
            low = min(ns) if ns else None
            if (
                cur is not None
                and low is not None
                and low >= cur_low + 5
                and t - cur < 192
            ):
                continue
            cur, cur_low = t, (low if low is not None else (cur_low or 0))
            out.append(t)
        return [
            (t, (out[i + 1] if i + 1 < len(out) else end) - t)
            for i, t in enumerate(out)
        ]
    onsets = []
    for _, s, e, *_ in bass_rows:
        if onsets and s - onsets[-1] < 36:
            continue
        onsets.append(s)
    out = []
    for i, s in enumerate(onsets):
        nxt = onsets[i + 1] if i + 1 < len(onsets) else end
        t = s
        while t < nxt:
            ln = min(192, nxt - t)
            out.append((t, ln))
            t += ln
    return out


def detect(notes, wins, bass_v, skip, mel_v):
    chords = []
    for a, ln in wins:
        b = a + ln
        weight = [0.0] * 12
        low = None
        for v, s, e, n, _, inst in notes:
            if v in skip or inst in PERC:
                continue
            ov = min(e, b) - max(s, a)
            if ov <= 0:
                continue
            weight[n % 12] += (
                ov * (2 if v == bass_v else 1) * (0.7 if v == mel_v else 1)
            )
            if v == bass_v and (low is None or n < low[0]) and s < a + max(ln // 2, 12):
                low = (n, s)
        bass_pc = low[0] % 12 if low else None
        best = None
        for root in range(12):
            for q, iv in QUALITIES.items():
                tones = {(root + i) % 12 for i in iv}
                score = sum(weight[p] for p in tones) - 1.2 * sum(
                    weight[p] for p in range(12) if p not in tones
                )
                score -= 8 * len(iv)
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
                "len": ln,
                "root": root,
                "q": q,
                "name": NAMES[root] + q,
                "bass_note": low[0] if low else root + 36,
            }
        )
    return chords


def R(*key):
    """按键生成固定随机数：同一段音乐每遍渲染完全一样（无缝循环需要）。"""
    return random.Random(zlib.crc32(repr(key).encode()))


# ---------- 输出 ----------


class Part:
    def __init__(self, prog, bank, channel):
        self.prog, self.bank, self.channel = prog, bank, channel
        self.events = []

    def note(self, t, dur, n, vel, jitter=5, key=None):
        if dur <= 0 or not 0 <= n <= 127:
            return
        t = max(
            0,
            int(
                t
                + (
                    R("t", self.prog, self.bank, *key).uniform(-jitter, jitter)
                    if key
                    else 0
                )
            ),
        )
        self.events.append(
            (t, 1, mido.Message("note_on", note=n, velocity=max(1, min(127, int(vel)))))
        )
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

    def swell(self, t, dur, a, b, steps=8):
        for i in range(steps + 1):
            x = i / steps
            val = a + (b - a) * (1 - abs(2 * x - 1))
            self.cc(t + dur * x, 11, val)
            if self.bank == 17:  # MuseScore 的 Expr. 音色力度由 CC2（呼吸）驱动
                self.cc(t + dur * x, 2, val)

    def save(self, path, tempos):
        mid = mido.MidiFile(ticks_per_beat=PPQ)
        tr = mido.MidiTrack()
        mid.tracks.append(tr)
        head = [(t, -3, m) for t, m in tempos]
        if self.channel != 9:
            head.append(
                (0, -2, mido.Message("control_change", control=0, value=self.bank))
            )
        head.append((0, -2, mido.Message("program_change", program=self.prog)))
        head += [
            (0, -2, mido.Message("control_change", control=7, value=100)),
            (0, -2, mido.Message("control_change", control=11, value=105)),
            (0, -2, mido.Message("control_change", control=2, value=100)),
        ]
        last = 0
        for t, _, m in sorted(head + self.events, key=lambda x: (x[0], x[1])):
            if not m.is_meta:
                m = m.copy(channel=self.channel)
            tr.append(m.copy(time=t - last))
            last = t
        tr.append(mido.MetaMessage("end_of_track", time=PPQ * 8))
        mid.save(path)


def arrange(info, intro_mode="auto", mode="preview", loops=None, cue=None):
    random.seed(
        info["track"] * 7 + 1
        if isinstance(info["track"], int)
        else zlib.crc32(info["track"].encode())
    )
    scene = SCENE[info["track"]] if cue is None else cue["scene"]
    opt = TRACK_OPT.get(info["track"], {}) if cue is None else cue
    pal = PALETTE[opt.get("palette", scene)]
    notes = info["notes"]
    end = info["ticks"]
    voices, mel_v, bass_v, inner_vs, perc, arp_bass, dups = roles(notes)
    if "roles" in opt:  # 人工指定声部角色
        r = opt["roles"]
        mel_v, bass_v, inner_vs, dups = r["melody"], r["bass"], r["inner"], r["dups"]
        rows = voices[bass_v]
        span = max(1, rows[-1][2] - rows[0][1])
        arp_bass = (
            st.median(x[2] - x[1] for x in rows) < 30 and len(rows) * 192 / span >= 6
        )
    bass_rows = voices.get(bass_v, [])
    wins = windows_from_bass(bass_rows, end, arp_bass)
    chords = (
        info["chords"]
        if "chords" in info
        else detect(notes, wins, bass_v, set(dups), mel_v)
    )
    cw0 = chords[0]["tick"] if "chords" in info else wins[0][0]
    voiced, prev = {}, None
    for c in chords:  # 和弦排列按整首顺序一次算好，每遍复用
        prev = voiced[c["tick"]] = voicing(c, prev=prev)
    loop_start = min(info.get("restart_ticks") or [0]) or 0
    if loops is not None:  # 循环模式：按仓库 loop_bounds 规则算出的原版循环区间
        loop_start = loops["start_tick"] or 0
    looping = scene != "jingle"

    n_intro = (
        INTRO_WINDOWS.get(scene, 0)
        if intro_mode == "auto"
        else (4 if intro_mode == "vamp" else 0)
    )
    intro_src = [c for c in chords[:n_intro]]
    intro_len = sum(c["len"] for c in intro_src)
    p1 = max(0, intro_len - cw0)
    vamp_off = p1 + cw0 - intro_len
    sections = []
    if intro_len:
        sections.append(("vamp", vamp_off, cw0, cw0 + intro_len, "light"))
    levels = ("light", "full") if "light" in pal else ("full", "full")
    sections.append(("pass1", p1, 0, end, levels[0]))
    p2 = p1 + end
    loop_points = None
    if mode == "loop" and looping:
        # [前奏]+第一遍(轻) |循环起点| 第二遍(满)+第三遍(轻) |循环终点| + 续接(满,只用于核对接缝)
        body = end - loop_start
        sections.append(("pass2", p2, loop_start, end, levels[1]))
        p3 = p2 + body
        sections.append(("pass1b", p3, loop_start, end, levels[0]))
        p4 = p3 + body
        sections.append(
            ("pass2b", p4, loop_start, min(end, loop_start + 4 * 192), levels[1])
        )
        loop_points = (p2, p4)
        outro = None
    elif looping:
        sections.append(("pass2", p2, loop_start, end, levels[1]))
        outro = p2 + end - loop_start
    else:
        outro = p1 + end

    parts = {}
    channels = iter([0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 11, 12, 13, 14, 15] * 4)

    def P(key, spec):
        if key not in parts:
            parts[key] = (Part(spec[0], spec[1], next(channels)), spec)
        return parts[key]

    def play(role, level, rows, at, base_vel, idx_key=None, shift=0):
        if not rows:
            return
        base_vel += opt.get("vel", 0)
        nxt = {
            r[1]: (rows[i + 1][1] if i + 1 < len(rows) else r[2])
            for i, r in enumerate(rows)
        }
        for j, spec in enumerate(pal[level].get(role, [])):
            part, _ = P(f"{role}_{level}_{j}_{spec[0]}_{spec[1]}", spec)
            prog, bank, art, octv, dv = spec
            if (
                role == "melody"
                and octv > 0
                and max(r[3] for r in rows) + 12 * octv > 88
            ):
                octv = -1  # 高八度加厚会超过 E6 刺耳，改为低八度
            for _, s, e, n, *_ in rows:
                if role == "inner" and "fold_above" in opt and n > opt["fold_above"]:
                    n -= 12
                dur = (e - s) * K
                if role == "melody" and opt.get("melody_fill"):
                    dur = max(dur, min(nxt[s] - s, 96) * K - 15)
                dur = (
                    dur + 30
                    if art == "legato"
                    else (min(dur, 220) * 0.55 if art == "stacc" else dur - 10)
                )
                contour = 12 * min(1, max(0, (n - 55) / 30))
                k = (role, level, j, s, n)
                part.note(
                    at(s),
                    dur,
                    n + 12 * octv + shift,
                    base_vel + dv + contour + R("v", *k).uniform(-5, 5),
                    key=k,
                )

    total_chords = []
    for sec, off, a, b, level in sections:
        at = (lambda off, a: (lambda t: (off + t - a) * K))(off, a)
        L = pal[level]
        sel = lambda rows: [r for r in rows if a <= r[1] < b]  # noqa: E731
        base = 74 if level == "light" else 88
        tr = opt.get("transpose", {}).get(level, 0)  # 段落移调（剧情配乐的“抬升”）
        if sec != "vamp":
            play("melody", level, sel(voices[mel_v]), at, base + 4, shift=tr)
        for v in inner_vs:
            play("inner", level, sel(voices[v]), at, base - 14, shift=tr)
        if bass_v is not None:
            if arp_bass:
                play("inner", level, sel(voices[bass_v]), at, base - 12, shift=tr)
            else:
                play("bass", level, sel(bass_rows), at, base, shift=tr)
        for c in chords:
            if not a <= c["tick"] < b:
                continue
            t0, ln = at(c["tick"]), c["len"] * K
            vv = [n + tr for n in voiced[c["tick"]]]
            for j, spec in enumerate(L.get("pad", [])):
                part, _ = P(f"pad_{level}_{j}_{spec[0]}_{spec[1]}", spec)
                for n in vv:
                    part.note(
                        t0,
                        ln + 40,
                        n + 12 * spec[3],
                        (50 if level == "light" else 62) + spec[4],
                        0,
                    )
                part.swell(t0, ln, 80, 112 if level == "full" else 96, steps=4)
            if arp_bass:
                for spec in L.get("bass", []):
                    part, _ = P(f"bass_{level}_sus_{spec[0]}_{spec[1]}", spec)
                    n = c["bass_note"] + tr
                    while n >= 48:
                        n -= 12
                    part.note(
                        t0,
                        ln - 20,
                        n + 12 * spec[3],
                        base - 6 + spec[4],
                        3,
                        key=("sus", level, c["tick"]),
                    )
            if "brass" in L and c["len"] >= 96:
                part, _ = P("brass_" + level, L["brass"][0])
                for n in (c["root"] + 48 + tr, c["root"] + 55 + tr):
                    part.note(t0, ln - 30, n, 62)
                part.swell(t0, ln, 70, 105, steps=4)
            if (
                L.get("timpani")
                and c["len"] >= 96
                and R("timp", c["tick"]).random() < (0.35 if scene != "battle" else 0.7)
            ):
                part, _ = P("timpani", I(47))
                n = (c["root"] + tr) % 12 + 36
                n = n if n >= 40 else n + 12
                part.note(
                    t0,
                    PPQ,
                    n,
                    70 if level == "light" else 88,
                    2,
                    key=("timp", c["tick"]),
                )
            total_chords.append(c["name"])
        if perc:  # 原版有打击乐就保留（各场景都用管弦乐鼓组）
            part, _ = P("perc", (48, 128, "normal", 0, 0))
            part.channel = 9
            for _, s, e, n, vel, inst in sel(perc):
                key = PERC[inst]
                v = (58 if level == "light" else 72) + (14 if e - s >= 20 else 0)
                if key == 42:
                    # 管弦乐鼓组 42 是定音鼓声：战斗里踩镲型节奏改由军鼓，其余场景用沙槌
                    key = 38 if scene == "battle" else 70
                    v = v - 12 if scene == "battle" else 30 + (8 if e - s >= 20 else 0)
                k = ("perc", level, s, n)
                part.note(at(s), 120, key, v + R("v", *k).uniform(-6, 6), 3, key=k)

        for t, key, vel, prog, bank, only in info.get(
            "perc_hits", []
        ):  # 原创曲目随谱写的打击乐
            if not a <= t < b or (only == "full" and level != "full"):
                continue
            part, _ = P(f"perc_hit_{prog}_{bank}", (prog, bank, "normal", 0, 0))
            if bank == 128:
                part.channel = 9
            k = ("hit", level, t, key)
            part.note(
                at(t),
                120 if bank == 128 else 360,
                key,
                vel - (10 if level == "light" else 0) + R("v", *k).uniform(-6, 6),
                3,
                key=k,
            )

    if pal["full"].get("fanfare"):
        dr, _ = P("perc", (48, 128, "normal", 0, 0))
        dr.channel = 9
        last = chords[-1]["tick"]
        roll_from = max(0, last - 48)
        for t in range(roll_from, last, 6):  # 最后一拍军鼓渐强滚奏
            dr.note((p1 + t) * K, 60, 38, 40 + 50 * (t - roll_from) / 48, 0)
        dr.note((p1 + last) * K, 960, 49, 110, 0)
        dr.note((p1 + last) * K, 480, 36, 105, 0)
        tp, _ = P("timpani", I(47))
        for t in range(roll_from, last, 8):
            tp.note(
                (p1 + t) * K,
                70,
                chords[-1]["root"] + 36
                if chords[-1]["root"] + 36 >= 40
                else chords[-1]["root"] + 48,
                60 + 40 * (t - roll_from) / 48,
                0,
            )

    # 尾声：循环曲回到主体首和弦；不循环的短乐句停在最后一个和弦（试听用；循环版没有尾声）
    tonic = chords[0] if looping else chords[-1]
    if outro is None:
        outro = 10**9  # 循环版：不加尾声
    t0 = outro * K
    vv = voicing(tonic)
    if outro == 10**9:
        fin = {}
    else:
        fin = pal["full"]
    for j, spec in enumerate(fin.get("pad", [])[:1] + fin.get("melody", [])[:1]):
        part, _ = P(f"outro_{j}_{spec[0]}_{spec[1]}", spec)
        span = PPQ * (2 if scene in ("battle", "jingle") else 6)
        for n in vv if j == 0 else [vv[-1] + 12]:
            part.note(t0, span, n, 78, 0)
        part.swell(t0, span, 110, 0, steps=6)
    for spec in fin.get("bass", [])[:1]:
        part, _ = P("outro_bass", spec)
        part.note(
            t0,
            PPQ * 4,
            tonic["bass_note"] if tonic["bass_note"] < 52 else tonic["bass_note"] - 12,
            80,
            0,
        )
    if fin.get("timpani"):
        P("timpani", I(47))[0].note(
            t0,
            PPQ * 2,
            tonic["root"] + 36 if tonic["root"] + 36 >= 40 else tonic["root"] + 48,
            85,
            0,
        )

    bpm = info["bpm"][-1] * opt.get("tempo", 1.0)
    tempos = [(0, mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(bpm)))]
    if scene not in ("battle", "jingle") and mode != "loop":
        for i in range(6):
            tempos.append(
                (
                    (outro * K - PPQ * 4) + i * PPQ * 4 // 6,
                    mido.MetaMessage(
                        "set_tempo", tempo=mido.bpm2tempo(bpm * (1 - 0.035 * (i + 1)))
                    ),
                )
            )
    plan = {
        "track": info["track"] if cue is None else cue["name"],
        "scene": scene,
        "melody": mel_v,
        "bass": bass_v,
        "inner": inner_vs,
        "duplicates": dups,
        "arp_bass": arp_bass,
        "perc_notes": len(perc),
        "loop_start": loop_start,
        "intro_ticks": intro_len,
        "sections": [s[:2] + s[2:] for s in sections],
        "chords": total_chords[: len(chords)],
        "mix": {"high_shelf": opt.get("high_shelf", 0)},
        "palette": opt.get("palette", scene),
        "mode": mode,
        "bpm": bpm,
        "loop_points_ticks": [loop_points[0] * K, loop_points[1] * K]
        if loop_points
        else None,
    }
    return parts, tempos, plan


def main():
    work, which, out = Path(sys.argv[1]), sys.argv[2], Path(sys.argv[3])
    intro = sys.argv[4] if len(sys.argv) > 4 else "auto"
    mode = sys.argv[5] if len(sys.argv) > 5 else "preview"
    cue = None
    src = None
    if which in ORIGINALS:  # 原创曲目：整首循环
        cue = dict(ORIGINALS[which], name=which)
        src = work / f"midi/{which}.json"
        loops = {"start_tick": 0} if mode == "loop" else None
    elif which in CUES:  # 剧情配乐：按配置从原版曲目取材
        cue = dict(CUES[which], name=which)
        track = cue["source"]
    else:
        track = int(which)
    if src is None:
        loops = (
            json.loads((work / "loops.json").read_text())[str(track)]
            if mode == "loop"
            else None
        )
        src = work / f"midi/track_{track:02d}.json"
    out.mkdir(parents=True, exist_ok=True)
    for old in out.glob("*.mid"):
        old.unlink()
    info = json.loads(src.read_text())
    parts, tempos, plan = arrange(info, intro, mode, loops, cue)
    for key, (part, _) in parts.items():
        part.save(out / f"{key}.mid", tempos)
    (out / "plan.json").write_text(json.dumps(plan, ensure_ascii=False, indent=1))
    print(
        json.dumps({k: v for k, v in plan.items() if k != "chords"}, ensure_ascii=False)
    )
    print(" ".join(plan["chords"][:24]))


if __name__ == "__main__":
    main()
