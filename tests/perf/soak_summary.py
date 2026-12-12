"""汇总 soak_routes.gd（每行一条路线）或 soak_slice.gd（每行一圈切片）的 JSONL：
圈数、失败、释放后内存与对象数的首末与最大值、线性趋势；切片另汇总逐圈帧时间。
首圈会加载内容和视图缓存，趋势另给“去掉首圈”的斜率。

用法：python tests/perf/soak_summary.py <soak.jsonl>
      [--minutes 120 --log <运行日志>... --verdict]

--verdict（交付门槛·两小时，2026-11-22）：另给“达标／不达标”判定，退出码 0 达标、1 不达标：
- 跑满：有 end 行，且总时长不少于 --minutes 的 98%（进程崩溃或卡死会没有 end 行或时长不足）；
- 无失败圈、Diagnostics 无 error；--log 给的日志里没有 SCRIPT ERROR、ERROR:、崩溃信号行；
- 不单调涨：后半程（按时间取后一半圈）释放后采样的线性回归斜率，每小时不超过阈值
  （静态内存、显存 ≤ 后半程均值的 2%/h；对象、资源、节点数 ≤ 均值的 0.5%/h 且至少容 10 个/h；
  孤儿节点 ≤ 1 个/h）。阈值依据 docs/release/perf.md 第四、八节：泄漏修复后静态内存约 +0.5–6.5 MB/h
  （均值约 370 MB），对象数不增长。首末值、最大值与全程每小时趋势照旧输出。
"""

import argparse
import json
import re
import sys
from pathlib import Path

MEMORY_KEYS = ("static_memory", "video_memory")
COUNT_KEYS = ("objects", "resources", "nodes")
MEMORY_PCT_PER_HOUR = 2.0
COUNT_PCT_PER_HOUR = 0.5
COUNT_FLOOR_PER_HOUR = 10.0
ORPHAN_PER_HOUR = 1.0
COMPLETE_FRACTION = 0.98
LOG_PATTERN = re.compile(
    r"SCRIPT ERROR|^ERROR:|CrashHandler|Program crashed|signal 11|Abort trap"
)


def slope(points: list[tuple[float, float]]) -> float:
    """最小二乘斜率（每小时增量）。"""
    if len(points) < 2:
        return 0.0
    n = len(points)
    mx = sum(x for x, _ in points) / n
    my = sum(y for _, y in points) / n
    den = sum((x - mx) ** 2 for x, _ in points)
    return 0.0 if den == 0 else sum((x - mx) * (y - my) for x, y in points) / den * 3600


def summarize(path: Path) -> dict:
    rows = [
        json.loads(line)
        for line in path.read_text(encoding="utf-8").splitlines()
        if line
    ]
    routes = [row for row in rows if row["kind"] in ("route", "lap")]
    end = next((row for row in rows if row["kind"] == "end"), None)
    result = {
        "routes_run": len(routes),
        "laps": end["laps"] if end else None,
        "elapsed_h": round((end or routes[-1])["elapsed_s"] / 3600, 3) if routes else 0,
        "failures": [
            {
                "lap": r["lap"],
                "route": r.get("route", "slice"),
                "status": r.get("status", ""),
                "problems": r.get("problems", []),
            }
            for r in routes
            if r["code"] != 0
        ],
        "diagnostic_errors": sorted(
            {e for r in routes for e in r["diagnostic_errors"]}
        ),
        "route_ms_max": max(
            (r.get("route_ms", r.get("lap_ms", 0)) for r in routes), default=0
        ),
    }
    keys = ["static_memory", "objects", "resources", "nodes", "orphan_nodes"]
    if routes and "video_memory" in routes[0]["released"]:
        keys.append("video_memory")
    for key in keys:
        series = [(r["elapsed_s"], r["released"][key]) for r in routes]
        values = [v for _, v in series]
        if values:
            result[key] = {
                "first": values[0],
                "last": values[-1],
                "max": max(values),
                "per_hour": round(slope(series), 1),
                "per_hour_after_first": round(slope(series[1:]), 1),
            }
    frames = [r["frames"] for r in routes if r.get("frames", {}).get("count")]
    if frames:
        result["frames"] = {
            "laps": len(frames),
            "count": sum(f["count"] for f in frames),
            "worst_lap_p95_ms": max(f["p95_ms"] for f in frames),
            "worst_lap_p99_ms": max(f["p99_ms"] for f in frames),
            "max_ms": max(f["max_ms"] for f in frames),
            "mean_ms": round(
                sum(f["mean_ms"] * f["count"] for f in frames)
                / sum(f["count"] for f in frames),
                3,
            ),
        }
        if end and end.get("frames", {}).get("count"):
            result["frames"]["overall"] = end["frames"]
    census = [r for r in routes if "census" in r]
    if len(census) >= 2:
        # 静态缓存逐圈增长（soak_slice --census）：首圈后到末圈仍在涨的项，按增量排序。
        first, last = census[1]["census"], census[-1]["census"]
        growth = {
            key: {
                "after_first": first.get(key, 0),
                "last": value,
                "per_lap": round(
                    (value - first.get(key, 0)) / max(1, len(census) - 2), 2
                ),
            }
            for key, value in last.items()
            if value > first.get(key, 0)
        }
        result["census_growth"] = dict(
            sorted(growth.items(), key=lambda item: -item[1]["per_lap"])
        )
    result["peak_static_memory_max"] = max(
        (r["peak"]["static_memory_max"] for r in routes), default=0
    )
    return result


