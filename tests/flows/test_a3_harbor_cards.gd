# 验收：无（A3 ⑨ 码-03 出航检查卡、码-04 补给表一屏，界面新增；规则与作答顺序不变）
# 核对：检查卡三行与出航门同一结果、点“调配给”开配给面板后重问；补给表选格菜单与原文字菜单同值，花费与现金按进场做差。
extends GutTest

var scripted: ScriptedInteraction


func context(answers: Array[Dictionary] = []) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var services: Services = Services.for_state(state, data, events)
	scripted = ScriptedInteraction.new(answers, fail_test)
	var ctx: FlowContext = FlowContext.new(state, data, scripted, events, services)
	state.world.current_port_id = 0
	services.economy.begin_harbor_supply(0)
	state.player_fleet().ships[0].crew = 10
	var inv: ShipInventory = ShipRules.inventory(state, 2000)
	inv.sailing_crew_percent = 50
	inv.secondary_crew_percent = 50
	inv.crew_health = 100
	inv.food = 300
	inv.water = 200
	return ctx


func _ids(card: ConfirmCardSpec) -> Array[StringName]:
	var ids: Array[StringName] = []
	for row: Dictionary in card.checks:
		var text: TextRef = row["text"]
		ids.append(text.id)
	return ids


func _marks(card: ConfirmCardSpec) -> Array[int]:
	var marks: Array[int] = []
	for row: Dictionary in card.checks:
		var mark: int = row["mark"]
		marks.append(mark)
	return marks


func test_sail_card_rows_when_allowed() -> void:
	var ctx: FlowContext = context()
	var card: ConfirmCardSpec = HarborSailFlow.sail_card(ctx, HarborRules.departure(ctx.state))
	assert_eq(card.layout, ConfirmCardSpec.LAYOUT_CHECKLIST)
	assert_eq(
		_ids(card), [&"ui:harbor.check.crew", &"ui:harbor.check.days", &"ui:harbor.check.days"]
	)
	assert_eq(
		_marks(card), [ConfirmCardSpec.MARK_OK, ConfirmCardSpec.MARK_OK, ConfirmCardSpec.MARK_OK]
	)
	var water: TextRef = card.checks[1]["text"]
	var food: TextRef = card.checks[2]["text"]
	var water_days: int = water.args[1]
	var food_days: int = food.args[1]
	assert_eq([water_days, food_days], [20, 30], "淡水 200、食物 300 ÷ 全舰队 10 人")
	assert_eq(card.ask.id, &"ui:harbor.confirm", "问句是店员原台词（能航行 N 天）")
	var code: int = card.ask.args[0]
	assert_eq(code, 0x3d, "10–180 天用 61 句（核对表补记）")
	assert_false(card.yes_blocked)
	assert_not_null(card.link, "卡上有“调配给”")


func test_sail_card_blocks_yes_and_names_crewless_ship() -> void:
	var ctx: FlowContext = context()
	ctx.state.player_fleet().ships[0].crew = 0
	var card: ConfirmCardSpec = HarborSailFlow.sail_card(ctx, HarborRules.departure(ctx.state))
	assert_true(card.yes_blocked, "不能出航：“是”禁用")
	assert_true(card.default_no)
	assert_eq(_ids(card), [&"ui:harbor.check.no_crew"], "全舰队没有水手时食水不计天数")
	assert_eq(card.ask.id, &"ui:harbor.message")
	var code: int = card.ask.args[0]
	assert_eq(code, 0x39, "这样可走不了（57）")


func test_sail_card_marks_short_supply() -> void:
	var ctx: FlowContext = context()
	ShipRules.inventory(ctx.state, 2000).food = 5
	var card: ConfirmCardSpec = HarborSailFlow.sail_card(ctx, HarborRules.departure(ctx.state))
	assert_eq(
		_marks(card), [ConfirmCardSpec.MARK_OK, ConfirmCardSpec.MARK_OK, ConfirmCardSpec.MARK_FAIL]
	)
	assert_eq(_ids(card)[2], &"ui:harbor.check.short", "食物：不够一天")
	assert_true(card.yes_blocked)


func test_departure_confirm_carries_card_and_link_reopens_after_rations() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "confirm:ui:harbor.confirm", "choose": ConfirmCardSpec.LINK},
			{"expect": "city.sidebar.rations", "cancelled": true},
			{"expect": "confirm:ui:harbor.confirm", "choose": 0},
		]
	)
	var before: Dictionary = ctx.state.to_dict()
	await HarborSailFlow.run(ctx, 0)
	assert_eq(scripted.remaining(), 0, "调配给 → 配给面板 → 重问")
	assert_eq(scripted.confirm_cards.size(), 2)
	assert_not_null(scripted.confirm_cards[0], "确认带检查卡")
	assert_eq(ctx.state.to_dict(), before, "答“否”不出航")


