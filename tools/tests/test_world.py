"""需求：REQ-M08-WEATHER   验收：ACC-M08-WEATHER、ACC-M08-NPC
#63 世界区域表：完整来源绑定、季节分段与拒绝损坏，不依赖原版文件。"""

import pytest
import struct

from tools.content import world


def fixture_events():
    main = b"".join(struct.pack("<HH", i + 1, i + 2) for i in range(10)) + bytes(
        range(10)
    )
    monster = b"".join(struct.pack("<HHB", i + 3, i + 4, i % 10) for i in range(40))
    rows = []
    for i in range(50):
        initial = i < 10
        n = i if initial else i - 10
        source = main if initial else monster
        category = "INITIAL" if initial else "QUEUE"
        offset = n * (4 if initial else 5)
        span = source[offset : offset + (4 if initial else 5)]
        x, y = struct.unpack_from("<HH", span)
        row = dict(
            stable_id=f"MOD08:DOS-CH:SEA-EVENT:{category}:{n:02d}",
            source_sha256=world.sha(source),
            file_offset=offset,
            raw_hex=span.hex(),
            x=x,
            y=y,
            type=n if initial else n % 10,
        )
        if initial:
            row.update(type_file_offset=40 + n, type_raw_hex=bytes([n]).hex())
        rows.append(row)
    return main, monster, rows


## ACC-M08-WEATHER-C02
def test_event_queue_binds_both_sources_and_preserves_full_range():
    main, monster, rows = fixture_events()
    result = world.event_queue(main, monster, rows)
    assert len(result) == 40
    assert result[0] == dict(id=0, x=3, y=4, kind=0)
    assert result[-1] == dict(id=39, x=42, y=43, kind=9)


## ACC-M08-WEATHER-C02
@pytest.mark.parametrize(
    "field,value",
    [("source_sha256", "0" * 64), ("type", 8), ("file_offset", 1), ("raw_hex", "00")],
)
def test_event_queue_rejects_unbound_or_misdescribed_record(field, value):
    main, monster, rows = fixture_events()
    rows[10][field] = value
    with pytest.raises(ValueError):
        world.event_queue(main, monster, rows)


def fixture_regions():
    raw = bytes(i % 256 for i in range(1350))
    rows = [
        {
            "stable_id": f"MOD03:DOS-CH:WEATHER:region:{i:03d}",
            "source_sha256": world.sha(raw),
            "offsets": [i, i + 450, i + 900],
            "summer": raw[i],
            "winter": raw[i + 450],
            "current": raw[i + 900],
            "raw_hex": bytes([raw[i], raw[i + 450], raw[i + 900]]).hex(),
        }
        for i in range(450)
    ]
    return raw, rows


## ACC-M08-WEATHER-C02
def test_regions_bound_to_all_three_source_segments():
    raw, rows = fixture_regions()
    result = world.regions(raw, rows)
    assert len(result) == 450
    assert result[449] == {
        "id": 449,
        "summer": raw[449],
        "winter": raw[899],
        "current": raw[1349],
    }


## ACC-M08-WEATHER-C02
@pytest.mark.parametrize(
    "damage", ["source", "offset", "value", "span", "missing", "duplicate"]
)
def test_reject_region_relabeling_or_partial_coverage(damage):
    raw, rows = fixture_regions()
    if damage == "source":
        rows[-1]["source_sha256"] = "0" * 64
    elif damage == "offset":
        rows[-1]["offsets"][2] -= 1
    elif damage == "value":
        rows[-1]["current"] ^= 1
    elif damage == "span":
        rows[-1]["raw_hex"] = "000000"
    elif damage == "missing":
        rows.pop()
    else:
        rows[-1] = rows[0]
    with pytest.raises(ValueError, match="区域"):
        world.regions(raw, rows)


## ACC-M08-WEATHER-C02
def test_wrong_windcur_span_rejected():
    raw, rows = fixture_regions()
    with pytest.raises(ValueError, match="区域"):
        world.regions(raw[:-1], rows)


def fixture_nodes():
    raw = b"".join(
        struct.pack("<6H4B", 0x8000 | i, i, 65535, 65535, 65535, 65535, 0, 1, 2, 3)
        for i in range(768)
    )
    rows = [
        dict(
            index=i,
            file_offset=i * 16,
            source_sha256=world.sha(raw),
            raw_hex=raw[i * 16 : (i + 1) * 16].hex(),
            x=i,
            y=i,
            neighbors=[65535] * 4,
            costs=[0, 1, 2, 3],
        )
        for i in range(768)
    ]
    return raw, rows


## ACC-M08-NPC-C25
def test_all_graph_nodes_bound_and_x_activity_bit_is_not_coordinate():
    raw, rows = fixture_nodes()
    result = world.bind_nodes(raw, rows)
    assert len(result) == 768
    assert result[767]["x"] == 767


## ACC-M08-NPC-C25
@pytest.mark.parametrize(
    "field,value",
    [
        ("source_sha256", "0" * 64),
        ("raw_hex", "00" * 16),
        ("x", 9),
        ("index", 9),
        ("file_offset", 9),
    ],
)
def test_graph_rejects_version_span_index_or_semantic_relabeling(field, value):
    raw, rows = fixture_nodes()
    rows[767][field] = value
    with pytest.raises(ValueError):
        world.bind_nodes(raw, rows)
