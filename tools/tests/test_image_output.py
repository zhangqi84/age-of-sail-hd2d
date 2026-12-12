"""需求：REQ-M01-IMAGE   验收：ACC-M01-IMAGE、ACC-X-CONTENT
人工小图验证索引、RGBA、透明色不会吞掉合法黑色。
"""

from pathlib import Path
from PIL import Image
import pytest
from tools.content.image_output import write_image, planar, safe_name


def test_planar_and_dual_png(tmp_path: Path) -> None:
    # 8像素两面：plane0为10100000，plane1为01000000。
    assert planar(bytes([0xA0, 0x40]), 8, 2) == bytes([2, 1, 2, 0, 0, 0, 0, 0])
    row = write_image(
        tmp_path,
        "test",
        "TEST:8",
        2,
        2,
        bytes([0, 1, 1, 0]),
        [(0, 0, 0), (255, 0, 0)],
        "test:palette",
        bytes([255, 0, 255, 255]),
    )
    rgba = Image.open(tmp_path / "data" / row["file"])
    idx = Image.open(tmp_path / "data" / row["indexed_file"])
    assert list(rgba.getdata()) == [
        (0, 0, 0, 255),
        (255, 0, 0, 0),
        (255, 0, 0, 255),
        (0, 0, 0, 255),
    ]
    assert idx.mode == "P"
    assert list(idx.getdata()) == [0, 2, 1, 0]
    assert list(idx.convert("RGBA").getdata())[2:] == list(rgba.getdata())[2:]
    with pytest.raises(ValueError):
        write_image(tmp_path, "test", "TEST:8", 2, 2, bytes(4), [(0, 0, 0)], "p")


def test_name_mapping() -> None:
    assert safe_name("DOS:Foo.DAT:1") == "dos_foo_dat_1"


def test_output_rejects_escape_and_protected(tmp_path):
    for category, protected in (
        ("../../outside", ()),
        ("images/test", (tmp_path / "data",)),
    ):
        with pytest.raises(ValueError):
            write_image(
                tmp_path,
                category,
                "x",
                1,
                1,
                b"\0",
                [(0, 0, 0)],
                "p",
                protected=protected,
            )


def test_graph_brg4_and_reverse():
    from tools.content.images import brg4_palette

    assert brg4_palette(bytes([1, 2, 3]) * 16, 0) == [[8, 12, 4]] * 16
    assert brg4_palette(bytes([1, 2, 3]) * 16, 1) == [[52, 48, 56]] * 16
    with pytest.raises(ValueError):
        brg4_palette(bytes([16, 0, 0]) * 16, 0)


def test_shader_indices_are_palette_independent_and_preserve_mask(tmp_path):
    # 合成图：透明位置仍保留原索引，不能用烘焙RGB反推索引。
    entries = [
        write_image(
            tmp_path, "test", name, 2, 1, bytes([1, 0]), colors, name, bytes([0, 255])
        )
        for name, colors in (
            ("day", [(0, 0, 0), (255, 0, 0)]),
            ("night", [(3, 4, 5), (0, 0, 80)]),
        )
    ]
    images = [
        Image.open(tmp_path / "data" / row["shader_indexed_file"]) for row in entries
    ]
    assert [list(image.getdata()) for image in images] == [
        [(1, 0), (0, 255)],
        [(1, 0), (0, 255)],
    ]
    assert entries[0]["sha256_shader_indexed"] == entries[1]["sha256_shader_indexed"]
    assert entries[0]["sha256_rgba"] != entries[1]["sha256_rgba"]
    assert all(row["shader_index_encoding"] == "r_u8_alpha" for row in entries)


def test_unbound_shader_indices_need_no_palette(tmp_path):
    from tools.content.image_output import write_shader_indices

    row = write_shader_indices(
        tmp_path, "images/unbound", "fixture", 2, 1, bytes([0, 255]), bytes([255, 0])
    )
    assert list(
        Image.open(tmp_path / "data" / row["shader_indexed_file"]).getdata()
    ) == [(0, 255), (255, 0)]
    assert "palette_id" not in row
    assert len(row["sha256_shader_indexed"]) == 64
    with pytest.raises(ValueError):
        write_shader_indices(tmp_path, "images/unbound", "bad", 2, 1, b"\0")
