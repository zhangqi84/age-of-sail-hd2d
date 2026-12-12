"""交付门槛·帧率（发布包口径，2026-11-22 线 6 要）：按场景起止时间切 --print-fps 日志，算各场景平均、最低、1% 低。

引擎 --print-fps 每秒打一行 “Project FPS: 60 (16.66 mspf)”，行本身不带时间。两种给时间的办法：
1. 推荐：用控制台程序启动，并给每行加时间前缀（PowerShell）：
     & .\\NewKoukai2.console.exe --print-fps 2>&1 |
       ForEach-Object { "{0:yyyy-MM-ddTHH:mm:ss} {1}" -f (Get-Date), $_ } | Tee-Object -FilePath fps.log
   行首是 ISO 时间（或 HH:MM:SS）的行按行首时间切。
2. 日志行不带时间时（--log-file 的日志），用 --first-at 给第一行 FPS 的时刻，之后每行按 +1 秒推算
   （引擎每满一秒打一行；卡顿时间隔会变长，所以推算会逐渐偏，只作兜底）。

场景表（CSV，UTF-8）：每行 “场景名,开始,结束”，时间写 HH:MM:SS 或 ISO，结束不含；表头行与解析不出时间的行跳过。例：
  港口-里斯本,22:31:05,22:31:40
口径：逐秒 FPS。平均＝各秒 FPS 的平均；最低＝最慢一秒；1% 低＝最慢 1%（至少 1 秒）各秒的平均。
逐秒数据看不到单帧卡顿，1% 低比夹具（tests/perf/gate_frame.py 的逐帧 1% 低）偏宽松，两者不能直接比。
判据（2026-11-25 用户定）平均 ≥ 59 且 1% 低 ≥ 55。每场景少于 60 秒样本记为“样本不足”、不判。
首次进入的单次卡顿不计入（单列 RC-369）：场景开始时刻填在卡顿之后，脚本不自动剔除。

发布包加 --frame-log（RC17 起）时，--log 直接给 user://logs/frames-*.csv：自动识别，按逐帧算，
1% 低＝最慢 1% 帧的平均（与夹具 PerfFrameStats 同口径），每场景另给最差帧与 process/渲染 CPU/GPU 毫秒。

用法：python tests/perf/fps_log_summary.py --log fps.log --scenes scenes.csv [--first-at 22:30:00]
      [--date 2026-11-22] [--out fps_summary.json]
输出 JSON（默认打印到标准输出），末行 FPS_LOG overall=pass|fail|broken scenes=N failed=M；
退出码 0 全部达标，1 有不达标，2 有场景没样本或日志读不出 FPS 行。
"""

from __future__ import annotations

import argparse
import csv
import json
import math
import re
import sys
from datetime import date, datetime, timedelta
from pathlib import Path

MEAN_FPS_MIN = 59.0
LOW_1PCT_FPS_MIN = 55.0
MIN_SAMPLES = 60
CRITERIA_NOTE = "判据（2026-11-25 用户定）"
FPS_LINE = re.compile(r"Project FPS:\s*(\d+(?:\.\d+)?)")
FRAMES_HEADER = "NK2_FRAMES v"
STAMP = re.compile(r"^\s*\[?(\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}|\d{2}:\d{2}:\d{2})")


def parse_time(text: str, day: date) -> datetime:
    text = text.strip()
    if len(text) <= 8:
        return datetime.combine(day, datetime.strptime(text, "%H:%M:%S").time())
    return datetime.fromisoformat(text[:19].replace(" ", "T"))


def read_samples(
    log: Path, first_at: datetime | None, day: date
) -> list[tuple[datetime, float]]:
    samples = []
    index = 0
    for line in log.read_text(encoding="utf-8", errors="replace").splitlines():
        match = FPS_LINE.search(line)
        if not match:
            continue
        stamp = STAMP.match(line)
        if stamp:
            when = parse_time(stamp.group(1), day)
        elif first_at is not None:
            when = first_at + timedelta(seconds=index)
        else:
            raise ValueError("FPS 行不带时间，要用 --first-at 给第一行的时刻")
        samples.append((when, float(match.group(1))))
        index += 1
    return samples


def is_frame_log(log: Path) -> bool:
    with log.open(encoding="utf-8-sig", errors="replace") as handle:
        return handle.readline().startswith(FRAMES_HEADER)


def read_frames(log: Path) -> list[dict]:
    """每秒一行；末行写到一半（强杀进程）时跳过。"""
    rows = []
    for line in log.read_text(encoding="utf-8-sig", errors="replace").splitlines()[1:]:
        cells = line.split(",")
        try:
            # v1 逐帧列在第 6 列；v2 前面多静态内存、显存、对象数、资源数四列。
            memory = [float(value) for value in cells[5:9]] if len(cells) > 6 else None
            frames = [int(value) for value in cells[-1].split()]
            if len(frames) != int(cells[1]) or not frames:
                continue
            row = {"at": datetime.fromisoformat(cells[0][:19]), "usec": frames}
            row["ms"] = [float(value) for value in cells[2:5]]
            row["memory"] = memory
        except (IndexError, ValueError):
            continue
        rows.append(row)
    return rows


