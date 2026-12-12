"""交付门槛·帧率（2026-11-22 主导派）：一条命令跑完门槛场景并给出“达标／不达标”。

门槛：默认画质档下 1920×1080 高档、2560×1440 中档稳定 60 帧。
场景：城市（里斯本 0、伊斯坦布尔 2、果阿 85、泉州 94，--ports 可换）、海上晴、暴风雨、夜（frame_bench），
海战、单挑（scene_frame_bench 的构造场景）。每档各跑一次两个夹具，原始报告原样留在输出目录。

判据（2026-11-25 用户定）：平均 FPS ≥ 59 且 1% 低帧 ≥ 55。原始数（平均、1% 低、p50/p95/p99、
最差帧时间、掉帧率）全部保留；垂直同步模式、帧率上限、刷新率写进报告——60 Hz 屏开垂直同步时平均封顶在 60，
59.x 属正常，所以平均门槛取 59 而不是 60。

窗口：夹具把窗口摆在主屏可用区左上角，测量期间窗口必须完整可见在屏内、不被遮挡、不最小化。
macOS 整窗移到屏外会挂起 Godot（停帧、截旧帧，11-21 线 7 一组图因此作废），帧率会失真；
不要加 --position 把窗口挪出屏。2560×1440 档要求屏幕放得下（报告 pixels 与 requested_pixels 不符即作废）。

发布包（导出的 NewKoukai2.exe）上测：本夹具要用工程源码加 Godot 编辑器程序跑；发布包只能用引擎的
--print-fps 逐秒日志，汇总见 tests/perf/fps_log_summary.py（逐秒口径，比本夹具的逐帧 1% 低宽松）。

用法（必须带窗口；Windows 与 macOS 同一命令）：
  python tests/perf/gate_frame.py --godot <godot 可执行文件> --data <本次内容目录> --out <输出目录>
      [--seconds 30] [--warmup 5] [--ports 0,2,85,94] [--profiles 1920x1080:high,2560x1440:medium]
只重算判定（已有原始报告时）：
  python tests/perf/gate_frame.py --judge <输出目录>
输出：<输出目录>/gate_frame.json；标准输出末行 GATE_FRAME overall=pass|fail rows=N failed=M。
退出码：0 全部达标，1 有不达标，2 夹具没跑成（缺报告、脚本错误、缺舞台、实际尺寸不符），
3 受刷新率限制无法判定（开垂直同步且刷新率 < 59 Hz，例如远程桌面会话报 32 Hz）。
--no-vsync：两个夹具都关垂直同步、不设帧率上限；刷新率低于 60 的会话（远程桌面）必须加，
否则帧率被压在刷新率附近，判定一律记“受刷新率限制，无法判定”。
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

MEAN_FPS_MIN = 59.0
LOW_1PCT_FPS_MIN = 55.0
CRITERIA_NOTE = "判据（2026-11-25 用户定）"
DEFAULT_PORTS = "0,2,85,94"
DEFAULT_PROFILES = "1920x1080:high,2560x1440:medium"
SEA_STAGES = ["sea", "sea_storm", "sea_night"]
COMBAT_HOLDS = "battle_input,duel_input"
EXPECTED_COMBAT = ["battle", "duel"]


def parse_profiles(text: str) -> list[tuple[str, str]]:
    result = []
    for item in text.split(","):
        size, _, tier = item.partition(":")
        if not size or tier not in ("low", "medium", "high"):
            raise ValueError("档位写成 宽x高:low|medium|high，逗号分隔：" + item)
        result.append((size, tier))
    return result


REFRESH_MISREPORT_RATIO = 1.2


def effective_refresh(report: dict) -> tuple[float, str]:
    """实际刷新率：开垂直同步时若平均帧率明显高于引擎报的刷新率（> 1.2 倍，如 ProMotion 报 60 实跑 120），
    以实测帧率上限为准并注明；否则用报的值。"""
    refresh = report.get("refresh_hz") or 0
    vsync = report.get("vsync_mode")
    observed = max(
        (row.get("mean_fps") or 0 for row in report.get("stages", [])), default=0
    )
    if (
        vsync not in (None, "disabled")
        and refresh > 0
        and observed > refresh * REFRESH_MISREPORT_RATIO
    ):
        return (
            observed,
            f"引擎报刷新率 {refresh:g} Hz，开垂直同步实测平均达 {observed:.1f}，以实测上限为准",
        )
    return refresh, ""


def refresh_limited(report: dict) -> bool:
    """开垂直同步且实际刷新率低于 59 Hz：帧率被刷新率压住，判不了是否达到 60。"""
    refresh, _ = effective_refresh(report)
    vsync = report.get("vsync_mode")
    return vsync not in (None, "disabled") and 0 < refresh < MEAN_FPS_MIN


def judge_row(row: dict) -> dict:
    """单行判定：原始数全部保留，另加 pass 与不达标原因。"""
    reasons = []
    mean = row.get("mean_fps")
    low = row.get("low_1pct_fps")
    if mean is None or low is None:
        reasons.append("缺平均或 1% 低帧（夹具版本过旧？）")
    else:
        if mean < MEAN_FPS_MIN:
            reasons.append(f"平均 {mean:.1f} < {MEAN_FPS_MIN:g}")
        if low < LOW_1PCT_FPS_MIN:
            reasons.append(f"1% 低帧 {low:.1f} < {LOW_1PCT_FPS_MIN:g}")
    return dict(row, passed=not reasons, reasons=reasons)


def expected_stages(ports: list[int]) -> list[str]:
    return [f"port:{p}" for p in ports] + SEA_STAGES + EXPECTED_COMBAT


def judge(out: Path, profiles: list[tuple[str, str]], ports: list[int]) -> dict:
    runs = []
    broken = []
    for size, tier in profiles:
        run = {"size": size, "tier": tier, "rows": [], "missing": [], "files": {}}
        for kind in ("frame", "scene"):
            path = out / f"{kind}_{size}_{tier}.json"
            log = out / f"{kind}_{size}_{tier}.log"
            run["files"][kind] = path.name
            if not path.exists():
                broken.append(f"{path.name} 不存在")
                continue
            report = json.loads(path.read_text(encoding="utf-8"))
            run.setdefault(
                "environment",
                {
                    key: report.get(key)
                    for key in (
                        "renderer",
                        "driver",
                        "adapter",
                        "os",
                        "engine",
                        "vsync_mode",
                        "max_fps",
                        "refresh_hz",
                        "screen_scale",
                        "screen_dpi",
                        "screen_size",
                        "quality_tier",
                    )
                },
            )
            want = [int(v) for v in size.split("x")]
            limited = refresh_limited(report)
            refresh, note = effective_refresh(report)
            run.setdefault("refresh_notes", [])
            if note:
                run["refresh_notes"].append(f"{kind}：{note}")
            run.setdefault("effective_refresh_hz", {})[kind] = refresh
            for row in report.get("stages", []):
                judged = judge_row(row)
                if limited:
                    judged["passed"] = None
                    judged["limited"] = True
                    judged["reasons"] = [
                        "受刷新率限制，无法判定（开垂直同步、刷新率 %s Hz）"
                        % report.get("refresh_hz")
                    ]
                # 帧率按实际渲染尺寸记：桌面放不下时窗口被裁小，这一档作废，不按请求值报。
                if row.get("pixels") and list(row["pixels"]) != want:
                    judged["passed"] = False
                    judged["reasons"] = judged["reasons"] + [
                        "实际渲染 %dx%d 与请求 %s 不符"
                        % (row["pixels"][0], row["pixels"][1], size)
                    ]
                    broken.append(f"{size} {row.get('stage')} 实际渲染尺寸不符")
                run["rows"].append(judged)
            if log.exists() and "SCRIPT ERROR" in log.read_text(
                encoding="utf-8", errors="replace"
            ):
                broken.append(f"{log.name} 有 SCRIPT ERROR")
        seen = {row.get("stage") for row in run["rows"]}
        run["missing"] = [s for s in expected_stages(ports) if s not in seen]
        if run["missing"]:
            broken.append(f"{size} {tier} 缺舞台：{', '.join(run['missing'])}")
        runs.append(run)
    rows = [row for run in runs for row in run["rows"]]
    failed = [
        f"{run['size']} {row['stage']}"
        for run in runs
        for row in run["rows"]
        if row["passed"] is False
    ]
    limited = [
        f"{run['size']} {row['stage']}"
        for run in runs
        for row in run["rows"]
        if row.get("limited")
    ]
    if broken:
        overall = "broken"
    elif failed:
        overall = "fail"
    elif limited:
        overall = "limited"
    else:
        overall = "pass"
    return {
        "criteria": {
            "mean_fps_min": MEAN_FPS_MIN,
            "low_1pct_fps_min": LOW_1PCT_FPS_MIN,
            "low_1pct_definition": "最慢 1% 帧（至少 1 帧）的平均 FPS",
            "note": CRITERIA_NOTE,
        },
        "ports": ports,
        "runs": runs,
        "rows": len(rows),
        "failed": failed,
        "limited": limited,
        "broken": broken,
        "overall": overall,
    }


def run_fixtures(args: argparse.Namespace, profiles: list[tuple[str, str]]) -> None:
    project = Path(__file__).resolve().parents[2]
    for size, tier in profiles:
        common = ["--data", args.data, "--size", size, "--tier", tier]
        common += ["--seconds", str(args.seconds), "--warmup", str(args.warmup)]
        if args.no_vsync:
            common.append("--no-vsync")
        jobs = [
            (
                "frame",
                "res://tests/perf/frame_bench.gd",
                ["--stages", "port," + ",".join(SEA_STAGES), "--port", args.ports],
            ),
            (
                "scene",
                "res://tests/perf/scene_frame_bench.gd",
                ["--holds", COMBAT_HOLDS],
            ),
        ]
        for kind, script, extra in jobs:
            out = Path(args.out) / f"{kind}_{size}_{tier}.json"
            log = Path(args.out) / f"{kind}_{size}_{tier}.log"
            command = [args.godot, "--path", str(project), "--script", script, "--"]
            command += common + extra + ["--out", str(out)]
            print("运行：" + " ".join(command), flush=True)
            with log.open("w", encoding="utf-8") as handle:
                code = subprocess.call(command, stdout=handle, stderr=subprocess.STDOUT)
            print(f"  退出码 {code}，日志 {log}", flush=True)


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"))
    parser.add_argument("--data")
    parser.add_argument("--out")
    parser.add_argument("--judge", help="只重算已有输出目录的判定")
    parser.add_argument("--seconds", type=float, default=30.0)
    parser.add_argument("--warmup", type=float, default=5.0)
    parser.add_argument("--ports", default=DEFAULT_PORTS)
    parser.add_argument("--profiles", default=DEFAULT_PROFILES)
    parser.add_argument("--no-vsync", action="store_true")
    args = parser.parse_args(argv)
    profiles = parse_profiles(args.profiles)
    ports = [int(p) for p in args.ports.split(",")]
    if args.judge:
        out = Path(args.judge)
    else:
        if not args.data or not args.out:
            parser.error("要么 --judge <目录>，要么给 --data 与 --out")
        out = Path(args.out)
        out.mkdir(parents=True, exist_ok=True)
        run_fixtures(args, profiles)
    result = judge(out, profiles, ports)
    (out / "gate_frame.json").write_text(
        json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    for problem in result["broken"]:
        print("没跑成：" + problem)
    for item in result["failed"]:
        print("不达标：" + item)
    for item in result["limited"]:
        print("受刷新率限制，无法判定：" + item)
    print(
        f"GATE_FRAME overall={result['overall']} rows={result['rows']} failed={len(result['failed'])}"
    )
    return {"pass": 0, "fail": 1, "limited": 3}.get(result["overall"], 2)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
