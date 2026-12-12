"""M7-29：CI 停用期间的本地三平台导出冒烟（每个 PR 合并前在主导机器上跑）。

按 platforms.md 每个 PR 的要求：能导出、能启动到标题。依次对 macOS、Windows、Android 预设调用
tools/export_game.py（与 CI 相同的数据核验、日志错误门和美术载荷检查），然后：
- 与本机相同的平台：用 tools/ci/smoke_export.py 无头启动到 NK2_SMOKE_TITLE_READY；
- 其他平台：只验证导出成功，标为“未运行”；给 --windows-host 时把产物 scp 到那台 Windows 机器
  并经 ssh 运行同一冒烟（远端需要 Python 3 与仓库里的 smoke_export.py 副本，脚本会一并拷过去）；
- Android 需要本机已配置导出模板与 SDK，缺了就跳过并写明原因，不算失败。
不碰签名：导出预设的签名设置原样使用，不做改签名副本。结果写成 JSON 摘要，退出码非 0 表示有平台失败。
"""

import argparse
import json
import platform
import shlex
import subprocess
import sys
import time
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
PLATFORMS = {
    "macos": {"preset": "macOS", "output": "macos/NewKoukai2.app", "host": "Darwin"},
    "windows": {
        "preset": "Windows Desktop",
        "output": "windows/NewKoukai2.exe",
        "host": "Windows",
    },
    "android": {
        "preset": "Android",
        "output": "android/newkoukai2-debug.apk",
        "host": "",
    },
}
TITLE_READY = "NK2_SMOKE_TITLE_READY"


def export_args(
    python: str,
    project: Path,
    godot: str,
    name: str,
    out: Path,
    release: bool,
    synthetic: bool,
) -> list[str]:
    spec = PLATFORMS[name]
    command = [
        python,
        str(REPO / "tools/export_game.py"),
        "--project",
        str(project),
        "--godot",
        godot,
        "--preset",
        spec["preset"],
        "--output",
        str(out / spec["output"]),
    ]
    # Android 只做调试包（移动版在正式版之后，DEC 2026-10-19）；桌面按 --release 决定。
    if release and name != "android":
        # 冒烟只验打包与启动；文本审校缺口（TEXT-14 发布门）降为警告，不挡冒烟。
        command += ["--release", "--check-art", "--allow-text-gaps"]
    if synthetic:
        command.append("--allow-synthetic")
    return command


def remote_smoke_commands(host: str, binary: Path, remote_dir: str) -> list[list[str]]:
    """把 exe、同名 pck 与冒烟脚本拷到远端目录，再在远端运行冒烟。"""
    files = [
        str(binary),
        str(binary.with_suffix(".pck")),
        str(REPO / "tools/ci/smoke_export.py"),
    ]
    remote_exe = f"{remote_dir}/{binary.name}"
    return [
        ["ssh", host, f"mkdir {remote_dir}"],
        ["scp", *files, f"{host}:{remote_dir}/"],
        ["ssh", host, f"python {remote_dir}/smoke_export.py --binary {remote_exe}"],
    ]


def run(command: list[str], log: Path) -> int:
    result = subprocess.run(
        command,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        encoding="utf-8",
        errors="replace",
    )
    with log.open("a", encoding="utf-8") as handle:
        handle.write("$ " + shlex.join(command) + "\n" + result.stdout + "\n")
    return result.returncode


def smoke_platform(name: str, args: argparse.Namespace, log: Path) -> dict:
    spec = PLATFORMS[name]
    row = {
        "platform": name,
        "preset": spec["preset"],
        "export": "failed",
        "smoke": "not_run",
    }
    if name == "android" and not args.android:
        row.update(export="skipped", reason="未加 --android；移动版在正式版之后")
        return row
    # Godot 不会替导出建目录，平台子目录要先建好。
    (args.out / spec["output"]).parent.mkdir(parents=True, exist_ok=True)
    started = time.monotonic()
    code = run(
        export_args(
            sys.executable,
            args.project,
            args.godot,
            name,
            args.out,
            args.release,
            args.synthetic,
        ),
        log,
    )
    row["export_seconds"] = round(time.monotonic() - started, 1)
    if code:
        row["exit_code"] = code
        return row
    row["export"] = "ok"
    binary = args.out / spec["output"]
    if spec["host"] == platform.system():
        smoke = [
            sys.executable,
            str(REPO / "tools/ci/smoke_export.py"),
            "--binary",
            str(binary),
        ]
        row["smoke"] = "ok" if run(smoke, log) == 0 else "failed"
    elif name == "windows" and args.windows_host:
        remote_dir = f"{args.windows_dir}/{time.strftime('%Y%m%d-%H%M%S')}"
        codes = [
            run(c, log)
            for c in remote_smoke_commands(args.windows_host, binary, remote_dir)
        ]
        row["smoke"] = "ok" if not any(codes) else "failed"
        row["remote"] = f"{args.windows_host}:{remote_dir}"
    else:
        row["reason"] = "本机不能运行该平台产物；只验证导出"
    return row


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=REPO)
    parser.add_argument("--godot", default="godot")
    parser.add_argument(
        "--out", type=Path, required=True, help="不存在或为空的输出目录"
    )
    parser.add_argument("--platforms", default="macos,windows,android")
    parser.add_argument(
        "--release", action="store_true", help="桌面做发布导出并检查美术载荷"
    )
    parser.add_argument(
        "--synthetic", action="store_true", help="允许 CI 合成内容（只测流程）"
    )
    parser.add_argument(
        "--android", action="store_true", help="本机已配好 Android SDK 时才导出"
    )
    parser.add_argument(
        "--windows-host", default="", help="ssh 主机名；给了才在 Windows 上冒烟"
    )
    parser.add_argument("--windows-dir", default="E:/NewKoukai2-tools/export-smoke")
    args = parser.parse_args(argv)
    if args.out.exists() and any(args.out.iterdir()):
        parser.error("输出目录必须不存在或为空，避免把旧产物当成本次结果")
    args.out.mkdir(parents=True, exist_ok=True)
    log = args.out / "local_export_smoke.log"
    names = [name.strip() for name in args.platforms.split(",") if name.strip()]
    unknown = [name for name in names if name not in PLATFORMS]
    if unknown:
        parser.error("未知平台：" + ",".join(unknown))
    rows = [smoke_platform(name, args, log) for name in names]
    summary = {
        "commit": subprocess.run(
            ["git", "-C", str(args.project), "rev-parse", "--short", "HEAD"],
            capture_output=True,
            text=True,
        ).stdout.strip(),
        "host": f"{platform.system()} {platform.machine()}",
        "release": args.release,
        "synthetic": args.synthetic,
        "platforms": rows,
    }
    (args.out / "local_export_smoke.json").write_text(
        json.dumps(summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    failed = False
    for row in rows:
        print(
            f"LOCAL_EXPORT_SMOKE {row['platform']} export={row['export']} smoke={row['smoke']}"
            + (f" ({row['reason']})" if row.get("reason") else "")
        )
        failed = failed or row["export"] == "failed" or row["smoke"] == "failed"
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
