"""需求：DEC-SFX / REQ-M13-AUDIO   验收：ACC-M13-AUDIO
人工音色夹具验证驱动接口及内容身份。
"""

import json
import struct
import pytest
from tools.content.sfx import SfxSequencer, wait_irqs, silence_end, matching_loop
from tools.content.manifest import content_version
from tools.content.music_render import Sequencer
from tools.content.sources import sha

TABLES = {"note_FNUM12": [343] * 12, "pitch_range16": [0] * 16}


def test_effect_load_play_clear():
    player = SfxSequencer(TABLES)
    raw = bytes([1, 2, 3, 0, 0, 0, 0, 240, 240, 15, 15, 0] + [0] * 10)
    player.load(raw)
    assert player.events[:2] == [(0, 1, 32), (0, 189, 0)]
    assert player.events[2:8] == [
        (0, 164, 0),
        (0, 180, 0),
        (0, 137, 15),
        (0, 140, 15),
        (0, 73, 63),
        (0, 76, 63),
    ]
    assert [r for _, r, _ in player.events[8:19]] == [
        41,
        44,
        196,
        233,
        236,
        73,
        76,
        105,
        108,
        137,
        140,
    ]
    player.voice.legato = True
    player.play(48)
    assert player.voice.key_on and not player.voice.gliding
    player.clear()
    assert player.events[-7:] == [
        (0, 164, 0),
        (0, 180, 0),
        (0, 137, 15),
        (0, 140, 15),
        (0, 73, 63),
        (0, 76, 63),
        (0, 180, 0),
    ]
    assert not player.voice.sounding


@pytest.mark.parametrize("value,expected", [(2, 10), (20, 97), (30, 145), (100, 484)])
def test_wait_and_irq(value, expected):
    assert wait_irqs(value) == expected
    player = SfxSequencer(TABLES)
    player.advance(expected)
    assert player.irq == expected
    assert player.global_counter == expected * 54 // 256
    assert player.frame == expected * 4096 * 48000 // 1193182


def test_free_requires_continuous_quiet_and_honors_limit():
    raw = struct.pack("<" + "h" * 12, *[99, 0, 0, 33, 32, -32, 0, 0, 0, 0, 0, 0])
    assert silence_end(raw, rate=40, quiet_seconds=0.1) == 8
    with pytest.raises(ValueError, match="无声"):
        silence_end(struct.pack("<hhhh", 99, 99, 99, 99), rate=40, quiet_seconds=0.1)


def test_loop_compares_every_register():
    assert matching_loop([(10, {164: 1, 180: 32}), (20, {164: 1, 180: 32})]) == (10, 20)
    with pytest.raises(ValueError, match="循环"):
        matching_loop([(10, {164: 1, 180: 32}), (20, {164: 1, 180: 0})])


def test_sfx_content_version_uses_pcm(tmp_path):
    folder = tmp_path / "sfx"
    folder.mkdir()
    ogg = folder / "sfx_0.ogg"
    ogg.write_bytes(b"a")
    index = folder / "index.json"
    index.write_text(
        json.dumps({"tracks": [{"file": "sfx/sfx_0.ogg", "pcm_sha256": "a" * 64}]})
    )
    first = content_version(tmp_path, {}, {}, ["sfx"])
    ogg.write_bytes(b"b")
    assert content_version(tmp_path, {}, {}, ["sfx"]) == first
    index.write_text(
        json.dumps({"tracks": [{"file": "sfx/sfx_0.ogg", "pcm_sha256": "b" * 64}]})
    )
    assert content_version(tmp_path, {}, {}, ["sfx"]) != first


def test_music_events_regression():
    source = bytes(1122) + bytes.fromhex("fe d0 300101 fd 310101 d2 ff")
    result = Sequencer(source, [1122, None, None, None], TABLES).run()
    assert (
        sha(json.dumps(result, sort_keys=True).encode())
        == "94d4e99fd1452e39e17c361080dc10e11042a04c0a5fd5c3b6d738670513de4e"
    )


def test_retrigger_clears_tie_and_rekeys():
    player = SfxSequencer(TABLES)
    player.load(bytes(22))
    player.play(48)
    offset = len(player.events)
    player.voice.legato = True
    player.play(48)
    assert player.events[offset:] == [(0, 180, 17), (0, 180, 49)]


