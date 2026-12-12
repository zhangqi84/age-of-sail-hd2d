# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT
# C1 第二步：删除忠实 2D 海战视图前，把 test_m5c_touch_targets.gd::test_combat_overlay_and_sea_information_button
# 补到 HD：海战指令改在 HdBattleHud（CombatViewHost 按 HD 视图集挂上），海上情报钮在协调层浮层。
# 遍历可见的可点控件（BaseButton、LineEdit、SpinBox），断言实际矩形宽高都不小于 UiScale.target()（44pt）。
# 扫描与夹具照抄原文件（1280×720 窗口、协调层按真实偏好配置界面倍率）。
extends GutTest

var host: GameUi
var box: GameTextBox
var coordinator: GameUiCoordinator
var original_size: Vector2i
var _touch_panel_shown: bool = false


## 桌面版默认隐藏屏幕按键面板（travel_input.gd）；与原文件一致，整份测试期间显式打开。
func before_all() -> void:
	_touch_panel_shown = TravelInput.show_touch_panel
	TravelInput.show_touch_panel = true


func after_all() -> void:
	TravelInput.show_touch_panel = _touch_panel_shown


func before_each() -> void:
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	host = GameUi.new()
	box = GameTextBox.new()
	add_child_autofree(host)
	add_child_autofree(box)
	coordinator = GameUiCoordinator.new()
	add_child_autofree(coordinator)
	var settings: AppSettings = AppSettings.new(MemorySaveBackend.new())
	coordinator.platform = DesktopPlatformServices.new()
	coordinator.configure(
		host,
		box,
		settings,
		settings.load_settings(),
		"user://missing-c1hd-touch-targets",
		ArtResolver.new("user://missing-c1hd-touch-targets")
	)


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	get_window().size = original_size
	coordinator._refresh_scale()
	await get_tree().process_frame


## 返回本次扫描到的可点控件数；不合格的写入 failures。
func scan(root: Node, failures: Array[String]) -> int:
	var count: int = 0
	if root is Control:
		var control: Control = root as Control
		var clickable: bool = control is BaseButton or control is LineEdit or control is SpinBox
		if (
			clickable
			and control.is_visible_in_tree()
			and control.mouse_filter != Control.MOUSE_FILTER_IGNORE
		):
			count += 1
			var rect: Rect2 = control.get_global_rect()
			var minimum: float = UiScale.target() - 0.5
			if rect.size.x < minimum or rect.size.y < minimum:
				failures.append("%s %s" % [control.get_path(), rect.size])
	for child: Node in root.get_children():
		count += scan(child, failures)
	return count


func settle() -> void:
	for frame: int in 3:
		await get_tree().process_frame


func assert_targets(root: Node, label: String) -> void:
	await settle()
	var failures: Array[String] = []
	var count: int = scan(root, failures)
	assert_gt(count, 0, "%s 没有扫描到可点控件" % label)
	assert_eq(failures, [] as Array[String], "%s 触控目标小于44pt" % label)


func test_hd_battle_command_buttons_and_sea_information_button() -> void:
	var battle_session: BattleSession = CombatFixture.session([], fail_test)
	(battle_session.services.combat as CombatService)._battle = battle_session.battle
	var session: GameSession = GameSession.new(
		battle_session.ctx.data, ScriptedInteraction.new([], fail_test), battle_session.ctx.events
	)
	session.ctx = battle_session.ctx
	var combat_host: CombatViewHost = CombatViewHost.new()
	combat_host.views = ViewSet.new(true)
	add_child_autofree(combat_host)
	combat_host.configure(session, GameInteraction.new(host, box), host, null)
	combat_host.speed = 0.0
	var started: GameEvent = GameEvent.new()
	started.type = &"combat.started"
	combat_host.on_event(started)
	var view: Hd2dBattleView = combat_host.battle as Hd2dBattleView
	var hud: HdBattleHud = combat_host.battle_hud
	assert_not_null(hud, "HD 皮肤下海战挂上面板")
	if view == null or hud == null:
		combat_host.clear()
		return
	await view.drain_events()
	var combat: CombatService = session.ctx.services.combat
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.command"
	spec.unit_uid = combat.list_visible_units()[0].id()
	for index: int in CommandRules.ACTIONS.size():
		spec.options.append(MenuOption.make(index, TextRef.ui("combat.ship", [index])))
	var answers: Array[BattleCommand] = []
	var ask: Callable = func() -> void: answers.append(await view.request_input(spec))
	ask.call()
	await settle()
	assert_true(view.is_menu_waiting())
	assert_eq(hud.buttons.size(), CommandRules.ACTIONS.size(), "指令按钮都在面板上")
	var failures: Array[String] = []
	var count: int = 0
	for button: Button in hud.buttons:
		count += scan(button, failures)
	assert_eq(count, hud.buttons.size(), "海战指令按钮都可见可点")
	assert_eq(failures, [] as Array[String], "HD 海战指令触控目标小于44pt")
	await assert_targets(hud, "HD 海战面板")
	combat_host.clear()
	coordinator.overlay.set_info_available(true)
	await assert_targets(coordinator.overlay, "海上情报按钮")
