"""#286：只读核验交响版来源，Ogg granule 是解码后的实际采样帧数。"""

import hashlib
import json
import re
from pathlib import Path

ROOT = Path("content/music/remaster")
LICENSE = "licenses/musescore_general_license.md"
POOL = "pool.json"
POOL_KEY = re.compile(r"(request|region|port):(0|[1-9][0-9]*)")


def ogg_info(raw: bytes) -> tuple[int, int, int]:
    """读取 Vorbis identification 与结束页，不靠文件名或索引猜时长。"""
    position = 0
    frames = -1
    rate = channels = 0
    packet = bytearray()
    ended = False
    while position < len(raw):
        if raw[position : position + 4] != b"OggS" or position + 27 > len(raw):
            raise ValueError("交响音乐不是完整 Ogg 文件")
        header = raw[position : position + 27]
        count = header[26]
        laces = raw[position + 27 : position + 27 + count]
        start = position + 27 + count
        end = start + sum(laces)
        if len(laces) != count or end > len(raw) or ended:
            raise ValueError("交响音乐 Ogg 页被截断或结束后仍有数据")
        cursor = start
        for size in laces:
            packet.extend(raw[cursor : cursor + size])
            cursor += size
            if size < 255:
                if packet.startswith(b"\x01vorbis") and len(packet) >= 30:
                    channels = packet[11]
                    rate = int.from_bytes(packet[12:16], "little")
                packet.clear()
        if header[5] & 4:
            ended = True
            frames = int.from_bytes(header[6:14], "little", signed=True)
        position = end
    if not ended or frames <= 0 or not rate or not channels or packet:
        raise ValueError("交响音乐缺少 Vorbis 头或结束采样帧")
    return rate, channels, frames


def validate_remaster(repo: Path) -> tuple[dict, list[bytes]]:
    source = repo / ROOT
    index = json.loads((source / "index.json").read_text(encoding="utf-8"))
    tracks = index.get("tracks", [])
    if (
        not isinstance(tracks, list)
        or not tracks
        or index.get("sample_rate") != 48000
        or index.get("channels") != 2
    ):
        raise ValueError("交响音乐必须声明非空曲目表且为48kHz双声道")
    identifiers: set[str] = set()
    files: set[str] = set()
    for row in tracks:
        identifier, filename = row.get("id"), row.get("file")
        if (
            not isinstance(identifier, str)
            or not identifier
            or identifier in identifiers
            or not isinstance(filename, str)
            or Path(filename).name != filename
            or "/" in filename
            or "\\" in filename
            or ":" in filename
            or Path(filename).suffix != ".ogg"
            or filename in files
        ):
            raise ValueError("交响音乐稳定ID或文件名无效或重复")
        identifiers.add(identifier)
        files.add(filename)
    if {path.name for path in source.glob("*.ogg")} != files:
        raise ValueError("交响音乐文件集合与索引不符")
    payloads = []
    for row in tracks:
        raw = (source / row["file"]).read_bytes()
        if hashlib.sha256(raw).hexdigest() != row.get("sha256"):
            raise ValueError("交响音乐 SHA256 不符或仍是 LFS 指针：" + row["file"])
        rate, channels, frames = ogg_info(raw)
        if (rate, channels, frames) != (48000, 2, row.get("frames")):
            raise ValueError("交响音乐实际采样格式或帧数不符：" + row["file"])
        loop = row.get("loop_available")
        if type(loop) is not bool:
            raise ValueError("交响音乐循环标志必须是布尔值")
        start, end = row.get("loop_start_frame"), row.get("loop_end_frame")
        if not loop:
            valid = start is None and end is None
        else:
            valid = (
                type(start) is int and type(end) is int and 0 <= start < end == frames
            )
        if not valid:
            raise ValueError("交响音乐循环范围必须结束于实际EOF：" + row["file"])
        payloads.append(raw)
    return index, payloads


def validate_pool(repo: Path) -> bytes | None:
    """原创配乐候选表：键为 request:/region:/port: 加非负整数，值为 ORIG:* 稳定 ID 列表。

    候选 ID 不要求已在索引里（曲子文件可能稍后才入库，运行时查不到就跳过）。
    """
    path = repo / ROOT / POOL
    if not path.exists():
        return None
    raw = path.read_bytes()
    pool = json.loads(raw.decode("utf-8"))
    scenes = pool.get("scenes")
    if pool.get("format") != 1 or not isinstance(scenes, dict):
        raise ValueError("原创配乐候选表格式不对")
    for key, ids in scenes.items():
        if not POOL_KEY.fullmatch(key):
            raise ValueError("原创配乐候选表键无效：" + key)
        if (
            not isinstance(ids, list)
            or not ids
            or len(set(ids)) != len(ids)
            or not all(
                isinstance(i, str) and i.startswith("ORIG:") and len(i) > 5 for i in ids
            )
        ):
            raise ValueError("原创配乐候选只能是不重复的 ORIG:* 稳定 ID：" + key)
    return raw
