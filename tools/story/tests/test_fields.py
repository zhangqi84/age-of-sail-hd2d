"""字段翻译不能把静态/动态拆分或位域当成未知内存。"""

import pytest

from tools.story.fields import entity_ref, field_view, translate_bindings


def test_entity_keys_use_supplied_registry_without_id_ranges():
    registry = {"original:person:12": 12, "ext_silk:person:zheng_he": 351}
    assert entity_ref("person", "ext_silk:person:zheng_he", registry) == {
        "kind": "person",
        "_id": 351,
    }
    assert entity_ref("person", 12, registry) == {"kind": "person", "_id": 12}
    with pytest.raises(ValueError):
        entity_ref("person", "ext_silk:item:compass", registry)
    with pytest.raises(ValueError):
        entity_ref("person", "ext_silk:person:absent", registry)
    with pytest.raises(ValueError):
        entity_ref("person", True, registry)


def test_static_dynamic_and_packed_fields():
    assert field_view(17, 0)["parts"][0]["field"] == "ItemDef.name_text_id"
    assert field_view(16, 5)["parts"][0]["field"] == "DiscoveryDef.difficulty"
    assert field_view(3, 44)["parts"] == [
        {"field": "Person.raw_fleet_index", "width_bits": 8, "signed": False}
    ]
    names = {part["field"] for part in field_view(3, 49)["parts"]}
    assert "Person.nation_id" in names
    assert "Person.wage_arrears" in names
    assert "Person.skills" not in names


def test_array_offset_translates_to_named_element():
    assert field_view(14, 112)["parts"][0]["field"] == "TradeRegionDef.goods_ids[2]"
    assert field_view(9, 14)["parts"][0]["field"] == "ShipInventory.cargo_amounts[1]"
    with pytest.raises(ValueError):
        field_view(9, 15)  # 跨字段/半字不能擅自当作数组下一项。


def test_all_untranslatable_bindings_reported_together():
    rows = [
        {"node_id": "a", "raw_hex": "dc0003ffff"},
        {"node_id": "b", "raw_hex": "d000fe0000"},
        {"node_id": "c", "raw_hex": "dc0003002c"},
    ]
    good, errors = translate_bindings(rows)
    assert set(good) == {"c"}
    assert [row["id"] for row in errors] == ["a", "b"]


def test_global_special_owner_is_explicit():
    assert field_view(18, 0)["owner_policy"] == "shared_loaded_colony"
    assert field_view(19, 0)["owner_policy"] == "goods_name_reference_cell"
    assert field_view(7, 0)["owner_policy"] == "capture_fleet_or_reserve_slot"
