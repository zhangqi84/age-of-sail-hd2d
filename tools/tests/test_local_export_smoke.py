"""验收：无（M7-29 本地三平台导出冒烟脚本自检）
不启动 Godot、不联网：替换 run 后检查各平台的命令、跳过与失败判定。
"""

import json
from pathlib import Path

import pytest

from tools.ci import local_export_smoke as smoke


def test_export_args_release_checks_art_only_for_desktop(tmp_path):
    desktop = smoke.export_args(
        "py", Path("p"), "godot", "macos", tmp_path, True, False
    )
    assert desktop[-3:] == ["--release", "--check-art", "--allow-text-gaps"]
    assert desktop[desktop.index("--preset") + 1] == "macOS"
    android = smoke.export_args(
        "py", Path("p"), "godot", "android", tmp_path, True, True
    )
    assert "--release" not in android
    assert android[-1] == "--allow-synthetic"


def test_remote_smoke_copies_exe_pck_and_runner():
    commands = smoke.remote_smoke_commands(
        "win", Path("/o/windows/NewKoukai2.exe"), "E:/x/1"
    )
    scp = commands[1]
    assert scp[0] == "scp"
    assert "/o/windows/NewKoukai2.exe" in scp and "/o/windows/NewKoukai2.pck" in scp
    assert scp[-1] == "win:E:/x/1/"
    assert commands[2][-1].endswith("--binary E:/x/1/NewKoukai2.exe")


def test_android_skipped_without_flag_and_failures_set_exit_code(tmp_path, monkeypatch):
    calls: list[list[str]] = []

    def fake_run(command, log):
        calls.append(command)
        # Windows 导出失败，其余成功。
        return 1 if "Windows Desktop" in command else 0

    monkeypatch.setattr(smoke, "run", fake_run)
    monkeypatch.setattr(smoke.platform, "system", lambda: "Darwin")
    out = tmp_path / "out"
    code = smoke.main(["--out", str(out), "--godot", "godot"])
    assert code == 1
    summary = json.loads((out / "local_export_smoke.json").read_text(encoding="utf-8"))
    rows = {row["platform"]: row for row in summary["platforms"]}
    assert rows["macos"]["export"] == "ok" and rows["macos"]["smoke"] == "ok"
    assert rows["windows"]["export"] == "failed"
    assert rows["android"]["export"] == "skipped"
    assert not any("Android" in command for command in calls)


def test_non_host_platform_export_only_and_output_dir_must_be_empty(
    tmp_path, monkeypatch
):
    monkeypatch.setattr(smoke, "run", lambda command, log: 0)
    monkeypatch.setattr(smoke.platform, "system", lambda: "Darwin")
    out = tmp_path / "out"
    assert smoke.main(["--out", str(out), "--platforms", "windows"]) == 0
    row = json.loads((out / "local_export_smoke.json").read_text(encoding="utf-8"))[
        "platforms"
    ][0]
    assert row["export"] == "ok" and row["smoke"] == "not_run" and "reason" in row
    assert (out / "windows").is_dir(), "导出前建好平台子目录"
    with pytest.raises(SystemExit):
        smoke.main(["--out", str(out), "--platforms", "windows"])
