# 需求：REQ-M05-SEAMS   验收：ACC-M05-SEAMS、ACC-X-TIME-SEAM
extends GutTest

var scripted: NoteInteraction


## 记下数量框收到的上限说明（RC-074）。
class NoteInteraction:
	extends ScriptedInteraction
	var notes: Array[StringName] = []

	func set_number_limit_note(note: TextRef) -> void:
		notes.append(note.id if note != null else &"")


func context(answers: Array[Dictionary] = []) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var services: Services = Services.for_state(state, data, events)
	scripted = NoteInteraction.new(answers, fail_test)
	var ctx: FlowContext = FlowContext.new(state, data, scripted, events, services)
	state.world.current_port_id = 0
	# RC-151：定价港存在存档里，夹具当作已进港 0（之后再进同港不改状态）。
	services.economy.begin_harbor_supply(0)
	state.player_fleet().ships[0].crew = 1
	var inv: ShipInventory = ShipRules.inventory(state, 2000)
	inv.sailing_crew_percent = 50
	inv.secondary_crew_percent = 50
	inv.crew_health = 100
	inv.food = 100
	inv.water = 100
	for location: PortLocation in state.port_locations:
		data._source_names[location.name_text_id] = "原名"
	return ctx


## ACC-M07-CONDITION-C15、ACC-M06-SERVICE-C16
func test_supply_commit_cancel_dump_and_live_inherited_price() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "harbor.supply", "choose": 1},
			{"expect": "input_number:ui:harbor.quantity", "choose": 2},
			{"expect": "harbor.supply", "choose": -2},
			{"expect": "harbor.supply", "choose": 1},
			{"expect": "input_number:ui:harbor.quantity", "choose": 1},
			{"expect": "harbor.supply", "cancelled": true}
		]
	)
	await HarborSupplyFlow.run(ctx, 0)
	assert_eq(ShipRules.inventory(ctx.state, 2000).food, 110)
	assert_eq(ctx.state.player.money, 9960)
	ctx.state.port(0).market_rates[2] = 100
	assert_eq(ctx.services.economy.supply_price(&"food"), 30)
	assert_eq(HarborRules.price(&"food", null), 31)
	assert_eq(HarborRules.price(&"materials", null), 147)
	assert_eq(HarborRules.price(&"ammunition", null), 186)
	assert_eq(scripted.remaining(), 0)
	assert_eq(ctx.state.calendar.tick, 0)


## ACC-M07-CONDITION-C15、ACC-M06-SERVICE-C17
func test_supply_number_cancel_and_no_money_are_read_only() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "harbor.supply", "choose": 0},
			{"expect": "input_number:ui:harbor.quantity", "cancelled": true},
			{"expect": "harbor.supply", "choose": 1},
			{"expect": "show_text:ui:harbor.message"},
			{"expect": "harbor.supply", "cancelled": true}
		]
	)
	ctx.state.player.money = 0
	var before: Dictionary = ctx.state.to_dict()
	await HarborSupplyFlow.run(ctx, 0)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(scripted.remaining(), 0)
	var said: TextRef = scripted.texts[-1]
	assert_eq(said.args, [28], "一个金币都没有才说“金币用完了”")


## RC-164 现代化改动（DEC-MODERNIZE）：还有钱但不够买一份时说明单价，不说“金币用完了”。
func test_supply_short_of_one_unit_names_price_instead_of_out_of_money() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "harbor.supply", "choose": 1},
			{"expect": "show_text:ui:harbor.cannot_afford"},
			{"expect": "harbor.supply", "cancelled": true}
		]
	)
	ctx.state.player.money = 15
	ctx.state.port(0).market_rates[2] = 100
	var before: Dictionary = ctx.state.to_dict()
	await HarborSupplyFlow.run(ctx, 0)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(scripted.remaining(), 0)
	var said: TextRef = scripted.texts[-1]
	var kind: TextRef = said.args[0]
	assert_eq(kind.id, &"ui:supply.food")
	var price: int = said.args[1]
	assert_eq(price, 30, "食物每份 20×(100+50)/100 = 30 金币，15 买不起")


