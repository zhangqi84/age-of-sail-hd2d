"""需求：REQ-M01-IDENTITY   验收：ACC-M01-IDENTITY、ACC-M13-NAME
#67：新增可写港名不得改变旧初态/旧存档的缺省表示。
"""

from jsonschema import Draft202012Validator

from tools.schema.generate import definitions
from tools.schema.model_contract import MODELS


def test_port_custom_name_is_optional_but_typed():
    definition = definitions()["PortLocation"]
    assert "custom_name" not in definition["required"]
    assert MODELS["PortLocation"]["owner"] == "K10"
    row = {
        "id": 0,
        "name_text_id": "synthetic:port",
        "nation_id": 0,
        "selected": False,
        "known": False,
        "lookout_excluded": False,
        "visited": False,
        "colonial_label": False,
    }
    validator = Draft202012Validator(definition)
    assert validator.is_valid(row)
    assert validator.is_valid(row | {"custom_name": "新港"})
    assert not validator.is_valid(row | {"custom_name": 3})


def test_runtime_name_override_does_not_duplicate_original_story_field():
    from tools.story.fields import BINDING_MODELS, field_view

    binding_type = next(
        k for k, models in BINDING_MODELS.items() if "PortLocation" in models
    )
    view = field_view(binding_type, 4)
    assert [part["field"] for part in view["parts"]] == ["PortLocation.name_text_id"]
    assert view["parts"][0]["value_kind"] == "text"
