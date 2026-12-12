"""需求：REQ-M13-AUDIO   验收：ACC-M13-AUDIO、ACC-X-AUDIO-GATE"""

import hashlib
import io
from pathlib import Path
import wave
from tools.generate_ui_sfx import SOUNDS, generate, synthesize


def test_four_project_owned_effects_are_finite_distinct_and_reproducible(tmp_path):
    first = generate(tmp_path / "first")
    second = generate(tmp_path / "repeat")
    assert first == second
    assert set(SOUNDS) == {"cursor", "confirm", "cancel", "reject"}
    assert len({row["sha256"] for row in first["sounds"]}) == len(SOUNDS)
    committed = Path(__file__).parents[2] / "game/audio/ui_sfx"
    for row in first["sounds"]:
        raw = synthesize(SOUNDS[row["id"]])
        assert raw == (committed / row["file"]).read_bytes()
        assert hashlib.sha256(raw).hexdigest() == row["sha256"]
        with wave.open(io.BytesIO(raw), "rb") as wav:
            assert wav.getframerate() == 48000
            assert wav.getnchannels() == 1 and wav.getsampwidth() == 2
            assert 0 < wav.getnframes() <= 5760
            samples = wav.readframes(wav.getnframes())
            assert samples[:2] == samples[-2:] == b"\0\0"
