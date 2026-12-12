"""验收：无（CI 范围判定的代表性场景）。"""

from pathlib import Path

import pytest

from tools.ci.ci_scope import (
    ROUTES,
    SAVE_SCENARIOS,
    SCENARIO_ALWAYS,
    SCENARIO_RULES,
    decide,
    is_export_risk,
    is_inert,
    is_macos_risk,
    scenario_arg,
    scenario_selection,
)

PR = "pull_request"
MAIN = "refs/heads/main"
PR_REF = "refs/pull/170/merge"


def test_code_pr_runs_checks_without_export():
    scope = decide(
        PR, PR_REF, ["core/flows/app/ending_flow.gd", "tests/unit/test_x.gd"]
    )
    assert (scope.checks, scope.export) == (True, False)


def test_docs_pr_skips_everything():
    files = [
        "docs/art/characters.md",
        "docs/product-decisions.md",
        "docs/architecture/story-ops.md",
        "docs/architecture/core-contracts.md",
        "art_source/a/b.png",
    ]
    scope = decide(PR, PR_REF, files)
    assert (scope.checks, scope.export) == (False, False)


@pytest.mark.parametrize(
    "path",
    [
        "docs/architecture/data-fields.md",
        "docs/architecture/acc-trace.md",
        "docs/architecture/schemas/event-script.schema.json",
        "docs/architecture/data-field-coverage.json",
        "docs/inputs/original-files.sha256",
        "docs/research/有效目录/spec/验收矩阵.json",
        "docs/research-gap-closure-2026-10-15.md",
        "docs/research/a.png",
    ],
)
def test_docs_read_by_tools_still_run_checks(path):
    assert not is_inert(path)
    assert decide(PR, PR_REF, [path]).checks


@pytest.mark.parametrize(
    "path",
    [
        "export_presets.cfg",
        "project.godot",
        ".github/workflows/ci.yml",
        "addons/raw_classic_export/raw_export.gd",
        "game/platform/user_dir_save_backend.gd",
        "tools/export_game.py",
        "tools/ci/smoke_export.py",
        "content/fonts/fusion_pixel/fusion-pixel-12px-monospaced-zh_hans.otf.import",
        "game/assets/icon.png.import",
    ],
)
def test_export_risk_pr_runs_exports(path):
    assert is_export_risk(path)
    scope = decide(PR, PR_REF, ["core/x.gd", path])
    assert (scope.checks, scope.export) == (True, True)
    assert scope.macos == is_macos_risk(path)
    assert [row["platform"] for row in scope.desktop()][0] == "windows"


@pytest.mark.parametrize(
    ("path", "macos"),
    [
        ("export_presets.cfg", True),
        (".github/workflows/ci.yml", True),
        ("tools/ci/smoke_export.py", True),
        ("game/platform/user_dir_save_backend.gd", False),
        ("addons/raw_classic_export/raw_export.gd", False),
    ],
)
def test_pr_macos_export_only_for_macos_risk(path, macos):
    scope = decide(PR, PR_REF, [path])
    assert scope.macos is macos
    platforms = [row["platform"] for row in scope.desktop()]
    assert platforms == (["windows", "macos"] if macos else ["windows"])


def test_long_lived_pr_with_gitattributes_does_not_export():
    files = [".gitattributes", "content/art/hd2d/x.png", "art_source/y.png"]
    scope = decide(PR, PR_REF, files)
    assert (scope.checks, scope.export, scope.macos) == (True, False, False)
    assert scope.desktop() == []


def test_main_merge_with_gitattributes_exports_all():
    scope = decide("push", MAIN, [".gitattributes"])
    assert (scope.export, scope.macos) == (True, False)


def test_gut_addon_is_not_export_risk():
    assert not is_export_risk("addons/gut/gut.gd")
    assert decide(PR, PR_REF, ["addons/gut/gut.gd"]).export is False


def test_art_pr_runs_unit_but_not_export():
    scope = decide(
        PR, PR_REF, ["content/art/shared/ui/button_normal.png", "art_source/x.kra"]
    )
    assert (scope.checks, scope.export) == (True, False)


def test_draft_pr_with_code_skips_until_ready():
    scope = decide(PR, PR_REF, ["core/a.gd"], draft=True)
    assert (scope.checks, scope.export) == (False, False)


def test_main_merge_with_runtime_code_exports():
    scope = decide("push", MAIN, ["game/ui/name/original_name_tables.gd"])
    assert (scope.checks, scope.export, scope.macos) == (True, True, False)


def test_main_merge_with_platform_code_exports_macos():
    scope = decide("push", MAIN, ["game/platform/desktop_platform_services.gd"])
    assert (scope.export, scope.macos) == (True, True)


def test_main_merge_core_only_skips_export():
    scope = decide("push", MAIN, ["core/rules/x.gd", "tests/unit/test_x.gd"])
    assert (scope.checks, scope.export) == (True, False)


def test_main_merge_docs_only_skips():
    assert decide("push", MAIN, ["docs/project-plan.md"]).checks is False


def test_unknown_change_list_runs_everything():
    assert decide(PR, PR_REF, None) == decide("push", MAIN, None)
    assert decide("push", MAIN, None).export


def test_release_tag_runs_everything():
    scope = decide("push", "refs/tags/v0.5.0", None)
    assert (scope.checks, scope.export, scope.macos) == (True, True, True)


@pytest.mark.parametrize(("choice", "export"), [("none", False), ("all", True)])
def test_manual_dispatch(choice, export):
    scope = decide(
        "workflow_dispatch", "refs/heads/batch/m5-b", None, export_input=choice
    )
    assert (scope.checks, scope.export, scope.macos) == (True, export, export)


