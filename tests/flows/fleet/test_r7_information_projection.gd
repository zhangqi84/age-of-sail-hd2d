# 需求：REQ-M07-SUMMARY   验收：ACC-M07-SUMMARY、ACC-X-RNG-BOUND
extends GutTest

const PATH: String = "res://core/flows/fleet/information_advice_projection.gd"


func _projection(method: StringName = &"goods") -> GDScript:
	assert_true(ResourceLoader.exists(PATH), "R7信息投影必须存在")
	if not ResourceLoader.exists(PATH):
		return null
	var script: GDScript = load(PATH)
	assert_true(script.has_method(method), "R7信息投影必须实现 %s" % method)
	return script if script.has_method(method) else null


## R7:M07-SUMMARY-C23：首次货位顺序及WORD累加，不能按商品ID排序或丢弃activity门。
func test_goods_keep_first_slot_order_and_word_sum() -> void:
	var script: GDScript = _projection()
	if script == null:
		return
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var inv: ShipInventory = state.inventories[0]
	inv.cargo_goods_ids.assign([4, 1, 4, -1, 2])
	inv.cargo_amounts.assign([65530, 5, 9, 100, 0])
	var rows: Array = script.call("goods", state)
	assert_eq(
		rows,
		[
			{"goods_id": 4, "quantity": 3},
			{"goods_id": 1, "quantity": 5},
			{"goods_id": 2, "quantity": 0}
		]
	)
	state.player_fleet().ships[0].activity = 2
	rows = script.call("goods", state)
	assert_eq(rows, [])
	# 数组物理顺序不是原船槽顺序；后槽先存也不能抢首次位置。
	state.player_fleet().ships[0].activity = 1
	var second: FleetShip = FleetShip.from_dict(state.player_fleet().ships[0].to_dict())
	second.slot = 3
	second.uid = 4001
	second.ship_uid = 2001
	var second_inv: ShipInventory = ShipInventory.from_dict(inv.to_dict())
	second_inv.uid = 3001
	second_inv.ship_uid = 2001
	second_inv.cargo_goods_ids.assign([1, 3, -1, -1, -1])
	second_inv.cargo_amounts.assign([1, 2, 0, 0, 0])
	state.inventories.append(second_inv)
	state.player_fleet().ships.push_front(second)
	rows = script.call("goods", state)
	assert_eq(
		rows,
		[
			{"goods_id": 4, "quantity": 3},
			{"goods_id": 1, "quantity": 6},
			{"goods_id": 2, "quantity": 0},
			{"goods_id": 3, "quantity": 2}
		]
	)


## R7:M07-SUMMARY-C24：只有visited可选，同价按港ID保先，无正值保原fallback0。
func test_best_port_requires_visited_and_strict_improvement() -> void:
	var script: GDScript = _projection(&"best_port")
	if script == null:
		return
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var events: EventBus = EventBus.new()
	var services: Services = Services.for_state(state, data, events)
	for port: PortState in state.ports:
		port.specialty_goods_id = -1
		port.trade_region_id = 0
		port.market_rates.fill(50)
	state.port_locations[8].visited = true
	state.port_locations[3].visited = true
	state.ports[1].market_rates.fill(100)
	state.port_locations.reverse()
	var best: int = script.call("best_port", state, data, services.economy, 0)
	assert_eq(best, 3)
	state.ports[8].market_rates.fill(51)
	best = script.call("best_port", state, data, services.economy, 0)
	assert_eq(best, 8)
	# 原220CC/220CF用signed WORD比较。-100基价经u16报价不应成为最佳正值。
	state.ports[8].specialty_goods_id = 0
	state.ports[8].specialty_price = 65436
	best = script.call("best_port", state, data, services.economy, 0)
	assert_eq(best, 3)
	for location: PortLocation in state.port_locations:
		location.visited = false
	best = script.call("best_port", state, data, services.economy, 0)
	assert_eq(best, 0)


## R7:M07-SUMMARY-C25：会计名册顺序与多个异常会计；主角有技能优先。
func test_advice_keeps_all_accountants_in_roster_order() -> void:
	var script: GDScript = _projection(&"speakers")
	if script == null:
		return
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.party.person_ids.fill(-1)
	state.party.person_ids[0] = 7
	state.party.person_ids[1] = 3
	state.person(7).post = Person.Post.ACCOUNTANT
	state.person(3).post = Person.Post.ACCOUNTANT
	state.person(3).skills.assign(["accounting"])
	var speakers: Array = script.call("speakers", state)
	assert_eq(speakers, [{"person_id": 7, "message_id": 850}, {"person_id": 3, "message_id": 849}])
	state.person(state.player.hero_id).skills.assign(["accounting"])
	speakers = script.call("speakers", state)
	assert_eq(speakers, [{"person_id": 0, "message_id": 848}])


## R7:M07-SUMMARY-C26：flags80清/40+20置，包含原100尾端，原顺序不能影响ID升序。
func test_discoveries_require_all_flags_and_sort_by_id() -> void:
	var script: GDScript = _projection(&"discoveries")
	if script == null:
		return
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	for site: DiscoveryState in state.discoveries:
		site.rumor = false
		site.discovered = false
	for id: int in [99, 5, 2]:
		state.discoveries[id].rumor = true
		state.discoveries[id].discovered = true
	state.discoveries[2].excluded = true
	state.discoveries[1].discovered = true
	state.discoveries.reverse()
	var ids: Array = script.call("discoveries", state, data)
	assert_eq(ids, [5, 99])


## R7:M07-SUMMARY-C27：2x2任一格门，无绘图/计数写入，行步长96且有效列90。
func test_chart_selection_uses_any_of_two_by_two_without_reveal() -> void:
	var script: GDScript = _projection(&"chart_selection_allowed")
	if script == null:
		return
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.world.charted_cells.fill(false)
	state.world.charted_cells[11 * 96 + 6] = true
	state.world.total_charted = 1
	state.world.unreported_charted = 1
	var before: Dictionary = state.world.to_dict()
	var allowed: bool = script.call("chart_selection_allowed", state.world, Vector2i(5, 10))
	assert_true(allowed)
	allowed = script.call("chart_selection_allowed", state.world, Vector2i(7, 10))
	assert_false(allowed)
	allowed = script.call("chart_selection_allowed", state.world, Vector2i(90, 10))
	assert_false(allowed)
	assert_eq(state.world.to_dict(), before)
