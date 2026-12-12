#!/usr/bin/env bash
# #45 macOS 对照复现：冷着色器缓存下 Forward+ → Mobile ×3，以及冷缓存直接 Mobile。
# 用法：tools/export/issue45_repro.sh <导出的 .app> <输出目录> [轮数，默认 5]
# 导出包的 user:// 为 ~/Library/Application Support/Godot/app_userdata/NewKoukai2；
# 开始时把已有 shader_cache 改名备份，每轮只删本脚本生成的缓存，结束后恢复原样。
# 不签名、不改签名：直接运行包内可执行文件。
set -u
# 包内可执行文件名取自 config/name（现为中文显示名），从 Info.plist 读，不写死。
app="$1/Contents/MacOS/$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$1/Contents/Info.plist")"
out="$2"
rounds="${3:-5}"
userdir="$HOME/Library/Application Support/Godot/app_userdata/NewKoukai2"
backup="$userdir/shader_cache.issue45-backup"
mkdir -p "$out"
if [ -e "$backup" ]; then
    printf '%s\n' "上次的缓存备份还在：$backup，请先手动恢复" >&2
    exit 2
fi
[ -d "$userdir/shader_cache" ] && mv "$userdir/shader_cache" "$backup"
clear_cache() { rm -rf "${userdir:?}/shader_cache"; }
launch() {
    local label="$1"
    shift
    local start end code ready renderer
    start=$(python3 -c 'import time;print(time.time())')
    timeout 90 "$app" "$@" --log-file "$out/$label.log" -- --smoke-title >"$out/$label.stdout" 2>&1
    code=$?
    end=$(python3 -c 'import time;print(time.time())')
    ready=no
    grep -q NK2_SMOKE_TITLE_READY "$out/$label.stdout" && ready=yes
    renderer=$(grep -o "Metal [0-9.]* - [^-]* - Using Device[^,]*" "$out/$label.stdout" | head -1)
    printf '%s,%s,%s,%s,%s\n' "$label" "$code" "$ready" \
        "$(python3 -c "print(round($end-$start,2))")" "$renderer" | tee -a "$out/summary.csv"
}
printf '%s\n' "label,exit,ready,seconds,renderer" >"$out/summary.csv"
for round in $(seq -w 1 "$rounds"); do
    clear_cache
    launch "r$round-0-forward"
    for run in 1 2 3; do launch "r$round-$run-mobile" --rendering-method mobile; done
    clear_cache
    launch "r$round-cold-mobile" --rendering-method mobile
done
clear_cache
[ -d "$backup" ] && mv "$backup" "$userdir/shader_cache"
failed=$(awk -F, 'NR > 1 && ($2 != 0 || $3 != "yes")' "$out/summary.csv" | wc -l | tr -d ' ')
printf '失败 %s 次，结果见 %s/summary.csv\n' "$failed" "$out"
