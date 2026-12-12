"""需求：REQ-M02-TEXT   验收：ACC-M02-TEXT
界面包、剧情改写包出现 JSON 重复键时构建与 rebatch 报错（#676：git 自动合并写出重复键）。
"""

from pathlib import Path

import pytest

from tools.content.text import load_package

REPO = Path(__file__).resolve().parents[2]


def test_duplicate_entry_key_is_rejected(tmp_path: Path) -> None:
    path = tmp_path / "ui" / "zh_hans.json"
    path.parent.mkdir()
    path.write_text(
        '{"entries": {"ui:a": {"text": "甲"}, "ui:b": {"text": "乙"}, "ui:a": {"text": "甲"}}}',
        encoding="utf-8",
    )
    with pytest.raises(ValueError, match="zh_hans.json（ui）：重复键：ui:a"):
        load_package(path)


def test_same_key_in_different_objects_is_allowed(tmp_path: Path) -> None:
    path = tmp_path / "zh_hans.json"
    path.write_text(
        '{"entries": {"ui:a": {"text": "甲"}, "ui:b": {"text": "乙"}}}',
        encoding="utf-8",
    )
    assert list(load_package(path)["entries"]) == ["ui:a", "ui:b"]


@pytest.mark.parametrize("folder", ["ui", "story_modern"])
def test_repo_packages_have_no_duplicate_keys(folder: str) -> None:
    for path in sorted((REPO / "content" / "text" / folder).glob("*.json")):
        load_package(path)
