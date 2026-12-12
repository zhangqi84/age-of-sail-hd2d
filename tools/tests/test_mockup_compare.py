"""验收：无（界面效果图还原对比工具的自检，#397 风格 B）"""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "art"))

import mockup_compare  # noqa: E402


def test_identical_images_have_zero_difference() -> None:
    image = Image.new("RGB", (64, 36), "#806040")
    heat, stats = mockup_compare.diff_map(image, image.copy(), 32)
    assert stats.mean == 0
    assert stats.over == 0
    assert heat.getextrema() == ((0, 0), (0, 0), (0, 0))


def test_difference_uses_max_channel_and_threshold() -> None:
    mockup = Image.new("RGB", (10, 10), (0, 0, 0))
    shot = mockup.copy()
    for x in range(5):
        shot.putpixel((x, 0), (10, 100, 0))  # 最大通道差 100，超过阈值
    shot.putpixel((9, 9), (0, 0, 20))  # 差 20，不超过阈值
    _, stats = mockup_compare.diff_map(mockup, shot, 32)
    assert stats.mean == (5 * 100 + 20) / 100
    assert stats.over == 0.05


def test_fit_letterboxes_other_aspect_ratio() -> None:
    shot = Image.new("RGB", (100, 100), "white")
    fitted = mockup_compare.fit(shot, (200, 100))
    assert fitted.size == (200, 100)
    assert fitted.getpixel((10, 50)) == (0, 0, 0)
    assert fitted.getpixel((100, 50)) == (255, 255, 255)


def test_compose_scales_shot_to_mockup_and_lays_out_three_columns() -> None:
    mockup = Image.new("RGB", (1920, 1080), "#304050")
    shot = Image.new("RGB", (2560, 1440), "#304050")
    sheet, stats = mockup_compare.compose(mockup, shot, width=320)
    assert stats.mean == 0
    assert sheet.width == 320 * 3 + mockup_compare.GAP * 4
    assert sheet.height == 180 + mockup_compare.LABEL_H + mockup_compare.GAP * 2


def test_cli_writes_sheet_and_prints_summary(tmp_path: Path, capsys) -> None:
    Image.new("RGB", (64, 36), "black").save(tmp_path / "a.png")
    Image.new("RGB", (64, 36), "white").save(tmp_path / "b.png")
    out = tmp_path / "out" / "cmp.png"
    assert (
        mockup_compare.main(
            [
                str(tmp_path / "a.png"),
                str(tmp_path / "b.png"),
                "--out",
                str(out),
                "--width",
                "64",
            ]
        )
        == 0
    )
    assert out.exists()
    assert (
        "MOCKUP_DIFF mean=255.00 over=100.00% threshold=32" in capsys.readouterr().out
    )


def test_exclusion_is_left_out_of_stats_and_marked() -> None:
    mockup = Image.new("RGB", (20, 10), (0, 0, 0))
    shot = mockup.copy()
    for x in range(10):
        for y in range(10):
            shot.putpixel((x, y), (255, 255, 255))  # 左半全异
    region = mockup_compare.parse_exclusion("0,0,10,10:按原版不做")
    heat, stats = mockup_compare.diff_map(mockup, shot, 32, [region])
    assert stats.mean == 0
    assert stats.over == 0
    assert heat.getpixel((5, 5)) == (70, 70, 70)
    assert region.note == "按原版不做"


def test_bad_exclusion_is_rejected(tmp_path: Path) -> None:
    Image.new("RGB", (8, 8)).save(tmp_path / "a.png")
    try:
        mockup_compare.main(
            [
                str(tmp_path / "a.png"),
                str(tmp_path / "a.png"),
                "--out",
                str(tmp_path / "o.png"),
                "--exclude",
                "1,2:x",
            ]
        )
    except SystemExit as exit_:
        assert exit_.code == 2
    else:
        raise AssertionError("格式错误的排除区应报错")
