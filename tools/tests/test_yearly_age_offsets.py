"""需求：REQ-M04-COST   验收：ACC-M04-COST
年度递增字段的中文记录偏移：人物+2Ah、Pub+0Dh（MOD04 YEAR，中文1B326）。
期望取自 docs/validation/m5-a-research.md 年结人物一节；英文 +22h/+0Ah 不得套用到中文记录。
"""

from tools.content.state_tables import decode_record
from tools.schema.model_contract import MODELS


## ACC-M04-COST-C05
def test_chinese_age_offsets_are_bound_and_english_offsets_are_not_reused() -> None:
    person_age = MODELS["Person"]["fields"]["age"]
    pub_age = MODELS["PubNpc"]["fields"]["age"]
    assert (person_age["offset"], person_age["width"], person_age["signed"]) == (
        0x2A,
        1,
        False,
    )
    assert (pub_age["offset"], pub_age["width"], pub_age["signed"]) == (0x0D, 1, False)
    assert person_age["maximum"] == 255 and pub_age["maximum"] == 255
    for value in (0, 16, 38, 254, 255):
        person = bytearray(50)
        person[0x2A] = value
        person[0x22] = 0x77  # 英文人物年度字段位置，中文记录中属其他字段。
        assert decode_record("Person", person, 0, base=0)["age"] == value
        pub = bytearray(19)
        pub[0x0D] = value
        pub[0x0A] = 0x55  # 英文Pub年度字段位置。
        assert decode_record("PubNpc", pub, 0, base=0)["age"] == value
