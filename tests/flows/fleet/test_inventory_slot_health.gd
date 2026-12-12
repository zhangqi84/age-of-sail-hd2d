# 需求：REQ-M07-SHIPS   验收：ACC-M07-SHIPS
# 库存槽残留健康度：中文2FD9:AF82（EN30C2A）建船不初始化库存+1C，复用槽沿用旧值。
extends GutTest


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)


func inventory_at(state: GameState, slot: int) -> ShipInventory:
	for row: ShipInventory in state.inventories:
		if row.slot == slot:
			return row
	return null


## ACC-M07-SHIPS-C25
func test_fresh_slot_takes_residue_and_release_leaves_it_for_next_ship() -> void:
	var ctx: FlowContext = context()
	var state: GameState = ctx.state
	state.inventory_slot_health[1] = 77
	var uid: int = ShipRules.acquire_at(state, ctx.data, 0, 1)
	assert_true(uid >= 0)
	assert_eq(inventory_at(state, 1).crew_health, 77, "空槽沿用残留值，不置0")
	inventory_at(state, 1).crew_health = 41
	assert_true(ShipRules.release(state, uid))
	assert_null(inventory_at(state, 1))
	assert_eq(state.inventory_slot_health[1], 41, "释放把库存+1C留给槽")
	var reused: int = ShipRules.acquire_at(state, ctx.data, 0, 1)
	assert_true(reused >= 0)
	assert_eq(inventory_at(state, 1).crew_health, 41, "再复用同槽沿用释放时的旧值")


## ACC-M07-SHIPS-C25
func test_swap_moves_residue_with_the_whole_record() -> void:
	var ctx: FlowContext = context()
	var state: GameState = ctx.state
	state.inventory_slot_health[0] = 11
	state.inventory_slot_health[3] = 33
	inventory_at(state, 0).crew_health = 90
	assert_true(ShipSlotRules.swap(state, 0, 3))
	assert_eq(inventory_at(state, 3).crew_health, 90, "活动船库存移到3号槽")
	assert_null(inventory_at(state, 0))
	assert_eq(state.inventory_slot_health[0], 33, "3号空槽的残留值随记录换到0号")
	var uid: int = ShipRules.acquire_at(state, ctx.data, 0, 0)
	assert_true(uid >= 0)
	assert_eq(inventory_at(state, 0).crew_health, 33)


## ACC-M07-SHIPS-C25
func test_missing_table_falls_back_to_zero_with_diagnostic() -> void:
	var ctx: FlowContext = context()
	ctx.state.inventory_slot_health.clear()
	Diagnostics.clear()
	var uid: int = ShipRules.acquire_at(ctx.state, ctx.data, 0, 2)
	assert_true(uid >= 0)
	assert_eq(inventory_at(ctx.state, 2).crew_health, 0)
	var code: StringName = Diagnostics.history()[-1].code
	assert_eq(code, &"fleet.inventory_slot_health_missing")


## ACC-X-SAVE-RECOVER-C01
func test_version_four_save_fills_table_from_pack_initial_state() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var current: GameState = GameState.from_dict(data.initial_state())
	current.inventory_slot_health[5] = 9
	var document: Dictionary = SaveData.capture(current, 101).to_dict()
	document["save_version"] = 4
	var fields: Dictionary = document["state"]
	fields.erase("inventory_slot_health")
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["slot_03"] = JSON.stringify(document).to_utf8_buffer()
	var loaded: SaveLoadResult = SaveStore.new(backend, data).load("slot_03")
	assert_eq(loaded.error, OK)
	if loaded.error != OK:
		return
	var initial: Array[int] = GameState.from_dict(data.initial_state()).inventory_slot_health
	assert_eq(loaded.state.inventory_slot_health, initial, "旧档按数据包开局表补齐")
	assert_eq(loaded.data.save_version, SaveData.SAVE_VERSION)
	var saved: Dictionary = SaveData.capture(loaded.state, 102).to_dict()
	var kept: Array = saved["state"]["inventory_slot_health"]
	assert_eq(kept.size(), initial.size(), "补齐后照常存回")


## ACC-M07-SHIPS-C25
func test_real_template_gives_pieter_gift_ship_full_health_and_crew_survives_voyage() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机原版生成数据未配置；不计为通过")
		return
	var data: GameData = GameData.load_from(directory)
	var template: Array = data.initial_state()["inventory_slot_health"]
	assert_eq(template.size(), ShipRules.ACTIVE_CAPACITY + ShipRules.RESERVE_CAPACITY)
	assert_true(template.all(func(value: int) -> bool: return value == 100), "模板各槽+1C=100")
	var scenario: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/scenarios/route_pieter.json")
	)
	var steps: Array = scenario["steps"]
	scenario["steps"] = steps.slice(0, 2)
	scenario["target_stage"] = "0.1"
	scenario.erase("expect")
	var driver: RouteDriver = RouteDriver.new(scenario)
	assert_eq(await driver.run(data, directory), 0)
	var state: GameState = driver.session.ctx.state
	var desc: FleetShip = state.player_fleet().ships[0]
	var cargo: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
	assert_eq(cargo.crew_health, 100, "SNR5剧情赠船复用0号槽，健康沿用模板值")
	# 出海三天：按原版日耗（低健康每天减员）不应把船员减光。
	state.world.current_port_id = -1
	var crew: int = desc.crew
	for day: int in 3:
		driver.session.ctx.services.fleet.daily_consumption(driver.session.ctx.rng.main, true)
	assert_eq(desc.crew, crew, "健康100不触发低健康减员")
	assert_eq(SupplyRules.end_message(state), 0)
