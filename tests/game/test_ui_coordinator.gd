# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT
extends GutTest


## 海上奇异事件插图的替身：任何 ID 都给一张 2×2 贴图。
class PictureArt:
	extends ArtResolver

	func resolve(_id: StringName, _art_set: StringName = &"classic") -> Resource:
		return ImageTexture.create_from_image(Image.create(2, 2, false, Image.FORMAT_RGBA8))


class FakeView:
	extends Node
	var title: String
	var title_updates: int = 0
	var paused: Array[bool] = []
	var player_rect: Rect2 = Rect2(200, 200, 32, 32)

	func set_port_title(value: String) -> void:
		title = value
		title_updates += 1

	func set_input_paused(value: bool) -> void:
		paused.append(value)

	func player_screen_rect() -> Rect2:
		return player_rect


class RollbackPlatform:
	extends PlatformServices
	var applied: int = 0

	func storage() -> SaveBackend:
		return MemorySaveBackend.new()

	func supports_quit() -> bool:
		return true

	func button_layout() -> StringName:
		return &"xbox"

	func device_tier() -> int:
		return 0

	func supports_window_settings() -> bool:
		return true

	func window_presets() -> Array[Vector2i]:
		return [Vector2i(1280, 800)]

	func apply_window(settings: Dictionary) -> void:
		applied += 1
		# 模拟屏幕放不下：与桌面实现相同，按引用回退为默认尺寸。
		settings["size"] = null


var host: GameUi
var box: GameTextBox
var coordinator: GameUiCoordinator
var view: FakeView
var original_size: Vector2i


func before_each() -> void:
	original_size = get_window().size
	get_window().size = Vector2i(960, 640)
	host = GameUi.new()
	box = GameTextBox.new()
	add_child_autofree(host)
	add_child_autofree(box)
	coordinator = GameUiCoordinator.new()
	add_child_autofree(coordinator)
	var settings: AppSettings = AppSettings.new(MemorySaveBackend.new())
	coordinator.configure(
		host,
		box,
		settings,
		settings.load_settings(),
		"user://missing-ui-coordinator-content",
		ArtResolver.new("user://missing-ui-coordinator-content")
	)
	view = FakeView.new()
	add_child_autofree(view)


func after_each() -> void:
	get_window().size = original_size
	await get_tree().process_frame


func test_coordinator_owns_overlay_and_forwards_avoidance_without_main_logic() -> void:
	assert_same(coordinator.overlay.get_parent(), coordinator)
	coordinator.attach_view(view, GameFlow.Phase.SEA)
	coordinator._process(0)
	assert_eq(host.avoid_rect, view.player_rect)
	assert_eq(box.avoid_rect, view.player_rect)
	assert_eq(coordinator.overlay.protected_rect, view.player_rect)
	var event: GameEvent = GameEvent.new()
	event.type = &"world.sea_event"
	event.data = {"picture_id": "sea_event:kraken"}
	coordinator.overlay.resolver = PictureArt.new()
	coordinator.on_event(event)
	assert_true(
		coordinator.overlay._panel.visible,
		str(
			[
				get_viewport().get_visible_rect(),
				coordinator.overlay._panel.size,
				coordinator.overlay.preferences_rect,
				coordinator.overlay.info_button.get_global_rect()
			]
		)
	)
	coordinator.attach_view(null, GameFlow.Phase.TITLE)
	coordinator._process(0)
	assert_false(coordinator.overlay._panel.visible)
	assert_eq(host.avoid_rect, Rect2())
	assert_eq(box.avoid_rect, Rect2())


func test_preferences_suspend_and_restore_current_ui_and_travel() -> void:
	coordinator.attach_view(view, GameFlow.Phase.SEA)
	host.active = true
	box.active = true
	coordinator._open_preferences()
	assert_eq(view.paused, [true])
	assert_false(host.active)
	assert_false(box.active)
	assert_true(coordinator.preferences_panel.visible)
	coordinator._close_preferences()
	assert_eq(view.paused, [true, false])
	assert_true(host.active)
	assert_true(box.active)
	assert_true(box._panel.visible)
	box.active = false
	host.active = false


