"""验收：无（M7-16 / HD2D-16 发布包不含忠实 2D 视图的导出检查自检）
忠实 2D 视图已在 C1 第二步删除：用伪造的包内条目检查判定，不导出。
"""

from tools.art.export_check import ROOT, RETIRED_CLASSIC_SCENES, check_classic_views


def test_retired_scenes_are_the_old_classic_stages_and_gone_from_repo():
    assert RETIRED_CLASSIC_SCENES == {
        "game/scenes/port.tscn",
        "game/scenes/sea.tscn",
        "game/scenes/battle.tscn",
        "game/scenes/duel.tscn",
        "game/scenes/ending.tscn",
    }
    for path in RETIRED_CLASSIC_SCENES:
        assert not (ROOT / path).exists(), path
    assert not (ROOT / "game/views/classic").exists()


def test_release_entries_flag_classic_scripts_and_scenes():
    entries = {
        "game/views/classic/city_view.gd.remap": b"",
        "game/views/classic/city_view.gdc": b"",
        "game/scenes/port.tscn.remap": b"",
        "game/scenes/hd2d/port.tscn.remap": b"",
        "game/scenes/title.tscn.remap": b"",
        "game/views/hd2d/city/hd2d_city_view.gdc": b"",
    }
    assert sorted(check_classic_views(entries)) == sorted(
        [
            "发布包含忠实 2D 视图脚本：game/views/classic/city_view.gd.remap",
            "发布包含忠实 2D 视图脚本：game/views/classic/city_view.gdc",
            "发布包含已删除的忠实 2D 场景：game/scenes/port.tscn.remap",
        ]
    )