def test_script_hold_clear_wait_and_reload():
    from tools.content.sfx import sequence_effect

    row = {
        "script": [
            ["load", "x"],
            ["play", "30"],
            ["hold_irq", 145],
            ["clear"],
            ["hold_irq", 97],
            ["load", "x"],
            ["play", "30"],
            ["hold_irq", 145],
            ["clear"],
        ]
    }
    result = sequence_effect(row, {"x": bytes(22)}, TABLES, 1193182)
    ons = [f for f, r, v in result["events"] if r == 180 and v & 32]
    assert ons == [0, 242 * 4096 * 48000 // 1193182]
    assert result["free_start"] == 387 * 4096 * 48000 // 1193182


def test_storm_uses_wave_cycle_and_keeps_full_boundary_states():
    # 人工三角波音色；步长70用于验证跨寄存器量化的完整调制周期。
    raw = bytearray(22)
    raw[12] = 70
    raw[14] = 2
    raw[15] = 50
    raw[21] = 1
    player = SfxSequencer(TABLES)
    player.load(bytes(raw))
    player.play(48)
    start, end = player.storm_loop()
    assert start >= 8 * 48000 and 15 * 48000 < end - start < 16 * 48000
    assert player.loop_states[0][1] == player.loop_states[1][1]
    assert len(player.loop_states[0][1]) == 15


@pytest.mark.parametrize(
    "tracks",
    [
        [],
        [{"file": "sfx/sfx_0.ogg", "pcm_sha256": "bad"}],
        [{"file": "sfx/sfx_0.ogg", "pcm_sha256": "a" * 64}] * 2,
    ],
)
def test_sfx_pcm_identity_rejects_bad_index(tmp_path, tracks):
    root = tmp_path / "sfx"
    root.mkdir()
    (root / "sfx_0.ogg").write_bytes(b"encoded")
    (root / "index.json").write_text(json.dumps({"tracks": tracks}))
    with pytest.raises(ValueError, match="PCM"):
        content_version(tmp_path, {}, {}, ["sfx"])


def test_free_budget_is_exactly_four_seconds():
    from tools.content.sfx import sequence_effect

    result = sequence_effect(
        {"script": [["load", "x"], ["play", "30"], ["free"]]},
        {"x": bytes(22)},
        TABLES,
        1193182,
    )
    assert result["frames"] == 192000
    assert all(frame < 192000 for frame, _, _ in result["events"])


# 评审6250560088：入库音效包提供无原件构建；原件齐全时必须重新合成核对。
def _stored_pack(tmp_path):
    repo = tmp_path / "repo"
    folder = repo / "content/audio/sfx"
    folder.mkdir(parents=True)
    contract = {
        "source": {"MAIN.EXE_sha256": sha(b"main"), "FMDRV.COM_sha256": sha(b"driver")},
        "voices": [],
        "sfx": [],
    }
    rows = []
    for identifier in range(8):
        voice = f"{identifier:04X}"
        contract["voices"].append({"voice_id": f"fixture:{voice}", "ds_near": voice})
        spec = {
            "id": identifier,
            "key": f"effect_{identifier}",
            "voice": voice,
            "pitch": "30",
            "script": [["load", voice], ["play", "30"], ["hold_irq", 1], ["clear"]],
        }
        contract["sfx"].append(spec)
        packet = b"\x01vorbis" + struct.pack("<IBI", 0, 1, 48000) + bytes(14)
        header = bytearray(
            b"OggS"
            + bytes([0, 6])
            + struct.pack("<QIII", 4, 1, 0, 0)
            + bytes([1, len(packet)])
        )
        raw = header + packet
        crc = 0
        for value in raw:
            crc ^= value << 24
            for _ in range(8):
                crc = (
                    (crc << 1) ^ 0x04C11DB7 if crc & 0x80000000 else crc << 1
                ) & 0xFFFFFFFF
        raw[22:26] = struct.pack("<I", crc)
        (folder / f"sfx_{identifier}.ogg").write_bytes(raw)
        rows.append(
            {
                "id": identifier,
                "key": spec["key"],
                "voice_id": f"fixture:{voice}",
                "pitch": 48,
                "script": spec["script"],
                "file": f"sfx/sfx_{identifier}.ogg",
                "pcm_sha256": "a" * 64,
                "ogg_sha256": sha(raw),
                "event_sha256": "b" * 64,
                "frames": 4,
                "loop_available": identifier == 4,
                "loop_start_frame": 1 if identifier == 4 else None,
                "loop_end_frame": 3 if identifier == 4 else None,
                "loop_register_state": {"1": 32} if identifier == 4 else None,
                "loop_boundary_states": [[1, {"1": 32}], [3, {"1": 32}]]
                if identifier == 4
                else [],
            }
        )
    contract_path = repo / "docs/research/sfx/original-sfx.json"
    contract_path.parent.mkdir(parents=True)
    contract_path.write_text(json.dumps(contract), encoding="utf-8")
    report = {
        "schema": "newkoukai2-sfx/v1",
        "verified": True,
        "counts": {"sfx": 8, "voices_validated": 9},
        "tracks": rows,
        "sources": {
            "MAIN.EXE": sha(b"main"),
            "FMDRV.COM": sha(b"driver"),
            "sfx-contract": sha(contract_path.read_bytes()),
        },
        "exceptions": [],
        "errors": [],
    }
    (folder / "index.json").write_text(json.dumps(report), encoding="utf-8")
    return repo, folder, report


def test_stored_sfx_fallback_without_original_research_or_tool(tmp_path, monkeypatch):
    from tools.content.sfx import build_sfx

    repo, folder, expected = _stored_pack(tmp_path)
    monkeypatch.delenv("MUSIC_TOOL", raising=False)
    result = build_sfx(tmp_path / "output", None, None, True, repo)
    assert result["build_mode"] == "stored_copy"
    assert result["verification_details"]["repeat_synthesis_performed"] is False
    assert result["sources"] == expected["sources"]
    assert (tmp_path / "output/data/sfx/index.json").read_bytes() == (
        folder / "index.json"
    ).read_bytes()
    for identifier in range(8):
        assert (tmp_path / f"output/data/sfx/sfx_{identifier}.ogg").read_bytes() == (
            folder / f"sfx_{identifier}.ogg"
        ).read_bytes()
    assert result["verified"] is True
    assert not (tmp_path / "output/build/sfx").exists()


@pytest.mark.parametrize(
    "damage", ["sha", "pointer", "path", "duplicate", "missing", "bad_ogg", "frames"]
)
def test_stored_sfx_rejects_corruption_and_bad_identity(tmp_path, damage):
    from tools.content.sfx import build_sfx

    repo, folder, report = _stored_pack(tmp_path)
    if damage == "sha":
        (folder / "sfx_0.ogg").write_bytes(b"broken")
    elif damage == "pointer":
        (folder / "sfx_0.ogg").write_bytes(
            b"version https://git-lfs.github.com/spec/v1\noid sha256:"
            + b"a" * 64
            + b"\nsize 100\n"
        )
    elif damage == "path":
        report["tracks"][0]["file"] = "sfx/../outside.ogg"
    elif damage == "duplicate":
        report["tracks"][1]["id"] = 0
    elif damage == "missing":
        (folder / "sfx_0.ogg").unlink()
    elif damage == "bad_ogg":
        (folder / "sfx_0.ogg").write_bytes(b"not vorbis")
        report["tracks"][0]["ogg_sha256"] = sha(b"not vorbis")
    elif damage == "frames":
        report["tracks"][0]["frames"] = 5
    (folder / "index.json").write_text(json.dumps(report), encoding="utf-8")
    with pytest.raises((ValueError, OSError), match="LFS|SHA|路径|编号|缺少|OGG|帧"):
        build_sfx(tmp_path / "output", None, None, True, repo)
    assert not (tmp_path / "output/data/sfx/index.json").exists()


@pytest.mark.parametrize("present", ["MAIN.EXE", "FMDRV.COM"])
def test_partial_originals_never_fall_back(tmp_path, present):
    from tools.content.sfx import build_sfx

    repo, _, _ = _stored_pack(tmp_path)
    original = tmp_path / "original"
    original.mkdir()
    (original / present).write_bytes(b"x")
    with pytest.raises(ValueError, match="原件不完整"):
        build_sfx(tmp_path / "output", original, None, True, repo)


def test_full_originals_need_research(tmp_path):
    from tools.content.sfx import build_sfx

    repo, _, _ = _stored_pack(tmp_path)
    original = tmp_path / "original"
    original.mkdir()
    (original / "MAIN.EXE").write_bytes(b"main")
    (original / "FMDRV.COM").write_bytes(b"driver")
    with pytest.raises(ValueError, match="research"):
        build_sfx(tmp_path / "output", original, None, True, repo)


@pytest.mark.parametrize(
    "changed",
    [
        None,
        "pcm_sha256",
        "frames",
        "event_sha256",
        "loop_end_frame",
        "loop_boundary_states",
    ],
)
def test_resynthesis_must_match_stored_pcm_events_frames_and_loop(
    tmp_path, monkeypatch, changed
):
    import copy
    from tools.content import sfx

    repo, folder, expected = _stored_pack(tmp_path)
    original = tmp_path / "original"
    original.mkdir()
    (original / "MAIN.EXE").write_bytes(b"main")
    (original / "FMDRV.COM").write_bytes(b"driver")
    rendered = copy.deepcopy(expected)
    rendered["tracks"][0]["ogg_sha256"] = "c" * 64
    if changed:
        rendered["tracks"][4][changed] = {
            "pcm_sha256": "d" * 64,
            "frames": 5,
            "event_sha256": "d" * 64,
            "loop_end_frame": 4,
            "loop_boundary_states": [],
        }[changed]
    calls = []

    def fake(project, original, research, verify, repo):
        calls.append(verify)
        return rendered

    monkeypatch.setattr(sfx, "_synthesize_sfx", fake)
    if changed:
        with pytest.raises(ValueError, match=changed):
            sfx.build_sfx(
                tmp_path / "output", original, tmp_path / "research", True, repo
            )
        assert not (tmp_path / "output/data/sfx/index.json").exists()
    else:
        result = sfx.build_sfx(
            tmp_path / "output", original, tmp_path / "research", True, repo
        )
        assert calls == [True]
        assert result["build_mode"] == "resynthesized_checked"
        assert result["verification_details"]["repeat_synthesis_performed"] is True
        assert result["verification_details"]["runtime_ogg_source"] == "stored_asset"
        assert result["sources"] == expected["sources"]
        assert (tmp_path / "output/data/sfx/index.json").read_bytes() == (
            folder / "index.json"
        ).read_bytes()
        assert result["verification_details"]["different_encoded_ogg_ids"] == [0]


def test_copy_and_resynthesis_have_identical_runtime_files_and_content_version(
    tmp_path, monkeypatch
):
    import copy
    from tools.content import sfx

    repo, _, expected = _stored_pack(tmp_path)
    copied = sfx.build_sfx(tmp_path / "copied", None, None, True, repo)
    original = tmp_path / "original"
    original.mkdir()
    (original / "MAIN.EXE").write_bytes(b"main")
    (original / "FMDRV.COM").write_bytes(b"driver")
    rendered = copy.deepcopy(expected)
    rendered["sources"]["machine_only_source"] = "c" * 64
    monkeypatch.setattr(sfx, "_synthesize_sfx", lambda *args: rendered)
    checked = sfx.build_sfx(
        tmp_path / "checked", original, tmp_path / "research", True, repo
    )
    assert content_version(
        tmp_path / "copied/data", {}, copied["sources"], ["sfx"]
    ) == content_version(tmp_path / "checked/data", {}, checked["sources"], ["sfx"])
    for left in (tmp_path / "copied/data").rglob("*"):
        if left.is_file():
            assert (
                left.read_bytes()
                == (
                    tmp_path
                    / "checked/data"
                    / left.relative_to(tmp_path / "copied/data")
                ).read_bytes()
            )


def test_stored_crc_is_checked_even_if_index_hash_is_updated(tmp_path):
    from tools.content.sfx import build_sfx

    repo, folder, report = _stored_pack(tmp_path)
    path = folder / "sfx_0.ogg"
    raw = bytearray(path.read_bytes())
    raw[-1] ^= 1
    path.write_bytes(raw)
    report["tracks"][0]["ogg_sha256"] = sha(raw)
    (folder / "index.json").write_text(json.dumps(report), encoding="utf-8")
    with pytest.raises(ValueError, match="CRC"):
        build_sfx(tmp_path / "output", None, None, True, repo)


def test_copy_without_verify_does_not_claim_repeat_synthesis(tmp_path):
    from tools.content.sfx import build_sfx

    repo, _, _ = _stored_pack(tmp_path)
    result = build_sfx(tmp_path / "output", None, None, False, repo)
    assert result["verified"] is False
    assert result["counts"]["voices_validated"] == 0
    assert result["verification_details"]["repeat_synthesis_performed"] is False


@pytest.mark.parametrize("kind", ["missing", "file"])
def test_explicit_original_path_must_be_an_existing_directory(tmp_path, kind):
    from tools.content.sfx import build_sfx

    repo, _, _ = _stored_pack(tmp_path)
    original = tmp_path / "bad_original"
    if kind == "file":
        original.write_bytes(b"not a directory")
    with pytest.raises(ValueError, match="原件目录不存在或不是目录"):
        build_sfx(tmp_path / "output", original, None, True, repo)


def test_existing_empty_original_directory_allows_stored_copy(tmp_path):
    from tools.content.sfx import build_sfx

    repo, _, _ = _stored_pack(tmp_path)
    original = tmp_path / "empty_original"
    original.mkdir()
    assert (
        build_sfx(tmp_path / "output", original, None, True, repo)["build_mode"]
        == "stored_copy"
    )
