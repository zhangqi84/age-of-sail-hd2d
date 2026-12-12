"""验收族与测试追溯：检查文件头、展开用例和生成文档的一致性。"""

import argparse
import ast
import json
from pathlib import Path
import re

from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parents[2]
SPEC = Path("docs/research/有效目录/spec")
DOC = Path("docs/architecture/acc-trace.md")
ACC = re.compile(r"ACC-[A-Z0-9]+(?:-[A-Z0-9]+)+")
CASE = re.compile(r"(.+)-C[0-9]{2,}$")
STATES = ("covered", "pending", "not_applicable", "blocked")


def _header(source: str, python: bool) -> str:
    if python:
        doc = ast.get_docstring(ast.parse(source), clean=False) or ""
        return doc.splitlines()[0] if doc else ""
    lines = []
    for line in source.splitlines():
        if not line.strip():
            if lines:
                break
            continue
        if not line.startswith("#"):
            break
        lines.append(line)
    return "\n".join(lines)


def _case_refs(source: str, python: bool) -> list[tuple[str, str]]:
    """仅关联函数前连续文档注释，正文字符串不构成覆盖证据。"""
    lines = source.splitlines()
    functions = []
    if python:
        for node in ast.walk(ast.parse(source)):
            if isinstance(
                node, (ast.FunctionDef, ast.AsyncFunctionDef)
            ) and node.name.startswith("test_"):
                start = min([node.lineno, *[d.lineno for d in node.decorator_list]])
                functions.append((start, node.name))
    else:
        for index, line in enumerate(lines, 1):
            match = re.match(r"func (test_\w+)\(", line)
            if match:
                functions.append((index, match[1]))
    refs = []
    for start, name in functions:
        index = start - 2
        while index >= 0 and lines[index].lstrip().startswith("##"):
            refs.extend((identifier, name) for identifier in ACC.findall(lines[index]))
            index -= 1
    return refs


def _cell(text: str) -> str:
    return text.replace("|", "\\|").replace("\n", " ")


def render_doc(result: dict) -> str:
    lines = [
        "# 验收追溯表",
        "",
        "由 `python tools/ci/acc_trace.py --write-doc` 生成，请勿手改。",
        "",
        "文件引用与 covered 只表示测试映射，不表示已经运行通过或全部规则完成。",
        "",
        "| 族 | 名称 | 展开 | 用例数 | covered | pending | not_applicable | blocked | 引用测试文件数 |",
        "|---|---|---|---:|---:|---:|---:|---:|---:|",
    ]
    for family, row in result["families"].items():
        counts = row["counts"]
        lines.append(
            f"| {family} | {_cell(row['title'])} | {'已展开' if row['expanded'] else '未展开'} | "
            f"{len(row['cases'])} | "
            + " | ".join(str(counts[s]) for s in STATES)
            + f" | {len(row['files'])} |"
        )
    for family, row in result["families"].items():
        lines.extend(["", f"## {family}", ""])
        if row["expanded"]:
            lines.extend(
                [
                    "| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |",
                    "|---|---|---|---|---|---|",
                ]
            )
            for case in row["cases"]:
                tests = "<br>".join(case["tests"]) or "—"
                lines.append(
                    f"| {case['id']} | {_cell(case['title'])} | "
                    + ",".join(map(str, case["dimensions"]))
                    + f" | {case['status']} | {tests} | {_cell(case.get('reason', ''))} |"
                )
        else:
            lines.extend(
                [f"- `{name}`" for name in row["files"]] or ["暂无文件级引用。"]
            )
    return "\n".join(lines) + "\n"


