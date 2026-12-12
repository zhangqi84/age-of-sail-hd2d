"""运行真实导出程序，限定60秒并验证标题标记及日志失败门。"""

import argparse
from pathlib import Path
import subprocess


TITLE_READY = "NK2_SMOKE_TITLE_READY"


def smoke(binary: Path, timeout: int = 60) -> str:
    if binary.suffix == ".app":
        executables = sorted((binary / "Contents/MacOS").iterdir())
        if len(executables) != 1:
            raise ValueError("macOS导出程序入口不唯一")
        binary = executables[0]
    result = subprocess.run(
        [
            str(binary.resolve()),
            "--headless",
            "--rendering-method",
            "gl_compatibility",
            "--",
            "--smoke-title",
        ],
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
    )
    if (
        result.returncode
        or TITLE_READY not in result.stdout
        or "ERROR:" in result.stdout
    ):
        raise RuntimeError(result.stdout or f"启动失败: {result.returncode}")
    return result.stdout


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", type=Path, required=True)
    args = parser.parse_args()
    print(smoke(args.binary), end="")


if __name__ == "__main__":
    main()
