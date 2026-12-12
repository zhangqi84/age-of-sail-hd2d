"""提交前编译检查：逐个对改动的 GDScript 跑 `godot --headless --check-only`。

gdlint 只看格式与命名，查不出强类型写法错误（Variant 传给带类型参数、变量与参数同名、
基类上调子类方法等）。这些错误要到 Godot 加载脚本时才暴露，带上服务器会让整轮
GUT 脚本加载失败或卡到超时。本工具在提交前把它们拦在本机。

选文件：
- 默认取当前分支相对 `origin/main`（merge-base）改动与新增的 `.gd`，含工作区改动和未跟踪文件；
- 再加一层直接依赖它们的脚本：按改动文件的 `class_name` 或 `res://` 路径 grep；
- 也可在命令行手动传文件，手动传时同样补一层依赖（`--no-deps` 关掉）。

约束：
- 工作树没导入过（没有 `.godot/global_script_class_cache.cfg`）或类表与源码 class_name 对不上
  （切分支后没重新导入），就提示先导入并退出，不自动导入；
- 开跑前 `pgrep -x godot`，有 Godot 在跑就拒跑（本机 Godot 由主导排队）；
- 只起一个 Godot 进程、串行，单个文件超时 60 秒；
- 不清理、不改任何文件。

退出码：0 全部通过；1 有错误；2 前置条件不满足（未导入、有 Godot 在跑、找不到 Godot）。
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

BASE_REF = "origin/main"
TIMEOUT_SECONDS = 60
# 依赖超过这个数就只查改动文件本身：常用类（如 GameUi）一层就能带出几百个脚本。
DEP_LIMIT = 40
CLASS_CACHE = Path(".godot") / "global_script_class_cache.cfg"
CLASS_NAME_RE = re.compile(r"^(?:@\w+\s+)*class_name\s+([A-Za-z_]\w*)", re.MULTILINE)
# Godot 输出里表示脚本加载或解析失败的行。
ERROR_MARKERS = (
    "SCRIPT ERROR",
    "Parse Error",
    "Compile Error",
    "Failed to load script",
)


def _git(repo: Path, *args: str) -> list[str]:
    out = subprocess.run(
        ["git", "-C", str(repo), *args],
        check=True,
        capture_output=True,
        text=True,
    ).stdout
    return [line for line in out.splitlines() if line.strip()]


def changed_scripts(repo: Path, base_ref: str = BASE_REF) -> list[str]:
    """分支相对 base_ref 改动或新增的 .gd（含工作区改动与未跟踪文件，不含已删除的）。"""
    base = _git(repo, "merge-base", "HEAD", base_ref)[0]
    names = set(
        _git(repo, "diff", "--name-only", "--diff-filter=ACMR", base, "--", "*.gd")
    )
    names.update(_git(repo, "ls-files", "--others", "--exclude-standard", "--", "*.gd"))
    return sorted(n for n in names if (repo / n).is_file())


def all_scripts(repo: Path) -> list[str]:
    """仓库里所有现存的 .gd（已跟踪加未跟踪）。"""
    names = set(_git(repo, "ls-files", "--", "*.gd"))
    names.update(_git(repo, "ls-files", "--others", "--exclude-standard", "--", "*.gd"))
    return sorted(n for n in names if (repo / n).is_file())


def _read(path: Path) -> str:
    return path.read_text(encoding="utf-8", errors="replace")


def dependents(repo: Path, targets: list[str], candidates: list[str]) -> list[str]:
    """candidates 里直接引用 targets 的脚本（按 class_name 整词或 res:// 路径，只查一层）。"""
    needles: list[re.Pattern[str]] = []
    for rel in targets:
        needles.append(re.compile(re.escape(f"res://{rel}")))
        for name in CLASS_NAME_RE.findall(_read(repo / rel)):
            needles.append(re.compile(rf"\b{re.escape(name)}\b"))
    if not needles:
        return []
    own = set(targets)
    found = []
    for rel in candidates:
        if rel in own:
            continue
        text = _read(repo / rel)
        if any(n.search(text) for n in needles):
            found.append(rel)
    return found


CACHE_ENTRY_RE = re.compile(r'"class": &"(\w+)".*?"path": "res://([^"]+)"', re.DOTALL)


def _ignored(repo: Path, rel: str) -> bool:
    """Godot 不扫描含 .gdignore 的目录及其子目录。"""
    parent = (repo / rel).parent
    while True:
        if (parent / ".gdignore").exists():
            return True
        if parent == repo or parent == parent.parent:
            return False
        parent = parent.parent


def class_cache_drift(repo: Path) -> list[str]:
    """类表缓存与源码 class_name 对不上的地方；非空说明导入已过期，检查结果会大面积误报。"""
    cached = dict(
        CACHE_ENTRY_RE.findall((repo / CLASS_CACHE).read_text(encoding="utf-8"))
    )
    source: dict[str, str] = {}
    for rel in all_scripts(repo):
        if _ignored(repo, rel):
            continue
        for name in CLASS_NAME_RE.findall(_read(repo / rel)):
            source[name] = rel
    drift = [f"类表缺 {n}（{p}）" for n, p in sorted(source.items()) if n not in cached]
    drift += [
        f"{n} 路径已变（{cached[n]} → {p}）"
        for n, p in sorted(source.items())
        if n in cached and cached[n] != p
    ]
    drift += [f"类表多出已删的 {n}" for n in sorted(cached) if n not in source]
    return drift


