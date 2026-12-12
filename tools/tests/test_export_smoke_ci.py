"""验收：无（导出冒烟运行器自检）
CI失败门与下载完整性；不请求网络、不导出原版数据。
"""

import hashlib
from pathlib import Path
import subprocess

import pytest

from tools.ci.make_synthetic_content import generate
from tools.ci.prepare_godot import verify_sha512
from tools.ci.smoke_export import TITLE_READY, smoke


def test_official_sha512_rejects_missing_and_changed_download(tmp_path):
    archive = tmp_path / "godot.zip"
    archive.write_bytes(b"official fixture")
    sums = hashlib.sha512(archive.read_bytes()).hexdigest() + "  godot.zip\n"
    verify_sha512(archive, sums)
    archive.write_bytes(b"changed")
    with pytest.raises(ValueError, match="SHA512"):
        verify_sha512(archive, sums)
    with pytest.raises(ValueError, match="缺少"):
        verify_sha512(archive, "")


def test_generator_refuses_existing_content_before_launch(tmp_path):
    data = tmp_path / "data"
    data.mkdir()
    (data / "manifest.json").write_text("real content", encoding="utf-8")
    with pytest.raises(ValueError, match="覆盖"):
        generate(tmp_path, "must-not-launch", data)
    assert (data / "manifest.json").read_text(encoding="utf-8") == "real content"


@pytest.mark.parametrize(
    ("code", "log", "accepted"),
    [
        (0, TITLE_READY, True),
        (0, "waiting", False),
        (1, TITLE_READY, False),
        (0, TITLE_READY + "\nERROR: broken", False),
        (0, TITLE_READY + "\nSCRIPT ERROR: broken", False),
    ],
)
def test_exported_binary_requires_title_marker_clean_log_and_zero_exit(
    tmp_path, monkeypatch, code, log, accepted
):
    captured = []

    def run(arguments, **kwargs):
        captured.append((arguments, kwargs))
        return subprocess.CompletedProcess(arguments, code, log)

    monkeypatch.setattr(subprocess, "run", run)
    if accepted:
        assert smoke(tmp_path / "game.exe") == TITLE_READY
    else:
        with pytest.raises(RuntimeError):
            smoke(tmp_path / "game.exe")
    assert captured[0][0][-2:] == ["--", "--smoke-title"]
    assert captured[0][1]["timeout"] == 60


def test_exported_binary_timeout_is_failure(tmp_path, monkeypatch):
    def run(arguments, **kwargs):
        raise subprocess.TimeoutExpired(arguments, kwargs["timeout"])

    monkeypatch.setattr(subprocess, "run", run)
    with pytest.raises(subprocess.TimeoutExpired):
        smoke(tmp_path / "game.exe")


def test_macos_app_uses_actual_bundle_binary(tmp_path, monkeypatch):
    app = tmp_path / "game.app"
    executable = app / "Contents/MacOS/game"
    executable.parent.mkdir(parents=True)
    executable.touch()

    def run(arguments, **_kwargs):
        assert Path(arguments[0]) == executable.resolve()
        return subprocess.CompletedProcess(arguments, 0, TITLE_READY)

    monkeypatch.setattr(subprocess, "run", run)
    assert smoke(app) == TITLE_READY


def test_clean_checkout_gitkeep_does_not_block_synthetic_generation(
    tmp_path, monkeypatch
):
    data = tmp_path / "data"
    data.mkdir()
    (data / ".gitkeep").touch()
    launched = []

    def run(arguments, **_kwargs):
        launched.append(arguments)
        marker = "NK2_SYNTHETIC_CONTENT_READY" if "-s" in arguments else "imported"
        return subprocess.CompletedProcess(arguments, 0, marker, "")

    monkeypatch.setattr(subprocess, "run", run)
    assert "NK2_SYNTHETIC_CONTENT_READY" in generate(tmp_path, "godot", data)
    assert len(launched) == 2
    assert not (data / ".gitkeep").exists()
