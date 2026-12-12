"""需求：REQ-M13-PRESENT   验收：ACC-X-PORTABLE"""

import pytest

from tools.content.manifest import payload_files


def test_only_three_empty_engine_ignore_markers_are_excluded(tmp_path):
    for name in ("images/.gdignore", "maps/.gdignore", "music/.gdignore"):
        path = tmp_path / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(b"")
    payload = tmp_path / "maps/world.json"
    payload.write_bytes(b"{}")
    rows = payload_files(tmp_path)
    assert [row["path"] for row in rows] == ["maps/world.json"]
    assert (
        rows[0]["sha256"]
        == "44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a"
    )


@pytest.mark.parametrize(
    "name,content",
    [
        ("font/.gdignore", b""),
        ("maps/.gdignore", b"x"),
        ("images/.gdignore", b"\n"),
        ("music/.gdignore", b"x"),
    ],
)
def test_unknown_or_nonempty_engine_markers_are_rejected(tmp_path, name, content):
    path = tmp_path / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(content)
    with pytest.raises(ValueError, match="非法内容产物路径"):
        payload_files(tmp_path)
