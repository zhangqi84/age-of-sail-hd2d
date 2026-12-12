# 验收：无（A3 设施界面只读接口第⑥批，主导 11-12 派：占卜签文、船长变更一屏、积载工作台；规则不变）
# 核对：签文句号与数值、船长与候选、积载条目与上限都与原流程同一算式，读取不改状态。
extends GutTest

var data: GameData


func before_each() -> void:
	data = GameData.load_from(SyntheticData.write_package())


## 主角船 2000 加 extra 条活动船，船长依次是人物 1、2。
func port_state(extra: int) -> GameState:
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = 0
	state.party.person_ids.fill(-1)
	state.party.wages_tens.fill(0)
	ShipRules.inventory(state, 2000).captain_id = state.player.hero_id
	for index: int in extra:
		var uid: int = ShipRules.acquire(state, data, 0)
		ShipRules.descriptor(state, uid).activity = 1
		var person: Person = state.person(index + 1)
		person.post = Person.Post.CAPTAIN
		state.party.person_ids[index] = person.id
		ShipRules.inventory(state, uid).captain_id = person.id
	return state


func context(state: GameState) -> FlowContext:
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)


func test_fortune_readings_match_flow_formulas() -> void:
	var ctx: FlowContext = context(port_state(0))
	var hero: Person = ctx.services.economy.hero()
	hero.nav_level = 255
	hero.nav_exp = 9721
	hero.battle_level = 0
	hero.battle_exp = 1
	hero.nation_id = 0
	hero.luck = 60
	var fame: HeroFame = BattleWorldCommit.fame(ctx.state)
	fame.rank = 9
	fame.trade = 40000
	fame.piracy = 0
	fame.adventure = 0
	var mate: Person = ctx.state.person(1)
	mate.luck = 99
	mate.loyalty = 30
	var before: Dictionary = ctx.state.to_dict()
	var career: Dictionary = FortuneReading.career(ctx.state, hero)
	assert_eq([_int(career, "nav_gap"), _int(career, "battle_gap")], [65535, 65535], "低 16 位差")
	assert_eq([_int(career, "fame_message"), _int(career, "fame_gap")], [547, 14400])
	fame.trade = 54400
	assert_eq(_int(FortuneReading.career(ctx.state, hero), "fame_message"), 754, "已达")
	hero.nation_id = 6
	assert_eq(_int(FortuneReading.career(ctx.state, hero), "fame_message"), -1, "海盗不念名声")
	hero.nation_id = 0
	fame.trade = 40000
	assert_eq(_int(FortuneReading.life(hero), "message"), 304, "302 + 60/25")
	var mates: Dictionary = FortuneReading.mates(mate)
	assert_eq([_int(mates, "luck_message"), _int(mates, "loyalty_message")], [81, 794])
	assert_eq(_int(mates, "person_id"), 1)
	assert_eq(ctx.state.to_dict(), before, "只读")


func test_fortune_love_picks_first_eligible() -> void:
	var ctx: FlowContext = context(port_state(0))
	for npc: PubNpc in ctx.state.pub_npcs:
		npc.eligible = false
	assert_eq(_int(FortuneReading.love(ctx.state, 0), "message"), 329, "没有人")
	var target: PubNpc = ctx.state.pub_npcs[0]
	target.port_id = 0
	target.eligible = true
	target.excluded = false
	for favor: int in [85, 80, 79, 50, 49]:
		target.favor = favor
		var reading: Dictionary = FortuneReading.love(ctx.state, 0)
		var expected: int = 326 if favor >= 80 else (327 if favor >= 50 else 328)
		assert_eq(_int(reading, "message"), expected, "好感 %d" % favor)
		assert_eq(_int(reading, "npc_id"), target.id)
	target.excluded = true
	assert_eq(_int(FortuneReading.love(ctx.state, 0), "npc_id"), -1, "排除的不算")


func test_captain_board_lists_ships_and_candidates() -> void:
	var state: GameState = port_state(2)
	var ctx: FlowContext = context(state)
	var board: Dictionary = PostAssignFlow.captain_board(state, ctx.services.fleet)
	var ships: Array = board["ships"]
	var active: Array[FleetShip] = SupplyRules.active(state)
	assert_eq(ships.size(), active.size(), "活动船")
	var captains: Array[int] = []
	for row: Dictionary in ships:
		captains.append(_int(row, "captain_id"))
	assert_eq(captains, [state.player.hero_id, 1, 2] as Array[int])
	var candidates: Array = board["candidates"]
	var ids: Array[int] = []
	for row: Dictionary in candidates:
		ids.append(_int(row, "person_id"))
	assert_eq(ids, [state.player.hero_id, 1, 2] as Array[int], "与船长名单同序，主角在前")
	var second: Dictionary = candidates[1]
	assert_eq(_int(second, "post"), Person.Post.CAPTAIN)
	assert_eq(_int(second, "ship_uid"), active[1].ship_uid)
	assert_true(_b(board, "hero_commands"))
	ShipRules.inventory(state, 2000).captain_id = 1
	var after: Dictionary = PostAssignFlow.captain_board(state, ctx.services.fleet)
	assert_false(_b(after, "hero_commands"), "主角没指挥船时退出会被拦")
	var after_rows: Array = after["candidates"]
	var hero_row: Dictionary = after_rows[0]
	assert_eq(_int(hero_row, "ship_uid"), -1)


func test_cargo_board_matches_quantity_limits() -> void:
	var state: GameState = port_state(1)
	var ctx: FlowContext = context(state)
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
	var pool: ShipCargoPool = ShipCargoPool.new()
	pool.items.append(ShipCargoAmount.new(&"goods", 5, 10))
	var before: Dictionary = state.to_dict()
	var board: Dictionary = ShipCargoAllocateFlow.board(ctx, pool)
	var pending: Array = board["pool"]
	assert_eq(pending.size(), 1)
	var ships: Array = board["ships"]
	assert_eq(ships.size(), 2)
	var first: Dictionary = ships[0]
	assert_eq(_int(first, "uid"), 2000)
	assert_eq(_int(first, "capacity"), 500)
	assert_eq(_int(first, "used"), 123 + 30, "淡水按份")
	var rows: Array = first["rows"]
	var kinds: Array[StringName] = []
	for row: Dictionary in rows:
		var kind: StringName = row["kind"]
		kinds.append(kind)
	assert_eq(
		kinds,
		[&"water", &"food", &"materials", &"ammunition", &"goods", &"goods"] as Array[StringName],
		"船上的在前，暂存区独有的接后"
	)
	var aboard: ShipCargoPool = ShipCargoPool.read_inventory(flagship, true)
	for row: Dictionary in rows:
		var kind: StringName = row["kind"]
		var item: ShipCargoAmount = ShipCargoAmount.new(kind, _int(row, "goods_id"), 0)
		assert_eq(_int(row, "limit"), pool.limit(aboard, item, 500), "%s 上限同数量框" % kind)
	var extra: Dictionary = rows[5]
	assert_eq([_int(extra, "goods_id"), _int(extra, "amount"), _int(extra, "limit")], [5, 0, 10])
	assert_eq(state.to_dict(), before, "只读")


func _int(row: Dictionary, key: String) -> int:
	var value: int = row[key]
	return value


func _b(row: Dictionary, key: String) -> bool:
	var value: bool = row[key]
	return value
