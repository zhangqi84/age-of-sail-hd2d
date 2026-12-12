# 验收：无（RC-262 / RCW-0142：海战胜利后的战利品分配阶段没有阶段标题）
# 分配阶段顶栏写“战利品分配”、不再写回合与舰数；俘船选格、选装货的船、选货的菜单换分配标题；
# 没进分配阶段时照旧写回合、风与舰数，选格标题照旧。
extends GutTest

var _window: Vector2i


func before_each() -> void:
	_window = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))


func after_each() -> void:
	get_tree().root.size = _window
	UiScale.configure(1.0, 100)


func test_spoils_phase_titles_top_bar_and_menus() -> void:
	var host: CombatViewHost = _combat_host()
	host.speed = 0.0
	host.on_event(_event(&"combat.started"))
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	await view.drain_events()
	view.flush_hud()  # RC-446：面板帧末才更新，同帧回读先交付
	var round_text: String = hud.top_bar.left_label.text
	assert_false(hud.state.spoils, "交战中不是分配阶段")
	var combat: CombatService = host.session.ctx.services.combat
	var visible: Array[BattleUnit] = combat.list_visible_units()
	var pick: MapPickSpec = MapPickSpec.new()
	pick.id = &"combat.capture"
	pick.options = [MenuOption.make(visible[1].id(), TextRef.ui("common.yes"))]
	var ask: Callable = func() -> void: await view.pick_on_map(pick)
	ask.call()
	await get_tree().process_frame
	assert_eq(hud.command_title.text, hud.label(TextRef.ui("battle.hud.pick")), "交战选格照旧")
	combat.get_battle_state().spoils = true
	view._push_hud()
	await get_tree().process_frame
	assert_true(hud.state.spoils)
	assert_eq(hud.top_bar.left_label.text, hud.label(TextRef.ui("battle.hud.spoils")), "顶栏写阶段标题")
	assert_ne(hud.top_bar.left_label.text, round_text, "不再写回合")
	for right: Label in hud.top_bar.right_labels:
		assert_false(right.visible, "不再写风与舰数")
	assert_eq(hud.command_title.text, hud.label(TextRef.ui("battle.hud.spoils.capture")), "俘船选格的标题")
	await BattleInput.key(self, KEY_ESCAPE)
	await get_tree().process_frame
	host.clear()
	await get_tree().process_frame


## 俘船选格由海战 HUD 换标题；选装货的船、选货走通用菜单，标题由分配流程给（test_loot_flow 断言）。
func test_spoils_menu_titles_have_copy() -> void:
	var keys: Array[String] = [
		HdBattleHud.SPOILS_TITLES.get(&"combat.pick", ""),
		"battle.hud.spoils.cargo_ship",
		"battle.hud.spoils.cargo_item",
	]
	var text: TextService = TextService.load_from("res://content/text")
	for key: String in keys:
		assert_false(key.is_empty())
		assert_false(text.plain(TextRef.ui(key)).begins_with("ui:"), "%s 标题有文案" % key)


func _combat_host() -> CombatViewHost:
	var battle_session: BattleSession = CombatFixture.session([], fail_test)
	(battle_session.services.combat as CombatService)._battle = battle_session.battle
	var session: GameSession = GameSession.new(
		battle_session.ctx.data, ScriptedInteraction.new([], fail_test), battle_session.ctx.events
	)
	session.ctx = battle_session.ctx
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var text: GameTextBox = GameTextBox.new()
	add_child_autofree(text)
	var host: CombatViewHost = CombatViewHost.new()
	host.views = ViewSet.new(true)
	add_child_autofree(host)
	host.configure(session, GameInteraction.new(ui, text), ui, null)
	return host


func _event(kind: StringName, data: Dictionary = {}) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message
