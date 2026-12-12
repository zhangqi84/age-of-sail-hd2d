"""验收：无（验收追溯检查器及生成文档自检）。"""

import json
from pathlib import Path
import shutil
import subprocess
import sys

import pytest

from tools.ci import acc_trace


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False), encoding="utf-8")


@pytest.fixture
def root(tmp_path):
    write_json(
        tmp_path / acc_trace.SPEC / "验收矩阵.json",
        {"families": [{"id": "ACC-M07-SUMMARY"}]},
    )
    write_json(
        tmp_path / acc_trace.SPEC / "重点验收案例.json",
        [{"id": "ACC-X-WIDTH", "family": "宽度"}],
    )
    schema = tmp_path / "tools/schema/acceptance_case.schema.json"
    schema.parent.mkdir(parents=True)
    shutil.copyfile(acc_trace.ROOT / "tools/schema/acceptance_case.schema.json", schema)
    write_json(
        tmp_path / "tests/acceptance/acc-m07-summary.json",
        {"family": "ACC-M07-SUMMARY", "cases": [case()]},
    )
    test = tmp_path / "tests/unit/test_summary.gd"
    test.parent.mkdir(parents=True)
    test.write_text(
        "# 验收：ACC-M07-SUMMARY、ACC-X-WIDTH\nextends GutTest\n\n"
        "## ACC-M07-SUMMARY-C01\nfunc test_summary() -> void:\n\tpass\n",
        encoding="utf-8",
    )
    refresh(tmp_path)
    return tmp_path


def case():
    return {
        "id": "ACC-M07-SUMMARY-C01",
        "title": "整数宽度",
        "dimensions": [2],
        "source": "合同#宽度",
        "expect_source": "hand:低16位独立算例",
        "status": "covered",
        "notes": "",
    }


def refresh(root):
    result = acc_trace.report(root)
    path = root / acc_trace.DOC
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(result["document"], encoding="utf-8")


def test_valid_trace_and_stable_generation(root):
    first = acc_trace.report(root)
    assert first["errors"] == []
    assert first["stats"] == {
        "families": 2,
        "expanded": 1,
        "test_files": 1,
        "cases": 1,
        "covered": 1,
        "pending": 0,
        "not_applicable": 0,
        "blocked": 0,
    }
    assert first == acc_trace.report(root)
    assert first["families"]["ACC-M07-SUMMARY"]["cases"][0]["tests"] == [
        "tests/unit/test_summary.gd::test_summary"
    ]


@pytest.mark.parametrize(
    "change,message",
    [
        (lambda s: s.replace("ACC-X-WIDTH", "ACC-X-BOGUS"), "未知验收编号"),
        (lambda s: s.replace("# 验收：", "# 备注："), "缺文件头"),
        (lambda s: s.replace("## ACC-M07-SUMMARY-C01\n", ""), "covered 但无"),
        (lambda s: s.replace("C01", "C99"), "未知验收编号"),
        (
            lambda s: s.replace(
                "# 验收：ACC-M07-SUMMARY、ACC-X-WIDTH", "# 验收：无（）"
            ),
            "原因",
        ),
    ],
)
def test_reject_bad_test_references(root, change, message):
    path = root / "tests/unit/test_summary.gd"
    path.write_text(change(path.read_text(encoding="utf-8")), encoding="utf-8")
    assert any(message in error for error in acc_trace.report(root)["errors"])


@pytest.mark.parametrize("status", ["pending", "blocked", "not_applicable"])
def test_noncovered_is_valid_only_without_function_reference(root, status):
    row = case() | {"status": status, "reason": "待实现或不适用"}
    write_json(
        root / "tests/acceptance/acc-m07-summary.json",
        {"family": "ACC-M07-SUMMARY", "cases": [row]},
    )
    assert any("必须 covered" in error for error in acc_trace.report(root)["errors"])
    path = root / "tests/unit/test_summary.gd"
    path.write_text(
        "# 验收：ACC-M07-SUMMARY\nextends GutTest\nfunc test_summary():\n\tpass\n",
        encoding="utf-8",
    )
    refresh(root)
    assert not acc_trace.report(root)["errors"]


