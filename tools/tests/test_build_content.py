"""需求：REQ-M01-IDENTITY   验收：ACC-M01-IDENTITY、ACC-X-CONTENT
ACC-M01-IDENTITY：合成来源、输出边界与完整校验链路。
"""

import hashlib
import json
import struct
from pathlib import Path

import pytest

from tools import build_content as content
from tools.content.ls11 import Member


def test_input_fingerprint_mismatch(tmp_path: Path) -> None:
    (tmp_path / "sample").write_bytes(b"changed")
    with pytest.raises(ValueError, match="SHA"):
        content.check_hashes(tmp_path, {"sample": "0" * 64})


def test_indexed_representation_is_not_decoded_oracle() -> None:
    row = {
        "packed_offset": 10,
        "packed_bytes": 3,
        "representation": {
            "format": "R8-index",
            "bytes": 3,
            "sha256": hashlib.sha256(b"abc").hexdigest(),
        },
    }
    assert (
        content.verify_member(Member(0, 10, 3, 3, b"abc"), row) == "缺少解压字节期望值"
    )


@pytest.fixture
def sources(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> tuple[Path, Path, Path]:
    repo, original, research = [
        tmp_path / name for name in ("repo", "original", "research")
    ]
    original.mkdir()
    (repo / "docs/inputs").mkdir(parents=True)
    (repo / "tests/oracles/content").mkdir(parents=True)
    (research / "resource-catalog/dos-v1").mkdir(parents=True)
    # 手工构造存储成员，期望文本直接来自夹具，不由解码器生成。
    source = b"LS11" + bytes(12) + bytes(range(256))
    source += struct.pack(">III", 3, 3, 0x120) + bytes(4) + b"abc"
    (original / "SAMPLE.LZW").write_bytes(source)
    digest = hashlib.sha256(source).hexdigest()
    (repo / "docs/inputs/original-files.sha256").write_text(f"{digest}  SAMPLE.LZW\n")
    catalog = b'{"resources":[]}'
    (research / "resource-catalog/dos-v1/catalog.json").write_bytes(catalog)
    (repo / "docs/inputs/research-exports.sha256").write_text(
        f"{hashlib.sha256(catalog).hexdigest()}  exports/resource-catalog/dos-v1/catalog.json\n"
    )
    row = {
        "file": "SAMPLE.LZW",
        "member": 0,
        "magic": "LS11",
        "directory_offset": 0x110,
        "packed_offset": 0x120,
        "packed_bytes": 3,
        "unpacked_bytes": 3,
        "unpacked_sha256": hashlib.sha256(b"abc").hexdigest(),
        "source_file_sha256": digest,
        "resource_id": "SYNTHETIC:0",
    }
    (repo / "tests/oracles/content/ls_members.json").write_text(
        json.dumps({"count": 1, "members": [row]})
    )
    monkeypatch.setattr(content, "REPO", repo)
    return repo, original, research


def test_complete_build_and_refuse_overwrite(sources: tuple[Path, Path, Path]) -> None:
    repo, original, research = sources
    report = content.build(repo, original, research, True)
    assert report["verified"] is True
    output = repo / "build/members/sample.lzw/000.bin"
    assert output.read_bytes() == b"abc"
    with pytest.raises(ValueError, match="已存在"):
        content.build(repo, original, research, True)
    assert output.read_bytes() == b"abc"


def test_readonly_overlap_rejected(sources: tuple[Path, Path, Path]) -> None:
    _, original, research = sources
    with pytest.raises(ValueError, match="重叠"):
        content.build(original, original, research, True)
    assert not (original / "build").exists()


def test_changed_input_writes_nothing(sources: tuple[Path, Path, Path]) -> None:
    repo, original, research = sources
    (original / "SAMPLE.LZW").write_bytes(b"changed")
    with pytest.raises(ValueError, match="SHA"):
        content.build(repo, original, research, True)
    assert not (repo / "build").exists()


def test_cli_reports_verification_failure(
    sources: tuple[Path, Path, Path], monkeypatch: pytest.MonkeyPatch
) -> None:
    repo, original, research = sources
    oracle = repo / "tests/oracles/content/ls_members.json"
    data = json.loads(oracle.read_text())
    data["members"][0]["unpacked_sha256"] = "0" * 64
    oracle.write_text(json.dumps(data))
    monkeypatch.setattr(
        "sys.argv",
        [
            "build_content",
            "--project",
            str(repo),
            "--original",
            str(original),
            "--research",
            str(research),
            "--only",
            "ls",
            "--verify",
        ],
    )
    assert content.main() == 1
    report = json.loads(
        (repo / "build/members/members.json").read_text(encoding="utf-8")
    )
    assert report["verified"] is False
    assert report["exceptions"][0]["reason"] == "解压长度或 SHA 不一致"


def test_cli_summary_explicitly_marks_unverified_and_saves_full_report(
    sources: tuple[Path, Path, Path],
    monkeypatch: pytest.MonkeyPatch,
    capsys: pytest.CaptureFixture,
) -> None:
    repo, original, research = sources
    monkeypatch.setattr(
        "sys.argv",
        [
            "build_content",
            "--project",
            str(repo),
            "--original",
            str(original),
            "--research",
            str(research),
            "--only",
            "ls",
        ],
    )
    assert content.main() == 0
    summary = json.loads(capsys.readouterr().out)
    assert summary["steps"]["ls"]["verification_status"] == "未核验"
    assert summary["steps"]["ls"]["verified"] is False
    assert "members" not in summary["steps"]["ls"]
    full = json.loads((repo / "build/content-report.json").read_text(encoding="utf-8"))
    assert full["ls"]["member_count"] == 1
    assert full["ls"]["members"]


def test_cli_exits_nonzero_when_story_tables_are_invalid(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture
) -> None:
    """11-15 #1369：speaker_overrides 校验失败时构建必须非零退出，不能被当成完整数据。"""
    from tools.story import stage_tables

    story = tmp_path / "content/story"
    story.mkdir(parents=True)
    repo_story = Path(__file__).resolve().parents[2] / "content/story"
    for name in ("speakers", "speaker_defaults.json"):
        source = repo_story / name
        target = story / name
        if source.is_dir():
            target.mkdir()
            for item in source.iterdir():
                (target / item.name).write_bytes(item.read_bytes())
        else:
            target.write_bytes(source.read_bytes())
    (story / "speaker_overrides.json").write_text(
        json.dumps({"lines": {"t:bad": {"name": "ui:facility.shipwright"}}}),
        encoding="utf-8",
    )

    def fake_run_steps(*_args: object) -> dict:
        stage_tables.build_stage(tmp_path)
        return {}

    monkeypatch.setattr(content, "run_steps", fake_run_steps)
    monkeypatch.setattr(
        "sys.argv", ["build_content", "--project", str(tmp_path), "--only", "story"]
    )
    with pytest.raises(SystemExit) as exited:
        content.main()
    assert exited.value.code == 1
    assert "name 必须是 story: 文本键或 null" in capsys.readouterr().err
