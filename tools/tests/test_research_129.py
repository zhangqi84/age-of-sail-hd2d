"""验收：无（离线研究候选解码器与只读保护自检）
#129：范围拼接保留边界，跳过无效字码，拒绝循环与原件写入。
"""

import pytest

from tools.content.research_129 import (
    build,
    candidate_codes,
    grid_rect,
    page_step,
    rendered_page,
    selector_code_valid,
    unicode_candidates,
    digest,
)


def test_candidate_gap_and_inclusive_jump_boundary():
    # 先发当前码再跳转；不能把jump_from改成开区间。
    assert candidate_codes(0x92B2, 0xB033, 0x92B4, 0xB030) == [
        0x92B2,
        0x92B3,
        0x92B4,
        0xB030,
        0xB031,
        0xB032,
    ]


def test_candidate_invalid_trails_and_alternative_kana():
    assert candidate_codes(0x9238, 0x9243, 0xFFFF, 0xFFFF) == [
        0x9238,
        0x9239,
        0x9241,
        0x9242,
    ]
    assert candidate_codes(0x82A0, 0x82F4, 0xFFFF, 0xFFFF) == list(
        range(0x82A0, 0x82F4)
    )


def test_candidate_cycles_rejected():
    with pytest.raises(ValueError, match="循环"):
        candidate_codes(0x9230, 0x9243, 0x9232, 0x9230)


def test_renderer_skips_boundary_but_page_step_keeps_it():
    assert rendered_page(0x92B2, 0x92B2, 0xB033, 0x92B4, 0xB030) == [
        0x92B2,
        0x92B3,
        0xB030,
        0xB031,
        0xB032,
    ]
    # 原第一字类只有两个候选；基础分页步进在两码循环内前进60次，回原页。
    assert page_step(0x92A0, 0x92A2, 0x92A0, 1) == 0x92A0
    assert selector_code_valid(0xD8FD)


def test_camera_parity_preserves_world_column_offset():
    assert grid_rect(0, 0, 0) == [0, 0, 32, 32]
    assert grid_rect(1, 0, 0) == [32, 16, 64, 48]
    assert grid_rect(0, 0, 1) == [0, 16, 32, 48]
    assert grid_rect(1, 0, 1) == [32, 0, 64, 32]


def test_readonly_inputs_and_wrong_identity_create_no_output(tmp_path):
    source = tmp_path / "source"
    source.mkdir()
    (source / "MAIN.EXE").write_bytes(b"wrong-version")
    with pytest.raises(ValueError, match="只读"):
        build(source, tmp_path / "research", source / "output", True)
    output = tmp_path / "output"
    with pytest.raises(ValueError, match="SHA"):
        build(source, tmp_path / "research", output, True)
    assert not output.exists()


def test_unicode_reuse_requires_exact_readback_and_excludes_conflicts():
    raw = bytes.fromhex("92a092a1")
    row = {
        "source_verified": True,
        "source": "fake",
        "source_file_sha256": digest(raw),
        "raw_hex": raw.hex(),
        "span_sha256": digest(raw),
        "offset": 0,
        "verified_transcription_text": "甲乙",
        "control_token_ids": [],
        "text_id": "verified:fake",
    }
    found, conflicts = unicode_candidates([row], lambda name: raw)
    assert not conflicts and found[0x92A0]["unicode"] == "甲"
    assert found[0x92A1]["source"]["code_file_offset"] == 2
    changed = {**row, "verified_transcription_text": "丙乙"}
    found, conflicts = unicode_candidates([row, changed], lambda name: raw)
    assert conflicts == {0x92A0} and 0x92A0 not in found
    with pytest.raises(ValueError, match="跨度"):
        unicode_candidates([row], lambda name: b"wrong")
