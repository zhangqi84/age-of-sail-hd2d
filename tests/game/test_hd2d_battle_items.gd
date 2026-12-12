# 需求：REQ-M13-INPUT   验收：无（A2 海战子层定稿帧 09，现代化界面改动：海战道具改指令面板原位的“道具”面板）
# 持有物列表在 HD 皮肤下改成原位面板：同种合并“×N”、选中答该种第一个槽；海战里选了没效果的（refuse 且不能装备）
# 灰显不可点；“装备／使用”只有一个有效时自动作答、点一次即结算，否则交通用二选一（DEC-MODERNIZE，主导 11-16）。
extends HdReleaseTest


func before_each() -> void:
	screen = Vector2i(1920, 1080)
	await super.before_each()


func after_each() -> void:
	await super.after_each()


func test_panel_groups_greys_and_single_action_settles_in_one_click() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	await view.drain_events()
	var seed: int = host.session.ctx.rng.main.seed_state
	# 槽 0、2 同种急救品（类别 9，只能使用），槽 1 杂物（类别 10，用不上），槽 3 武器（类别 0，只能装备）。
	var pick: ItemMenuSpec = _pick([[41, 9], [99, 10], [41, 9], [7, 0]])
	var answers: Array[Choice] = []
	var ask: Callable = func(menu: MenuSpec) -> void:
		answers.append(await host.interaction.choose(menu))
	ask.call(pick)
	await get_tree().process_frame
	var panel: HdBattleItems = hud.items
	assert_true(panel.open and panel.panel.visible, "原位道具面板")
	assert_false(host.ui.active, "不弹通用列表")
	assert_false(hud.command_panel.visible, "面板开着时指令面板收起")
	assert_eq(panel.title.text, "道具")
	assert_eq(panel.rows.size(), 3, "同种合并成一行")
	assert_eq(_line(panel.rows[0])[2], "×2")
	assert_false(panel.rows[0].disabled)
	assert_true(panel.rows[1].disabled, "海战里用不上的灰显")
	assert_false(panel.rows[2].disabled, "能装备的保持可选")
	assert_true(panel.note.visible and not panel.note.text.is_empty(), "有灰行时写一句说明")
	assert_eq(panel.back_button.text, "返回")
	assert_true(await click_control(panel.rows[1]), "真实点灰行")
	await get_tree().process_frame
	assert_eq(answers.size(), 0, "灰行不可点")
	await RealInput.press(self, panel.rows[0])
	await get_tree().process_frame
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].value, 0, "合并行答该种的第一个槽")
	assert_false(panel.panel.visible)
	# 第二步：只能使用的道具由界面自动作答“使用”（1），不弹二选一。
	ask.call(ItemUseFlow.action_menu(_definition(9), []))
	await get_tree().process_frame
	assert_eq(answers.size(), 2, "点一次即结算：二选一当帧自动作答")
	assert_eq(answers[1].value, 1)
	assert_false(host.ui.active)
	assert_eq(host.session.ctx.rng.main.seed_state, seed, "面板与自动作答都不取随机")
	host.clear()
	await get_tree().process_frame


func test_equip_only_item_auto_equips_and_back_cancels() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	await view.drain_events()
	var answers: Array[Choice] = []
	var ask: Callable = func(menu: MenuSpec) -> void:
		answers.append(await host.interaction.choose(menu))
	ask.call(_pick([[41, 9], [7, 0]]))
	await get_tree().process_frame
	await RealInput.press(self, hud.items.rows[1])
	await get_tree().process_frame
	assert_eq(answers[0].value, 1)
	ask.call(ItemUseFlow.action_menu(_definition(0), []))
	await get_tree().process_frame
	assert_eq(answers[1].value, 0, "只能装备：自动作答“装备”")
	ask.call(_pick([[41, 9]]))
	await get_tree().process_frame
	assert_false(hud.items.note.visible, "没有灰行时不写说明")
	await RealInput.press(self, hud.items.back_button)
	await get_tree().process_frame
	assert_true(answers[2].cancelled, "返回：流程收到一次取消")
	assert_false(hud.items.panel.visible)
	host.clear()
	await get_tree().process_frame


