"""为隔离的 Linux CI 写入 Godot Android SDK/JDK 编辑器设置，不写签名凭据。"""

import argparse
import json
from pathlib import Path


def configure(config_home: Path, android_sdk: Path, java_sdk: Path) -> Path:
    android_sdk = android_sdk.resolve()
    java_sdk = java_sdk.resolve()
    for path in (android_sdk / "platform-tools/adb", java_sdk / "bin/java"):
        if not path.is_file():
            raise FileNotFoundError(f"CI SDK 工具缺失: {path}")
    target = config_home / "godot/editor_settings-4.7.tres"
    if target.exists():
        raise FileExistsError(f"拒绝覆盖已有编辑器设置: {target}")
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(
        '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
        f"export/android/android_sdk_path = {json.dumps(android_sdk.as_posix())}\n"
        f"export/android/java_sdk_path = {json.dumps(java_sdk.as_posix())}\n",
        encoding="utf-8",
    )
    return target


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config-home", type=Path, required=True)
    parser.add_argument("--android-sdk", type=Path, required=True)
    parser.add_argument("--java-sdk", type=Path, required=True)
    args = parser.parse_args()
    print(f"Android 编辑器设置已生成: {configure(**vars(args))}")


if __name__ == "__main__":
    main()
