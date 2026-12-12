# 需求：REQ-M07-CONDITION   验收：ACC-M07-CONDITION
# 期望按 exports/people-fleet/dos-v1/effective-contracts.json 的 MOD07:C:DOS-EN:RULE:* 手算。
extends GutTest


func _ratio(values: Array[int]) -> ShipInventory:
	var inventory: ShipInventory = ShipInventory.new()
	inventory.sailing_crew_percent = values[0]
	inventory.secondary_crew_percent = values[1]
	return inventory


## ACC-M07-CONDITION-C01
func test_ratio_arrow_rotation_limits_and_display_remainder() -> void:
	# [航行,瞭望,战斗]；选瞭望时次序为[瞭望,战斗,航行]。
	var vectors: Array[Array] = [
		[[50, 0], 1, 1, true, [50, 1, 49]],
		[[50, 50], 1, 1, true, [49, 51, 0]],
		[[0, 0], 2, 1, false, [0, 0, 100]],
		[[30, 0], 1, -1, false, [30, 0, 70]],
		[[30, 10], 2, -1, true, [31, 10, 59]],
		[[100, 0], 0, 1, false, [100, 0, 0]],
		[[0, 100], 0, 1, true, [1, 99, 0]]
	]
	for row: Array in vectors:
		var raw: Array = row[0]
		var start: Array[int] = []
		start.assign(raw)
		var inventory: ShipInventory = _ratio(start)
		var selected: int = row[1]
		var direction: int = row[2]
		var changed: bool = row[3]
		var expected: Array = row[4]
		assert_eq(CrewRules.adjust_ratio(inventory, selected, direction), changed, str(row))
		assert_eq(CrewRules.ratios(inventory), expected, str(row))
	# 显示：floor(crew*N/100)、floor(crew*L/100)，余数归第三组；总人数不变。
	assert_eq(CrewRules.distribution(7, _ratio([50, 25])), [3, 1, 3])
	assert_eq(CrewRules.distribution(500, _ratio([33, 33])), [165, 165, 170])


## ACC-M07-CONDITION-C08、ACC-M07-CONDITION-C09
func test_daily_consumption_and_health_change_vectors() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var desc: FleetShip = state.player_fleet().ships[0]
	var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
	var captain: Person = state.person(inventory.captain_id)
	desc.crew = 150
	# 海上：min(stock, floor(150*70/100)+1)=106；t=100-floor(50/5)-70=20，H-=20/5。
	inventory.food = 1000
	inventory.crew_health = 80
	captain.leadership = 50
	SupplyRules.consume_resource(state, &"food", 70, false)
	assert_eq(inventory.food, 894)
	assert_eq(inventory.crew_health, 76)
	# 登陆：分母200，floor(150*100/200)+1=76；t=100-0-100=0走/10分支，不变。
	captain.leadership = 0
	SupplyRules.consume_resource(state, &"food", 100, true)
	assert_eq(inventory.food, 818)
	assert_eq(inventory.crew_health, 76)
	# t=-20：trunc(-20/10)=-2，健康+2后封顶100。
	captain.leadership = 100
	inventory.crew_health = 99
	SupplyRules.consume_resource(state, &"food", 100, false)
	assert_eq(inventory.crew_health, 100)
	# 库存不足只取库存。
	inventory.food = 50
	SupplyRules.consume_resource(state, &"food", 100, false)
	assert_eq(inventory.food, 0)
	# t=100：H 15-20 钳0，<20 时损失 min(crew, trunc(20*150/100)+1)=31。
	captain.leadership = 0
	inventory.water = 1000
	inventory.crew_health = 15
	SupplyRules.consume_resource(state, &"water", 0, false)
	assert_eq(inventory.water, 999)
	assert_eq(inventory.crew_health, 0)
	assert_eq(desc.crew, 119)


## ACC-M07-CONDITION-C14
func test_crew_empty_end_distinguishes_no_active_ship_and_no_crew() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var desc: FleetShip = state.player_fleet().ships[0]
	desc.crew = 1
	assert_eq(SupplyRules.end_message(state), 0)
	desc.crew = 0
	assert_eq(SupplyRules.end_message(state), 442)
	desc.activity = 2
	assert_eq(SupplyRules.end_message(state), 577, "建造中不计活动船")
	desc.activity = 0
	assert_eq(SupplyRules.end_message(state), 577)


