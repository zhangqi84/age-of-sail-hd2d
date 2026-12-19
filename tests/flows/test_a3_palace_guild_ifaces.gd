# 验收：无（A3 设施界面只读接口第⑤批，主导 11-12 派：王宫势力板收益、证书获得事件、援助卡，商会委托名单、国家情报卡；规则不变）
# 核对：各接口与原流程同一算式、同一道门，读取不改状态。
extends GutTest

var _input: ScriptedInteraction


func _context(answers: Array[Dictionary] = []) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	_input = ScriptedInteraction.new(answers, fail_test)
	var events: EventBus = EventBus.new()
	events.set_history_enabled(true)
	return FlowContext.new(
		state, data, _input, events, Services.for_state(state, data, events, StoryService.new())
	)


## 王宫势力板：incomes 与 options 同序，没有本国港为 NO_PORTS，否则同 PalacePowerRules.income。
func test_power_board_incomes_follow_region_rules() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "show_text:dos-zh:MESSAGE.DAT:byte:0000315B"},
			{"expect": "palace.grant", "choose": 0},
			{"expect": "palace.power", "cancelled": true},
			{"expect": "show_text:dos-zh:MESSAGE.DAT:byte:00003183"},
			{"expect": "palace.grant", "cancelled": true},
		]
	)
	ctx.state.persons[0].nation_id = 0
	for location: PortLocation in ctx.state.port_locations:
		location.nation_id = 7
		location.selected = false
	for port: PortState in ctx.state.ports:
		port.geography_id = 7
		port.industry = 0
		port.commerce = 0
	ctx.state.port_locations[0].nation_id = 0
	var owned: int = 0
	for location: PortLocation in ctx.state.port_locations:
		var ordinal: int = NationDomain.ordinal(ctx.data, location.id)
		if location.id == 0 or ordinal < 0 or ordinal >= NationDomain.REGULAR_PORTS:
			continue
		location.nation_id = 0
		var port: PortState = ctx.state.port(location.id)
		port.geography_id = 0
		port.industry = 40
		port.commerce = 100
		owned += 1
		if owned == 8:
			break
	await PalaceGrantFlow.run(ctx, 0)
	assert_eq(_input.remaining(), 0)
	var board: PowerBoardSpec = _input.menus[1]
	assert_eq(board.incomes.size(), board.options.size(), "与地域同序")
	var empty: int = 0
	for index: int in board.options.size():
		var region: int = board.options[index].value
		var expected: int = PowerBoardSpec.NO_PORTS
		if not PalacePowerRules.ports(ctx.state, ctx.data, 0, region).is_empty():
			expected = PalacePowerRules.income(ctx.state, ctx.data, 0, region)
		assert_eq(board.incomes[index], expected, "地域 %d 收益" % region)
		if expected == PowerBoardSpec.NO_PORTS:
			empty += 1
	assert_eq(board.incomes[0], 200, "工业 320 达标，商业 800/4")
	assert_gt(empty, 0, "没有本国港的地域标 NO_PORTS")


## 证书写进最后一个空格时发 economy.item_granted，满了不发。
func test_item_granted_event_names_slot() -> void:
	var ctx: FlowContext = _context()
	var items: Array[int] = ctx.state.party.item_ids
	items.fill(-1)
	items[items.size() - 1] = 3
	assert_true(ctx.services.economy.grant_carried_item_last_empty(5))
	var granted: Array[Dictionary] = _granted(ctx)
	assert_eq(granted.size(), 1)
	assert_eq(_int(granted[0], "item_id"), 5)
	assert_eq(_int(granted[0], "slot"), items.size() - 2, "最后一个空格")
	items.fill(1)
	assert_false(ctx.services.economy.grant_carried_item_last_empty(6))
	assert_eq(_granted(ctx).size(), 1, "满了不发")


## 援助卡：金额、现金预览、赠船型数值，各道门与流程同一判定；只读。
func test_palace_aid_card_matches_gates() -> void:
	var ctx: FlowContext = _context()
	assert_false(_b(PalaceAid.info(ctx, 0), "valid"), "不是首都没有王宫")
	var nation: NationState = ctx.state.nations[0]
	nation.capital_port_id = 0
	nation.gold_aid_thousands = 3
	nation.aid_ship_count = 2
	nation.aid_ship_type_id = 1
	ctx.state.party.person_ids[0] = 1
	ctx.state.person(1).post = Person.Post.FIRST_MATE
	ctx.state.player.money = 500
	var before: Dictionary = ctx.state.to_dict()
	var card: Dictionary = PalaceAid.info(ctx, 0)
	assert_true(_b(card, "valid"))
	assert_eq(
		[_int(card, "gold"), _int(card, "money"), _int(card, "money_after")], [3000, 500, 3500]
	)
	assert_eq(_name(card, "gold_blocked"), &"", "可领资助")
	assert_eq(_name(card, "ship_blocked"), &"", "可领赠船")
	var definition: ShipTypeDef = ctx.data.ship_type(1)
	assert_eq(_int(card, "ship_durability"), definition.base_durability)
	assert_eq(_int(card, "ship_capacity"), definition.capacity)
	assert_eq(_int(card, "ship_count"), 2)
	assert_eq(ctx.state.to_dict(), before, "只读")
	ctx.state.player.money = 599998000
	assert_eq(_name(PalaceAid.info(ctx, 0), "gold_blocked"), &"cash_cap", "530 句的门")
	nation.gold_aid_thousands = 0
	assert_eq(_name(PalaceAid.info(ctx, 0), "gold_blocked"), &"none", "461 句的门")
	ctx.state.inventories[0].delivery_port_id = 0
	assert_eq(_name(PalaceAid.info(ctx, 0), "ship_blocked"), &"pending", "本港待交付")
	ctx.state.party.person_ids.fill(-1)
	assert_eq(_name(PalaceAid.info(ctx, 0), "ship_blocked"), &"no_captain", "船长门先于待交付")
	nation.aid_ship_count = 0
	assert_eq(_name(PalaceAid.info(ctx, 0), "ship_blocked"), &"none")