## ACC-M07-CONDITION-C16、ACC-M06-SERVICE-C21、ACC-X-TIME-SEAM-C15、ACC-M05-SEAMS-C03
func test_departure_accumulator_boundary_and_confirmed_commit() -> void:
	assert_eq(HarborRules.sailing_crew(1, 50, 50), 1)
	assert_eq(HarborRules.sailing_crew(1, 25, 50), 0)
	var ctx: FlowContext = context([{"expect": "confirm:ui:harbor.confirm", "choose": 1}])
	ctx.state.party.days_at_sea = 23
	ctx.state.voyage.anchored = true
	ctx.state.party.food_percent = 100
	ctx.state.party.water_percent = 100
	var result: FlowResult = await HarborSailFlow.run(ctx, 0)
	assert_eq(result.value, 1)
	assert_eq(ctx.state.world.current_port_id, -1)
	assert_eq(ctx.state.world.loaded_port_id, -1)
	assert_eq(ctx.state.player_fleet().heading, 8)
	assert_false(ctx.state.voyage.anchored)
	assert_eq(ctx.state.party.days_at_sea, 0)
	assert_eq(ShipRules.inventory(ctx.state, 2000).food, 98)
	assert_eq(ctx.state.calendar.tick, 0)
	assert_eq(ctx.state.player.money, 10000)


## ACC-M07-CONDITION-C16、ACC-M06-SERVICE-C21、ACC-M05-SEAMS-C04
func test_departure_decline_and_zero_supplies_leave_state() -> void:
	var ctx: FlowContext = context([{"expect": "confirm:ui:harbor.confirm", "choose": 0}])
	var before: Dictionary = ctx.state.to_dict()
	await SupplyPortSailFlow.run(ctx, 0)
	assert_eq(ctx.state.to_dict(), before)
	ShipRules.inventory(ctx.state, 2000).water = 0
	var gate: Dictionary = HarborRules.departure(ctx.state)
	var allowed: bool = gate.allowed
	assert_false(allowed)
	var message: int = gate.message
	assert_eq(message, 0x3b)
	ctx.state.player_fleet().ships[0].crew = 0
	gate = HarborRules.departure(ctx.state)
	message = gate.message
	assert_eq(message, 0x39)


## DEC-DEPART-REASON（RC-035，用户 11-09）：被拒时原台词与原因合成一句，由店员一次说完；判定与原台词照原版。
func test_departure_refusal_joins_reason_into_original_line() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:harbor.message_reason"},
			{"expect": "show_text:ui:harbor.message_reason"},
		]
	)
	var ship: FleetShip = ctx.state.player_fleet().ships[0]
	var crew: int = ship.crew
	ship.crew = 0
	await HarborSailFlow.run(ctx, 0)
	ship.crew = crew
	ShipRules.inventory(ctx.state, 2000).water = 0
	await HarborSailFlow.run(ctx, 0)
	assert_eq(scripted.remaining(), 0)
	assert_eq(scripted.texts.size(), 2, "原台词与原因同一页")
	var reasons: Array[StringName] = []
	for joined: TextRef in scripted.texts:
		var original: TextRef = joined.args[0]
		assert_eq(original.id, &"ui:harbor.message", "原台词照原版")
		var reason: TextRef = joined.args[1]
		reasons.append(reason.id)
	var first: TextRef = scripted.texts[0].args[1]
	var name: TextRef = first.args[0]
	assert_eq(name.id, &"ui:ship.name")
	var uid: int = name.args[0]
	assert_eq(uid, 2000, "写出没有水手的那艘船")
	assert_eq(reasons, [&"ui:harbor.depart_no_crew", &"ui:harbor.depart_no_water"])


## RC-035：多艘缺水手时按舰队顺序全部列出，用顿号连接（“甲、乙、丙没有水手。”）。
func test_departure_refusal_lists_every_crewless_ship() -> void:
	var gate: Dictionary = {
		"message": 0x39, "allowed": false, "ship_uid": 7, "ship_uids": [7, 8, 9]
	}
	var reason: TextRef = HarborSailFlow.refusal_reason(gate)
	assert_eq(reason.id, &"ui:harbor.depart_no_crew")
	var outer: TextRef = reason.args[0]
	assert_eq(outer.id, &"ui:harbor.ship_list")
	var inner: TextRef = outer.args[0]
	assert_eq(inner.id, &"ui:harbor.ship_list")
	var names: Array[int] = []
	for ref: TextRef in [inner.args[0], inner.args[1], outer.args[1]]:
		assert_eq(ref.id, &"ui:ship.name")
		var uid: int = ref.args[0]
		names.append(uid)
	assert_eq(names, [7, 8, 9] as Array[int], "按舰队顺序")
	var single: TextRef = HarborSailFlow.refusal_reason({"message": 0x39, "ship_uid": 7})
	var only: TextRef = single.args[0]
	assert_eq(only.id, &"ui:ship.name", "旧档只有一艘时不拼接")