def test_manual_dispatch_rejects_unknown_choice():
    with pytest.raises(ValueError):
        decide("workflow_dispatch", MAIN, None, export_input="mac")


def test_single_star_does_not_cross_directories():
    assert is_inert("docs/lisbon_placeholder_v1.png")
    assert not is_inert("docs/research/x/y.png")
    assert not is_inert("README.md.bak")


# ---- 复验场景范围 ----


ALWAYS = set(SCENARIO_ALWAYS)
SCENARIO_ROOT = Path(__file__).resolve().parents[2] / "tests" / "scenarios"


def _picked(files):
    selection, _reason = scenario_selection(files)
    return selection


def test_every_named_scenario_exists():
    names = set(SCENARIO_ALWAYS)
    for _patterns, scenarios in SCENARIO_RULES:
        names.update(scenarios)
    missing = sorted(n for n in names if not (SCENARIO_ROOT / f"{n}.json").is_file())
    assert missing == []


def test_unknown_change_list_runs_all():
    assert _picked(None) is None
    assert scenario_arg(None) == ""


@pytest.mark.parametrize(
    "path",
    [
        "game/ui/combat/hd_duel_hud.gd",
        "game/views/hd2d/city/city_view.gd.uid",
        "content/art/ui/a.png",
        "content/hd2d/city/x.tres",
        "content/text/review/batches.json",
        "docs/release/rc-bugs.md",
        "tests/game/test_x.gd",
        "tests/scenarios/natural/natural_joao.json",
        "tools/ci/ci_scope.py",
        "game/assets/icon.png.import",
    ],
)
def test_presentation_and_docs_run_only_always(path):
    assert set(_picked([path])) == ALWAYS


def test_empty_change_list_runs_only_always():
    assert set(_picked([])) == ALWAYS


@pytest.mark.parametrize(
    ("path", "expected"),
    [
        ("core/flows/story/event_runner.gd", set(ROUTES) | {"joao_day3_sea_story"}),
        ("core/rules/story/x.gd", set(ROUTES) | {"joao_day3_sea_story"}),
        ("content/story/snr1.json", set(ROUTES) | {"joao_day3_sea_story"}),
        ("tests/scenarios/route/route_driver.gd", set(ROUTES)),
        ("core/persist/save_store.gd", set(SAVE_SCENARIOS)),
        ("core/app/title_flow.gd", set(SAVE_SCENARIOS)),
        (
            "core/flows/combat/duel_flow.gd",
            {"joao_constructed_battle", "joao_constructed_duel", "route_joao"},
        ),
        (
            "core/app/duel_command.gd",
            {"joao_constructed_battle", "joao_constructed_duel", "route_joao"},
        ),
        ("core/flows/world/landing_flow.gd", {"codex-r5-scholar"}),
        ("tests/scenarios/scholar_scenario.gd", {"codex-r5-scholar"}),
        (
            "core/flows/navigation/voyage_flow.gd",
            {
                "joao_loop_ceuta_seville",
                "joao_day3_sea_story",
                "joao_natural_save_load_seville",
            },
        ),
        (
            "core/flows/world/npc_flow.gd",
            {
                "joao_loop_ceuta_seville",
                "joao_day3_sea_story",
                "joao_natural_save_load_seville",
            },
        ),
        (
            "core/flows/economy/harbor_supply_flow.gd",
            {"joao_loop_ceuta_seville", "joao_e2e_save_load_no_battle"},
        ),
        (
            "core/app/facility_menu_flow.gd",
            {"joao_loop_ceuta_seville", "joao_e2e_save_load_no_battle"},
        ),
        (
            "core/flows/fleet/info_menu_flow.gd",
            {"joao_loop_ceuta_seville", "route_joao"},
        ),
    ],
)
def test_core_area_adds_related_scenarios(path, expected):
    assert set(_picked([path])) == ALWAYS | expected


def test_uid_follows_its_script():
    assert _picked(["core/persist/save_store.gd.uid"]) == _picked(
        ["core/persist/save_store.gd"]
    )


def test_changed_scenario_json_runs_itself():
    assert set(_picked(["tests/scenarios/route_otto.json"])) == ALWAYS | {"route_otto"}


@pytest.mark.parametrize(
    "path",
    [
        "core/foundation/game_rng.gd",
        "core/model/game_state.gd",
        "core/data/content_pack_loader.gd",
        "core/text/text_service.gd",
        "core/app/game_flow.gd",
        "content/text/ui/zh_hans.json",
        "content/packs/original/manifest.json",
        "tests/scenarios/scenario_runner.gd",
        "tests/scenarios/setups/x.gd",
        "project.godot",
        "addons/other/plugin.gd",
        "tools/content/build_data.py",
        "brand_new_dir/x.gd",
    ],
)
def test_shared_or_unknown_paths_run_all(path):
    assert _picked([path]) is None


def test_one_unknown_path_among_known_runs_all():
    assert _picked(["game/ui/a.gd", "core/model/fleet.gd"]) is None


def test_rules_union_across_areas():
    picked = set(
        _picked(["core/persist/save_store.gd", "core/flows/combat/duel_flow.gd"])
    )
    assert picked == ALWAYS | set(SAVE_SCENARIOS) | {
        "joao_constructed_battle",
        "joao_constructed_duel",
        "route_joao",
    }


def test_scenario_arg_format():
    arg = scenario_arg(["joao_new_game_refusals", "route_al"])
    assert (
        arg
        == "tests/scenarios/joao_new_game_refusals.json,tests/scenarios/route_al.json"
    )
