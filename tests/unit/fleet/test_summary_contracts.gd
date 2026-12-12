# 需求：REQ-M07-SUMMARY   验收：ACC-M07-SUMMARY
# 期望按 MOD07:C:DOS-EN:RULE:fleet-summary 与 docs/validation/m5-a-research.md 中文锚点手算。
extends GutTest


func summary_data() -> GameData:
	# 与 test_fleet_summary.gd 同一合成风表/炮重夹具；不含原版数值。
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var wind: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/navigation/wind.json")
	)
	assert_true(data._load_navigation(wind))
	var definition: Dictionary = data.rows_for_test(&"ship_types")[0]
	definition.merge({"min_crew": 10, "capacity": 100, "wind_matrix_column": 0}, true)
	var guns: Array[Dictionary] = []
	for index: int in 8:
		guns.append({"id": index, "cargo_weight": 0})
	data._facilities["guns"] = guns
	return data


## ACC-M07-SUMMARY-C04
func test_summary_defaults_without_fleet_or_active_ship_and_invalid_reference() -> void:
	var data: GameData = summary_data()
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.player_fleet().ships[0].activity = 0
	var empty: FleetSummary = SummaryRules.evaluate(state, data)
	assert_true(empty.valid)
	assert_eq(
		[empty.battles, empty.crew, empty.cannons, empty.durability, empty.health], [0, 0, 0, 0, 0]
	)
	assert_eq([empty.bottleneck_ship_uid, empty.panel_speed], [-1, -1])
	state.player_fleet().ships[0].activity = 1
	state.player_fleet().ships[0].crew = 0
	var crewless: FleetSummary = SummaryRules.evaluate(state, data)
	assert_eq(crewless.health, 0, "零船员分母改1，显示健康0")
	# 活动船炮型越表或船长缺失：整体invalid并诊断，不返回半成品。
	Diagnostics.clear()
	state.player_fleet().ships[0].cannon_type = 8
	var invalid: FleetSummary = SummaryRules.evaluate(state, data)
	assert_false(invalid.valid)
	state.player_fleet().ships[0].cannon_type = 1
	state.inventories[0].captain_id = -1
	assert_false(SummaryRules.evaluate(state, data).valid)
	var codes: Array = Diagnostics.history().map(func(d: Dictionary) -> StringName: return d.code)
	assert_eq(codes.count(&"fleet.summary_reference_invalid"), 2)
	# 无玩家舰队：默认值。
	var orphan: GameState = GameState.from_dict(SyntheticData.state_dict())
	orphan.person(orphan.player.hero_id).fleet_link = Person.FleetLink.NONE
	orphan.fleets.clear()
	var none: FleetSummary = SummaryRules.evaluate(orphan, data)
	assert_true(none.valid)
	assert_eq(none.bottleneck_ship_uid, -1)


## ACC-M07-SUMMARY-C11
func test_own_fleet_panel_six_fields_without_health_and_empty_fleet_message() -> void:
	var data: GameData = summary_data()
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var desc: FleetShip = state.player_fleet().ships[0]
	desc.crew = 120
	desc.cannons = 20
	desc.cannon_type = 1
	desc.durability = 70
	desc.rudder = 60
	desc.sails = 65
	var inventory: ShipInventory = state.inventories[0]
	inventory.sailing_crew_percent = 50
	inventory.secondary_crew_percent = 25
	inventory.crew_health = 80
	var service: FleetService = FleetService.new(state, data, EventBus.new())
	var before: Dictionary = state.to_dict()
	var info: Dictionary = service.get_fleet_info(state.player_fleet().uid)
	var id: StringName = &"fleet.information.fleet"
	var card: InfoPanelSpec = service.build_information_panel(id, info)
	var ship: Ship = state.ship(desc.ship_uid)
	assert_eq(card.person, state.person(state.player_fleet().admiral_id))
	assert_eq(card.picture, StringName("original:ship_type:%d:card" % ship.type_id))
	var keys: Array[StringName] = []
	for field: Dictionary in info["fields"]:
		var key: StringName = field["key"]
		keys.append(key)
	assert_eq(
		keys,
		[
			&"admiral",
			&"navigation",
			&"battle",
			&"tacking_crew",
			&"power_guns",
			&"durability_battles"
		]
	)
	var last: Dictionary = info["fields"][5]
	var ref: TextRef = last["value"]
	# 中文22648..226A8：a=min(300,30)=30，炮项 min(20,30)*(2*RANGES[1]+STRENGTHS[1])/10。
	var factor: int = 2 * CombatCoefficients.RANGES[1] + CombatCoefficients.STRENGTHS[1]
	assert_eq(ref.args, [70, 140 + 30 + IntOps.div_trunc(20 * factor, 10)])
	assert_eq(state.to_dict(), before)
	# 无活动船：只显示“一艘船也沒有”。
	desc.activity = 2
	info = service.get_fleet_info(state.player_fleet().uid)
	card = service.build_information_panel(id, info)
	assert_eq(card.person, state.person(state.player_fleet().admiral_id))
	assert_true(card.picture.is_empty())
	var fields: Array = info["fields"]
	assert_eq(fields.size(), 1)
	var only: Dictionary = fields[0]
	var empty: TextRef = only["value"]
	assert_eq(empty.id, InformationText.message(0x396).id)
	# 无效身份：各面板返回invalid，不构造面板。
	var ship_info: Dictionary = service.get_ship_info(987654)
	var person_info: Dictionary = service.get_person_info(987654)
	var ship_valid: bool = ship_info.get("valid", true)
	var person_valid: bool = person_info.get("valid", true)
	assert_false(ship_valid)
	assert_false(person_valid)
	assert_null(service.build_information_panel(&"fleet.information.ship", ship_info))


