# gdlint: disable=max-public-methods
# 需求：REQ-M05-CITY、REQ-M07-PEOPLE   验收：ACC-M05-CITY、ACC-M07-PEOPLE
# #317 港内MENU27第4、5项与MENU28第3–5项，均经CitySideMenuFlow生产入口。
extends GutTest

var data: GameData


func before_each() -> void:
	data = GameData.load_from(SyntheticData.write_package())


## 主角船2000在槽0，再加两条活动船；船长分别为人物1、2（名册0、1槽）。
func port_state(extra_ships: int = 2) -> GameState:
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = 0
	state.party.person_ids.fill(-1)
	state.party.wages_tens.fill(0)
	ShipRules.inventory(state, 2000).captain_id = state.player.hero_id
	for index: int in extra_ships:
		var uid: int = ShipRules.acquire(state, data, 0)
		var desc: FleetShip = ShipRules.descriptor(state, uid)
		desc.activity = 1
		var person: Person = state.person(index + 1)
		person.post = Person.Post.CAPTAIN
		state.party.person_ids[index] = person.id
		ShipRules.inventory(state, uid).captain_id = person.id
	return state


func context(state: GameState, answers: Array[Dictionary]) -> FlowContext:
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


func uids(state: GameState) -> Array[int]:
	var result: Array[int] = []
	for desc: FleetShip in SupplyRules.active(state):
		result.append(desc.ship_uid)
	return result


func message(code: int, table: Dictionary) -> String:
	var identifier: String = table[code]
	return identifier


## ACC-M05-CITY + DEC-FLEET-MENU-SPLIT：舰队菜单舰船销毁：旗舰拒绝，其他船确认后释放，不退款、不抽随机。
func test_menu27_scrap_rejects_flagship_and_releases_confirmed_ship() -> void:
	var state: GameState = port_state()
	var ships: Array[int] = uids(state)
	var scrap: Dictionary = ScrapShipFlow.MESSAGES
	var ctx: FlowContext = context(
		state,
		[
			{"expect": "city.sidebar.fleet", "choose": FleetMenuFlow.SCRAP},
			{"expect": "city.sidebar.scrap.ship", "choose": 2000},
			{"expect": "show_text:" + message(233, scrap)},
			{"expect": "city.sidebar.scrap.ship", "choose": ships[1]},
			{"expect": "confirm:" + message(234, scrap), "choose": 0},
			{"expect": "city.sidebar.scrap.ship", "choose": ships[1]},
			{"expect": "confirm:" + message(234, scrap), "choose": 1},
			{"expect": "city.sidebar.scrap.ship", "cancelled": true},
			{"expect": "city.sidebar.fleet", "cancelled": true}
		]
	)
	var money: int = state.player.money
	var captain: Person = state.person(1)
	await CitySideMenuFlow.run(ctx, 8)
	var input: ScriptedInteraction = ctx.ui._interaction
	assert_eq(input.remaining(), 0)
	assert_true(input.menus[0].options[FleetMenuFlow.CARGO].enabled)
	assert_true(input.menus[0].options[FleetMenuFlow.SCRAP].enabled)
	assert_eq(uids(state), [2000, ships[2]] as Array[int])
	assert_null(state.ship(ships[1]))
	assert_eq(captain.post, Person.Post.UNASSIGNED)
	assert_eq(state.player.money, money)


