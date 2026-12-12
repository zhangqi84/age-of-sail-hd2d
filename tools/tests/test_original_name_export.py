"""需求：REQ-M13-NAME   验收：ACC-M13-NAME（导出字形读取静态门槛）"""

from pathlib import Path


def test_original_name_atlas_uses_export_safe_raw_png_bytes():
    source = (
        Path(__file__).resolve().parents[2] / "game/ui/name/original_name_tables.gd"
    ).read_text(encoding="utf-8")
    assert "Image.load_from_file" not in source
    # 资源包（#1114）起统一经 PackFiles 读原始字节：包内条目或散放文件，都不走图片导入映射。
    assert "PackFiles.read_bytes(path)" in source
    assert "load_png_from_buffer" in source