## 用户 11-16：右侧面板与铭牌不压右上角齿轮，之间至少留 GAP；子面板底边停在敌舰框上方。
func test_right_panels_clear_the_gear() -> void:
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		await use_size(size)
		var host: CombatViewHost = _combat_host()
		var view: Hd2dBattleView = host.battle as Hd2dBattleView
		var hud: HdBattleHud = host.battle_hud
		await view.drain_events()
		var k: float = hud._k()
		var floor_y: float = PreferenceGear.bottom() + HdBattleHud.GAP * k - 0.5
		assert_gte(hud.command_panel.get_global_rect().position.y, floor_y, "指令框在齿轮下方")
		var answers: Array[Choice] = []
		var ask: Callable = func(menu: MenuSpec) -> void:
			answers.append(await host.interaction.choose(menu))
		ask.call(_pick([[41, 9]]))
		await get_tree().process_frame
		assert_gte(hud.items.title.get_global_rect().position.y, floor_y, "道具铭牌在齿轮下方")
		# C2：夹具挂上发布美术，子面板拿到倍率，两档都核底边。
		assert_lte(
			hud.items.panel.get_global_rect().end.y,
			hud.enemy_panel.get_global_rect().position.y - HdBattleHud.GAP * k + 0.5,
			"道具面板底边停在敌舰框上方"
		)
		await RealInput.press(self, hud.items.back_button)
		await get_tree().process_frame
		host.clear()
		await get_tree().process_frame


func test_rules_for_grey_and_auto_action() -> void:
	assert_true(Hd2dBattleItems.usable(9), "急救品可用")
	assert_true(Hd2dBattleItems.usable(8), "辅助品可用")
	assert_true(Hd2dBattleItems.usable(7), "测量仪可用")
	assert_true(Hd2dBattleItems.usable(12), "地图可用")
	assert_true(Hd2dBattleItems.usable(0), "武器可装备")
	assert_false(Hd2dBattleItems.usable(10), "杂物用不上")
	assert_eq(Hd2dBattleItems.auto_action(9).value, 1)
	assert_eq(Hd2dBattleItems.auto_action(4).value, 0)
	assert_null(Hd2dBattleItems.auto_action(-1), "不明时交通用二选一")
	assert_null(Hd2dBattleItems.auto_action(10), "两个都无效时也交通用二选一（原版照常弹拒绝文）")


## 不是 item.pick 之后的二选一（类别未知）照旧走通用界面。
func test_action_without_pick_falls_back_to_generic_menu() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	var answers: Array[Choice] = []
	var ask: Callable = func(menu: MenuSpec) -> void:
		answers.append(await host.interaction.choose(menu))
	ask.call(ItemUseFlow.action_menu(_definition(9), []))
	await get_tree().process_frame
	assert_eq(answers.size(), 0, "没自动作答")
	assert_true(host.ui.active, "出通用二选一")
	host.ui.cancel()
	await get_tree().process_frame
	host.clear()
	await get_tree().process_frame


## rows 每项 [item_id, category]；选项值为槽号。
func _pick(rows: Array) -> ItemMenuSpec:
	var spec: ItemMenuSpec = ItemMenuSpec.new()
	spec.id = &"item.pick"
	spec.title = TextRef.ui("item.inventory")
	for slot: int in rows.size():
		var row: Array = rows[slot]
		spec.options.append(MenuOption.make(slot, TextRef.ui("common.yes")))
		spec.row_metadata.append({"item_id": row[0], "slot": slot, "category": row[1]})
	return spec


func _definition(category: int) -> ItemDef:
	return (
		ItemDef
		. new(
			{
				"id": 0,
				"name_text_id": "ui:common.yes",
				"image_selector": 0,
				"price_hundreds": 0,
				"category": category,
				"key": "test:item",
				"permit_nation_id": 0,
			}
		)
	)


## 行内三格的文字：[图标占位, 名称, ×N]。
func _line(row: Button) -> Array[String]:
	var line: HBoxContainer = row.get_child(0) as HBoxContainer
	return ["", (line.get_child(1) as Label).text, (line.get_child(2) as Label).text]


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
	host.configure(session, GameInteraction.new(ui, text), ui, ArtResolver.new())
	host.speed = 1.0
	var message: GameEvent = GameEvent.new()
	message.type = &"combat.started"
	host.on_event(message)
	return host