## RC-221：确认框列出随船损失，只写有的项；空船仍只问原版 234。
func test_scrap_question_lists_losses() -> void:
	var state: GameState = port_state()
	var uid: int = uids(state)[1]
	var ship: Ship = state.ship(uid)
	var cargo: ShipInventory = ShipRules.inventory(state, uid)
	var desc: FleetShip = ShipRules.descriptor(state, uid)
	desc.crew = 0
	cargo.water = 0
	cargo.food = 0
	cargo.materials = 0
	cargo.ammunition = 0
	cargo.cargo_goods_ids.assign([-1, -1, -1, -1, -1])
	cargo.cargo_amounts.assign([0, 0, 0, 0, 0])
	var empty: TextRef = ScrapShipFlow.question(state, ship, cargo)
	assert_eq(String(empty.id), message(234, ScrapShipFlow.MESSAGES))
	desc.crew = 5
	cargo.water = 50
	cargo.cargo_goods_ids.assign([3, -1, 4, -1, -1])
	cargo.cargo_amounts.assign([20, 9, 7, 0, 0])
	var asked: TextRef = ScrapShipFlow.question(state, ship, cargo)
	assert_eq(asked.id, &"ui:fleet.scrap_confirm")
	var text: TextService = TextService.load_from("res://content/text")
	var list: TextRef = asked.args[1]
	var lost: String = text.format(list).text.replace(String.chr(0x2060), "")
	assert_eq(lost.replace(String.chr(0xA0), " "), "水手 5 人、淡水 50、货物 27", "空槽的残留数不算")
	cargo.food = 120
	var longer: TextRef = ScrapShipFlow.question(state, ship, cargo)
	list = longer.args[1]
	lost = text.format(list).text.replace(String.chr(0x2060), "")
	assert_eq(lost.replace(String.chr(0xA0), " "), "水手 5 人、淡水 50、食物 120、\n货物 27", "每行三项")