def report(root: Path) -> dict:
    root = Path(root)
    errors = []
    families = {}
    try:
        matrix = json.loads((root / SPEC / "验收矩阵.json").read_text(encoding="utf-8"))
        cross = json.loads(
            (root / SPEC / "重点验收案例.json").read_text(encoding="utf-8")
        )
        requirements_path = root / SPEC / "requirements.json"
        requirements = (
            json.loads(requirements_path.read_text(encoding="utf-8"))["requirements"]
            if requirements_path.exists()
            else []
        )
        titles = {row["acceptance_family"]: row["title"] for row in requirements}
        for row in [*matrix["families"], *cross]:
            family = row["id"]
            if family in families:
                errors.append(f"重复验收族：{family}")
            families[family] = {
                "title": titles.get(family, row.get("family", family)),
                "expanded": False,
                "cases": [],
                "files": [],
                "counts": dict.fromkeys(STATES, 0),
            }
        schema = json.loads(
            (root / "tools/schema/acceptance_case.schema.json").read_text(
                encoding="utf-8"
            )
        )
        Draft202012Validator.check_schema(schema)
        validator = Draft202012Validator(schema)
    except (OSError, ValueError, KeyError) as exc:
        return {"errors": [f"追溯输入读取失败：{exc}"], "families": {}, "stats": {}}
    cases = {}
    for path in sorted((root / "tests/acceptance").glob("*.json")):
        relative = path.relative_to(root).as_posix()
        try:
            expanded = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError) as exc:
            errors.append(f"{relative}：{exc}")
            continue
        invalid = sorted(validator.iter_errors(expanded), key=lambda e: str(e.path))
        errors.extend(f"{relative} Schema {list(e.path)}：{e.message}" for e in invalid)
        if invalid:
            continue
        family = expanded["family"]
        if family not in families:
            errors.append(f"{relative}：未知族 {family}")
            continue
        if path.stem != family.lower():
            errors.append(f"{relative}：文件名必须等于族编号小写")
        if families[family]["expanded"]:
            errors.append(f"重复展开族：{family}")
        families[family]["expanded"] = True
        for entry in expanded["cases"]:
            case = dict(entry, tests=[])
            if CASE.fullmatch(case["id"])[1] != family:
                errors.append(f"用例编号不属于族：{case['id']}")
                continue
            if case["id"] in cases:
                errors.append(f"重复用例编号：{case['id']}")
            cases[case["id"]] = case
            families[family]["cases"].append(case)
    files = sorted(
        [
            *(root / "tests").rglob("test_*.gd"),
            *(root / "tools/tests").glob("test_*.py"),
        ]
    )
    for path in files:
        relative = path.relative_to(root).as_posix()
        try:
            source = path.read_text(encoding="utf-8")
            header = _header(source, path.suffix == ".py")
            marker = re.search(r"验收：([^\n]+)", header)
            if not marker:
                errors.append(f"{relative}：缺文件头验收标注")
                continue
            value = marker[1].strip()
            ids = ACC.findall(value)
            if not ids and not re.fullmatch(r"无（[^（）]+）[。]?", value):
                errors.append(f"{relative}：验收必须引用编号或无（原因）")
            refs = [(identifier, None) for identifier in ids]
            refs.extend(_case_refs(source, path.suffix == ".py"))
            for line in source.splitlines():
                if line.startswith("##"):
                    for identifier in ACC.findall(line):
                        if identifier not in families and identifier not in cases:
                            errors.append(f"{relative}：未知验收编号 {identifier}")
            for identifier, function in refs:
                if identifier in families:
                    family = identifier
                elif identifier in cases:
                    case = cases[identifier]
                    family = CASE.fullmatch(identifier)[1]
                    if function:
                        case["tests"].append(f"{relative}::{function}")
                        if case["status"] != "covered":
                            errors.append(
                                f"{relative}::{function}：引用用例 {identifier} 必须 covered"
                            )
                    else:
                        errors.append(
                            f"{relative}：文件头应引用族而非用例 {identifier}"
                        )
                else:
                    errors.append(f"{relative}：未知验收编号 {identifier}")
                    continue
                families[family]["files"].append(relative)
        except (OSError, SyntaxError) as exc:
            errors.append(f"{relative}：无法读取测试 {exc}")
    for identifier, case in sorted(cases.items()):
        case["tests"] = sorted(set(case["tests"]))
        if case["status"] == "covered" and not case["tests"]:
            errors.append(f"{identifier}：covered 但无测试函数引用")
    counts = dict.fromkeys(STATES, 0)
    for row in families.values():
        row["files"] = sorted(set(row["files"]))
        row["cases"].sort(key=lambda case: case["id"])
        for case in row["cases"]:
            row["counts"][case["status"]] += 1
            counts[case["status"]] += 1
    result = {
        "families": dict(sorted(families.items())),
        "errors": errors,
        "stats": {
            "families": len(families),
            "expanded": sum(row["expanded"] for row in families.values()),
            "test_files": len(files),
            "cases": len(cases),
            **counts,
        },
    }
    text = render_doc(result)
    result["document"] = text
    doc = root / DOC
    if not doc.exists() or doc.read_text(encoding="utf-8") != text:
        errors.append(f"{DOC.as_posix()}：生成文档过期，请运行 --write-doc")
    return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--write-doc", action="store_true")
    args = parser.parse_args()
    result = report(args.root)
    if args.write_doc and "document" in result:
        path = args.root / DOC
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(result["document"], encoding="utf-8", newline="\n")
        result = report(args.root)
    output = {key: value for key, value in result.items() if key != "document"}
    text = json.dumps(output, ensure_ascii=False, indent=2) + "\n"
    if args.output:
        args.output.write_text(text, encoding="utf-8")
    else:
        print(text, end="")
    if result["errors"]:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