def _normalize(repo: Path, raw: str) -> str:
    """把命令行传入的路径（绝对、相对或 res://）规整成仓库相对路径。"""
    if raw.startswith("res://"):
        return raw[len("res://") :]
    path = Path(raw)
    if not path.is_absolute():
        path = (Path.cwd() / path).resolve()
    try:
        return path.relative_to(repo.resolve()).as_posix()
    except ValueError:
        raise FileNotFoundError(f"不在仓库内：{raw}") from None


@dataclass
class Selection:
    files: list[str]
    # 因超过上限而没查的依赖个数。
    skipped_deps: int = 0


def select_files(
    repo: Path,
    explicit: list[str] | None = None,
    base_ref: str = BASE_REF,
    with_deps: bool = True,
    dep_limit: int | None = DEP_LIMIT,
) -> Selection:
    """要检查的脚本：手动传入的或分支改动的，加一层直接依赖（超过 dep_limit 就不带）。"""
    if explicit:
        targets = sorted({_normalize(repo, raw) for raw in explicit})
        missing = [t for t in targets if not (repo / t).is_file()]
        if missing:
            raise FileNotFoundError("找不到：" + "、".join(missing))
    else:
        targets = changed_scripts(repo, base_ref)
    if not with_deps or not targets:
        return Selection(targets)
    deps = dependents(repo, targets, all_scripts(repo))
    if dep_limit is not None and len(deps) > dep_limit:
        return Selection(targets, len(deps))
    return Selection(sorted(set(targets) | set(deps)))


@dataclass
class Result:
    path: str
    errors: list[str] = field(default_factory=list)


def error_lines(output: str) -> list[str]:
    return [
        line.strip()
        for line in output.splitlines()
        if any(m in line for m in ERROR_MARKERS)
    ]


def check_one(
    godot: str, repo: Path, rel: str, timeout: int = TIMEOUT_SECONDS
) -> Result:
    cmd = [
        godot,
        "--headless",
        "--path",
        str(repo),
        "--check-only",
        "-s",
        f"res://{rel}",
    ]
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return Result(rel, [f"超时（{timeout} 秒）"])
    errors = error_lines(proc.stdout + "\n" + proc.stderr)
    if proc.returncode != 0 and not errors:
        tail = [
            ln.strip() for ln in (proc.stdout + proc.stderr).splitlines() if ln.strip()
        ]
        errors = [f"退出码 {proc.returncode}"] + tail[-3:]
    return Result(rel, errors)


def godot_running() -> bool:
    return subprocess.run(["pgrep", "-x", "godot"], capture_output=True).returncode == 0


def find_godot(explicit: str | None) -> str | None:
    return explicit or os.environ.get("GODOT_BIN") or shutil.which("godot")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument(
        "files", nargs="*", help="要检查的 .gd；不传则取分支相对 origin/main 的改动"
    )
    parser.add_argument("--base", default=BASE_REF, help="比较基准（默认 origin/main）")
    parser.add_argument("--no-deps", action="store_true", help="不补依赖它们的脚本")
    parser.add_argument(
        "--all-deps", action="store_true", help=f"依赖超过 {DEP_LIMIT} 个也全查"
    )
    parser.add_argument(
        "--godot", help="Godot 可执行文件；默认 GODOT_BIN 或 PATH 上的 godot"
    )
    parser.add_argument(
        "--list", action="store_true", help="只列出要检查的文件，不起 Godot"
    )
    args = parser.parse_args(argv)

    repo = Path(_git(Path.cwd(), "rev-parse", "--show-toplevel")[0])
    try:
        selection = select_files(
            repo,
            args.files,
            args.base,
            not args.no_deps,
            None if args.all_deps else DEP_LIMIT,
        )
    except (FileNotFoundError, ValueError) as err:
        print(f"编译检查：{err}")
        return 2
    files = selection.files
    skipped = ""
    if selection.skipped_deps:
        skipped = f"；依赖 {selection.skipped_deps} 个未查，可加 --all-deps"
    if args.list:
        for rel in files:
            print(rel)
        if skipped:
            print(skipped.lstrip("；"))
        return 0
    if not files:
        print("编译检查：没有要检查的 .gd")
        return 0
    if not (repo / CLASS_CACHE).is_file():
        print(
            f"编译检查：工作树未导入（缺 {CLASS_CACHE}）；先向主导申请空档并导入，再跑本检查"
        )
        return 2
    drift = class_cache_drift(repo)
    if drift:
        print(
            f"编译检查：类表与源码不一致 {len(drift)} 处，导入已过期；"
            "先向主导申请空档重新导入，再跑本检查"
        )
        for line in drift[:10]:
            print(f"- {line}")
        return 2
    if godot_running():
        print("编译检查：已有 godot 在运行，拒跑；先向主导申请本机 Godot 空档")
        return 2
    godot = find_godot(args.godot)
    if not godot:
        print("编译检查：找不到 Godot；用 --godot 或 GODOT_BIN 指定")
        return 2

    failed: list[Result] = []
    for i, rel in enumerate(files, 1):
        result = check_one(godot, repo, rel)
        print(
            f"[{i}/{len(files)}] {'失败' if result.errors else '通过'} {rel}",
            flush=True,
        )
        if result.errors:
            print(f"    {result.errors[0]}", flush=True)
            failed.append(result)
    total = sum(len(r.errors) for r in failed)
    if not failed:
        print(f"编译检查通过：{len(files)} 个脚本，错误 0 行{skipped}")
        return 0
    print(
        f"编译检查失败：{len(files)} 个脚本中 {len(failed)} 个出错，错误 {total} 行{skipped}"
    )
    for r in failed:
        print(f"- {r.path}")
        for line in r.errors[:5]:
            print(f"    {line}")
    return 1


if __name__ == "__main__":
    sys.exit(main())
