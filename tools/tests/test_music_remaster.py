"""需求：REQ-M01-MUSIC   验收：ACC-M01-MUSIC
交响资源按源索引声明校验；人工 Ogg 页只用于文件结构测试，不生成音乐。
"""

import hashlib
import json
from pathlib import Path

import pytest

from tools.content.music_remaster import ROOT, validate_remaster


def write_index(repo: Path, rows: list[dict]) -> bytes:
    """用最小 identification 包与 EOF 页隔离索引校验，不依赖编码器。"""
    packet = b"\x01vorbis" + bytes(4) + b"\x02" + (48000).to_bytes(4, "little")
    packet += bytes(30 - len(packet))
    header = bytearray(27)
    header[:4] = b"OggS"
    header[5] = 4
    header[6:14] = (100).to_bytes(8, "little")
    header[26] = 1
    raw = bytes(header) + bytes([len(packet)]) + packet
    source = repo / ROOT
    source.mkdir(parents=True)
    for row in rows:
        row.update(sha256=hashlib.sha256(raw).hexdigest(), frames=100)
        (source / row["file"]).write_bytes(raw)
    (source / "index.json").write_text(
        json.dumps({"sample_rate": 48000, "channels": 2, "tracks": rows}),
        encoding="utf-8",
    )
    return raw


@pytest.mark.parametrize("track_id", ["MOD01:DOS-CH:D2.MML:ROW:11", "EXTRA:harbor"])
@pytest.mark.parametrize("loop", [False, True])
def test_arbitrary_track_uses_declared_loop_mode(tmp_path, track_id, loop):
    row = {
        "id": track_id,
        "file": "harbor.ogg",
        "loop_available": loop,
        "loop_start_frame": 20 if loop else None,
        "loop_end_frame": 100 if loop else None,
    }
    raw = write_index(tmp_path, [row])
    index, payloads = validate_remaster(tmp_path)
    assert index["tracks"] == [row]
    assert payloads == [raw]


@pytest.mark.parametrize(
    ("loop", "start", "end"),
    [
        (False, 0, 100),
        (True, None, None),
        (True, -1, 100),
        (True, 100, 100),
        (True, 20, 99),
        (True, False, 100),
        (None, None, None),
        (1, 20, 100),
    ],
)
def test_declared_loop_rejects_invalid_type_or_range(tmp_path, loop, start, end):
    write_index(
        tmp_path,
        [
            {
                "id": "EXTRA:harbor",
                "file": "harbor.ogg",
                "loop_available": loop,
                "loop_start_frame": start,
                "loop_end_frame": end,
            }
        ],
    )
    with pytest.raises(ValueError, match="循环"):
        validate_remaster(tmp_path)


@pytest.mark.parametrize("field", ["id", "file"])
def test_duplicate_track_identity_is_rejected(tmp_path, field):
    rows = [
        {
            "id": name,
            "file": name + ".ogg",
            "loop_available": False,
            "loop_start_frame": None,
            "loop_end_frame": None,
        }
        for name in ("harbor", "sea")
    ]
    rows[1][field] = rows[0][field]
    write_index(tmp_path, rows)
    with pytest.raises(ValueError):
        validate_remaster(tmp_path)


def test_pool_copied_and_validated(tmp_path):
    """原创配乐候选表：随 copy_remaster 原样复制；键与 ID 写法不对就拒绝。"""
    import json
    from pathlib import Path

    from tools.content import music_remaster

    repo = Path(__file__).resolve().parents[2]
    raw = music_remaster.validate_pool(repo)
    assert raw is not None
    pool = json.loads(raw.decode("utf-8"))
    scenes = pool["scenes"]
    # 主导 11-22 定：堺、长崎日本曲，东亚其余中国曲；北非、东地中海中东曲；东南亚曲（同日补）。
    assert scenes["port:98"] == scenes["port:99"] == ["ORIG:city_japan"]
    assert scenes["region:12"] == ["ORIG:city_china"]
    assert scenes["region:3"] == scenes["region:4"] == ["ORIG:city_mideast"]
    assert scenes["region:11"] == ["ORIG:city_seasia"]
    # 开源版热带 4 区仅保留纯原创地域曲。
    assert scenes["region:5"] == scenes["region:8"] == ["ORIG:city_africa"]
    assert scenes["region:6"] == scenes["region:7"] == ["ORIG:city_americas"]
    assert all(
        scenes[f"request:{n}"] == ["ORIG:sea_tailwind", "ORIG:sea_farwater"]
        for n in range(4, 10)
    )
    fake = tmp_path / "content/music/remaster"
    fake.mkdir(parents=True)
    for bad in (
        {"format": 1, "scenes": {"town:1": ["ORIG:x"]}},
        {"format": 1, "scenes": {"port:1": ["STORY:x"]}},
        {"format": 1, "scenes": {"port:1": []}},
        {"format": 2, "scenes": {}},
    ):
        (fake / "pool.json").write_text(json.dumps(bad), encoding="utf-8")
        try:
            music_remaster.validate_pool(tmp_path)
        except ValueError:
            continue
        raise AssertionError(f"应拒绝：{bad}")
    (fake / "pool.json").unlink()
    assert music_remaster.validate_pool(tmp_path) is None
