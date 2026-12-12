"""通过项目唯一SyntheticData夹具生成可被正式入口装载的合成CI内容。"""

import argparse
from pathlib import Path
import subprocess


READY = "NK2_SYNTHETIC_CONTENT_READY"


def generate(project: Path, godot: str, output: Path) -> str:
    project = project.resolve()
    output = output.resolve()
    if output.exists():
        if not output.is_dir() or any(
            path.name != ".gitkeep" or not path.is_file() for path in output.iterdir()
        ):
            raise ValueError(
                "合成输出目录必须不存在、为空或仅含.gitkeep，拒绝覆盖已有内容"
            )
        # clean checkout只跟踪占位文件；只删除这个准确路径，真实内容不作清理。
        (output / ".gitkeep").unlink(missing_ok=True)
    arguments = [godot, "--headless", "--path", str(project)]
    for command, marker in (
        ([*arguments, "--editor", "--quit"], None),
        (
            [
                *arguments,
                "-s",
                "res://tools/ci/make_synthetic_content.gd",
                "--",
                "--output",
                str(output),
            ],
            READY,
        ),
    ):
        result = subprocess.run(
            command,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=120,
        )
        log = result.stdout + result.stderr
        if result.returncode or "ERROR:" in log or (marker and marker not in log):
            raise RuntimeError(log)
    return log


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--project", type=Path, default=Path(__file__).resolve().parents[2]
    )
    parser.add_argument("--godot", required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    print(generate(args.project, args.godot, args.output), end="")


if __name__ == "__main__":
    main()
