"""验收：无（交付门槛·帧率与两小时的判定脚本，非业务验收）
只用合成数据核对 gate_frame.py 与 soak_summary.py --verdict 的判定，不跑 Godot。
"""

import importlib.util
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def _load(name: str):
    spec = importlib.util.spec_from_file_location(
        name, ROOT / "tests/perf" / f"{name}.py"
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


gate = _load("gate_frame")
soak = _load("soak_summary")


def _row(stage: str, mean: float, low: float) -> dict:
    return {
        "stage": stage,
        "pixels": [1920, 1080],
        "mean_fps": mean,
        "low_1pct_fps": low,
        "p50_ms": 16.6,
        "p95_ms": 17.0,
        "p99_ms": 18.0,
        "worst_ms": 40.0,
        "dropped_pct": 0.2,
    }


def test_row_keeps_raw_numbers_and_applies_provisional_criteria():
    ok = gate.judge_row(_row("sea", 59.6, 56.0))
    assert ok["passed"] and ok["p99_ms"] == 18.0 and ok["worst_ms"] == 40.0
    low = gate.judge_row(_row("sea", 59.6, 50.0))
    assert not low["passed"] and "1% 低帧" in low["reasons"][0]
    slow = gate.judge_row(_row("sea", 58.0, 56.0))
    assert not slow["passed"] and "平均" in slow["reasons"][0]
    assert not gate.judge_row({"stage": "sea"})["passed"]


def _write_reports(
    out: Path, size: str, tier: str, stages: list[dict], combat: list[dict]
):
    env = {"vsync_mode": "enabled", "max_fps": 0, "refresh_hz": 60.0}
    (out / f"frame_{size}_{tier}.json").write_text(
        json.dumps(dict(env, stages=stages)), encoding="utf-8"
    )
    (out / f"scene_{size}_{tier}.json").write_text(
        json.dumps(dict(env, stages=combat)), encoding="utf-8"
    )


def test_gate_pass_fail_and_broken(tmp_path):
    ports = [0, 94]
    stages = [_row(f"port:{p}", 60.0, 58.0) for p in ports]
    stages += [_row(s, 59.5, 56.0) for s in gate.SEA_STAGES]
    combat = [_row("battle", 59.9, 57.0), _row("duel", 59.9, 57.0)]
    _write_reports(tmp_path, "1920x1080", "high", stages, combat)
    profiles = [("1920x1080", "high")]
    result = gate.judge(tmp_path, profiles, ports)
    assert result["overall"] == "pass" and result["rows"] == 7
    assert result["criteria"]["note"] == gate.CRITERIA_NOTE
    assert result["runs"][0]["environment"]["vsync_mode"] == "enabled"
    combat[1] = _row("duel", 45.0, 30.0)
    _write_reports(tmp_path, "1920x1080", "high", stages, combat)
    result = gate.judge(tmp_path, profiles, ports)
    assert result["overall"] == "fail" and result["failed"] == ["1920x1080 duel"]
    _write_reports(tmp_path, "1920x1080", "high", stages[1:], combat)
    result = gate.judge(tmp_path, profiles, ports)
    assert result["overall"] == "broken" and "port:0" in result["broken"][0]
    (tmp_path / "frame_1920x1080_high.log").write_text(
        "SCRIPT ERROR: x\n", encoding="utf-8"
    )
    _write_reports(tmp_path, "1920x1080", "high", stages, combat)
    assert gate.judge(tmp_path, profiles, ports)["overall"] == "broken"
    # 桌面放不下：实际渲染被裁成 2048x1104，按实际尺寸记、整档作废，不按请求值报。
    (tmp_path / "frame_1920x1080_high.log").unlink()
    small = [dict(row, pixels=[2048, 1104]) for row in stages]
    _write_reports(tmp_path, "2560x1440", "medium", small, combat)
    result = gate.judge(tmp_path, [("2560x1440", "medium")], ports)
    assert result["overall"] == "broken"
    assert any(
        "2048x1104" in reason for reason in result["runs"][0]["rows"][0]["reasons"]
    )


def _soak(path: Path, laps: int, hours: float, grow: float, end: bool = True):
    rows = [{"kind": "start"}]
    for lap in range(laps):
        elapsed = hours * 3600 * (lap + 1) / laps
        sample = {
            "static_memory": 370e6 + grow * elapsed / 3600,
            "static_memory_max": 900e6,
            "video_memory": 300e6,
            "objects": 2500,
            "resources": 500,
            "nodes": 1,
            "orphan_nodes": 0,
        }
        rows.append(
            {
                "kind": "lap",
                "lap": lap,
                "code": 0,
                "diagnostic_errors": [],
                "elapsed_s": elapsed,
                "released": sample,
                "peak": sample,
            }
        )
    if end:
        rows.append({"kind": "end", "laps": laps, "elapsed_s": hours * 3600})
    path.write_text("\n".join(json.dumps(r) for r in rows) + "\n", encoding="utf-8")


def test_soak_verdict(tmp_path):
    path = tmp_path / "soak.jsonl"
    log = tmp_path / "soak.log"
    log.write_text("SOAK_SLICE_DONE laps=100 failures=0\n", encoding="utf-8")
    _soak(path, 100, 2.0, 1.4e6)
    result = soak.verdict(path, 120, [log])
    assert result["passed"], result["problems"]
    assert result["trend_second_half"]["static_memory"]["limit_per_hour"] > 7e6
    _soak(path, 100, 2.0, 20e6)
    assert not soak.verdict(path, 120, [log])["passed"], "后半程每小时 +20 MB 超阈值"
    _soak(path, 50, 1.0, 0, end=False)
    problems = soak.verdict(path, 120, [log])["problems"]
    assert any("end" in p for p in problems)
    _soak(path, 100, 2.0, 0)
    log.write_text("ERROR: Condition failed\n", encoding="utf-8")
    assert not soak.verdict(path, 120, [log])["passed"]


fps_log = _load("fps_log_summary")


def test_fps_log_cut_by_scene_times(tmp_path):
    from datetime import date

    log = tmp_path / "fps.log"
    lines = ["Godot Engine v4.7.2 启动"]
    for second in range(120):
        fps = 48 if second == 90 else 60
        at = f"22:{31 + second // 60}:{second % 60:02d}"
        lines.append(f"2026-11-22T{at} Project FPS: {fps} (16.66 mspf)")
    log.write_text("\n".join(lines) + "\n", encoding="utf-8")
    scenes = tmp_path / "scenes.csv"
    scenes.write_text(
        "场景名,开始,结束\n港口-里斯本,22:31:00,22:32:00\n海上-晴,22:32:00,22:33:00\n"
        "海战,22:40:00,22:41:00\n设施,22:31:00,22:31:59\n",
        encoding="utf-8",
    )
    day = date(2026, 11, 22)
    samples = fps_log.read_samples(log, None, day)
    assert len(samples) == 120
    result = fps_log.judge(samples, fps_log.read_scenes(scenes, day))
    port, sea, battle, short = result["scenes"]
    assert port["passed"] and port["mean_fps"] == 60 and port["seconds"] == 60
    assert sea["min_fps"] == 48 and sea["low_1pct_fps"] == 48 and not sea["passed"]
    assert battle["broken"] and result["overall"] == "broken"
    assert short["reasons"] == ["样本不足"] and not short["passed"], "59 秒不判过"
    # 行不带时间：用 --first-at 推算，每行 +1 秒。
    plain = tmp_path / "plain.log"
    plain.write_text("Project FPS: 60 (16.66 mspf)\n" * 40, encoding="utf-8")
    first = fps_log.parse_time("22:31:00", day)
    timed = fps_log.read_samples(plain, first, day)
    assert timed[-1][0] == fps_log.parse_time("22:31:39", day)


def test_frame_log_judged_per_frame(tmp_path):
    """--frame-log：逐帧算 1% 低；每秒平均 59 以上但单帧卡顿也要判不达标；末行残缺跳过。"""
    from datetime import date

    log = tmp_path / "frames.csv"
    smooth = " ".join(["10000"] * 100)
    hitch = " ".join(["9000"] * 99 + ["109000"])
    lines = [fps_log.FRAMES_HEADER + "1 start,frames,process_ms,x,y,usec"]
    for second in range(60):
        lines.append(f"2026-11-24T10:00:{second:02d}.120,100,2.0,1.0,3.0,{smooth}")
    for second in range(60):
        lines.append(f"2026-11-24T10:01:{second:02d}.120,100,4.0,1.0,3.0,{hitch}")
    lines.append("2026-11-24T10:02:00.120,100,2.0,1.0")
    log.write_text("\n".join(lines), encoding="utf-8")
    scenes = tmp_path / "scenes.csv"
    scenes.write_text("港口,10:00:00,10:01:00\n海上,10:01:00,10:02:00\n", "utf-8")
    assert fps_log.is_frame_log(log)
    day = date(2026, 11, 24)
    rows = fps_log.read_frames(log)
    assert len(rows) == 120
    result = fps_log.judge(rows, fps_log.read_scenes(scenes, day), True)
    port, sea = result["scenes"]
    assert port["passed"] and port["mean_fps"] == 100 and port["render_gpu_ms"] == 3.0
    assert sea["mean_fps"] == 100 and sea["worst_ms"] == 109
    assert sea["low_1pct_fps"] == 9.17 and not sea["passed"]
    assert sea["process_ms"] == 4.0


def test_frame_log_v2_reports_memory(tmp_path):
    """v2 多四列内存：逐帧照算，另给场景首末的静态内存、显存、对象、资源。"""
    from datetime import date

    log = tmp_path / "frames.csv"
    usec = " ".join(["10000"] * 100)
    lines = [fps_log.FRAMES_HEADER + "2 start,frames,process_ms"]
    for second in range(60):
        lines.append(
            f"2026-11-24T10:00:{second:02d}.120,100,2.0,1.0,3.0,"
            f"{500 + second}.0,{900 + second}.5,{9000 + second},{4000 + second},{usec}"
        )
    log.write_text("\n".join(lines), encoding="utf-8")
    scenes = tmp_path / "scenes.csv"
    scenes.write_text("港口,10:00:00,10:01:00\n", "utf-8")
    assert fps_log.is_frame_log(log)
    day = date(2026, 11, 24)
    rows = fps_log.read_frames(log)
    port = fps_log.judge(rows, fps_log.read_scenes(scenes, day), True)["scenes"][0]
    assert port["passed"] and port["mean_fps"] == 100
    assert port["static_mb"] == {"start": 500.0, "end": 559.0}
    assert port["video_mb"] == {"start": 900.5, "end": 959.5}
    assert port["objects"]["end"] == 9059.0 and port["resources"]["end"] == 4059.0


def test_low_refresh_with_vsync_is_not_judged(tmp_path):
    """远程桌面会话报 32 Hz 且开垂直同步：帧率被压住，记“受刷新率限制，无法判定”；关垂直同步才判。"""
    ports = [0]
    stages = [_row("port:0", 31.9, 30.0)] + [
        _row(s, 31.9, 30.0) for s in gate.SEA_STAGES
    ]
    combat = [_row("battle", 31.9, 30.0), _row("duel", 31.9, 30.0)]
    profiles = [("1920x1080", "high")]
    for kind, rows in (("frame", stages), ("scene", combat)):
        env = {
            "vsync_mode": "enabled",
            "max_fps": 0,
            "refresh_hz": 32.0,
            "stages": rows,
        }
        (tmp_path / f"{kind}_1920x1080_high.json").write_text(
            json.dumps(env), encoding="utf-8"
        )
    result = gate.judge(tmp_path, profiles, ports)
    assert result["overall"] == "limited" and not result["failed"]
    assert result["runs"][0]["rows"][0]["passed"] is None
    assert "受刷新率限制" in result["runs"][0]["rows"][0]["reasons"][0]
    for kind, rows in (("frame", stages), ("scene", combat)):
        env = {
            "vsync_mode": "disabled",
            "max_fps": 0,
            "refresh_hz": 32.0,
            "stages": rows,
        }
        (tmp_path / f"{kind}_1920x1080_high.json").write_text(
            json.dumps(env), encoding="utf-8"
        )
    assert gate.judge(tmp_path, profiles, ports)["overall"] == "fail", (
        "关垂直同步后照常判"
    )


def test_misreported_refresh_uses_measured_cap(tmp_path):
    """ProMotion 屏报 60 Hz、开垂直同步实测 120：以实测上限为准、注明，照常判定。"""
    report = {
        "vsync_mode": "enabled",
        "refresh_hz": 60.0,
        "stages": [_row("duel", 120.0, 102.0)],
    }
    refresh, note = gate.effective_refresh(report)
    assert refresh == 120.0 and "以实测上限为准" in note
    assert gate.effective_refresh(dict(report, vsync_mode="disabled"))[1] == ""
    low = {
        "vsync_mode": "enabled",
        "refresh_hz": 32.0,
        "stages": [_row("duel", 31.9, 30.0)],
    }
    assert gate.refresh_limited(low) and not gate.refresh_limited(report)
