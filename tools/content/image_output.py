"""共享图像表示：原始索引 + 明确色表，透明索引在色表之外。"""

import re
from pathlib import Path
from PIL import Image
from .sources import sha
from .evidence import destination


def safe_name(identifier: str) -> str:
    return re.sub("[^a-z0-9_-]", "_", identifier.lower())


def planar(
    raw: bytes, block_pixels: int, planes: int, high_first: bool = True
) -> bytes:
    block_bytes = block_pixels * planes // 8
    if block_pixels % 8 or not raw or len(raw) % block_bytes:
        raise ValueError("位面长度不完整")
    result = bytearray()
    # MOD01 grouped/separated plane：每块依次放各位面，位内 MSB 先。
    for start in range(0, len(raw), block_bytes):
        for pixel in range(block_pixels):
            result.append(
                sum(
                    (
                        (
                            raw[start + p * (block_pixels // 8) + pixel // 8]
                            >> (7 - pixel % 8)
                        )
                        & 1
                    )
                    << (planes - 1 - p if high_first else p)
                    for p in range(planes)
                )
            )
    return bytes(result)


def write_shader_indices(
    project: Path,
    category: str,
    identifier: str,
    width: int,
    height: int,
    indices: bytes,
    alpha: bytes | None = None,
    protected: tuple[Path, ...] = (),
) -> dict:
    """不带场景色表的索引与alpha，透明位置也保留索引字节。"""
    if width <= 0 or height <= 0 or len(indices) != width * height:
        raise ValueError("图像尺寸非法")
    alpha = bytes([255]) * len(indices) if alpha is None else alpha
    if len(alpha) != len(indices) or any(a not in (0, 255) for a in alpha):
        raise ValueError("遮罩必须是同尺寸二值 alpha")
    filename = category + "/" + safe_name(identifier) + "_shader.idx.png"
    path = destination(project, "data/" + filename, protected)
    pixels = bytes(channel for pair in zip(indices, alpha) for channel in pair)
    Image.frombytes("LA", (width, height), pixels).save(path)
    return {
        "shader_indexed_file": filename,
        "shader_index_encoding": "r_u8_alpha",
        "sha256_shader_indexed": sha(path.read_bytes()),
    }


def write_image(
    project: Path,
    category: str,
    identifier: str,
    width: int,
    height: int,
    indices: bytes,
    palette: list,
    palette_id: str,
    alpha: bytes | None = None,
    composition: dict | None = None,
    origin: tuple[int, int] = (0, 0),
    protected: tuple[Path, ...] = (),
) -> dict:
    if len(indices) != width * height or not palette or len(palette) > 255:
        raise ValueError("图像尺寸或色表非法")
    if any(i >= len(palette) for i in indices):
        raise ValueError("图像索引越界")
    alpha = bytes([255]) * len(indices) if alpha is None else alpha
    if len(alpha) != len(indices) or any(a not in (0, 255) for a in alpha):
        raise ValueError("遮罩必须是同尺寸二值 alpha")
    filename = category + "/" + safe_name(identifier)
    paths = [
        destination(project, "data/" + filename + suffix, protected)
        for suffix in (".png", ".idx.png")
    ]
    rgba = bytes(
        channel for index, a in zip(indices, alpha) for channel in (*palette[index], a)
    )
    indexed = bytes(i if a else len(palette) for i, a in zip(indices, alpha))
    paths[0].parent.mkdir(parents=True, exist_ok=True)
    Image.frombytes("RGBA", (width, height), rgba).save(paths[0])
    pic = Image.frombytes("P", (width, height), indexed)
    colors = [v for rgb in palette for v in rgb]
    pic.putpalette(colors + [0] * (768 - len(colors)))
    pic.save(paths[1], transparency=len(palette))
    shader = write_shader_indices(
        project, category, identifier, width, height, indices, alpha, protected
    )
    return {
        "id": identifier,
        "file": filename + ".png",
        "indexed_file": filename + ".idx.png",
        **shader,
        "size": [width, height],
        "origin": list(origin),
        "palette_id": palette_id,
        "mask": "applied" if 0 in alpha else "none",
        "composition": composition or {},
        "sha256_rgba": sha(paths[0].read_bytes()),
        "sha256_indexed": sha(paths[1].read_bytes()),
        "indices_sha256": sha(indices),
        "rgba_pixels_sha256": sha(rgba),
    }
