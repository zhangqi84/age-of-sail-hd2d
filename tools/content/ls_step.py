"""K03 C-1：LS 步骤，保留全部成员校验与输出约定。"""

import json
from collections import Counter
from pathlib import Path

from .ls11 import Member, decode
from .sources import check_hashes, read_hashes, sha


def verify_member(member: Member, row: dict) -> str | None:
    if (member.offset, member.packed_size) != (
        row["packed_offset"],
        row["packed_bytes"],
    ):
        return "目录跨度不一致"
    if row.get("unpacked_sha256"):
        size, digest = row["unpacked_bytes"], row["unpacked_sha256"]
    else:
        return "缺少解压字节期望值"
    if member.unpacked_size != size or sha(member.data) != digest:
        return "解压长度或 SHA 不一致"
    return None


def build_ls(
    project: Path, original: Path, research: Path | None, verify: bool, repo: Path
) -> dict:
    project, original = project.resolve(), original.resolve()
    research = research.resolve() if research is not None else None
    # 防止输出路径通过链接写入只读材料，或者覆盖以前的产物。
    destination = project / "build" / "members"
    if destination.resolve() != destination or destination.exists():
        raise ValueError("输出目录已存在或经过链接，请使用新的项目输出目录")
    if any(
        destination.is_relative_to(p) or p.is_relative_to(destination)
        for p in (original, research)
        if p is not None
    ):
        raise ValueError("输出与只读来源重叠")
    hashes = {
        name: value
        for name, value in read_hashes(
            repo / "docs/inputs/original-files.sha256"
        ).items()
        if name.endswith(".LZW")
    }
    actual = {p.name for p in original.iterdir() if p.suffix.lower() == ".lzw"}
    if actual != set(hashes):
        raise ValueError("LZW 文件集合与原版 SHA 清单不同")
    check_hashes(original, hashes)
    research_hashes: dict[str, str] = {}
    catalog_members: dict[tuple[str, int], dict] = {}
    if research is not None:
        prefix = "exports/resource-catalog/dos-v1/"
        research_hashes = {
            name.removeprefix("exports/"): value
            for name, value in read_hashes(
                repo / "docs/inputs/research-exports.sha256"
            ).items()
            if name.startswith(prefix)
        }
        if not research_hashes:
            raise ValueError("研究来源清单为空")
        check_hashes(research, research_hashes)
        catalog = json.loads(
            (research / "resource-catalog/dos-v1/catalog.json").read_text(
                encoding="utf-8"
            )
        )
        for row in catalog["resources"]:
            selector = row.get("selector", {})
            if row.get("file") in hashes and set(selector) == {"member"}:
                key = (row["file"], selector["member"])
                if key in catalog_members:
                    raise ValueError(f"研究目录成员重复：{key}")
                catalog_members[key] = row
    oracle_path = repo / "tests/oracles/content/ls_members.json"
    oracle_bytes = oracle_path.read_bytes()
    oracle = json.loads(oracle_bytes)
    expected = {}
    for source_row in oracle["members"]:
        row = dict(source_row)
        key = (row["file"], row["member"])
        if key in expected or row["source_file_sha256"] != hashes.get(row["file"]):
            raise ValueError(f"原始成员期望值重复或来源不一致：{key}")
        if row["directory_offset"] != 0x110 + row["member"] * 12:
            raise ValueError(f"期望值目录位置不一致：{key}")
        if (
            row["file"] == "OPGRAPH.LZW"
            and row["unpacked_sha256"] is None
            and key in catalog_members
        ):
            catalog_row = catalog_members[key]
            if (row["packed_offset"], row["packed_bytes"], row["unpacked_bytes"]) != (
                catalog_row["locator"]["offset"],
                catalog_row["locator"]["length"],
                catalog_row["unpacked_bytes"],
            ):
                raise ValueError(f"OPGRAPH 两份期望值跨度或长度冲突：{key}")
            row["unpacked_sha256"] = catalog_row["unpacked_sha256"]
        expected[key] = row
    if oracle["count"] != len(expected) or {f for f, _ in expected} != set(hashes):
        raise ValueError("原始成员期望值数量或文件集合不一致")
    decoded = {name: decode((original / name).read_bytes()) for name in sorted(hashes)}
    rows, exceptions = [], []
    counts: Counter[str] = Counter()
    for name, members in decoded.items():
        signature = (original / name).read_bytes()[:4].decode("ascii")
        counts[signature] += 1
        if verify and {i for f, i in expected if f == name} != set(range(len(members))):
            exceptions.append({"file": name, "reason": "研究成员编号/数量不一致"})
        for member in members:
            key = (name, member.index)
            issue = None
            if verify:
                issue = (
                    verify_member(member, expected[key])
                    if key in expected
                    and (
                        research is not None
                        or expected[key].get("unpacked_sha256") is not None
                    )
                    else (
                        None
                        if research is None and key in expected
                        else "研究目录缺少成员"
                    )
                )
                if key in expected and expected[key]["magic"] != signature:
                    issue = "文件签名不一致"
            if issue:
                exceptions.append(
                    {"file": name, "member": member.index, "reason": issue}
                )
            rows.append(
                {
                    "file": name,
                    "signature": signature,
                    "index": member.index,
                    "offset": member.offset,
                    "packed_size": member.packed_size,
                    "unpacked_size": member.unpacked_size,
                    "sha256": sha(member.data),
                    "resource_id": expected.get(key, {}).get("resource_id"),
                    "verified": verify and issue is None,
                }
            )
    report = {
        "tool_version": "0.1.0",
        "sources": hashes,
        "research_sources": research_hashes,
        "oracle_sha256": sha(oracle_bytes),
        "signature_counts": dict(counts),
        "member_count": len(rows),
        "members": rows,
        "exceptions": exceptions,
        "verified": verify and not exceptions,
    }
    destination.mkdir(parents=True)
    for name, members in decoded.items():
        folder = destination / name.lower()
        folder.mkdir()
        for member in members:
            (folder / f"{member.index:03}.bin").write_bytes(member.data)
    (destination / "members.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )
    return report
