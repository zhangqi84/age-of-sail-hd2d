"""从官方发布下载引擎和模板，校验SHA512后安装平台所需文件。"""

import argparse
import hashlib
import os
from pathlib import Path
import shutil
import stat
import sys
import time
import urllib.request
import zipfile


VERSION = "4.7.2-stable"
BASE = f"https://github.com/godotengine/godot-builds/releases/download/{VERSION}"
ENGINES = {
    "android": f"Godot_v{VERSION}_linux.x86_64.zip",
    "windows": f"Godot_v{VERSION}_win64.exe.zip",
    "macos": f"Godot_v{VERSION}_macos.universal.zip",
}
TEMPLATES = f"Godot_v{VERSION}_export_templates.tpz"


def download(name: str, cache: Path) -> Path:
    target = cache / name
    if not target.is_file():
        for attempt in range(3):
            temporary = target.with_suffix(target.suffix + ".download")
            try:
                with (
                    urllib.request.urlopen(f"{BASE}/{name}", timeout=120) as source,
                    temporary.open("wb") as output,
                ):
                    shutil.copyfileobj(source, output)
                temporary.replace(target)
                break
            except OSError:
                temporary.unlink(missing_ok=True)
                if attempt == 2:
                    raise
                time.sleep(2)
    return target


def verify_sha512(path: Path, sums: str) -> None:
    expected = None
    for line in sums.splitlines():
        parts = line.split()
        if len(parts) == 2 and parts[1].lstrip("*") == path.name:
            expected = parts[0].lower()
            break
    if expected is None or len(expected) != 128:
        raise ValueError(f"官方SHA512清单缺少: {path.name}")
    with path.open("rb") as source:
        actual = hashlib.file_digest(source, "sha512").hexdigest()
    if actual != expected:
        raise ValueError(f"SHA512不符: {path.name}")


def template_directory(platform: str) -> Path:
    if platform == "windows":
        return Path(os.environ["APPDATA"]) / "Godot/export_templates/4.7.2.stable"
    if platform == "macos":
        return (
            Path.home()
            / "Library/Application Support/Godot/export_templates/4.7.2.stable"
        )
    if platform == "android":
        data_home = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"))
        return data_home / "godot/export_templates/4.7.2.stable"
    raise ValueError(f"不支持的平台: {platform}")


def prepare(platform: str, cache: Path) -> Path:
    cache = cache.resolve()
    cache.mkdir(parents=True, exist_ok=True)
    (cache / ".gdignore").touch()
    sums = download("SHA512-SUMS.txt", cache).read_text(encoding="utf-8")
    engine = download(ENGINES[platform], cache)
    templates = download(TEMPLATES, cache)
    verify_sha512(engine, sums)
    verify_sha512(templates, sums)
    unpacked = cache / "engine"
    unpacked.mkdir(exist_ok=True)
    with zipfile.ZipFile(engine) as archive:
        archive.extractall(unpacked)
    if platform == "windows":
        binary = unpacked / f"Godot_v{VERSION}_win64_console.exe"
        names = [
            "windows_debug_x86_64.exe",
            "windows_release_x86_64.exe",
            "windows_debug_x86_64_console.exe",
            "windows_release_x86_64_console.exe",
            "version.txt",
        ]
    elif platform == "macos":
        binary = unpacked / "Godot.app/Contents/MacOS/Godot"
        names = ["macos.zip", "version.txt"]
        binary.chmod(binary.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    else:
        binary = unpacked / f"Godot_v{VERSION}_linux.x86_64"
        names = ["android_debug.apk", "android_release.apk", "version.txt"]
        binary.chmod(binary.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    destination = template_directory(platform)
    destination.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(templates) as archive:
        for name in names:
            with (
                archive.open("templates/" + name) as source,
                (destination / name).open("wb") as output,
            ):
                shutil.copyfileobj(source, output)
    if not binary.is_file():
        raise FileNotFoundError(binary)
    return binary


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--platform", choices=ENGINES, required=True)
    parser.add_argument("--cache", type=Path, default=Path(".ci-godot-export"))
    args = parser.parse_args()
    binary = prepare(args.platform, args.cache)
    print(f"已校验引擎与导出模板: {binary}")
    if "GITHUB_OUTPUT" in os.environ:
        with Path(os.environ["GITHUB_OUTPUT"]).open("a", encoding="utf-8") as output:
            output.write(f"godot={binary}\n")
    else:
        print(binary, file=sys.stdout)


if __name__ == "__main__":
    main()
