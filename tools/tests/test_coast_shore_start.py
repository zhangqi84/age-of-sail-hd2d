"""验收：无（RC-450：海战岸图“岸边特征起点”的量取脚本自检）
北欧、东亚等海水为平色的岸图，对齐线外没有画浅水渐变；tools/hd2d/coast_shore_start.py 量出后在各区 manifest.json
记 shore_start_cells，运行时按起点加宽海侧透明度淡入。manifest 必须与量取结果一致，地中海等符合版式的图不记。
"""

from __future__ import annotations

import json
from pathlib import Path

from tools.hd2d import coast_shore_start

ROOT = Path(__file__).resolve().parents[2]
COAST = ROOT / "content/art/hd2d/battle/coast"


def test_manifests_match_measurement() -> None:
    assert coast_shore_start.main(["--check"]) == 0


def _starts(biome: str) -> dict[str, float | None]:
    doc = json.loads((COAST / biome / "manifest.json").read_text(encoding="utf-8"))
    return {key: row.get("shore_start_cells") for key, row in doc["assets"].items()}


def test_conforming_biomes_not_flagged() -> None:
    for biome in ("mediterranean", "tropical", "africa"):
        assert all(v is None for v in _starts(biome).values()), biome


def test_flat_sea_paintings_flagged() -> None:
    nordic = _starts("nordic")
    assert nordic["west_v2"] == 1.5
    assert nordic["north_v2"] == 0.0
    assert _starts("east_asia")["west_v3"] == 2.25


def test_flag_rule() -> None:
    assert coast_shore_start.flat(None)
    assert not coast_shore_start.flat(-1.75)
    assert not coast_shore_start.flat(-0.5)
    assert coast_shore_start.flat(-0.375)
    assert coast_shore_start.flat(1.5)
