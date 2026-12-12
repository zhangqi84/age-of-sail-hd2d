"""本机双换行内容对照；不替代 macOS 等其他平台的实际执行记录。"""

import argparse
from pathlib import Path

from tools.content.state_tables import build_initial, build_tables, source_fingerprints


def compare(repo: Path, original: Path, research: Path, output: Path) -> dict[str, str]:
    """只复制导入源码及SHA清单，原版与研究材料始终只读。"""
    if output.exists():
        raise ValueError("对照输出目录已存在，拒绝覆盖")
    output = output.resolve()
    for source in (repo, original, research):
        if output.is_relative_to(source.resolve()) or source.resolve().is_relative_to(
            output
        ):
            raise ValueError("对照输出必须与仓库、原件和研究目录隔离")
    versions = {}
    sources = list(source_fingerprints(repo)) + [
        "docs/inputs/original-files.sha256",
        "docs/inputs/research-exports.sha256",
    ]
    for label, newline in (("lf", "\n"), ("crlf", "\r\n")):
        checkout = output / label / "source"
        for relative in sources:
            destination = checkout / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes(
                (repo / relative)
                .read_text(encoding="utf-8")
                .replace("\n", newline)
                .encode("utf-8")
            )
        project = output / label / "output"
        build_tables(project, original, research, True, checkout)
        versions[label] = build_initial(project, original, research, True, checkout)[
            "data_version"
        ]
    if len(set(versions.values())) != 1:
        raise ValueError(f"双换行版本不一致：{versions}")
    left, right = output / "lf/output/data", output / "crlf/output/data"
    for path in left.rglob("*.json"):
        if path.read_bytes() != (right / path.relative_to(left)).read_bytes():
            raise ValueError(f"双换行输出不一致：{path.name}")
    return versions


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("repo", "original", "research", "output"):
        parser.add_argument("--" + name, type=Path, required=True)
    args = parser.parse_args()
    print(compare(args.repo, args.original, args.research, args.output))
    print("本机LF/CRLF全部JSON逐字节一致；不能替代另一台机器的实测。")


if __name__ == "__main__":
    main()
