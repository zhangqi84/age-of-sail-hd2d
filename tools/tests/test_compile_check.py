"""验收：无（提交前工具，只测选文件逻辑，不起 Godot）。"""

import subprocess
from pathlib import Path

from tools.ci.compile_check import class_cache_drift, error_lines, select_files


def _git(repo: Path, *args: str) -> None:
    subprocess.run(["git", "-C", str(repo), *args], check=True, capture_output=True)


def _write(repo: Path, rel: str, text: str) -> None:
    path = repo / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _repo(tmp_path: Path) -> Path:
    repo = tmp_path / "repo"
    repo.mkdir()
    _git(repo, "init", "-q", "-b", "main")
    _git(repo, "config", "user.email", "t@example.invalid")
    _git(repo, "config", "user.name", "t")
    _write(repo, "core/base.gd", "class_name BaseThing\nextends RefCounted\n")
    _write(repo, "core/user_by_class.gd", "extends BaseThing\n")
    _write(repo, "core/user_by_path.gd", 'const B := preload("res://core/plain.gd")\n')
    _write(repo, "core/plain.gd", "extends Node\n")
    _write(repo, "core/unrelated.gd", "var x: BaseThingy\n")
    _write(repo, "core/second_hop.gd", "extends UserByClass\n")
    _write(repo, "core/gone.gd", "extends Node\n")
    _write(repo, "notes.md", "BaseThing\n")
    _git(repo, "add", "-A")
    _git(repo, "commit", "-q", "-m", "base")
    # 用本地分支充当 origin/main，避免依赖远端。
    _git(repo, "branch", "base")
    _git(repo, "checkout", "-q", "-b", "work")
    return repo


## 默认取分支改动加一层依赖：class_name 整词匹配、res:// 路径匹配；不越过第二层，不收已删除文件
def test_branch_changes_with_one_layer_of_dependents(tmp_path):
    repo = _repo(tmp_path)
    _write(
        repo, "core/base.gd", "class_name BaseThing\nextends RefCounted\nvar y := 1\n"
    )
    _git(repo, "rm", "-q", "core/gone.gd")
    _git(repo, "commit", "-qam", "change")
    _write(repo, "core/plain.gd", "extends Node\nvar z := 2\n")  # 工作区改动
    _write(repo, "core/new_one.gd", "extends Node\n")  # 未跟踪新增
    assert select_files(repo, base_ref="base").files == [
        "core/base.gd",
        "core/new_one.gd",
        "core/plain.gd",
        "core/user_by_class.gd",
        "core/user_by_path.gd",
    ]


## --no-deps 只留改动文件本身
def test_without_dependents(tmp_path):
    repo = _repo(tmp_path)
    _write(
        repo, "core/base.gd", "class_name BaseThing\nextends RefCounted\nvar y := 1\n"
    )
    assert select_files(repo, base_ref="base", with_deps=False).files == [
        "core/base.gd"
    ]


## 手动传文件（res:// 或仓库内路径）时不看分支改动，同样补一层依赖
def test_explicit_files(tmp_path, monkeypatch):
    repo = _repo(tmp_path)
    _write(repo, "core/unrelated.gd", "var x: BaseThingy\nvar w := 3\n")
    monkeypatch.chdir(repo / "core")
    assert select_files(repo, ["res://core/plain.gd"], base_ref="base").files == [
        "core/plain.gd",
        "core/user_by_path.gd",
    ]
    assert select_files(repo, ["base.gd"], base_ref="base", with_deps=False).files == [
        "core/base.gd"
    ]


## 分支没有改动 .gd 时为空
def test_no_changes(tmp_path):
    repo = _repo(tmp_path)
    assert select_files(repo, base_ref="base").files == []


## 依赖超过上限就只查改动文件本身，并报出没查的依赖个数；不设上限时全带
def test_dependent_limit(tmp_path):
    repo = _repo(tmp_path)
    _write(
        repo, "core/base.gd", "class_name BaseThing\nextends RefCounted\nvar y := 1\n"
    )
    capped = select_files(repo, base_ref="base", dep_limit=0)
    assert (capped.files, capped.skipped_deps) == (["core/base.gd"], 1)
    full = select_files(repo, base_ref="base", dep_limit=None)
    assert (full.files, full.skipped_deps) == (
        ["core/base.gd", "core/user_by_class.gd"],
        0,
    )


def _cache(repo: Path, entries: dict[str, str]) -> None:
    body = ",\n".join(
        f'{{\n"base": &"RefCounted",\n"class": &"{n}",\n"icon": "",\n"path": "res://{p}"\n}}'
        for n, p in entries.items()
    )
    _write(repo, ".godot/global_script_class_cache.cfg", f"list=[{body}]\n")


## 类表过期判定：缺类、路径变、多出已删的类都算；带 @abstract 的 class_name 照认；.gdignore 目录里的不算
def test_class_cache_drift(tmp_path):
    repo = _repo(tmp_path)
    _write(repo, "proto/.gdignore", "")
    _write(repo, "proto/skip.gd", "class_name Skipped\n")
    _write(repo, "core/abs.gd", "@abstract class_name AbsThing\nextends RefCounted\n")
    _cache(repo, {"AbsThing": "core/abs.gd", "BaseThing": "core/base.gd"})
    assert class_cache_drift(repo) == []
    _write(repo, "core/new_cls.gd", "class_name NewCls\n")
    _cache(
        repo,
        {
            "AbsThing": "core/abs.gd",
            "BaseThing": "core/old_base.gd",
            "Gone": "core/gone_cls.gd",
        },
    )
    assert class_cache_drift(repo) == [
        "类表缺 NewCls（core/new_cls.gd）",
        "BaseThing 路径已变（core/old_base.gd → core/base.gd）",
        "类表多出已删的 Gone",
    ]


## 错误行识别：解析错误、脚本错误、加载失败都算，普通输出不算
def test_error_lines():
    out = (
        "Godot Engine v4.7.2\n"
        'SCRIPT ERROR: Parse Error: The variable "a" has the same name as a parameter.\n'
        "   at: GDScript::reload (res://core/x.gd:3)\n"
        'ERROR: Failed to load script "res://core/x.gd" with error "Parse error".\n'
        "WARNING: something else\n"
    )
    assert len(error_lines(out)) == 2
