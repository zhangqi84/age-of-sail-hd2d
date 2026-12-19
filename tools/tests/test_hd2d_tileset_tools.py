"""需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
V2-A 映射表工具：底稿规则、表格排版与通行判定（hd2d.md §11.4 V2，hd2d-city.md 第 3 节）。
"""

from __future__ import annotations

import json
from pathlib import Path

from tools.hd2d import draft_tileset

ROOT = Path(__file__).resolve().parents[2]


def _city(
    tiles: list[int], width: int, height: int, doors: list[dict] | None = None
) -> dict:
    return {
        "width": width,
        "height": height,
        "tiles": tiles,
        "collision_meta": [0, 29, 34, 40],
        "doors": doors or [],
    }


def test_dump_reproduces_reviewed_tileset_0_layout():
    path = ROOT / "content/hd2d/tileset_0.json"
    text = path.read_text(encoding="utf-8")
    assert draft_tileset.dump(json.loads(text)) == text


def test_committed_drafts_use_the_same_layout_and_heights():
    for tileset in (1, 2):
        path = ROOT / f"content/hd2d/tileset_{tileset}.json"
        text = path.read_text(encoding="utf-8")
        table = json.loads(text)
        assert draft_tileset.dump(table) == text
        assert [item["id"] for item in table["tiles"]] == list(range(240))
        for item in table["tiles"]:
            expected = draft_tileset.row(item["id"], item["category"], tileset)
            assert item["height"] == expected["height"], item
            assert item["part"] == expected["part"], item


def test_blocked_matches_core_collision_rule():
    # 左格 < m2、右格 < m3，且右格 < m1 或 ≥ m2 才可走（core/rules/city/city_map_rules.gd）。
    walkable = _city([0, 0, 0, 0, 0, 0], 3, 2)
    assert not draft_tileset.blocked(walkable, 0, 0)
    right_door_half = _city([0, 0, 0, 0, 30, 0], 3, 2)
    assert draft_tileset.blocked(right_door_half, 0, 0), "右格落在 [m1, m2) 不可走"
    left_door_half = _city([0, 0, 0, 30, 0, 0], 3, 2)
    assert not draft_tileset.blocked(left_door_half, 0, 0), "左格落在 [m1, m2) 可走"
    wall = _city([0, 0, 0, 50, 0, 0], 3, 2)
    assert draft_tileset.blocked(wall, 0, 0)
    assert draft_tileset.blocked(walkable, 2, 0), "右脚出界"


def test_stand_cells_include_door_feet_even_when_blocked():
    tiles = [50] * 16
    city = _city(
        tiles,
        4,
        4,
        [{"building_id": 0, "x": 1, "y": 1}, {"building_id": 1, "x": 255, "y": 255}],
    )
    assert draft_tileset.stand_cells(city) == {(1, 2), (2, 2)}


def test_classify_rules_cover_the_main_categories():
    base = {
        "blue": 0.0,
        "green": 0.0,
        "dark": 0.3,
        "light": 0.0,
        "stand": 0.0,
        "water_neighbors": 0.0,
        "south": 0.2,
        "door_row": 0.0,
        "door_up": 0.0,
        "door_feet": 0.0,
        "beside_door": 0.0,
    }
    assert draft_tileset.classify({**base, "door_feet": 1.0}) == "door"
    assert draft_tileset.classify({**base, "stand": 1.0, "green": 0.9}) == "grass"
    assert draft_tileset.classify({**base, "blue": 0.9}) == "water"
    assert draft_tileset.classify({**base, "water_neighbors": 0.9}) == "hull"
    assert (
        draft_tileset.classify({**base, "water_neighbors": 0.9, "light": 0.5}) == "sail"
    )
    assert draft_tileset.classify({**base, "green": 0.85}) == "tree"
    assert draft_tileset.classify({**base, "door_up": 1.0}) == "wall"
    assert draft_tileset.classify({**base, "beside_door": 1.0, "light": 0.2}) == "sign"
    assert draft_tileset.classify({**base, "south": 0.8}) == "roof"
    assert draft_tileset.classify({**base, "light": 0.2, "dark": 0.4}) == "window"
    assert draft_tileset.classify(base) == "wall"


def test_precinct_old_sills(monkeypatch):
    """重画街区地坪时，各区旧门槛和造船台残格都应清除。"""
    monkeypatch.syspath_prepend(str(ROOT / "tools/hd2d/precincts"))
    from layout import OLD_SILLS

    assert set(OLD_SILLS[0]) == {34, 40, 110, 111, 112, 206}
    assert OLD_SILLS[1] == (30,)
    assert set(OLD_SILLS[3]) == {22, 25, 26, 30}
    assert OLD_SILLS[6] == (25,)


def test_shore_masks_match_atlas(monkeypatch):
    """逐块对照原版像素，重跑岸线工具不能改动水格和栈桥。"""
    import os

    monkeypatch.syspath_prepend(str(ROOT / "tools/hd2d"))
    import water_masks

    data = Path(os.environ.get("NEWKOUKAI2_DATA", ROOT / "data"))
    for tileset in range(1, 7):
        path = ROOT / f"content/hd2d/tileset_{tileset}.json"
        text = path.read_text(encoding="utf-8")
        table = json.loads(text)
        for row in table["tiles"]:
            if row["category"] == "shore":
                mask = row["water_mask"].split("|")
                assert len(mask) == 4 and all(len(line) == 4 for line in mask)
                assert set("".join(mask)) == {".", "#"}
        if (data / "maps/city/000.json").exists():
            found = water_masks.masks(data, tileset, table)
            assert water_masks.apply(path, found, "", shore_only=True) == text
