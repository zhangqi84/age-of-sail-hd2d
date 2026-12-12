"""分轨渲染（FluidSynth，无内置混响）→ pedalboard 混音 → 响度归一 → wav。

跨平台自动查找 fluidsynth（可用 FLUIDSYNTH_BIN 环境变量覆盖）。
"""

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

SR = 48000

# 声像(-1..1)、电平(dB)、混响送量(0..1)、高通(Hz)
MIX = {
    "lead1": (0.0, 0, 0.30, 150),
    "lead2": (0.05, 0, 0.32, 150),
    "lead_dbl": (-0.25, -6, 0.35, 80),
    "pad": (0.0, -7, 0.45, 180),
    "pad2": (0.0, -9, 0.55, 250),
    "arp": (0.35, -5, 0.45, 200),
    "bass": (-0.05, -2, 0.15, 30),
    "bass_oct": (0.1, -8, 0.15, 25),
    "inner": (0.3, -6, 0.35, 180),
    "brass": (-0.35, -8, 0.40, 90),
    "timpani": (0.0, -4, 0.35, 35),
    "swell": (0.0, -6, 0.5, 150),
    "comp": (-0.4, -6, 0.25, 120),
    "drums": (0.0, -6, 0.15, 30),
}

ROLE = {
    "melody": (0, 0.30, 120),
    "inner": (-6, 0.35, 150),
    "bass": (-3, 0.20, 30),
    "pad": (-8, 0.45, 150),
    "brass": (-9, 0.40, 80),
    "timpani": (-5, 0.35, 35),
    "perc": (-7, 0.30, 40),
    "outro": (-4, 0.45, 40),
}
SEAT = {
    48: -0.3,
    40: -0.3,
    73: 0.15,
    68: 0.1,
    71: -0.1,
    74: 0.1,
    60: -0.35,
    56: 0.25,
    61: 0.3,
    58: 0.4,
    46: -0.45,
    45: 0.2,
    42: 0.35,
    43: 0.45,
    44: 0.0,
    49: 0.0,
    52: 0.0,
    24: -0.35,
    32: 0.2,
    21: 0.3,
    47: 0.0,
    107: -0.3,
    77: 0.15,
    110: 0.1,
    12: -0.2,
    108: 0.25,
    75: 0.15,
    116: 0.0,
    104: -0.15,
    15: 0.25,
}
PROG_GAIN = {104: 9, 15: 9, 11: 5, 8: 4, 14: 4}


def find_fluidsynth() -> str:
    configured = os.environ.get("FLUIDSYNTH_BIN", "").strip()
    if configured:
        return configured
    found = shutil.which("fluidsynth")
    if not found:
        raise RuntimeError(
            "未找到 fluidsynth 可执行文件；请安装 FluidSynth 或设置 FLUIDSYNTH_BIN"
        )
    return found


def mix_params(key: str) -> tuple[float, float, float, float]:
    if key in MIX:
        return MIX[key]
    parts = key.split("_")
    db, rv, hp = ROLE.get(parts[0], (-6, 0.3, 100))
    prog = int(parts[-2]) if len(parts) >= 3 and parts[-2].isdigit() else None
    pan_pos = SEAT.get(prog, 0.0)
    db += PROG_GAIN.get(prog, 0)
    if parts[0] == "melody" and len(parts) > 2 and parts[2] != "0":
        db -= 6
    return pan_pos, db, rv, hp


def render_stem(mid: Path, sf2: Path, fluidsynth_bin: str):
    import numpy as np
    import soundfile as sf

    wav = mid.with_suffix(".wav")
    subprocess.run(
        [
            fluidsynth_bin,
            "-ni",
            "-q",
            "-R",
            "0",
            "-C",
            "0",
            "-g",
            "0.5",
            "-r",
            str(SR),
            "-F",
            str(wav),
            str(sf2),
            str(mid),
        ],
        check=True,
    )
    data, sr = sf.read(wav, always_2d=True)
    if sr != SR:
        raise ValueError(f"采样率不符：{sr} != {SR}")
    return data.T.astype(np.float32)