@pytest.mark.parametrize(
    "update",
    [
        {"dimensions": [0]},
        {"dimensions": [1, 1]},
        {"status": "unknown"},
        {"status": "pending", "reason": " "},
        {"expect_source": "runtime:被测代码"},
        {"id": "ACC-M07-SUMMARY-C1"},
        {"unexpected": True},
    ],
)
def test_schema_rejects_invalid_expansion(root, update):
    write_json(
        root / "tests/acceptance/acc-m07-summary.json",
        {"family": "ACC-M07-SUMMARY", "cases": [case() | update]},
    )
    assert any("Schema" in error for error in acc_trace.report(root)["errors"])


def test_duplicate_id_and_filename_family_are_rejected(root):
    path = root / "tests/acceptance/acc-m07-summary.json"
    write_json(path, {"family": "ACC-M07-SUMMARY", "cases": [case(), case()]})
    assert any("重复用例" in error for error in acc_trace.report(root)["errors"])
    path.rename(path.with_name("wrong.json"))
    assert any("文件名" in error for error in acc_trace.report(root)["errors"])
    write_json(
        path.with_name("wrong.json"), {"family": "ACC-X-BOGUS", "cases": [case()]}
    )
    assert any("未知族" in error for error in acc_trace.report(root)["errors"])


def test_wrong_case_owner_does_not_crash_and_noncovered_needs_reason(root):
    path = root / "tests/acceptance/acc-m07-summary.json"
    write_json(
        path,
        {"family": "ACC-M07-SUMMARY", "cases": [case() | {"id": "ACC-X-WIDTH-C01"}]},
    )
    assert any("不属于族" in error for error in acc_trace.report(root)["errors"])
    write_json(
        path, {"family": "ACC-M07-SUMMARY", "cases": [case() | {"status": "pending"}]}
    )
    assert any("reason" in error for error in acc_trace.report(root)["errors"])


def test_python_requires_marker_on_docstring_first_line(root):
    path = root / "tools/tests/test_example.py"
    path.parent.mkdir(parents=True)
    path.write_text(
        '"""普通说明\n验收：无（框架自检）\n"""\ndef test_example():\n    pass\n',
        encoding="utf-8",
    )
    assert any("缺文件头" in error for error in acc_trace.report(root)["errors"])


def test_detached_or_unknown_doc_comment_cannot_cover_case(root):
    path = root / "tests/unit/test_summary.gd"
    path.write_text(
        "# 验收：ACC-M07-SUMMARY\nextends GutTest\n"
        "## ACC-X-BOGUS-C01\n\n## ACC-M07-SUMMARY-C01\n\n"
        "func test_summary():\n\tpass\n",
        encoding="utf-8",
    )
    errors = acc_trace.report(root)["errors"]
    assert any("未知验收编号" in error for error in errors)
    assert any("covered 但无" in error for error in errors)


def test_python_docstring_decorators_and_no_whitelist(root):
    path = root / "tools/tests/test_example.py"
    path.parent.mkdir(parents=True)
    path.write_text(
        '"""验收：ACC-M07-SUMMARY。"""\n'
        '## ACC-M07-SUMMARY-C01\n@pytest.mark.parametrize("value", [1])\n'
        "def test_example(value):\n    pass\n",
        encoding="utf-8",
    )
    refresh(root)
    assert not acc_trace.report(root)["errors"]
    assert (
        len(acc_trace.report(root)["families"]["ACC-M07-SUMMARY"]["cases"][0]["tests"])
        == 2
    )
    path.write_text(
        '"""验收：无（检查器自检）。"""\ndef test_ok():\n    pass\n', encoding="utf-8"
    )
    refresh(root)
    assert not acc_trace.report(root)["errors"]
    path.write_text("def test_missing():\n    pass\n", encoding="utf-8")
    assert any("缺文件头" in error for error in acc_trace.report(root)["errors"])


def test_cli_checks_document_drift_and_writes_stable_doc(root):
    command = [
        sys.executable,
        str(Path(acc_trace.__file__)),
        "--root",
        str(root),
        "--output",
        str(root / "report.json"),
    ]
    (root / acc_trace.DOC).write_text("过期", encoding="utf-8")
    assert subprocess.run(command, capture_output=True).returncode == 1
    assert (
        subprocess.run([*command, "--write-doc"], capture_output=True).returncode == 0
    )
    first = (root / acc_trace.DOC).read_bytes()
    assert (
        subprocess.run([*command, "--write-doc"], capture_output=True).returncode == 0
    )
    assert first == (root / acc_trace.DOC).read_bytes()
    assert (
        json.loads((root / "report.json").read_text(encoding="utf-8"))["errors"] == []
    )