def summarize_frames(rows: list[dict]) -> dict:
    ordered = sorted((value for row in rows for value in row["usec"]), reverse=True)
    count = len(ordered)
    slow = ordered[: max(1, math.ceil(count * 0.01))]
    result = {
        "seconds": len(rows),
        "frames": count,
        "mean_fps": round(count * 1e6 / sum(ordered), 2),
        "min_fps": round(min(len(r["usec"]) * 1e6 / sum(r["usec"]) for r in rows), 2),
        "low_1pct_fps": round(len(slow) * 1e6 / sum(slow), 2),
        "worst_ms": round(ordered[0] / 1000, 2),
    }
    for index, key in enumerate(("process_ms", "render_cpu_ms", "render_gpu_ms")):
        total = sum(row["ms"][index] * len(row["usec"]) for row in rows)
        result[key] = round(total / count, 3)
    first, last = rows[0]["memory"], rows[-1]["memory"]
    if first and last:
        names = ("static_mb", "video_mb", "objects", "resources")
        for name, start, end in zip(names, first, last):
            result[name] = {"start": start, "end": end}
    return result


def summarize(values: list[float]) -> dict:
    ordered = sorted(values)
    slow = max(1, math.ceil(len(ordered) * 0.01))
    return {
        "seconds": len(ordered),
        "mean_fps": round(sum(ordered) / len(ordered), 2),
        "min_fps": ordered[0],
        "low_1pct_fps": round(sum(ordered[:slow]) / slow, 2),
    }


def judge(
    samples: list,
    scenes: list[tuple[str, datetime, datetime]],
    per_frame: bool = False,
):
    rows = []
    for name, start, end in scenes:
        if per_frame:
            values = [item for item in samples if start <= item["at"] < end]
        else:
            values = [fps for when, fps in samples if start <= when < end]
        row = {"scene": name, "start": start.isoformat(), "end": end.isoformat()}
        if len(values) < MIN_SAMPLES:
            row.update(
                seconds=len(values), passed=False, broken=True, reasons=["样本不足"]
            )
        else:
            row.update(summarize_frames(values) if per_frame else summarize(values))
            reasons = []
            if row["mean_fps"] < MEAN_FPS_MIN:
                reasons.append(f"平均 {row['mean_fps']} < {MEAN_FPS_MIN:g}")
            if row["low_1pct_fps"] < LOW_1PCT_FPS_MIN:
                reasons.append(f"1% 低 {row['low_1pct_fps']} < {LOW_1PCT_FPS_MIN:g}")
            row.update(passed=not reasons, broken=False, reasons=reasons)
        rows.append(row)
    broken = [r["scene"] for r in rows if r["broken"]]
    failed = [r["scene"] for r in rows if not r["passed"] and not r["broken"]]
    overall = "broken" if broken or not samples else ("fail" if failed else "pass")
    return {
        "criteria": {
            "mean_fps_min": MEAN_FPS_MIN,
            "low_1pct_fps_min": LOW_1PCT_FPS_MIN,
            "caliber": (
                "逐帧（--frame-log）；1% 低为最慢 1% 帧的平均"
                if per_frame
                else "逐秒 FPS（--print-fps）；1% 低为最慢 1% 秒的平均，比逐帧口径宽松"
            ),
            "note": CRITERIA_NOTE,
        },
        "fps_lines": len(samples),
        "scenes": rows,
        "failed": failed,
        "broken": broken,
        "overall": overall,
    }


def read_scenes(path: Path, day: date) -> list[tuple[str, datetime, datetime]]:
    scenes = []
    with path.open(encoding="utf-8-sig", newline="") as handle:
        for row in csv.reader(handle):
            if not row or row[0].startswith("#"):
                continue
            name, start, end = (cell.strip() for cell in row[:3])
            try:
                begin, finish = parse_time(start, day), parse_time(end, day)
            except ValueError:
                # 表头（“场景名,开始,结束”）或写错的行：跳过并提示，不整份退出。
                print(f"跳过场景表中解析不出时间的行：{','.join(row)}", file=sys.stderr)
                continue
            scenes.append((name, begin, finish))
    return scenes


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--log", required=True)
    parser.add_argument("--scenes", required=True)
    parser.add_argument("--first-at")
    parser.add_argument("--date", help="HH:MM:SS 时间所属日期，默认今天")
    parser.add_argument("--out")
    args = parser.parse_args(argv)
    day = date.fromisoformat(args.date) if args.date else date.today()
    first = parse_time(args.first_at, day) if args.first_at else None
    log = Path(args.log)
    per_frame = is_frame_log(log)
    samples = read_frames(log) if per_frame else read_samples(log, first, day)
    result = judge(samples, read_scenes(Path(args.scenes), day), per_frame)
    text = json.dumps(result, ensure_ascii=False, indent=2)
    if args.out:
        Path(args.out).write_text(text + "\n", encoding="utf-8")
    else:
        print(text)
    print(
        f"FPS_LOG overall={result['overall']} scenes={len(result['scenes'])} "
        f"failed={len(result['failed'])}"
    )
    return {"pass": 0, "fail": 1}.get(result["overall"], 2)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
