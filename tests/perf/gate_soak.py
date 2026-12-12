"""交付门槛·两小时无崩溃（2026-11-22 主导派）：一条命令跑完长跑并给出“达标／不达标”。

夹具：tests/perf/soak_slice.gd --rotation，按圈轮换若昂三港循环 → 构造海战 → 构造单挑，
覆盖城市↔海上↔海战↔单挑，每圈丢弃会话后采样内存与对象。判定见 tests/perf/soak_summary.py 的 --verdict。

用法（默认带窗口；--headless 只看规则层与内存，不含真实渲染）：
  python tests/perf/gate_soak.py --godot <godot 可执行文件> --data <本次内容目录> --out <输出目录>
      [--minutes 120] [--size 1920x1080] [--headless]
只重算判定：python tests/perf/gate_soak.py --judge <输出目录> [--minutes 120]
输出：<输出目录>/soak.jsonl、soak.log、gate_soak.json；标准输出末行 GATE_SOAK overall=pass|fail。
退出码：0 达标，1 不达标。进程外层另设 minutes+20 分钟的超时，超时按卡死记不达标。
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import soak_summary  # noqa: E402


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"))
    parser.add_argument("--data")
    parser.add_argument("--out")
    parser.add_argument("--judge")
    parser.add_argument("--minutes", type=float, default=120.0)
    parser.add_argument("--size", default="1920x1080")
    parser.add_argument("--headless", action="store_true")
    args = parser.parse_args(argv)
    out = Path(args.judge or args.out or "")
    if not args.judge:
        if not args.data or not args.out:
            parser.error("要么 --judge <目录>，要么给 --data 与 --out")
        out.mkdir(parents=True, exist_ok=True)
        project = Path(__file__).resolve().parents[2]
        command = [args.godot]
        if args.headless:
            command.append("--headless")
        command += [
            "--path",
            str(project),
            "--script",
            "res://tests/perf/soak_slice.gd",
            "--",
        ]
        command += ["--data", args.data, "--minutes", f"{args.minutes:g}", "--rotation"]
        command += ["--size", args.size, "--out", str(out / "soak.jsonl")]
        print("运行：" + " ".join(command), flush=True)
        with (out / "soak.log").open("w", encoding="utf-8") as handle:
            try:
                code = subprocess.call(
                    command,
                    stdout=handle,
                    stderr=subprocess.STDOUT,
                    timeout=(args.minutes + 20) * 60,
                )
            except subprocess.TimeoutExpired:
                code = "timeout"
                handle.write("\nGATE_SOAK_TIMEOUT 进程超时未退出，按卡死记\n")
        print(f"  退出码 {code}", flush=True)
    jsonl = out / "soak.jsonl"
    if not jsonl.exists():
        print("没跑成：soak.jsonl 不存在")
        print("GATE_SOAK overall=fail problems=1")
        return 1
    logs = [p for p in [out / "soak.log"] if p.exists()]
    result = soak_summary.verdict(jsonl, args.minutes, logs)
    (out / "gate_soak.json").write_text(
        json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    for problem in result["problems"]:
        print("不达标：" + problem)
    print(
        "GATE_SOAK overall=%s problems=%d"
        % ("pass" if result["passed"] else "fail", len(result["problems"]))
    )
    return 0 if result["passed"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
