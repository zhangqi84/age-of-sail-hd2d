#!/usr/bin/env bash
# 桌面性能与长时运行实测（#326 线 4 起，2026-11-22 改为交付门槛口径）。用法：
#   tests/perf/run_perf.sh <本次内容目录> <输出目录> [长时运行分钟数，默认 120]
# 依次跑交付门槛两条（都带窗口）：
#   1. 帧率：tests/perf/gate_frame.py（1920x1080 高档、2560x1440 中档；4 座港、海上三种、海战、单挑）；
#   2. 两小时：tests/perf/gate_soak.py（soak_slice --rotation，城市↔海上↔海战↔单挑轮换）。
# 旧口径（两档各 30 秒只测标题、港口、海上，再无头跑六条路线）已停用；无头六条路线仍可单独跑 soak_routes.gd。
# 结果：<输出目录>/frame/gate_frame.json、<输出目录>/soak/gate_soak.json。退出码非 0 表示有一条不达标或没跑成。
set -uo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
godot_bin="${GODOT_BIN:-godot}"
python_bin="${PYTHON:-python3}"
data="$1"
out="$2"
minutes="${3:-120}"
mkdir -p "$out"
"$python_bin" "$project_dir/tests/perf/gate_frame.py" --godot "$godot_bin" --data "$data" --out "$out/frame"
frame=$?
"$python_bin" "$project_dir/tests/perf/gate_soak.py" --godot "$godot_bin" --data "$data" --out "$out/soak" --minutes "$minutes"
soak=$?
printf 'run_perf：帧率退出码 %s，两小时退出码 %s\n' "$frame" "$soak"
[ "$frame" -eq 0 ] && [ "$soak" -eq 0 ]
