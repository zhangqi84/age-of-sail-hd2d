"""验收：无（#312 离线原卡绑定工具自检）"""

import pytest

from tools.story.convert_snr import colony_names


def test_colony_names_bind_both_texts_for_every_fixed_record():
    texts = {f"dos-zh:COLONY.DAT:byte:{offset:08X}": {} for offset in (0, 16, 177, 193)}
    assert colony_names(bytes(354), texts) == [
        {
            "id": 0,
            "text_id": "dos-zh:COLONY.DAT:byte:00000000",
            "description_text_id": "dos-zh:COLONY.DAT:byte:00000010",
        },
        {
            "id": 1,
            "text_id": "dos-zh:COLONY.DAT:byte:000000B1",
            "description_text_id": "dos-zh:COLONY.DAT:byte:000000C1",
        },
    ]


def test_colony_description_missing_rejects_incomplete_card_binding():
    with pytest.raises(ValueError, match="说明"):
        colony_names(bytes(177), {"dos-zh:COLONY.DAT:byte:00000000": {}})
