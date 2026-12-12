"""验收：无（M7-17 发布严格模式走查脚本自检）
只解析伪造日志与渲染报告，不启动 Godot。
"""

from tools.art.release_walkthrough import (
    classic_views,
    parse_log,
    parse_story_ending,
    render,
)


def test_parse_log_takes_last_marker_lines():
    log = "\n".join(
        [
            "noise",
            'SCENARIO_ART_STRICT [{"id": "a", "requested": "a", "reason": "missing"}]',
            'SCENARIO_VIEW_GAPS [{"code": "view.hd2d_placeholder", "data": {"key": "ship"}}]',
            'SCENARIO_VIEWS ["res://game/views/hd2d/sea/hd2d_sea_view.gd"]',
            'SCENARIO_VIEWS ["res://game/views/classic/ending_view.gd"]',
        ]
    )
    parsed = parse_log(log)
    assert parsed["strict"][0]["id"] == "a"
    assert parsed["gaps"][0]["data"]["key"] == "ship"
    assert classic_views(parsed["views"]) == ["res://game/views/classic/ending_view.gd"]


def test_render_lists_each_gap_and_coverage_groups():
    report = {
        "scenarios": [
            {
                "stage": "battle",
                "scenario": "tests/scenarios/joao_constructed_battle.json",
                "code": 0,
                "strict": [],
                "gaps": [{"code": "view.hd2d_placeholder", "data": {"key": "grid"}}],
                "views": [],
                "classic": [],
            }
        ],
        "coverage": {"missing": ["x"], "by_group": {"hd2d_battle_grid": 10}},
    }
    text = render(report)
    assert "| battle | `joao_constructed_battle.json` | 0 | 0 | 1 | 无 |" in text
    assert '"key": "grid"' in text
    assert "| hd2d_battle_grid | 10 |" in text


def test_story_ending_marker_and_render():
    log = 'x\nRELEASE_STORY_ENDING_MISSING ["ending:e0_bg", "story:a"]\n'
    assert parse_story_ending(log) == ["ending:e0_bg", "story:a"]
    assert parse_story_ending("no marker") is None
    report = {
        "scenarios": [],
        "story_ending": {
            "code": 0,
            "missing": ["ending:e0_bg"],
            "story": [{"event": "s1", "missing": []}],
            "endings": [{"ending": "main:0", "missing": [{"id": "ending:e0_bg"}]}],
        },
    }
    text = render(report)
    assert "剧情事件 1 个、结局 1 种，严格缺图 1 项" in text
    assert "- main:0：`ending:e0_bg`" in text
