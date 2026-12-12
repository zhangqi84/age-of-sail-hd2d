#!/usr/bin/env bash
# K16 TS-1：从任意工作目录启动，保留 Godot/GUT 的失败退出码。
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
godot_bin="${GODOT_BIN:-godot}"
version="$("$godot_bin" --version)"
printf '%s\n' "$version"
if [[ "$version" != 4.7.2.stable.official.* ]]; then
    printf '%s\n' '需要官方 Godot 4.7.2.stable；请设置 GODOT_BIN。' >&2
    exit 2
fi
# Godot 的脚本错误可能不影响退出码，必须同时检查日志。
test_log="$(mktemp)"
trap 'rm -f -- "$test_log"' EXIT
run_checked() {
    "$godot_bin" "$@" 2>&1 | tee "$test_log"
    if grep -Eq 'SCRIPT ERROR:|ERROR:' "$test_log"; then
        printf '%s\n' '检测到引擎或脚本错误，本次测试失败。' >&2
        exit 1
    fi
}
# 首次检出必须先导入全局类，不能让 GUT 因缓存缺失提前结束。
# 同一检出连续运行时可设 NEWKOUKAI2_SKIP_IMPORT=1 跳过，少启动一次 Godot。
# 导入一次；正常结束且日志无错误返回 0。
import_attempt() {
    if ! "$godot_bin" --headless --path "$project_dir" --editor --import 2>&1 | tee "$test_log"; then
        return 1
    fi
    if grep -Eq 'SCRIPT ERROR:|ERROR:' "$test_log"; then
        return 1
    fi
    return 0
}
# 0 字节的字体缓存（12-07 线 1：并行重导字体时引擎工作线程崩溃，留下空 fontdata，之后的导入当它已是最新）。
empty_fonts() {
    find "$project_dir/.godot/imported" -name '*.fontdata' -size 0 2>/dev/null || true
}
drop_files() {
    local file
    while IFS= read -r file; do
        [[ -n "$file" ]] && rm -f -- "$file"
    done <<< "$1"
}
# 导入后有空字体缓存就删掉重导一次；仍为空则失败退出。不静默：删了什么都写进日志。
import_project() {
    local stale failed=0 empty
    stale="$(empty_fonts)"
    if [[ -n "$stale" ]]; then
        printf '检测到空字体缓存（上次导入中断留下），已删除，本次导入重建：\n%s\n' "$stale" >&2
        drop_files "$stale"
    fi
    import_attempt || failed=1
    empty="$(empty_fonts)"
    if [[ -n "$empty" ]]; then
        printf '检测到空字体缓存，已重导：\n%s\n' "$empty" >&2
        drop_files "$empty"
        failed=0
        import_attempt || failed=1
        empty="$(empty_fonts)"
        if [[ -n "$empty" ]]; then
            printf '重导后字体缓存仍为空，停止：\n%s\n' "$empty" >&2
            exit 1
        fi
    fi
    if [[ "$failed" -ne 0 ]]; then
        printf '%s\n' '导入失败：引擎退出码非 0 或检测到引擎、脚本错误。' >&2
        exit 1
    fi
}
if [[ "${NEWKOUKAI2_SKIP_IMPORT:-}" != "1" ]]; then
    import_project
fi
# NEWKOUKAI2_SCENARIO 可指向单个场景 JSON，或指向目录（同一进程内依次运行目录中全部场景）。
if [[ -n "${NEWKOUKAI2_SCENARIO:-}" ]]; then
    run_checked --headless --path "$project_dir" -s tests/scenarios/scenario_runner.gd
    exit 0
fi
run_checked --headless --path "$project_dir" \
    -s addons/gut/gut_cmdln.gd \
    -gdir=res://tests/unit,res://tests/flows,res://tests/data,res://tests/game \
    -ginclude_subdirs -gexit
