"""验收：无（测试框架自检）
K16 TS-1：验证 pytest 夹具及临时文件隔离，不使用原版素材。
"""

import json
from pathlib import Path


def test_synthetic_json_roundtrip(tmp_path: Path) -> None:
    target = tmp_path / "synthetic.json"
    target.write_text('{"id": 7}', encoding="utf-8")
    assert json.loads(target.read_text(encoding="utf-8")) == {"id": 7}