## ACC-M06-SERVICE-C22、ACC-X-STAGED-CANCEL-C22
func test_rename_old_save_missing_custom_and_duplicate_cancel_success() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:harbor.message"},
			{"expect": "input_name:ui:harbor.name", "text": "原名"},
			{"expect": "show_text:ui:harbor.message"},
			{"expect": "show_text:ui:harbor.message"},
			{"expect": "input_name:ui:harbor.name", "cancelled": true},
			{"expect": "show_text:ui:harbor.message"},
			{"expect": "input_name:ui:harbor.name", "text": "新名字"},
			{"expect": "show_text:ui:harbor.message"}
		]
	)
	ctx.state.port_locations[0].custom_name = ""
	var old: Dictionary = ctx.state.port_locations[0].to_dict()
	assert_false(old.has("custom_name"))
	assert_eq(PortLocation.from_dict(old).to_dict(), old)
	await SupplyPortRenameFlow.run(ctx, 0)
	assert_eq(ctx.state.port_locations[0].custom_name, "")
	var cancelled: FlowResult = await SupplyPortRenameFlow.run(ctx, 0)
	assert_eq(cancelled.value, 1)
	await SupplyPortRenameFlow.run(ctx, 0)
	assert_eq(ctx.state.port_locations[0].custom_name, "新名字")
	assert_eq(PortLocation.from_dict(ctx.state.port_locations[0].to_dict()).custom_name, "新名字")
	assert_eq(scripted.remaining(), 0)


## ACC-M07-CONDITION-C15、ACC-M06-SERVICE-C19
func test_supply_writer_rejects_over_capacity_without_touching_inventory() -> void:
	var ctx: FlowContext = context()
	var inventory: ShipInventory = ShipRules.inventory(ctx.state, 2000)
	ctx.state.ship(2000).cargo_capacity = TradeRules.used_space(inventory)
	var before: Dictionary = inventory.to_dict()
	assert_false(ctx.services.fleet.set_supply(2000, &"materials", 65535))
	assert_false(ctx.services.fleet.set_supply(2000, &"water", 110))
	assert_eq(inventory.to_dict(), before)
	assert_true(ctx.services.fleet.set_supply(2000, &"water", 90))
	assert_eq(inventory.water, 90)
	assert_true(ctx.services.fleet.set_supply(2000, &"water", 100))
	assert_false(ctx.services.fleet.set_supply(2000, &"water", 110))


## ACC-M06-SERVICE-C20
func test_loaded_regular_port_binds_live_price_but_sea_start_uses_zero_pointer() -> void:
	var ctx: FlowContext = context()
	ctx.state.port(0).market_rates[2] = 100
	var regular: EconomyService = EconomyService.new(ctx.state, ctx.data, ctx.events)
	assert_eq(regular.supply_price(&"food"), 30)
	ctx.state.port(0).market_rates[2] = 50
	assert_eq(regular.supply_price(&"food"), 20)
	ctx.state.world.current_port_id = -1
	# 旧档没有 supply_price_port_id（-1）：照原版从零指针取 105/114。
	ctx.state.world.supply_price_port_id = -1
	var sea: EconomyService = EconomyService.new(ctx.state, ctx.data, ctx.events)
	assert_eq(sea.supply_price(&"food"), 31)
	sea.begin_harbor_supply(0)
	sea.begin_harbor_supply(100)
	assert_eq(sea.supply_price(&"food"), 20)


