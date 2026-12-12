# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
extends GutTest
var main: GameMain
var result: FlowResult


func test_synthetic_boot_and_phase_views_keep_ui_host() -> void:
	var packed: PackedScene = load("res://game/main.tscn")
	main = packed.instantiate() as GameMain
	main.injected_data = GameData.load_from(SyntheticData.write_package())
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		fail_test
	)
	main.flow_finished.connect(func(value: FlowResult) -> void: result = value)
	add_child_autofree(main)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_not_null(result)
	assert_eq(main.stage.name, &"Title")
	var host: GameUi = main.ui
	main.switch_stage(GameFlow.Phase.PORT)
	assert_eq(main.stage.name, &"Port")
	assert_not_null(main.interaction.city_view)
	main.switch_stage(GameFlow.Phase.SEA)
	assert_eq(main.stage.name, &"Sea")
	assert_not_null(main.interaction.sea_view)
	assert_same(main.ui, host)
	await get_tree().process_frame


func test_missing_content_boot_shows_bundled_startup_and_retry_text() -> void:
	main = GameMain.new()
	main.content_directory = "user://missing-content-for-boot-test"
	var failures: Array[int] = []
	main.boot_failed.connect(func() -> void: failures.append(1))
	add_child_autofree(main)
	var bundled: TextService = TextService.load_from("res://content/text")
	bundled.set_locale(main.ui.text_service.locale())
	assert_eq(main.presentation.loading.text, bundled.plain(TextRef.ui("startup.loading")))
	assert_ne(main.presentation.loading.text, "ui:startup.loading")
	for frame: int in range(4):
		await get_tree().process_frame
	assert_eq(failures.size(), 1)
	assert_null(main.session)
	assert_true(main.ui.active)
	assert_eq(
		main.ui._title.text,
		bundled.plain(TextRef.ui("startup.content_missing", [main.content_directory]))
	)
	assert_ne(main.ui._title.text, "ui:startup.content_missing")
	assert_eq(main.ui._buttons[0].text, bundled.plain(TextRef.ui("common.yes")))
	assert_eq(main.ui._buttons[1].text, bundled.plain(TextRef.ui("common.no")))


func test_view_interfaces_are_nodes_without_2d_transform() -> void:
	for view: Node in [
		CityViewBase.new(),
		SeaViewBase.new(),
		BattleViewBase.new(),
		DuelViewBase.new(),
		StoryPresenterBase.new()
	]:
		assert_false(view is Node2D)
		view.free()


func test_stage_layout_accepts_3d_without_changing_its_scale() -> void:
	main = GameMain.new()
	var scene: Node3D = Node3D.new()
	scene.scale = Vector3(2, 3, 4)
	main.stage = scene
	add_child_autofree(scene)
	main._layout_stage()
	assert_same(main.stage, scene)
	assert_eq(scene.scale, Vector3(2, 3, 4))
	main.free()


func test_player_suspend_and_settings_do_not_change_synthetic_boot() -> void:
	# 在当前隔离目录内模拟试玩目录；绝不创建或覆盖机器上的真实玩家档案。
	var outer_name: String = ProjectSettings.get_setting(
		"application/config/custom_user_dir_name", ""
	)
	var player_name: String = outer_name + "/pretend_player"
	ProjectSettings.set_setting("application/config/custom_user_dir_name", player_name)
	assert_eq(DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir()), OK)
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var backend: UserDirSaveBackend = UserDirSaveBackend.new()
	var store: SaveStore = SaveStore.new(backend, data)
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	assert_eq(store.save("suspend", SaveData.capture(state, 1, &"suspend")), OK)
	var player_file: String = ProjectSettings.globalize_path("user://saves/suspend.json")
	var original_sha: String = PackFiles.sha256(player_file)
	var hook: GutHookScript = preload("res://tests/support/isolated_user_directory.gd").new()
	hook.run()
	assert_false(UiScale.touch_probe.is_custom(), "钩子不能把 lambda 存进静态变量，否则 macOS 无头退出时 abort")
	assert_false(PackFiles.exists("user://saves/suspend.json"))
	result = null
	await test_synthetic_boot_and_phase_views_keep_ui_host()
	assert_eq(PackFiles.sha256(player_file), original_sha)
	assert_true((main.injected_interaction as ScriptedInteraction).mismatches.is_empty())
	main.queue_free()
	await get_tree().process_frame
	ProjectSettings.set_setting("application/config/custom_user_dir_name", outer_name)


## p0（10-24）：开发运行时 --data 优先于 NEWKOUKAI2_DATA；导出包与显式目录不被覆盖。
func test_content_directory_resolution_for_development_runs() -> void:
	var none: PackedStringArray = []
	var equals: PackedStringArray = ["--data=/tmp/a"]
	var spaced: PackedStringArray = ["--view=hd2d", "--data", "/tmp/b"]
	var base: String = GameMain.DEFAULT_CONTENT
	var cases: Array[Array] = [
		[GameMain.resolve_content_directory(base, equals, "/tmp/env", false), "/tmp/a"],
		[GameMain.resolve_content_directory(base, spaced, "", false), "/tmp/b"],
		[GameMain.resolve_content_directory(base, none, "/tmp/env", false), "/tmp/env"],
		[GameMain.resolve_content_directory(base, none, "", false), base],
		[GameMain.resolve_content_directory(base, equals, "/tmp/env", true), base],
		[GameMain.resolve_content_directory("user://x", equals, "/tmp/env", false), "user://x"],
	]
	for row: Array in cases:
		var actual: String = row[0]
		var expected: String = row[1]
		assert_eq(actual, expected)
