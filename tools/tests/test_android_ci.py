"""验收：无（Android工具链准备与路径保护自检）
Android CI 安装及隔离配置回归，不替代运行器实际 APK 导出。
"""

import hashlib
from pathlib import Path
import zipfile

import pytest

from tools.ci import prepare_android, prepare_godot


def test_android_installs_verified_linux_engine_and_apk_templates(
    tmp_path, monkeypatch
):
    cache = tmp_path / "cache"
    cache.mkdir()
    engine_name = prepare_godot.ENGINES["android"]
    binary_name = f"Godot_v{prepare_godot.VERSION}_linux.x86_64"
    with zipfile.ZipFile(cache / engine_name, "w") as archive:
        archive.writestr(binary_name, b"linux-test-engine")
    with zipfile.ZipFile(cache / prepare_godot.TEMPLATES, "w") as archive:
        archive.writestr("templates/android_debug.apk", b"debug-template")
        archive.writestr("templates/android_release.apk", b"release-template")
        archive.writestr("templates/version.txt", b"4.7.2.stable")
    sums = "".join(
        f"{hashlib.sha512((cache / name).read_bytes()).hexdigest()}  {name}\n"
        for name in (engine_name, prepare_godot.TEMPLATES)
    )
    (cache / "SHA512-SUMS.txt").write_text(sums, encoding="utf-8")
    data_home = tmp_path / "data"
    monkeypatch.setenv("XDG_DATA_HOME", str(data_home))
    binary = prepare_godot.prepare("android", cache)
    assert binary.read_bytes() == b"linux-test-engine"
    target = data_home / "godot/export_templates/4.7.2.stable"
    assert (target / "android_debug.apk").read_bytes() == b"debug-template"
    assert (target / "android_release.apk").read_bytes() == b"release-template"
    # 已缓存的文件也必须重新校验，损坏时不能继续解包。
    (cache / engine_name).write_bytes(b"tampered")
    with pytest.raises(ValueError, match="SHA512不符"):
        prepare_godot.prepare("android", cache)


def test_android_settings_quote_paths_and_refuse_existing_settings(tmp_path):
    sdk = tmp_path / "android sdk"
    java = tmp_path / "java sdk"
    for path in (sdk / "platform-tools/adb", java / "bin/java"):
        path.parent.mkdir(parents=True)
        path.touch()
    config_home = tmp_path / "config"
    settings = prepare_android.configure(config_home, sdk, java)
    text = settings.read_text(encoding="utf-8")
    assert 'type="EditorSettings"' in text
    assert f'export/android/android_sdk_path = "{sdk.as_posix()}"' in text
    assert f'export/android/java_sdk_path = "{java.as_posix()}"' in text
    assert "keystore" not in text
    with pytest.raises(FileExistsError):
        prepare_android.configure(config_home, sdk, java)
    assert settings.read_text(encoding="utf-8") == text


def test_android_missing_sdk_fails_before_writing_settings(tmp_path):
    with pytest.raises(FileNotFoundError, match="SDK 工具缺失"):
        prepare_android.configure(tmp_path / "config", tmp_path / "sdk", Path("jdk"))
    assert not (tmp_path / "config").exists()