func test_refusal_shows_card_and_link_reopens() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:harbor.message_reason", "choose": ConfirmCardSpec.LINK},
			{"expect": "city.sidebar.rations", "cancelled": true},
			{"expect": "show_text:ui:harbor.message_reason"},
		]
	)
	ShipRules.inventory(ctx.state, 2000).water = 0
	await HarborSailFlow.run(ctx, 0)
	assert_eq(scripted.remaining(), 0)
	var card: ConfirmCardSpec = scripted.confirm_cards[0]
	assert_true(card.yes_blocked, "不能出航的卡")


func test_classic_answers_never_link() -> void:
	# 经典皮肤只会答是／否：答 1 照旧出航，不会进配给面板。
	var ctx: FlowContext = context([{"expect": "confirm:ui:harbor.confirm", "choose": 1}])
	var result: FlowResult = await HarborSailFlow.run(ctx, 0)
	assert_eq(result.value, 1)
	assert_eq(scripted.remaining(), 0)


func test_supply_table_spec_keeps_menu_values_and_tracks_spent() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "harbor.supply", "choose": 1},
			{"expect": "input_number:ui:harbor.quantity", "choose": 2},
			{"expect": "harbor.supply", "cancelled": true},
		]
	)
	var money: int = ctx.state.player.money
	await HarborSupplyFlow.run(ctx, 0)
	assert_eq(scripted.remaining(), 0)
	var first: SupplyTableSpec = scripted.menus[0] as SupplyTableSpec
	assert_not_null(first, "补给表一屏的说明")
	assert_eq(first.title.id, &"ui:menu.harbor.supply", "标题同原文字菜单")
	assert_eq(first.options.size(), first.cells.size() + 1, "页签一行加每格一行")
	assert_eq(first.options[0].value, SupplyTableSpec.TOGGLE)
	for index: int in first.cells.size():
		assert_eq(first.options[index + 1].value, index, "格号即作答值")
	assert_eq(first.ships.size(), 1)
	var ship: Dictionary = first.ships[0]
	assert_eq(_int(ship, "uid"), 2000)
	assert_gt(_int(ship, "capacity"), 0)
	assert_eq(first.spent, 0)
	var second: SupplyTableSpec = scripted.menus[1] as SupplyTableSpec
	var price: int = ctx.services.economy.supply_price(&"food")
	assert_eq(second.spent, 2 * price, "本次花费 = 进场现金 − 现在现金")
	assert_eq(second.money, money - 2 * price)
	assert_eq(second.focus, 1, "回到表上焦点留在刚选的格")
	var heading: TextRef = scripted.number_statuses[0]
	assert_eq(heading.id, &"ui:harbor.cell_load", "数量卡写现有与最多可补")


func _int(row: Dictionary, key: String) -> int:
	var value: int = row[key]
	return value


func test_presets_fill_water_then_match_food_per_ship() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "harbor.supply", "choose": SupplyTableSpec.PRESET_WATER},
			{"expect": "harbor.supply", "choose": SupplyTableSpec.PRESET_FOOD},
			{"expect": "harbor.supply", "cancelled": true},
		]
	)
	var economy: EconomyService = ctx.services.economy
	var inv: ShipInventory = ShipRules.inventory(ctx.state, 2000)
	var water_max: int = _int(HarborSupplyFlow.limit(economy, 2000, &"water", false), "max_count")
	var money: int = ctx.state.player.money
	await HarborSupplyFlow.run(ctx, 0)
	assert_eq(scripted.remaining(), 0)
	var water_units: int = IntOps.div_trunc(inv.water, 10)
	assert_eq(water_units, 20 + water_max, "淡水补到上限（不收钱）")
	var food_units: int = IntOps.div_trunc(inv.food, 10)
	assert_true(food_units <= water_units, "食物不超过淡水份数")
	var bought: int = food_units - 30
	assert_eq(ctx.state.player.money, money - bought * economy.supply_price(&"food"), "按份收钱")
	assert_eq(economy.free_space(2000) == 0 or food_units == water_units, true, "补到同份数或舱位满为止")


func test_presets_are_ignored_on_dump_tab() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "harbor.supply", "choose": -2},
			{"expect": "harbor.supply", "choose": SupplyTableSpec.PRESET_WATER},
			{"expect": "harbor.supply", "cancelled": true},
		]
	)
	var before: int = ShipRules.inventory(ctx.state, 2000).water
	await HarborSupplyFlow.run(ctx, 0)
	assert_eq(scripted.remaining(), 1, "卸下页不认预设值，当作离开")
	assert_eq(ShipRules.inventory(ctx.state, 2000).water, before)