## ACC-M05-CITY：只有一条船时印217后返回。
func test_scrap_with_single_ship_only_reports() -> void:
	var state: GameState = port_state(0)
	var ctx: FlowContext = context(
		state, [{"expect": "show_text:" + message(217, ScrapShipFlow.MESSAGES)}]
	)
	var result: FlowResult = await ScrapShipFlow.run(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(uids(state), [2000] as Array[int])


## ACC-M05-CITY：MENU27第5项积载分配从空暂存区开始，可在船间搬货；选行即写回、水粮保留个位。
class InitialRecorder:
	extends ScriptedInteraction
	var initial: int = -2

	func set_number_initial(value: int) -> void:
		if value != -1:
			initial = value


## RC-222（DEC-MODERNIZE）：数量框默认当前量并写明现有量。
func test_cargo_quantity_defaults_to_current_amount() -> void:
	var state: GameState = port_state(1)
	var ctx: FlowContext = context(state, [])
	var inventory: ShipInventory = ShipRules.inventory(state, 2000)
	inventory.water = 108
	var answers: Array[Dictionary] = [
		{"expect": "shipyard.cargo.ship", "choose": 2000},
		{"expect": "shipyard.cargo.item", "choose": 0},
		{"expect": "input_number:ui:shipyard.cargo.quantity_supply", "cancelled": true},
		{"expect": "shipyard.cargo.item", "cancelled": true},
		{"expect": "shipyard.cargo.ship", "cancelled": true},
		{"expect": "confirm:ui:shipyard.confirm", "cancelled": true}
	]
	var input: InitialRecorder = InitialRecorder.new(answers, fail_test)
	ctx.ui = UiPort.new(input, ctx.rng)
	await ShipCargoAllocateFlow.run_city(ctx)
	assert_eq(input.initial, 10, "108 淡水读作 10 份")
	assert_eq(input.remaining(), 0)


## RC-222：退出前列明丢弃多少，水粮与数量框同口径（份）。
func test_discard_note_lists_pending_cargo() -> void:
	var ctx: FlowContext = context(port_state(1), [])
	var pool: ShipCargoPool = ShipCargoPool.new()
	pool.items.append(ShipCargoAmount.new(&"water", -1, 9))
	pool.items.append(ShipCargoAmount.new(&"ammunition", -1, 3))
	var notes: Array[TextRef] = ShipCargoAllocateFlow._discard_notes(ctx, pool)
	assert_eq(notes.size(), 1)
	var note: TextRef = notes[0]
	assert_eq(note.id, &"ui:shipyard.cargo.discard")
	var rows: TextRef = note.args[0]
	var first: TextRef = rows.args[0]
	var second: TextRef = rows.args[1]
	assert_eq(first.id, &"ui:shipyard.cargo.discard_row_supply", "水粮写明份")
	assert_eq(second.id, &"ui:shipyard.cargo.discard_row")
	var water: int = first.args[1]
	var shells: int = second.args[1]
	assert_eq(water, 9)
	assert_eq(shells, 3)


## RC-222：放不下的不留在滚动条后面，一船 9 项分两页列全。
func test_discard_note_pages_long_list() -> void:
	var ctx: FlowContext = context(port_state(1), [])
	var pool: ShipCargoPool = ShipCargoPool.new()
	for amount: int in 9:
		pool.items.append(ShipCargoAmount.new(&"ammunition", -1, amount + 1))
	var notes: Array[TextRef] = ShipCargoAllocateFlow._discard_notes(ctx, pool)
	assert_eq(notes.size(), 2)
	var last: TextRef = notes[1].args[0]
	var row: TextRef = last.args[1]
	var amount: int = row.args[1]
	assert_eq(amount, 9)


func test_menu27_cargo_allocation_moves_goods_between_ships() -> void:
	var state: GameState = port_state(1)
	var other: int = uids(state)[1]
	var flagship: ShipInventory = ShipRules.inventory(state, 2000)
	flagship.water = 1234
	flagship.food = 0
	flagship.materials = 0
	flagship.ammunition = 0
	flagship.cargo_goods_ids.fill(-1)
	flagship.cargo_amounts.fill(0)
	flagship.cargo_goods_ids[0] = 3
	flagship.cargo_amounts[0] = 30
	state.ship(2000).cargo_capacity = 500
	state.ship(other).cargo_capacity = 500
	var target: ShipInventory = ShipRules.inventory(state, other)
	target.water = 0
	target.food = 0
	target.materials = 0
	target.ammunition = 0
	target.cargo_goods_ids.fill(-1)
	target.cargo_amounts.fill(0)
	var ctx: FlowContext = context(
		state,
		[
			{"expect": "city.sidebar.fleet", "choose": FleetMenuFlow.CARGO},
			{"expect": "shipyard.cargo.ship", "choose": 2000},
			{"expect": "shipyard.cargo.item", "choose": 4},
			{"expect": "input_number:ui:shipyard.cargo.quantity", "choose": 10},
			{"expect": "shipyard.cargo.item", "cancelled": true},
			{"expect": "shipyard.cargo.ship", "choose": other},
			{"expect": "shipyard.cargo.item", "choose": 4},
			{"expect": "input_number:ui:shipyard.cargo.quantity", "choose": 20},
			{"expect": "shipyard.cargo.item", "cancelled": true},
			{"expect": "shipyard.cargo.ship", "cancelled": true},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "city.sidebar.fleet", "cancelled": true}
		]
	)
	await CitySideMenuFlow.run(ctx, 8)
	var input: ScriptedInteraction = ctx.ui._interaction
	assert_eq(input.remaining(), 0)
	assert_eq(flagship.cargo_amounts[0], 10)
	assert_eq(flagship.water, 1234, "RC-222：写回保留水的个位")
	assert_eq(target.cargo_goods_ids[0], 3)
	assert_eq(target.cargo_amounts[0], 20)
	assert_eq(input.number_limits[0], Vector2i(0, 30))


## ACC-M05-CITY：选行后数字取消也写回船行（24E26无条件调用24A51）。
func test_cargo_row_selection_rewrites_even_when_cancelled() -> void:
	var state: GameState = port_state(1)
	var flagship: ShipInventory = ShipRules.inventory(state, 2000)
	flagship.food = 987
	var ctx: FlowContext = context(
		state,
		[
			{"expect": "shipyard.cargo.ship", "choose": 2000},
			{"expect": "shipyard.cargo.item", "choose": 0},
			{"expect": "input_number:ui:shipyard.cargo.quantity_supply", "cancelled": true},
			{"expect": "shipyard.cargo.item", "cancelled": true},
			{"expect": "shipyard.cargo.ship", "cancelled": true},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1}
		]
	)
	await ShipCargoAllocateFlow.run_city(ctx)
	assert_eq(flagship.food, 987, "RC-222：取消不损失个位")