def second_half_slopes(path: Path) -> dict:
    """后半程（按时间）释放后采样的每小时斜率与均值。"""
    rows = [
        json.loads(line)
        for line in path.read_text(encoding="utf-8").splitlines()
        if line
    ]
    laps = [row for row in rows if row["kind"] in ("route", "lap")]
    half = laps[len(laps) // 2 :]
    result = {}
    for key in MEMORY_KEYS + COUNT_KEYS + ("orphan_nodes",):
        series = [
            (r["elapsed_s"], r["released"][key]) for r in half if key in r["released"]
        ]
        if len(series) >= 2:
            mean = sum(v for _, v in series) / len(series)
            result[key] = {"per_hour": slope(series), "mean": mean, "laps": len(series)}
    return result


def verdict(path: Path, minutes: float, logs: list[Path]) -> dict:
    summary = summarize(path)
    problems = []
    rows = [
        json.loads(line)
        for line in path.read_text(encoding="utf-8").splitlines()
        if line
    ]
    end = next((row for row in rows if row["kind"] == "end"), None)
    if end is None:
        problems.append("没有 end 行：进程中途崩溃、卡死或被终止")
    elif end["elapsed_s"] < minutes * 60 * COMPLETE_FRACTION:
        problems.append(
            f"只跑了 {end['elapsed_s'] / 60:.1f} 分钟，不足 {minutes:g} 分钟"
        )
    if summary["failures"]:
        problems.append(f"{len(summary['failures'])} 圈失败")
    if summary["diagnostic_errors"]:
        problems.append("Diagnostics error：" + "、".join(summary["diagnostic_errors"]))
    log_hits = []
    for log in logs:
        for number, line in enumerate(
            log.read_text(encoding="utf-8", errors="replace").splitlines(), 1
        ):
            if LOG_PATTERN.search(line):
                log_hits.append(f"{log.name}:{number}: {line.strip()[:160]}")
    if log_hits:
        problems.append(f"日志有 {len(log_hits)} 行错误或崩溃")
    slopes = second_half_slopes(path)
    trend = {}
    for key, value in slopes.items():
        if key in MEMORY_KEYS:
            limit = value["mean"] * MEMORY_PCT_PER_HOUR / 100
        elif key in COUNT_KEYS:
            limit = max(value["mean"] * COUNT_PCT_PER_HOUR / 100, COUNT_FLOOR_PER_HOUR)
        else:
            limit = ORPHAN_PER_HOUR
        ok = value["per_hour"] <= limit
        trend[key] = {
            "second_half_per_hour": round(value["per_hour"], 2),
            "limit_per_hour": round(limit, 2),
            "second_half_mean": round(value["mean"], 1),
            "passed": ok,
        }
        if not ok:
            problems.append(
                f"{key} 后半程每小时 +{value['per_hour']:.1f}，超过阈值 {limit:.1f}"
            )
    return {
        "passed": not problems,
        "problems": problems,
        "log_hits": log_hits[:50],
        "trend_second_half": trend,
        "thresholds": {
            "complete_fraction": COMPLETE_FRACTION,
            "memory_pct_per_hour": MEMORY_PCT_PER_HOUR,
            "count_pct_per_hour": COUNT_PCT_PER_HOUR,
            "count_floor_per_hour": COUNT_FLOOR_PER_HOUR,
            "orphan_per_hour": ORPHAN_PER_HOUR,
        },
        "summary": summary,
    }


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("jsonl")
    parser.add_argument("--verdict", action="store_true")
    parser.add_argument("--minutes", type=float, default=120.0)
    parser.add_argument("--log", action="append", default=[])
    args = parser.parse_args(argv)
    path = Path(args.jsonl)
    if not args.verdict:
        print(json.dumps(summarize(path), ensure_ascii=False, indent=2))
        return 0
    result = verdict(path, args.minutes, [Path(p) for p in args.log])
    print(json.dumps(result, ensure_ascii=False, indent=2))
    print(
        "GATE_SOAK overall=%s problems=%d"
        % ("pass" if result["passed"] else "fail", len(result["problems"]))
    )
    return 0 if result["passed"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
