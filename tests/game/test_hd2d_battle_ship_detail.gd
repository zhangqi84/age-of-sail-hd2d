# 需求：REQ-M13-INPUT   验收：无（A2 海战子层定稿帧 16，现代化界面改动：敌船情报面板改羊皮纸详情卡）
# 情报“敌船”选中一艘后，原版敌船面板在 HD 皮肤下改成全屏压暗、该船聚光的详情卡。用户 11-16 定方案 A：内容照原版
# （提督、耐久、舵、帆、水手各“当前／上限”），不加炮门与能力表；看完关闭＝原版等键，流程只收到一次作答，不取随机。
extends GutTest

var _window: Vector2i


func before_each() -> void:
	_window = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))


func after_each() -> void:
	get_tree().root.size = _window
	UiScale.configure(1.0, 100)


func test_enemy_ship_panel_shows_card_with_original_fields() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	await view.drain_events()
	var enemy: BattleUnit = null
	for unit: BattleUnit in combat.list_visible_units():
		if not combat.is_player_camp_unit(unit):
			enemy = unit
	assert_not_null(enemy)
	var seed: int = host.session.ctx.rng.main.seed_state
	var pick: MapPickSpec = MapPickSpec.new()
	pick.id = &"combat.information.enemy_ship"
	view._detail.note_pick(pick, Choice.answer(enemy.id()))
	var battle: BattleState = combat.get_battle_state()
	var admiral_id: int = battle.sides[enemy.side].admiral_id
	var info: Dictionary = InformationPanelRules.enemy_ship(
		host.session.ctx.state, host.session.ctx.data, enemy, admiral_id
	)
	var valid: Variant = info.get("valid", false)
	var ok: bool = false
	if valid is bool:
		ok = valid
	assert_true(ok, "原版敌船面板数据有效")
	var spec: InfoPanelSpec = host.session.ctx.services.fleet.build_information_panel(
		&"combat.information.enemy_ship_panel", info
	)
	assert_not_null(spec)
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void: answers.append(await host.interaction.choose(spec))
	ask.call()
	await get_tree().process_frame
	var card: HdBattleShipCard = hud.ship_card
	assert_true(card.open and card.visible, "详情卡")
	assert_false(host.ui.active, "不弹通用面板")
	assert_eq(card.bars.size(), 4, "原版四项：耐久、舵、帆、水手（不加炮门）")
	assert_true(hud.hint_strip.visible, "关闭键写在底部提示条")
	assert_eq(hud.hint_strip.label.text, "右键关闭", "鼠标：右键关闭")
	var data: Dictionary = Hd2dBattleShipDetail.card_data(view, spec, enemy)
	assert_eq(str(data["role"]), "提督", "写提督不写船长")
	assert_eq(str(data["side"]), "敌方")
	var rows: Array = data["rows"]
	var first: Dictionary = rows[0]
	var now: int = -1
	var top: int = -1
	if first["value"] is int and first["max"] is int:
		now = first["value"]
		top = first["max"]
	assert_eq(now, enemy.durability, "耐久当前值")
	assert_eq(top, enemy.max_durability, "耐久上限")
	assert_eq(answers.size(), 0, "看完前流程在等")
	Input.parse_input_event(_key(KEY_ESCAPE))
	await get_tree().process_frame
	assert_eq(answers.size(), 1, "关闭：流程收到一次作答")
	assert_false(card.visible)
	assert_false(hud.hint_strip.visible, "关闭后提示条收起")
	assert_eq(host.session.ctx.rng.main.seed_state, seed, "不取随机")
	host.clear()
	await get_tree().process_frame


func _key(code: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	return event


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
	host.speed = 1.0
	var message: GameEvent = GameEvent.new()
	message.type = &"combat.started"
	host.on_event(message)
	return host