def pan(x, p: float):
    import numpy as np

    mono = x.mean(axis=0)
    width = 0.5
    left = np.cos((p + 1) * np.pi / 4) * np.sqrt(2)
    right = np.sin((p + 1) * np.pi / 4) * np.sqrt(2)
    return np.stack(
        [
            (1 - width) * mono * left + width * x[0] * left,
            (1 - width) * mono * right + width * x[1] * right,
        ]
    )


def mix_directory(arr: Path, sf2: Path, out: Path) -> Path:
    import numpy as np
    import pyloudnorm
    import soundfile as sf
    from pedalboard import (
        Compressor,
        Gain,
        HighpassFilter,
        HighShelfFilter,
        LowShelfFilter,
        PeakFilter,
        Pedalboard,
        Reverb,
    )

    fluidsynth_bin = find_fluidsynth()
    plan_path = arr / "plan.json"
    plan = (
        json.loads(plan_path.read_text(encoding="utf-8")) if plan_path.exists() else {}
    )
    shelf = plan.get("mix", {}).get("high_shelf", 0)
    stems = {}
    for mid in sorted(arr.glob("*.mid")):
        stems[mid.stem] = render_stem(mid, sf2, fluidsynth_bin)
    length = max(stem.shape[1] for stem in stems.values())
    dry = np.zeros((2, length), np.float32)
    send = np.zeros((2, length), np.float32)
    for key, stem in stems.items():
        pan_pos, db, rv, hp = mix_params(key)
        padded = np.pad(stem, ((0, 0), (0, length - stem.shape[1])))
        processed = Pedalboard([HighpassFilter(hp), Gain(db)])(padded, SR)
        panned = pan(processed, pan_pos)
        dry += panned
        send += panned * rv
    hall = Pedalboard(
        [
            HighpassFilter(250),
            Reverb(
                room_size=0.88,
                damping=0.45,
                wet_level=1.0,
                dry_level=0.0,
                width=1.0,
            ),
            HighShelfFilter(6000, gain_db=-4),
        ]
    )(send, SR)
    mixbus = dry + hall * 0.9
    master = Pedalboard(
        [
            LowShelfFilter(120, gain_db=1.5),
            PeakFilter(350, gain_db=-1.5, q=0.8),
            HighShelfFilter(9000, gain_db=2.0 + shelf),
            HighShelfFilter(4000, gain_db=min(0, shelf)),
            Compressor(threshold_db=-18, ratio=2.0, attack_ms=25, release_ms=200),
        ]
    )(mixbus, SR)
    meter = pyloudnorm.Meter(SR)
    loud = meter.integrated_loudness(master.T)
    master = master * (10 ** ((-16 - loud) / 20))
    master = Pedalboard(
        [Compressor(threshold_db=-3, ratio=20, attack_ms=1, release_ms=80)]
    )(master, SR)
    ceiling = 10 ** (-1 / 20)
    master = np.tanh(master / ceiling) * ceiling
    if plan.get("mode") != "loop":
        env = np.abs(master).max(axis=0)
        last = int(np.nonzero(env > 1e-3)[0][-1]) + SR // 2
        master = master[:, :last]
        fade = min(master.shape[1], int(SR * 0.5))
        master[:, -fade:] *= np.linspace(1, 0, fade)
    wav_out = out.with_suffix(".wav")
    wav_out.parent.mkdir(parents=True, exist_ok=True)
    sf.write(wav_out, master.T, SR, subtype="PCM_16")
    return wav_out


def main() -> int:
    if len(sys.argv) != 4:
        raise SystemExit(
            "用法：python -m tools.content.remaster.mix <arr_dir> <soundfont> <out_base>"
        )
    mix_directory(Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