## RC-222：水粮按份调整，个位留在船上。
func test_cargo_write_keeps_supply_units() -> void:
	var inventory: ShipInventory = ShipInventory.new()
	inventory.water = 108
	inventory.ammunition = 15
	var pool: ShipCargoPool = ShipCargoPool.new()
	pool.items.append(ShipCargoAmount.new(&"water", -1, 7))
	pool.items.append(ShipCargoAmount.new(&"ammunition", -1, 3))
	pool.write_inventory(inventory)
	assert_eq(inventory.water, 78)
	assert_eq(inventory.ammunition, 3, "资材弹药不按份，没有余数")
	pool.items[0].amount = 0
	pool.write_inventory(inventory)
	assert_eq(inventory.water, 8)


## DEC-MODERNIZE（RC-101）：积载分配退出确认“可以吗？”上取消直接离开；答“否”照原版回选船。
func test_cargo_exit_confirm_cancel_leaves_and_no_returns_to_ship_pick() -> void:
	var state: GameState = port_state(1)
	var scripted: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "shipyard.cargo.ship", "cancelled": true},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 0},
			{"expect": "shipyard.cargo.ship", "cancelled": true},
			{"expect": "confirm:ui:shipyard.confirm", "cancelled": true}
		],
		fail_test
	)
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, scripted, events, Services.for_state(state, data, events)
	)
	var result: FlowResult = await ShipCargoAllocateFlow.run_city(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK, "取消确认就离开积载分配")
	assert_eq(scripted.remaining(), 0, "答“否”回选船一次，取消才离开")


## ACC-M05-CITY + DEC-FLEET-MENU-SPLIT：舰队菜单队形变更：取消撤销上一选，确认后按选定顺序换槽。
func test_menu28_formation_reorders_ships_and_cancel_undoes_last_pick() -> void:
	var state: GameState = port_state()
	var ships: Array[int] = uids(state)
	var formation: Dictionary = FormationFlow.MESSAGES
	var pick: String = "city.sidebar.formation.ship"
	var ctx: FlowContext = context(
		state,
		[
			{"expect": "city.sidebar.fleet", "choose": FleetMenuFlow.FORMATION},
			{"expect": pick, "choose": 2},
			{"expect": pick, "choose": 0},
			{"expect": pick, "cancelled": true},
			{"expect": pick, "choose": 1},
			{"expect": pick, "choose": 0},
			{"expect": "confirm:" + message(219, formation), "choose": 1},
			{"expect": "city.sidebar.fleet", "cancelled": true}
		]
	)
	await CitySideMenuFlow.run(ctx, 8)
	var input: ScriptedInteraction = ctx.ui._interaction
	assert_eq(input.remaining(), 0)
	var titles: Array = []
	for index: int in range(1, 6):
		titles.append(input.menus[index].title.args)
	assert_eq(titles, [[1], [2], [3], [2], [3]])
	assert_eq(uids(state), [ships[2], ships[1], ships[0]] as Array[int])
	for desc: FleetShip in SupplyRules.active(state):
		assert_eq(ShipRules.inventory(state, desc.ship_uid).slot, desc.slot)


## RC-291（RC14 RCW-0205）：一艘都没选就取消，直接回上一级，不问“可以吗？”；选过之后“否”仍从头重来。
func test_formation_cancel_first_leaves_and_no_restarts() -> void:
	var state: GameState = port_state(1)
	var ships: Array[int] = uids(state)
	var confirm: String = "confirm:" + message(219, FormationFlow.MESSAGES)
	var pick: String = "city.sidebar.formation.ship"
	var leave: FlowContext = context(state, [{"expect": pick, "cancelled": true}])
	var left: FlowResult = await FormationFlow.run(leave)
	var quiet: ScriptedInteraction = leave.ui._interaction
	assert_eq(quiet.remaining(), 0, "未选就取消：不进确认")
	assert_eq(left.kind, FlowResult.Kind.OK)
	var ctx: FlowContext = context(
		state,
		[
			{"expect": pick, "choose": 1},
			{"expect": pick, "choose": 0},
			{"expect": confirm, "choose": 0},
			{"expect": pick, "cancelled": true}
		]
	)
	await FormationFlow.run(ctx)
	var input: ScriptedInteraction = ctx.ui._interaction
	assert_eq(input.remaining(), 0, "“否”从头重来，再取消就离开")
	assert_eq(uids(state), ships, "队形不变")