## 委托名单：照常是 story.tasks，offers 与 options 同序，作答值不变。
func test_task_menu_carries_offers() -> void:
	var ctx: FlowContext = _context([{"expect": "story.tasks", "cancelled": true}])
	var values: Array[int] = ctx.state.story.public_values
	values[0] = 4
	values[1] = 0
	values[2] = 4
	var expected: Array[TaskOffer] = TaskRules.offers(ctx.state, 7)
	assert_false(expected.is_empty())
	var story: StoryService = ctx.services.story as StoryService
	await TaskEntryFlow.accept(ctx, story, 7)
	assert_eq(_input.remaining(), 0)
	var menu: TaskOfferMenuSpec = _input.menus[0] as TaskOfferMenuSpec
	assert_not_null(menu, "名单带委托")
	assert_eq(menu.offers.size(), menu.options.size())
	for index: int in menu.options.size():
		assert_eq(menu.options[index].value, menu.offers[index].row, "作答值是行号")
		assert_eq(menu.offers[index].mode, expected[index].mode, "第 %d 行种类" % index)


## UX-007：商会委托名单点“再看看”或拒绝委托返回后，保留上次焦点行，不跳回第一行。
func test_ux007_declining_or_browsing_guild_offer_preserves_focus() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "story.tasks", "choose": 1, "text": str(TaskOfferMenuSpec.BROWSE)},
			{"expect": "story.tasks", "choose": 2},
			{"expect": "story.tasks", "cancelled": true},
		]
	)
	var values: Array[int] = ctx.state.story.public_values
	values[0] = 4
	values[1] = 2
	values[2] = 3
	var story: StoryService = ctx.services.story as StoryService
	await TaskEntryFlow.accept(ctx, story, 7)
	assert_eq(_input.remaining(), 0)
	assert_eq(_input.menus.size(), 3)
	var first: TaskOfferMenuSpec = _input.menus[0] as TaskOfferMenuSpec
	var second: TaskOfferMenuSpec = _input.menus[1] as TaskOfferMenuSpec
	var third: TaskOfferMenuSpec = _input.menus[2] as TaskOfferMenuSpec
	assert_eq(first.focus_value, -1, "首次打开无预选覆盖")
	assert_eq(second.focus_value, 1, "点再看看后停在第 2 行")
	assert_eq(third.focus_value, 2, "拒绝委托返回后停在第 3 行")


## 国家情报卡：友好度减 100、关系减 30，不列自己。
func test_national_info_card_offsets() -> void:
	var ctx: FlowContext = _context()
	var nation: NationState = ctx.state.nations[1]
	nation.guild_profit = 1952
	nation.relations[0] = 45
	nation.allied[0] = true
	var info: NationalInfo = NationalInfo.read(ctx.state, 1)
	assert_not_null(info)
	var card: Dictionary = info.card()
	assert_eq(_int(card, "nation_id"), 1)
	assert_eq(_int(card, "profit"), 1952)
	assert_eq(_int(card, "friendship"), info.friendship - NationalInfo.FRIENDSHIP_OFFSET)
	var rows: Array = card["relations"]
	assert_eq(rows.size(), nation.relations.size() - 1, "不列自己")
	var first: Dictionary = rows[0]
	assert_eq(_int(first, "nation"), 0)
	assert_eq(_int(first, "value"), 15, "45 - 30")
	assert_true(_b(first, "allied"))
	for row: Dictionary in rows:
		assert_ne(_int(row, "nation"), 1)


func _granted(ctx: FlowContext) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for event: GameEvent in ctx.events.history():
		if event.type == &"economy.item_granted":
			rows.append(event.data)
	return rows


func _int(row: Dictionary, key: String) -> int:
	var value: int = row[key]
	return value


func _b(row: Dictionary, key: String) -> bool:
	var value: bool = row[key]
	return value


func _name(row: Dictionary, key: String) -> StringName:
	var value: StringName = row[key]
	return value