## U3：标题画面打开设置时收起主菜单，关闭后恢复。
func test_title_menu_hides_while_preferences_open() -> void:
	host.menu_id = &"app.title"
	host.active = true
	host._panel.show()
	coordinator._open_preferences()
	assert_false(host._panel.visible, "设置页不与标题菜单并排")
	coordinator._close_preferences()
	assert_true(host._panel.visible)
	host.active = false
	host.menu_id = &""


func test_port_title_updates_on_attachment_and_rename_not_every_domain_event() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	session.ctx.state.world.current_port_id = 0
	session.ctx.state.port_locations[0].custom_name = "合成港名"
	coordinator.attach_session(session)
	coordinator.attach_view(view, GameFlow.Phase.PORT)
	# HD 顶栏已写港名（#416 第二轮），视图左上角的小港名留空；这里只守刷新时机。
	assert_eq(view.title, "")
	assert_eq(view.title_updates, 1)
	var event: GameEvent = GameEvent.new()
	event.type = &"time.tick"
	coordinator.on_event(event)
	assert_eq(view.title_updates, 1)
	session.ctx.state.port_locations[0].custom_name = "更新港名"
	event.type = &"world.port_renamed"
	coordinator.on_event(event)
	assert_eq(view.title_updates, 2)
	assert_eq(view.title, "")


func test_preference_layout_uses_display_safe_rect() -> void:
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	coordinator._layout_preferences()
	# 主题可提高combined minimum；右侧16pt留白按实际矩形验证。齿轮在各画面同一位置（10-26 统一）。
	for frame: int in 2:
		await get_tree().process_frame
	var button: Rect2 = coordinator.preference_button.get_global_rect()
	assert_eq(button.end.x, safe.end.x - UiScale.px(16))
	assert_eq(button.position.y, safe.position.y + UiScale.px(8))
	assert_true(safe.encloses(button))
	var gear: bool = coordinator.preference_gear != null
	assert_gte(button.size.x, UiScale.target(56 if gear else 132))
	# 读取卡在 HD 下由 LoadingCard.place 居中摆放，位置见 test_system_frames。


func test_preference_changes_are_saved_applied_and_emitted_for_root_reconfiguration() -> void:
	var changed: Array[Dictionary] = []
	coordinator.preferences_changed.connect(
		func(values: Dictionary) -> void: changed.append(values)
	)
	var values: Dictionary = coordinator.preferences.duplicate(true)
	values["anim_speed"] = 2
	values["text_speed"] = 4
	coordinator._save_preferences(values)
	assert_eq(changed.size(), 1)
	var speed: int = changed[0]["anim_speed"]
	assert_eq(speed, 2)
	assert_eq(box.speed, 4)
	var restored: Dictionary = coordinator.settings.load_settings()
	var restored_speed: int = restored["anim_speed"]
	assert_eq(restored_speed, 2)


func test_stage_pixel_layout_preserves_3d_transform() -> void:
	var stage: Node3D = Node3D.new()
	stage.scale = Vector3(2, 3, 4)
	coordinator.layout_stage(stage)
	assert_eq(stage.scale, Vector3(2, 3, 4))
	stage.free()


## G2/G9：只有窗口字段变化才应用窗口；平台回退尺寸后面板值同步。
func test_window_applies_only_on_window_change_and_panel_syncs_rollback() -> void:
	var fake: RollbackPlatform = RollbackPlatform.new()
	coordinator.platform = fake
	coordinator.preferences_panel.platform = fake
	coordinator._open_preferences()
	var values: Dictionary = coordinator.preferences.duplicate(true)
	values["volume"]["music"] = 30
	values["text_speed"] = 2
	values["locale"] = "zh_hant"
	coordinator._save_preferences(values)
	assert_eq(fake.applied, 0, "音量、语言、文字速度不动窗口")
	values = coordinator.preferences.duplicate(true)
	values["window"]["size"] = [1280, 800]
	coordinator.preferences_panel.values["window"]["size"] = [1280, 800]
	coordinator._save_preferences(values)
	assert_eq(fake.applied, 1)
	var panel_window: Dictionary = coordinator.preferences_panel.values["window"]
	var saved_window: Dictionary = coordinator.preferences["window"]
	var panel_size: Variant = panel_window.get("size", 0)
	var saved_size: Variant = saved_window.get("size", 0)
	assert_true(panel_size == null, "面板值同步平台回退尺寸")
	assert_true(saved_size == null, "保存值为回退尺寸")
	coordinator.preferences_panel.hide()
	coordinator._close_preferences()
