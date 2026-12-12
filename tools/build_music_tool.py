"""编译已锁定的离线OPL/Vorbis工具；不下载源文件，不安装运行时依赖。"""

import argparse
import hashlib
import json
import subprocess
from pathlib import Path


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def native_path(path: Path, wsl: str) -> str:
    if not wsl:
        return str(path.resolve())
    return subprocess.check_output(
        ["wsl", "-d", wsl, "--exec", "wslpath", "-a", str(path.resolve())], text=True
    ).strip()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--nuked-source", type=Path, required=True)
    parser.add_argument(
        "--include", type=Path, required=True, help="vorbis/ogg开发头文件目录"
    )
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--wsl", default="")
    parser.add_argument("--compiler", default="cc")
    args = parser.parse_args()
    root = Path(__file__).resolve().parent
    lock = json.loads(
        (root / "content/music-tools.lock.json").read_text(encoding="utf-8")
    )
    for name, expected in lock["nuked_opl3"]["files"].items():
        if sha(args.nuked_source / name) != expected:
            raise ValueError("Nuked源文件SHA不一致：" + name)
    if args.output.exists():
        raise ValueError("输出已存在；请使用新路径")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    prefix = ["wsl", "-d", args.wsl, "--exec"] if args.wsl else []
    # libogg无版本查询API：WSL使用实际系统库的软件包版本，其他平台用链接配置版本。
    ogg_command = (
        ["dpkg-query", "-W", "-f=${Version}", "libogg0"]
        if args.wsl
        else ["pkg-config", "--modversion", "ogg"]
    )
    ogg_version = subprocess.check_output(prefix + ogg_command, text=True).strip()
    if ogg_version.split("-", 1)[0] != lock["libogg"]["version"]:
        raise ValueError("libogg版本不匹配：" + ogg_version)
    command = prefix + [
        args.compiler,
        "-O2",
        "-std=c99",
        "-Wall",
        "-Wextra",
        "-I" + native_path(args.nuked_source, args.wsl),
        "-I" + native_path(args.include, args.wsl),
        native_path(root / "content/opl_render.c", args.wsl),
        native_path(args.nuked_source / "opl3.c", args.wsl),
    ]
    command += (
        ["-Wl,-l:libvorbisenc.so.2", "-Wl,-l:libvorbis.so.0", "-Wl,-l:libogg.so.0"]
        if args.wsl
        else ["-lvorbisenc", "-lvorbis", "-logg"]
    )
    command += ["-lm", "-o", native_path(args.output, args.wsl)]
    subprocess.run(command, check=True)
    metadata = {
        "binary_sha256": sha(args.output),
        "wrapper_sha256": sha(root / "content/opl_render.c"),
        "lock_sha256": sha(root / "content/music-tools.lock.json"),
        "compiler": subprocess.check_output(
            prefix + [args.compiler, "--version"], text=True
        ).splitlines()[0],
        "wsl": args.wsl,
        "libogg_version": ogg_version,
        "libogg_version_source": "dpkg-query libogg0" if args.wsl else "pkg-config ogg",
        "version": json.loads(
            subprocess.check_output(
                prefix + [native_path(args.output, args.wsl), "version"], text=True
            )
        ),
    }
    if "1.3.7" not in metadata["version"]["vorbis"]:
        raise ValueError("libvorbis版本不匹配")
    args.output.with_suffix(".json").write_text(
        json.dumps(metadata, indent=2) + "\n", encoding="utf-8"
    )


if __name__ == "__main__":
    main()
