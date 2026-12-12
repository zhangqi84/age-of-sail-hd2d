"""验收：无（#238 发布包原版字模排除门禁）"""

import hashlib
import json

from tools.art.export_check import check_classic


def test_release_rejects_glyph_atlas_and_manifest_entry():
    payload = b"synthetic glyph atlas"
    entries = {
        "data/font/original/atlas.png": payload,
        "data/manifest.json": json.dumps(
            {
                "files": [
                    {
                        "path": "font/original/atlas.png",
                        "sha256": hashlib.sha256(payload).hexdigest(),
                    }
                ]
            }
        ).encode(),
    }
    errors = check_classic(entries, "release")
    assert any("发布包含原版图像" in error for error in errors)
    assert any("清单仍登记" in error for error in errors)
    assert check_classic(entries, "debug") == []