## ACC-M07-SUMMARY-C08
func test_extension_item_equips_through_same_three_groups_by_stable_id() -> void:
	var data: GameData = GameData.load_from(PackFixture.write_package(), ["ext_demo"])
	assert_not_null(data)
	if data == null:
		return
	var state: GameState = GameState.from_dict(data.initial_state())
	var service: FleetService = FleetService.new(state, data, EventBus.new())
	var original: int = 0
	assert_eq(data.item(original).category, data.item(1000).category, "同属武器组")
	state.party.item_ids.assign([original, 1000])
	ItemUseRules.item_state(state, original).equipped = true
	assert_true(service.equip_item(1000))
	assert_true(ItemUseRules.item_state(state, 1000).equipped)
	assert_false(ItemUseRules.item_state(state, original).equipped, "同组互斥")
	assert_true(service.equip_item(1000))
	assert_false(ItemUseRules.item_state(state, 1000).equipped, "已装备再选即取下")
	state.party.item_ids.assign([original])
	assert_false(service.equip_item(1000), "不在随身槽的物品拒绝")


## ACC-M07-SUMMARY-C15
func test_equipment_and_panels_survive_store_roundtrip_without_new_save_entry() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var service: FleetService = FleetService.new(state, data, EventBus.new())
	# 随身槽固定20格，空格-1。
	state.party.item_ids.fill(-1)
	state.party.item_ids[0] = 0
	assert_true(service.equip_item(0))
	var person_before: Dictionary = service.get_person_info(0)
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), data)
	assert_eq(store.save("slot_01", SaveData.capture(state, 0)), OK)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	if loaded.error != OK:
		return
	var reloaded: FleetService = FleetService.new(loaded.state, data, EventBus.new())
	assert_true(ItemUseRules.item_state(loaded.state, 0).equipped)
	var person_after: Dictionary = reloaded.get_person_info(0)
	var after_fields: Array = person_after["fields"]
	var before_fields: Array = person_before["fields"]
	assert_eq(_plain(after_fields), _plain(before_fields))
	# 继续：读档后再选同物品即取下，与未存档路径一致。
	assert_true(reloaded.equip_item(0))
	assert_false(ItemUseRules.item_state(loaded.state, 0).equipped)
	# MENU26十项均为信息入口，没有存档项。
	assert_eq(InfoMenuFlow.OFFSETS.size(), 10)


## ACC-M07-SUMMARY-C12
func test_chinese_watch_all_ticks_use_24_hour_and_twenty_minute_steps() -> void:
	# 中文2E898：tick/3→B16B“%d時”；余数非0再以余数*2→B170“%d0分”；无AM/PM。
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var ctx: FlowContext = FlowContext.new(
		state, null, ScriptedInteraction.new([], fail_test), EventBus.new(), Services.new()
	)
	for tick: int in 72:
		var clock: Vector2i = ItemUseRules.watch_time(tick)
		assert_eq(clock, Vector2i(tick / 3, (tick % 3) * 20), str(tick))
		state.calendar.tick = tick
		var text: TextRef = ItemUseFlow._aid_text(ctx, &"watch", null)
		var hours: TextRef = ItemUseRules.main_text(0x484bb, [tick / 3])
		if tick % 3 == 0:
			assert_eq([text.id, text.args], [hours.id, hours.args], str(tick))
		else:
			var minutes: TextRef = ItemUseRules.main_text(0x484c0, [(tick % 3) * 2])
			var expected: TextRef = ItemUseRules.concat(hours, minutes)
			assert_eq(_plain(text), _plain(expected), str(tick))
	assert_eq(ItemUseRules.watch_time(39), Vector2i(13, 0), "24小时制，不转PM")


func _plain(value: Variant) -> Array:
	# TextRef按身份比较不可用；逐层展开为id与参数，字典按键序展开。
	if value is TextRef:
		var ref: TextRef = value
		return ["ref", String(ref.id), _plain(ref.args)]
	if value is Array:
		var source: Array = value
		var items: Array = []
		for item: Variant in source:
			items.append(_plain(item))
		return items
	if value is Dictionary:
		var source: Dictionary = value
		var pairs: Array = []
		for key: Variant in source:
			pairs.append([str(key), _plain(source[key])])
		return pairs
	return [value]
