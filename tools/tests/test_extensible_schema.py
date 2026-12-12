"""需求：REQ-M01-IDENTITY   验收：ACC-M01-IDENTITY、ACC-M13-NAME
#42：通用模型的实体空间与原版二进制位宽分离。
"""

from tools.schema.generate import schemas
from tools.content.state_tables import permit_nation
import jsonschema
import pytest


def test_chinese_name_limit_is_six_characters_and_schema_keeps_max_length():
    props = schemas()["initial_state"]["$defs"]["Person"]["properties"]
    for key in ("custom_first_name", "custom_last_name"):
        assert props[key]["maxLength"] == 6
        jsonschema.validate("甲乙丙丁戊己", props[key])
        jsonschema.validate("abcdef", props[key])
        with pytest.raises(jsonschema.ValidationError):
            jsonschema.validate("甲乙丙丁戊己庚", props[key])


def test_entity_space_is_extensible_but_slot_capacity_stays_fixed():
    schema = schemas()["initial_state"]
    for table in ("persons", "ports", "port_locations", "items", "discoveries"):
        assert "maxItems" not in schema["properties"][table]
        assert "minItems" not in schema["properties"][table]
    assert schema["properties"]["nations"]["maxItems"] == 7
    assert schema["$defs"]["Person"]["properties"]["id"]["maximum"] == 2147483647
    assert (
        schema["$defs"]["ShipInventory"]["properties"]["cargo_goods_ids"]["items"][
            "maximum"
        ]
        == 2147483647
    )
    assert (
        schema["$defs"]["ShipInventory"]["properties"]["cargo_goods_ids"]["maxItems"]
        == 5
    )


def test_prices_use_explicit_ids_and_rng_metadata_are_backward_compatible():
    all_schemas = schemas()
    prices = all_schemas["trade_regions"]["$defs"]["TradeRegionDef"]["properties"][
        "sell_prices"
    ]
    assert prices["items"]["required"] == ["goods_id", "price"]
    assert "maxItems" not in prices
    assert "key" in all_schemas["persons"]["$defs"]["PersonDef"]["required"]
    props = all_schemas["initial_state"]["properties"]
    assert "ext" in props["rng"]["properties"]
    assert "ext" not in props["rng"]["required"]
    assert "content_packs" in props["meta"]["properties"]
    assert "content_packs" not in props["meta"]["required"]


def test_each_original_permit_item_matches_original_id_comparison():
    for item in range(100):
        for nation in range(7):
            assert (permit_nation(item) == nation) == (
                nation < 6 and item == 0x23 + nation
            )


@pytest.mark.parametrize(
    "model,field,cells",
    [
        ("Person", "custom_first_name", 6),
        ("Person", "custom_last_name", 6),
        ("Ship", "custom_name", 7),
        ("PortLocation", "custom_name", 8),
    ],
)
def test_name_cells_and_control_rejection(model, field, cells):
    spec = schemas()["initial_state"]["$defs"][model]["properties"][field]
    jsonschema.validate("船" * cells, spec)
    jsonschema.validate("A" * cells, spec)
    for invalid in ["船" * (cells + 1), "甲\n", "\x00", "甲\x7f", "\x9f"]:
        with pytest.raises(jsonschema.ValidationError):
            jsonschema.validate(invalid, spec)
