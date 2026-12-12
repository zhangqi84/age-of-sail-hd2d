"""#160/6230592924：纯代码合成现代界面音效，不读取外部或原版音色。"""

import argparse
import hashlib
import io
import json
import math
from pathlib import Path
import struct
import wave

RATE = 48000
SOUNDS = {
    "cursor": {
        "duration_ms": 35,
        "frequency_start": 900,
        "frequency_end": 1100,
        "waveform": "sine",
        "gain": 0.12,
    },
    "confirm": {
        "duration_ms": 90,
        "frequency_start": 660,
        "frequency_end": 990,
        "waveform": "sine",
        "gain": 0.14,
    },
    "cancel": {
        "duration_ms": 75,
        "frequency_start": 440,
        "frequency_end": 220,
        "waveform": "sine",
        "gain": 0.14,
    },
    "reject": {
        "duration_ms": 120,
        "frequency_start": 140,
        "frequency_end": 100,
        "waveform": "square",
        "gain": 0.09,
    },
}


def synthesize(spec: dict) -> bytes:
    frames = RATE * spec["duration_ms"] // 1000
    attack = RATE * 4 // 1000
    release = RATE * 20 // 1000
    phase = 0.0
    samples = bytearray()
    for index in range(frames):
        frequency = spec["frequency_start"] + (
            spec["frequency_end"] - spec["frequency_start"]
        ) * index / max(1, frames - 1)
        phase += 2 * math.pi * frequency / RATE
        value = math.sin(phase)
        if spec["waveform"] == "square":
            value = 1 if value >= 0 else -1
        envelope = min(1.0, index / attack, (frames - 1 - index) / release)
        samples += struct.pack("<h", round(32767 * spec["gain"] * envelope * value))
    output = io.BytesIO()
    with wave.open(output, "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(RATE)
        wav.writeframes(samples)
    return output.getvalue()


def generate(output: Path) -> dict:
    output.mkdir(parents=True, exist_ok=True)
    rows = []
    for name, spec in SOUNDS.items():
        content = synthesize(spec)
        (output / f"{name}.wav").write_bytes(content)
        rows.append(
            {
                "id": name,
                "file": f"{name}.wav",
                **spec,
                "attack_ms": 4,
                "release_ms": 20,
                "sha256": hashlib.sha256(content).hexdigest(),
            }
        )
    parameters = {
        "origin": "project-owned procedural synthesis; no external samples or original instrument",
        "sample_rate": RATE,
        "channels": 1,
        "sample_bits": 16,
        "sounds": rows,
    }
    (output / "parameters.json").write_text(
        json.dumps(parameters, ensure_ascii=False, sort_keys=True, indent=2) + "\n",
        encoding="utf8",
    )
    return parameters


if __name__ == "__main__":
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument("--output-dir", type=Path, required=True)
    arguments = parser.parse_args()
    print(json.dumps(generate(arguments.output_dir), ensure_ascii=False))