## A3 ⑩ 定稿帧 17：选船题带船图、船名、已排队形与舰位数；“完成”把剩下的船按原顺序补在后面再确认。
func test_formation_panel_rows_and_done_fills_rest() -> void:
	var state: GameState = port_state()
	var ships: Array[int] = uids(state)
	var confirm: String = "confirm:" + message(219, FormationFlow.MESSAGES)
	var pick: String = "city.sidebar.formation.ship"
	var ctx: FlowContext = context(
		state,
		[
			{"expect": pick, "choose": 2},
			{"expect": pick, "choose": FormationFlow.DONE},
			{"expect": confirm, "choose": 1}
		]
	)
	await FormationFlow.run(ctx)
	var input: ScriptedInteraction = ctx.ui._interaction
	assert_eq(input.remaining(), 0)
	var first: FleetPanelSpec = input.menus[0] as FleetPanelSpec
	assert_not_null(first, "选船题是队形面板")
	assert_eq(first.kind, FleetPanelSpec.FORMATION)
	assert_eq(first.places, 3)
	assert_eq(first.rows.size(), 3, "每条待选船一行")
	assert_true(first.lineup.is_empty())
	var name: TextRef = first.rows[0].get("name")
	assert_not_null(name, "行带船名")
	var second: FleetPanelSpec = input.menus[1] as FleetPanelSpec
	assert_eq(second.lineup.size(), 1, "已排 1 号舰")
	assert_eq(second.rows.size(), 2)
	assert_eq(uids(state), [ships[2], ships[0], ships[1]] as Array[int], "剩下的按原顺序补齐")
	# 用户 11-21：“可以吗？”带纯问句卡（HD 皮肤弹羊皮纸卡），问句仍是原文 219，默认焦点“是”。
	var card: ConfirmCardSpec = input.confirm_cards.back()
	assert_not_null(card, "确认带卡")
	assert_eq(card.layout, ConfirmCardSpec.LAYOUT_QUESTION)
	assert_eq(card.ask.id, FormationFlow.message(219).id)
	assert_false(card.default_no)


## ACC-M05-CITY：MENU28第4项粮食分配：四键各±1，范围0..100。
func test_menu28_rations_buttons_clamp_to_range() -> void:
	var state: GameState = port_state(0)
	state.party.water_percent = 100
	state.party.food_percent = 0
	var panel: String = "city.sidebar.rations"
	var ctx: FlowContext = context(
		state,
		[
			{"expect": "city.sidebar.menu28", "choose": 4},
			{"expect": panel, "choose": RationFlow.Key.WATER_UP},
			{"expect": panel, "choose": RationFlow.Key.WATER_DOWN},
			{"expect": panel, "choose": RationFlow.Key.FOOD_DOWN},
			{"expect": panel, "choose": RationFlow.Key.FOOD_UP},
			{"expect": panel, "cancelled": true},
			{"expect": "city.sidebar.menu28", "cancelled": true}
		]
	)
	await CitySideMenuFlow.run(ctx, 2)
	var input: ScriptedInteraction = ctx.ui._interaction
	assert_eq(input.remaining(), 0)
	assert_eq([state.party.water_percent, state.party.food_percent], [99, 1])
	var last: InfoPanelSpec = input.menus[5]
	var water: TextRef = last.fields[0]["value"]
	assert_eq(water.args, [99])


