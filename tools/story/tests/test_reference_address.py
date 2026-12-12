"""#322：引用转原地址表只含已核类别与字段，偏移来自模型合同。"""

from tools.schema.model_contract import MODELS
from tools.story.fields import REFERENCE_ADDRESSES, reference_address_table


def test_table_matches_dc_handler_fleet_entry_and_model_offsets():
    table = reference_address_table()
    assert table == {
        "fleet": {
            "base": 0x2E76,
            "stride": 0x85,
            "fields": {"Fleet.world_x": 0, "Fleet.world_y": 2},
        }
    }
    assert MODELS["Fleet"]["fields"]["world_y"]["offset"] == 2


def test_only_verified_binding_types_are_registered():
    assert set(REFERENCE_ADDRESSES) == {8}
    assert all(spec["source"] for spec in REFERENCE_ADDRESSES.values())
