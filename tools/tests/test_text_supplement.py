"""需求：REQ-M02-TEXT   验收：ACC-M02-TEXT、ACC-X-CONTENT
新增转录必须匹配原件，不能覆盖已审语料；简体仍走统一转换。
"""

import pytest
from tools.content.text import supplemental_rows
from tools.content.sources import sha


def test_alias_compares_source_and_target_bytes_including_nul():
    from tools.content.text import referenced_supplement

    source = b"\x91\x92\0\x91\x92\0"
    row = {
        "text_id": "dos-zh:MAIN.EXE:byte:00000003",
        "source": "MAIN.EXE",
        "offset": 3,
        "raw_hex": "9192",
    }
    spec = {
        "source": "MAIN.EXE",
        "source_sha256": sha(source),
        "entries": [],
        "aliases": [
            {"offset": 0, "text_id": row["text_id"], "span_sha256": sha(source[:3])}
        ],
    }
    assert referenced_supplement(source, spec, [row]) == []
    for bad in (
        b"\x91\x93\0\x91\x92\0",
        b"\x91\x92!\x91\x92\0",
        b"\x91\x92\0\x91\x92!",
    ):
        # 更新文件锁，仍必须被逐字节/NUL门拒绝，不能只检查整件SHA。
        spec["source_sha256"] = sha(bad)
        with pytest.raises(ValueError, match="别名"):
            referenced_supplement(bad, spec, [row])


def sample():
    source = b"\x00\x91\x92\x00"
    supplement = {
        "source": "MAIN.EXE",
        "source_sha256": sha(source),
        "entries": [{"offset": 1, "raw_hex": "9192", "transcription": "字"}],
    }
    return source, supplement


def test_source_sha_and_exact_span_required_without_verify_flag():
    source, supplement = sample()
    assert (
        supplemental_rows(source, supplement, [])[0]["text_id"]
        == "dos-zh:MAIN.EXE:byte:00000001"
    )
    with pytest.raises(ValueError, match="SHA"):
        supplemental_rows(b"different", supplement, [])
    supplement["entries"][0]["raw_hex"] = "9193"
    with pytest.raises(ValueError, match="字节"):
        supplemental_rows(source, supplement, [])


def test_overlap_with_published_or_supplemental_transcriptions_is_rejected():
    source, supplement = sample()
    with pytest.raises(ValueError, match="覆盖"):
        supplemental_rows(
            source, supplement, [{"source": "MAIN.EXE", "offset": 0, "raw_hex": "0091"}]
        )
    supplement["entries"] *= 2
    with pytest.raises(ValueError, match="覆盖"):
        supplemental_rows(source, supplement, [])


def test_metadata_only_supplement_checks_each_reused_character():
    from tools.content.text import referenced_supplement

    source = b"\x91\x92\x93\x94\0"
    row = {
        "text_id": "old",
        "source": "OTHER",
        "raw_hex": "93949192",
        "offset": 0,
        "verified_transcription_text": "BA",
    }
    refs = [
        {
            "text_id": "old",
            "byte_offset": off,
            "character_index": char,
            "span_sha256": sha(bytes.fromhex(row["raw_hex"])),
        }
        for off, char in [(2, 1), (0, 0)]
    ]
    spec = {
        "source": "MAIN.EXE",
        "source_sha256": sha(source),
        "entries": [
            {
                "offset": 0,
                "length": 4,
                "span_sha256": sha(source[:4]),
                "characters": refs,
            }
        ],
    }
    assert (
        referenced_supplement(source, spec, [row])[0]["verified_transcription_text"]
        == "AB"
    )
    refs[0]["byte_offset"] = 0
    with pytest.raises(ValueError, match="字码"):
        referenced_supplement(source, spec, [row])
    refs[0]["byte_offset"] = 2
    with pytest.raises(ValueError, match="终止符"):
        referenced_supplement(source[:-1] + b"!", spec, [row])
    spec["entries"][0]["span_sha256"] = "bad"
    with pytest.raises(ValueError, match="跨度SHA"):
        referenced_supplement(source, spec, [row])