## RC-276：滑条、预设档直接设值；越界的目标值不写。
func test_menu28_rations_set_answers_jump_and_ignore_out_of_range() -> void:
	var state: GameState = port_state(0)
	state.party.water_percent = 100
	state.party.food_percent = 100
	var panel: String = "city.sidebar.rations"
	var ctx: FlowContext = context(
		state,
		[
			{"expect": "city.sidebar.menu28", "choose": 4},
			{"expect": panel, "choose": RationFlow.SET_FOOD + 50},
			{"expect": panel, "choose": RationFlow.SET_WATER + 25},
			{"expect": panel, "choose": RationFlow.SET_FOOD + 101},
			{"expect": panel, "cancelled": true},
			{"expect": "city.sidebar.menu28", "cancelled": true}
		]
	)
	await CitySideMenuFlow.run(ctx, 2)
	var input: ScriptedInteraction = ctx.ui._interaction
	assert_eq(input.remaining(), 0)
	assert_eq([state.party.water_percent, state.party.food_percent], [25, 50])
	var last: InfoPanelSpec = input.menus[4]
	var food: Dictionary = last.fields[1]
	var current: int = food["current"]
	var presets: Array = food["presets"]
	assert_eq(current, 50, "面板带当前值给滑条")
	assert_eq(presets, RationFlow.PRESETS as Array)


## ACC-M07-PEOPLE：MENU28第5项酬金设定：低于现薪重输，成交后忠诚与槽薪更新。
func test_menu28_wage_rejects_lower_offer_and_raises_loyalty() -> void:
	var state: GameState = port_state()
	var mate: Person = state.person(2)
	mate.loyalty = 50
	state.party.wages_tens[1] = 10
	state.person(1).post = Person.Post.ACCOUNTANT
	var wage: Dictionary = WageSetFlow.MESSAGES
	var ctx: FlowContext = context(
		state,
		[
			{"expect": "city.sidebar.menu28", "choose": 5},
			{"expect": "city.sidebar.wage.person", "choose": 2},
			{"expect": "input_number:ui:wage.prompt", "choose": 50},
			{"expect": "show_text:" + message(224, wage)},
			{"expect": "input_number:ui:wage.prompt", "choose": 200},
			{"expect": "show_text:" + message(223, wage)},
			{"expect": "city.sidebar.wage.person", "cancelled": true},
			{"expect": "city.sidebar.menu28", "cancelled": true}
		]
	)
	await CitySideMenuFlow.run(ctx, 2)
	var input: ScriptedInteraction = ctx.ui._interaction
	assert_eq(input.remaining(), 0)
	# A2②：港内只列 3..5，最后一行是酬金设定（值 5）。
	var options: Array[MenuOption] = input.menus[0].options
	var last: MenuOption = options[options.size() - 1]
	assert_eq(last.value, 5)
	assert_true(last.enabled)
	assert_eq(String(input.appended[0].id), message(222, wage), "会计发言询问他人薪水")
	assert_eq(input.number_limits[0], Vector2i(0, 2000))
	assert_eq(mate.loyalty, 70)
	assert_eq(state.party.wages_tens[1], 20)
	# A3 ⑩ 定稿帧 20：选人题是带展示字段的面板（只读，不改作答与规则）。
	var panel: FleetPanelSpec = input.menus[1] as FleetPanelSpec
	assert_not_null(panel, "选人题带面板字段")
	assert_eq(panel.kind, FleetPanelSpec.WAGE)
	assert_eq(panel.rows.size(), panel.options.size())
	var index: int = -1
	for at: int in panel.options.size():
		if panel.options[at].value == 2:
			index = at
	var shown: Dictionary = panel.row(index)
	var wage_shown: int = shown.get("wage", -1)
	var person_shown: Person = shown.get("person")
	assert_eq(wage_shown, 100, "现薪＝槽薪×10（改薪前）")
	assert_eq(person_shown, mate)
	assert_true(shown.get("name") is TextRef)
	assert_eq(panel.heading, last.label, "面板标题取指令子菜单里“酬金设定”一项")