## RC-151 现代化改动（DEC-MODERNIZE）：定价港存进存档，读档后补给港价格不变；旧档缺字段照旧。
func test_supply_price_port_survives_save_round_trip() -> void:
	var ctx: FlowContext = context()
	ctx.state.port(0).market_rates[2] = 50
	ctx.services.economy.begin_harbor_supply(0)
	var before: int = ctx.services.economy.supply_price(&"food")
	assert_eq(before, 20)
	ctx.state.world.current_port_id = -1
	var saved: Dictionary = ctx.state.world.to_dict()
	var stored: int = saved["supply_price_port_id"]
	assert_eq(stored, 0)
	ctx.state.world = WorldState.from_dict(saved)
	var loaded: EconomyService = EconomyService.new(ctx.state, ctx.data, ctx.events)
	assert_eq(loaded.supply_price(&"food"), before, "读档后补给价与读档前一致")
	saved.erase("supply_price_port_id")
	var old: WorldState = WorldState.from_dict(saved)
	assert_eq(old.supply_price_port_id, -1, "旧档缺字段读成 -1")


## ACC-M07-CONDITION-C15、ACC-M06-SERVICE-C18
func test_supply_price_keeps_low_word_signed_division() -> void:
	var ctx: FlowContext = context()
	ctx.state.port(0).market_rates[2] = 255
	assert_eq(HarborRules.price(&"ammunition", ctx.state.port(0)), -289)
	assert_eq(HarborRules.price(&"food", ctx.state.port(0)), 61)


## ACC-M06-SERVICE-C19、ACC-M06-SERVICE-C22
func test_full_hold_and_overlong_rename_leave_state() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "harbor.supply", "choose": 0},
			{"expect": "input_number:ui:harbor.quantity", "choose": 0},
			{"expect": "harbor.supply", "cancelled": true},
			{"expect": "show_text:ui:harbor.message"},
			{"expect": "input_name:ui:harbor.name", "text": "一二三四五六七八九"},
		]
	)
	ctx.state.ship(2000).cargo_capacity = TradeRules.used_space(
		ShipRules.inventory(ctx.state, 2000)
	)
	var before: Dictionary = ctx.state.to_dict()
	await HarborSupplyFlow.run(ctx, 0)
	await SupplyPortRenameFlow.run(ctx, 0)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(scripted.remaining(), 0)
	assert_eq(scripted.notes, [&"ui:harbor.limit_full"], "RC-074：舱位取到 0 写船舱已满")


## ACC-M06-SERVICE-C18
func test_abnormal_negative_price_is_diagnosed_without_cash_stock_or_rng_changes() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "harbor.supply", "choose": 3},
			{"expect": "harbor.supply", "cancelled": true},
		]
	)
	ctx.state.port(0).market_rates[2] = 255
	var before: Dictionary = ctx.state.to_dict()
	await HarborSupplyFlow.run(ctx, 0)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(scripted.remaining(), 0)


## ACC-M06-DISPATCH-C10
func test_shipyard_expulsion_is_visible_until_daily_reset() -> void:
	var ctx: FlowContext = context()
	assert_false(ctx.services.economy.should_leave_shipyard())
	ctx.services.economy.expel_from_shipyard()
	assert_true(ctx.services.economy.should_leave_shipyard())
	ctx.services.economy.clear_daily_flags()
	assert_false(ctx.services.economy.should_leave_shipyard())


## ACC-M06-SERVICE-C22
func test_rename_four_chinese_characters_fits_eight_character_limit() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:harbor.message"},
			{"expect": "input_name:ui:harbor.name", "text": "新的港口"},
			{"expect": "show_text:ui:harbor.message"}
		]
	)
	await SupplyPortRenameFlow.run(ctx, 100)
	assert_eq(ctx.state.port_locations[100].custom_name, "新的港口")
	assert_eq(TextFormat.byte_length(ctx.state.port_locations[100].custom_name), 8)
	assert_eq(scripted.remaining(), 0)


## ACC-M06-SERVICE-C20
func test_supply_port_facility_preserves_price_reference_and_partial_cash_limit() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "harbor.supply", "choose": 1},
			{"expect": "input_number:ui:harbor.quantity", "choose": 2},
			{"expect": "harbor.supply", "cancelled": true}
		]
	)
	ctx.state.player.money = 65
	ctx.state.port(0).market_rates[2] = 100
	ctx.services.economy.begin_harbor_supply(0)
	var result: FlowResult = await ctx.services.economy.run_facility_command(
		ctx, &"supply_port", &"supply", 100
	)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(scripted.number_limits, [Vector2i(0, 2)])
	assert_eq(ctx.state.player.money, 5)
	assert_eq(ShipRules.inventory(ctx.state, 2000).food, 120)
	assert_eq(ctx.services.economy.supply_price(&"food"), 30)