## ACC-M07-CONDITION-C16
func test_sail_guard_projected_days_use_u16_totals_and_message_bands() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var first: FleetShip = state.player_fleet().ships[0]
	var second_uid: int = ShipRules.acquire(state, data, 0)
	var second: FleetShip = ShipRules.descriptor(state, second_uid)
	for desc: FleetShip in [first, second]:
		var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		desc.crew = 100
		inventory.sailing_crew_percent = 50
		inventory.secondary_crew_percent = 25
		inventory.food = 40000
		inventory.water = 50000
	# 食物u16和=80000-65536=14464，水=34464；14464/200=72天→61(0x3D)；不按无限精度400天。
	var gate: Dictionary = HarborRules.departure(state)
	var days: int = gate["days"]
	var message: int = gate["message"]
	assert_eq(days, 72)
	assert_eq(message, 0x3d)
	var vectors: Array[Array] = [[1, 200, 0x3b], [200, 200, 0x3c], [2000, 200, 0x3d]]
	vectors.append([36000, 200, 0x3d])
	vectors.append([36400, 200, 0x3a])
	for row: Array in vectors:
		var stock: int = row[0]
		for desc: FleetShip in [first, second]:
			var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
			inventory.food = IntOps.div_trunc(stock, 2)
			inventory.water = IntOps.div_trunc(stock, 2)
		gate = HarborRules.departure(state)
		message = gate["message"]
		var expected: int = row[2]
		assert_eq(message, expected, str(row))


## ACC-M07-CONDITION-C27、ACC-M07-SUMMARY-C06
func test_equipment_without_economy_or_out_of_domain_type_writes_nothing() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var fleet: FleetService = FleetService.new(state, data, events)
	state.ship(2000).cannon_capacity = 10
	var services: Services = Services.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, ScriptedInteraction.new([], fail_test), events, services
	)
	var before: Dictionary = state.to_dict()
	Diagnostics.clear()
	var prices: Dictionary[int, int] = {1: 10}
	var result: FlowResult = await EquipFlow.new().run(ctx, fleet, 2000, prices)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(state.to_dict(), before)
	var codes: Array = Diagnostics.history().map(func(d: Dictionary) -> StringName: return d.code)
	assert_true(codes.has(&"fleet.economy_unwired"))
	# 存储炮型只接受1..7，0表示未装备；数量须>0且不超炮位。
	for cannon_type: int in [0, 8]:
		assert_false(fleet.set_cannon(2000, cannon_type, 1))
	assert_false(fleet.set_cannon(2000, 1, 0))
	assert_false(fleet.set_cannon(2000, 1, 11))
	assert_eq(state.to_dict(), before)
	assert_true(fleet.set_cannon(2000, 1, 10))
	assert_eq(fleet.descriptor(2000).cannon_type, 1)


## ACC-M07-CONDITION-C28
func test_condition_fields_roundtrip_and_next_day_matches_unsaved_state() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var desc: FleetShip = state.player_fleet().ships[0]
	var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
	desc.crew = 123
	inventory.crew_health = 37
	inventory.sailing_crew_percent = 61
	inventory.secondary_crew_percent = 7
	inventory.food = 321
	inventory.water = 654
	state.person(inventory.captain_id).leadership = 45
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), data)
	assert_eq(store.save("slot_01", SaveData.capture(state, 0)), OK)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	if loaded.error != OK:
		return
	for target: GameState in [state, loaded.state]:
		SupplyRules.consume_resource(target, &"food", 80, false)
		SupplyRules.consume_resource(target, &"water", 80, false)
	var expected: Dictionary = state.to_dict()
	var actual: Dictionary = loaded.state.to_dict()
	expected.erase("meta")
	actual.erase("meta")
	assert_eq(actual, expected)
	assert_eq(ShipRules.inventory(loaded.state, 2000).sailing_crew_percent, 61)