## ACC-M07-PEOPLE：忠诚≥80婉拒；发言人就是本人时印221。
func test_wage_content_mate_declines_and_self_speaker_asks_directly() -> void:
	var state: GameState = port_state()
	state.person(1).loyalty = 80
	state.person(2).loyalty = 10
	state.person(2).post = Person.Post.ACCOUNTANT
	var wage: Dictionary = WageSetFlow.MESSAGES
	var ctx: FlowContext = context(
		state,
		[
			{"expect": "city.sidebar.wage.person", "choose": 1},
			{"expect": "show_text:" + message(220, wage)},
			{"expect": "city.sidebar.wage.person", "choose": 2},
			{"expect": "input_number:ui:wage.prompt", "cancelled": true},
			{"expect": "city.sidebar.wage.person", "cancelled": true}
		]
	)
	await WageSetFlow.run(ctx)
	var input: ScriptedInteraction = ctx.ui._interaction
	assert_eq(input.remaining(), 0)
	assert_eq(String(input.appended[0].id), message(221, wage))
	# 契约 29：25B76 忠诚 ≥80 亮此人头像说 220；25B9F 参谋（会计优先）问薪，输入结束关窗。
	var lower: DialogPortrait.Slot = DialogPortrait.Slot.LOWER_RIGHT
	assert_eq(
		input.portraits,
		[
			[DialogPortrait.Kind.PERSON, 1, lower, 0],
			[DialogPortrait.Kind.NONE, -1, lower, 1],
			[DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST, 2, lower, 1],
			[DialogPortrait.Kind.NONE, -1, lower, 2]
		]
	)
	assert_eq(state.person(2).loyalty, 10)


## ACC-M05-CITY + DEC-FLEET-MENU-SPLIT：MENU28港内禁0..2，队形迁至舰队；只列4（粮食）、5（酬金）。
func test_menu28_masks_follow_ships_and_mates() -> void:
	var state: GameState = port_state(0)
	var ctx: FlowContext = context(state, [{"expect": "city.sidebar.menu28", "cancelled": true}])
	await CitySideMenuFlow.run(ctx, 2)
	var input: ScriptedInteraction = ctx.ui._interaction
	var enabled: Array[bool] = []
	var values: Array[int] = []
	for option: MenuOption in input.menus[0].options:
		enabled.append(option.enabled)
		values.append(option.value)
	assert_eq(values, [4, 5] as Array[int])
	assert_eq(enabled, [true, false] as Array[bool])


## A2 城市 09（主导 11-12 定）：选船表分列船型、耐久、水手；主角任船长的旗舰事先灰显并标“旗舰不能销毁”。
func test_scrap_candidates_columns_and_flagship_greyed() -> void:
	var state: GameState = port_state()
	var options: Array[MenuOption] = ScrapShipFlow.candidates(state, data)
	assert_gt(options.size(), 1)
	var flagship: int = 0
	for option: MenuOption in options:
		assert_eq(option.cells.size(), 3, "船型、耐久、水手三列")
		var cargo: ShipInventory = ShipRules.inventory(state, option.value)
		if cargo.captain_id == state.player.hero_id:
			flagship += 1
			assert_false(option.enabled, "旗舰灰显")
			assert_eq(option.note.id, &"ui:fleet.scrap_flagship")
		else:
			assert_true(option.enabled)
	assert_eq(flagship, 1)
	assert_true(ScrapShipFlow.candidates(state)[0].cells.is_empty(), "不给数据时不分列")


## A2 城市 09（主导 11-12）：没有伙伴时“人事变更”灰显并挂“没有伙伴”小签；有伙伴时不挂。
func test_personnel_change_tagged_when_no_mates() -> void:
	var lonely: MenuSpec = OrganizationMenuFlow.menu(
		context(port_state(0), []), &"city.sidebar.menu27"
	)
	assert_false(lonely.options[1].enabled)
	assert_eq(lonely.options[1].note.id, &"ui:fleet.no_mates_tag")
	var crewed: MenuSpec = OrganizationMenuFlow.menu(
		context(port_state(2), []), &"city.sidebar.menu27"
	)
	if crewed.options[1].enabled:
		assert_null(crewed.options[1].note, "有伙伴时不挂签")
