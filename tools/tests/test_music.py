"""需求：REQ-M01-MUSIC   验收：ACC-M01-MUSIC
人工MML与整数时钟/相位算例；不执行原版驱动。
"""

import pytest
from tools.content.music_sequence import (
    parse_events,
    tempo_increment,
    WaveState,
    wave,
    pitch_modulate,
)
from tools.content.music_render import Sequencer
from tools.content.music import loop_bounds, request_map


def test_event_lengths_and_wrapped_instrument():
    raw = bytes.fromhex("f4ffff 30302d 90 d0 d1 fe ff")
    rows = parse_events(raw, 0, len(raw))
    assert [r["offset"] for r in rows] == [0, 3, 6, 7, 8, 9, 10]
    assert rows[0]["instrument"] == 65535
    with pytest.raises(ValueError):
        parse_events(bytes([0x30, 48]), 0, 2)


def test_tempo_preserves_zero_and_low_byte():
    assert tempo_increment(2, 0, 123) == 123
    assert tempo_increment(2, 120, 0) == 21597
    assert tempo_increment(1, 255, 0) == ((0x1312D // 18) & 255) * 17998 // 100


def test_wave_signed_boundary_and_pitch_rounding():
    state = WaveState(phase=32760, step=10)
    assert wave(state, 0) == 32760
    assert state.phase == -32760
    state = WaveState(phase=32760, step=10)
    assert wave(state, 4) == 32767
    assert pitch_modulate(343, 32767, 32767) == 686
    assert pitch_modulate(343, -32767, 32767) == 171


def sequence(raw):
    return Sequencer(
        bytes(1122) + bytes.fromhex(raw),
        [1122, None, None, None],
        {"note_FNUM12": [343] * 12},
    )


def test_finite_repeat_last_pass_break_and_restart():
    # D2共三轮；最后轮FD跳过第二音符，一共五音而非六音。
    player = sequence("fe d0 300101 fd 310101 d2 ff")
    result = player.run()
    assert len([e for e in result["events"] if e[1] == 0xB0 and e[2] & 0x20]) == 5
    assert [m["kind"] for m in result["markers"]] == ["restart", "conditional_end"]
    assert result["markers"][-1]["restart_offset"] == 1123
    assert result["frames"] - result["end_frame"] == 96000


def test_zero_gate_rest_zero_length_256_ticks_and_zero_tempo_preserves_phase():
    player = sequence("f200 300000 ff")
    player.sequence_phase = 123
    player.next_note(player.voices[0])
    assert player.sequence_phase == 123
    for _ in range(255):
        player.sequence_tick()
    assert player.voices[0].cursor != 0
    player.sequence_tick()
    assert player.voices[0].cursor == 0
    assert not any(
        register == 0xB0 and value & 32 for _, register, value in player.events
    )


def test_mixed_loop_rejects_different_end_or_start():
    markers = []
    for voice in range(2):
        markers.extend(
            [
                {"slot": voice, "kind": "restart", "source_offset": 10, "frame": 3},
                {
                    "slot": voice,
                    "kind": "conditional_end",
                    "restart_offset": 11,
                    "frame": 20,
                },
            ]
        )
    assert loop_bounds(markers) == (3, 20)
    markers[-1]["frame"] = 21
    assert loop_bounds(markers) == (None, None)
    markers[-1]["frame"] = 20
    markers[2]["frame"] = 4
    assert loop_bounds(markers) == (None, None)


def test_all_music_requests_and_noop():
    raw = bytes(list(range(22, 0, -1)) + [0, 0])
    expected = [
        {
            "request_ID": n,
            "table_file_offset": n,
            "driver_AL": v,
            "resource_row": v - 1 if v else None,
        }
        for n, v in enumerate(raw)
    ]
    rows = request_map(raw, expected)
    assert rows[0]["track_id"] == "MOD01:DOS-CH:D2.MML:ROW:21"
    assert all(r["no_op"] and r["track_id"] is None for r in rows[22:])
    with pytest.raises(ValueError):
        request_map(bytes(24), expected)


def test_remaster_copy_validates_real_frames_hash_and_loop(tmp_path):
    from tools.content import music
    import json
    from pathlib import Path

    repo = Path(__file__).resolve().parents[2]
    tracks = music.copy_remaster(tmp_path, repo, ())
    # 前 22 行按 D2 行号对应原版请求，其后只能是按稳定 ID 查找的剧情配乐（STORY:*）
    # 与原创配乐（ORIG:*，按候选表与原曲轮换）
    ids = [
        row["id"]
        for row in json.loads(
            (repo / "content/music/remaster/index.json").read_text(encoding="utf-8")
        )["tracks"]
    ]
    if any(identifier.startswith("MOD01:") for identifier in ids):
        assert ids[:22] == [f"MOD01:DOS-CH:D2.MML:ROW:{n}" for n in range(22)]
        assert all(
            identifier.startswith(("STORY:", "ORIG:")) for identifier in ids[22:]
        )
        assert len(tracks) == 22
        assert tracks[11]["loop_available"] is False
    else:
        # 开源分支仅入库 11 首纯原创配乐，原版 22 首交响曲由本地构建脚本从 D2.MML 生成。
        assert len(ids) >= 11
        assert all(identifier.startswith("ORIG:") for identifier in ids)
        assert tracks == []
    for row in json.loads(
        (repo / "content/music/remaster/index.json").read_text(encoding="utf-8")
    )["tracks"]:
        assert (tmp_path / "data/music/remaster" / row["file"]).is_file()
        assert row["loop_end_frame"] == row["frames"] or not row["loop_available"]
    assert (
        json.loads(
            (tmp_path / "data/music/remaster/index.json").read_text(encoding="utf-8")
        )["sample_rate"]
        == 48000
    )
    assert (
        tmp_path / "data/music/remaster/licenses/musescore_general_license.md"
    ).is_file()
    # 原创配乐候选表随交响版一起进 data（曲子文件可稍后入库）。
    assert (tmp_path / "data/music/remaster/pool.json").read_bytes() == (
        repo / "content/music/remaster/pool.json"
    ).read_bytes()


def test_remaster_rejects_index_frame_hash_and_path_corruption(tmp_path):
    from tools.content import music
    import json
    import shutil
    from pathlib import Path

    source = Path(__file__).resolve().parents[2] / "content/music/remaster"
    target = tmp_path / "repo/content/music/remaster"
    shutil.copytree(source, target)
    index = json.loads((target / "index.json").read_text(encoding="utf-8"))
    for key, value in [
        ("frames", 1),
        ("sha256", "0" * 64),
        ("file", "../track_00.ogg"),
        ("loop_end_frame", 3),
    ]:
        changed = json.loads(json.dumps(index))
        changed["tracks"][0][key] = value
        (target / "index.json").write_text(json.dumps(changed), encoding="utf-8")
        with pytest.raises(ValueError):
            music.copy_remaster(tmp_path / "out", tmp_path / "repo", ())
