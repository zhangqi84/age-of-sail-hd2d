# gdlint: disable=max-public-methods
# 需求：REQ-M08-NPC   验收：ACC-M08-NPC
# M3 收尾：按 MOD08:DOS-EN:NPC:RULE:* 合同补齐任务、限流、到港、反应、接触、自动战与存读档用例。
# 期望值均由合同文字或研究文档手算，不读取被测实现的中间结果。
extends GutTest

# npc-context-mode9.md 国家策略选择表（策略+03 → 原u16），用于手算 capital-sortie 期望。
const SELECTOR_WORDS: Array[int] = [0x198, 0x198, 0x298, 0x166, 0x156, 0x156, 0x156, 0x696, 0x646]
# 同表逐列：末位1..4、末位0/5/6、末位7..9。
const SELECTOR_MODES: Array = [
	[1, 9, 8],
	[1, 9, 8],
	[2, 9, 8],
	[1, 6, 6],
	[1, 5, 6],
	[1, 5, 6],
	[1, 5, 6],
	[6, 9, 6],
	[6, 4, 6]
]


func context(tick: int = 0) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var tiles: PackedByteArray = []
	tiles.resize(2160 * 1080)
	data._world_map = WorldMapDef.new(2160, 1080, tiles)
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = -1
	state.calendar.tick = tick
	state.player_fleet().world_x = 30
	state.player_fleet().world_y = 30
	for fleet: Fleet in state.fleets:
		fleet.status_condition_0 = fleet == state.player_fleet()
	for index: int in 4:
		data.rows_for_test(&"ports")[index]["world_x"] = 100 * (index + 1)
		data.rows_for_test(&"ports")[index]["world_y"] = 10 * (index + 1)
	var hero: Person = state.person(state.player.hero_id)
	hero.fleet_interaction_eligible = true
	var events: EventBus = EventBus.new()
	var services: Services = Services.for_state(state, data, events)
	services.combat = null
	return FlowContext.new(state, data, ScriptedInteraction.new([], fail_test), events, services)


## 按原槽号建立NPC舰队，并把提督人物关联到该舰队（目标解析经人物所属）。
func npc(ctx: FlowContext, slot: int, person_id: int, docked: bool = false) -> Fleet:
	var fleet: Fleet = Fleet.from_dict(ctx.state.player_fleet().to_dict())
	fleet.uid = ctx.state.alloc_uid()
	fleet.slot = slot
	fleet.admiral_id = person_id
	fleet.status_condition_0 = true
	fleet.status_condition_4 = docked
	fleet.status_condition_5 = false
	fleet.status_condition_6 = false
	fleet.objective = 0
	fleet.objective_argument = 0
	fleet.home_port_id = 1
	fleet.port_wait_days = 0
	fleet.target_x = 777
	fleet.target_y = 555
	fleet.world_x = 1000
	fleet.world_y = 500
	fleet.goods_id = -1
	fleet.goods_amount = 0
	fleet.route_filled = [false, false, false, false]
	fleet.route_nodes = [0, 0, 0, 0]
	for ship: FleetShip in fleet.ships:
		ship.uid = ctx.state.alloc_uid()
	SyntheticData.npc_ships(ctx.state, fleet)
	ctx.state.fleets.append(fleet)
	var person: Person = ctx.state.person(person_id)
	person.fleet_link = Person.FleetLink.FLEET
	person.raw_fleet_index = slot
	person.fleet_uid = fleet.uid
	person.fleet_interaction_eligible = true
	person.portrait_selector = 0
	return fleet


func country(ctx: FlowContext, identifier: int) -> NationState:
	return BattleWorldCommit.nation(ctx.state, identifier)


## ACC-M08-NPC-C01
func test_assignment_port_modes_home_merchant_and_three_seven_keep_course() -> void:
	# 合同 assignment：0/9→home(+26)；1/2→国家+04；3/7保留selector参数与航路；均不取随机。
	var expected: Dictionary = {0: 1, 9: 1, 1: 3, 2: 3}
	for mode: int in [0, 9, 1, 2, 3, 7]:
		var ctx: FlowContext = context()
		var fleet: Fleet = npc(ctx, 11, 20, true)
		fleet.objective_argument = 2
		country(ctx, 1).merchant_port_id = 3
		var rng: TestSequenceRng = TestSequenceRng.new([])
		assert_true(NpcMissionRules.assign(ctx.state, ctx.data, fleet, mode, rng))
		assert_eq(fleet.objective, mode)
		assert_eq(rng.bounds.size(), 0)
		if mode in [3, 7]:
			assert_eq([fleet.objective_argument, fleet.target_x, fleet.target_y], [2, 777, 555])
			assert_true(fleet.status_condition_4, "保留航路不调用set_destination")
			continue
		var port: int = expected[mode]
		assert_eq(fleet.objective_argument, port)
		assert_eq([fleet.target_x, fleet.target_y], [100 * (port + 1), 10 * (port + 1)])
		assert_false(fleet.status_condition_4)


## ACC-M08-NPC-C02
func test_assignment_fleet_arguments_follow_strategy_rank_and_target_nation_seven() -> void:
	# [模式, 策略, 目标国, 爵位, 随机值, 期望目标槽(-1=主角), 期望随机界]；目标国7取主角国3。
	var rows: Array = [
		[4, 0, 2, 0, [], -1, []],
		[5, 3, 2, 0, [], -1, []],
		[6, 7, 2, 0, [], -1, []],
		[8, 0, 2, 0, [2], 13, [4]],
		[5, 4, 2, 3, [0], 20, [5]],
		[5, 4, 2, 2, [3], 24, [4]],
		[6, 8, 7, 0, [0], 31, [4]],
		[5, 5, 2, 0, [1], 26, [2]],
		[6, 6, 2, 0, [8], 69, [9]],
	]
	for row: Array in rows:
		var ctx: FlowContext = context()
		var fleet: Fleet = npc(ctx, 17, 20, true)
		fleet.objective_argument = 4
		var nation: NationState = country(ctx, 1)
		nation.strategy_mode = row[1]
		nation.target_nation = row[2]
		ctx.state.hero_fame[0].rank = row[3]
		ctx.state.person(ctx.state.player.hero_id).nation_id = 3
		var expected_sailor: int = ctx.state.player.hero_id
		var target_slot: int = row[5]
		if target_slot >= 0:
			npc(ctx, target_slot, 40, true)
			expected_sailor = 40
		var sequence: Array[int] = []
		var raw_sequence: Array = row[4]
		sequence.assign(raw_sequence)
		var rng: TestSequenceRng = TestSequenceRng.new(sequence)
		var mode: int = row[0]
		assert_true(NpcMissionRules.assign(ctx.state, ctx.data, fleet, mode, rng), str(row))
		assert_eq([fleet.objective, fleet.objective_argument], [mode, expected_sailor], str(row))
		var bounds: Array[int] = []
		var raw_bounds: Array = row[6]
		bounds.assign(raw_bounds)
		assert_eq(rng.bounds, bounds, str(row))


## ACC-M08-NPC-C03
func test_capital_sortie_selector_nibbles_for_nine_strategies_and_non_capital_zero() -> void:
	var ctx: FlowContext = context()
	var graph: NpcGraph = NpcGraph.new()
	graph.selectors.assign(SELECTOR_WORDS)
	ctx.data._npc_graph = graph
	var nation: NationState = country(ctx, 1)
	nation.capital_port_id = 2
	var columns: Dictionary = {11: 0, 14: 0, 10: 1, 15: 1, 16: 1, 17: 2, 19: 2}
	for strategy: int in 9:
		nation.strategy_mode = strategy
		for slot: int in columns:
			var fleet: Fleet = Fleet.new()
			fleet.slot = slot
			fleet.objective_argument = 2
			var column: int = columns[slot]
			var expected: int = SELECTOR_MODES[strategy][column]
			assert_eq(NpcMissionRules.select_mode(ctx.state, ctx.data, fleet), expected)
			fleet.objective_argument = 3
			assert_eq(NpcMissionRules.select_mode(ctx.state, ctx.data, fleet), 0, "非首都返回0")
	nation.strategy_mode = 9
	var outside: Fleet = Fleet.new()
	outside.slot = 11
	outside.objective_argument = 2
	assert_eq(NpcMissionRules.select_mode(ctx.state, ctx.data, outside), 0)


## ACC-M08-NPC-C03
func test_loaded_chinese_selector_words_match_research_table() -> void:
	var root: String = OS.get_environment("NEWKOUKAI2_DATA")
	if root.is_empty():
		pending("需本机生成数据，不提交原件图表")
		return
	var data: GameData = GameData.load_from(root)
	var graph: NpcGraph = data.npc_graph()
	assert_not_null(graph)
	if graph != null:
		assert_eq(graph.selectors, SELECTOR_WORDS)


## ACC-M08-NPC-C04
func test_class_guard_limits_counts_and_story_or_pirate_bypass() -> void:
	var ctx: FlowContext = context()
	var caller: Fleet = npc(ctx, 13, 20, true)
	var first: Fleet = npc(ctx, 11, 21)
	var second: Fleet = npc(ctx, 12, 22, true)
	npc(ctx, 21, 23)  # 他国同位置不计。
	assert_true(NpcMissionRules.class_allowed(ctx.state, caller), "停港调用者+1艘在海=1<2")
	second.status_condition_4 = false
	assert_false(NpcMissionRules.class_allowed(ctx.state, caller), "2艘在海拒绝")
	second.status_condition_0 = false
	assert_false(NpcMissionRules.class_allowed(ctx.state, caller), "已败未停港仍占名额")
	second.status_condition_4 = true
	first.status_condition_4 = true
	caller.status_condition_4 = false
	assert_true(NpcMissionRules.class_allowed(ctx.state, caller), "在海调用者计自己=1")
	caller.status_condition_6 = true
	first.status_condition_4 = false
	second.status_condition_4 = false
	assert_true(NpcMissionRules.class_allowed(ctx.state, caller), "故事40绕过")
	for slot: int in [15, 17]:
		var guard: Fleet = npc(ctx, slot, 30 + slot, true)
		var mate: Fleet = npc(ctx, slot + 1, 50 + slot, true)
		assert_true(NpcMissionRules.class_allowed(ctx.state, guard))
		mate.status_condition_4 = false
		assert_false(NpcMissionRules.class_allowed(ctx.state, guard), "5..6与7..9各限1")
	var pirate: Fleet = npc(ctx, 61, 61)
	npc(ctx, 62, 62)
	npc(ctx, 63, 63)
	assert_true(NpcMissionRules.class_allowed(ctx.state, pirate), "海盗不受国家位置限流")


## ACC-M08-NPC-C04
func test_class_guard_failure_writes_home_delay_five_and_keeps_course() -> void:
	var ctx: FlowContext = context()
	var caller: Fleet = npc(ctx, 15, 20)
	npc(ctx, 16, 21)
	caller.objective = 9
	caller.objective_argument = 2
	caller.port_wait_days = 0
	# 港口helper：mode0豁免限流。
	assert_true(NpcMissionRules.port_assignment(ctx.state, ctx.data, caller, 0, 3))
	assert_eq([caller.objective, caller.objective_argument, caller.target_x], [0, 3, 400])
	# 港口helper非0与舰队helper：失败写0/home/5并保留当前航路。
	caller.status_condition_4 = false
	assert_false(NpcMissionRules.port_assignment(ctx.state, ctx.data, caller, 1, 2))
	assert_eq([caller.objective, caller.objective_argument, caller.port_wait_days], [0, 1, 5])
	assert_eq([caller.target_x, caller.target_y], [400, 40])
	caller.port_wait_days = 0
	caller.objective = 8
	assert_false(NpcMissionRules.fleet_assignment(ctx.state, caller, 5, 21))
	assert_eq([caller.objective, caller.objective_argument, caller.port_wait_days], [0, 1, 5])
	assert_eq([caller.target_x, caller.target_y], [400, 40])
	# 舰队helper不豁免模式0之外的限流，且限流先于目标有效性检查。
	caller.objective = 8
	assert_false(NpcMissionRules.fleet_assignment(ctx.state, caller, 5, 999))
	assert_eq(caller.objective, 0)


## ACC-M08-NPC-C05
func test_arrival_upper_bound_r8_seven_and_mode_specific_wait_and_dock_bits() -> void:
	# R8+8：R=7 → 15；0/1/2同次减到14；9裸RET保持15；3清停港位不进处理也不写分派组。
	for mode: int in [0, 1, 2, 9, 3]:
		var ctx: FlowContext = context()
		var fleet: Fleet = npc(ctx, 23, 20)
		fleet.objective = mode
		fleet.objective_argument = 2
		var world: WorldService = ctx.services.world
		world.last_dispatch_nation = -1
		var rng: TestSequenceRng = TestSequenceRng.new([7])
		NpcPortFlow.arrival(world, fleet, rng)
		assert_eq([fleet.world_x, fleet.world_y], [300, 30])
		assert_eq(fleet.port_wait_days, 14 if mode in [0, 1, 2] else 15)
		assert_eq(fleet.status_condition_4, mode != 3)
		assert_true(fleet.status_condition_5)
		assert_eq(world.last_dispatch_nation, -1 if mode == 3 else 2)
		assert_eq(rng.bounds, [8])


## ACC-M08-NPC-C06
func test_offscreen_docked_wait_decrements_at_tick_zero_and_again_in_daily_slot() -> void:
	# REQ behavior“抵港等待可同日多消费”：tick0近循环停港处理先于区域门，远处日槽再处理一次。
	var ctx: FlowContext = context(0)
	var fleet: Fleet = npc(ctx, 1, 20, true)
	fleet.world_x = 1000
	fleet.port_wait_days = 5
	var world: WorldService = ctx.services.world
	await world.run_sea_step(ctx)
	assert_eq(fleet.port_wait_days, 4)
	await NpcFlow.daily(ctx, world, fleet)
	assert_eq(fleet.port_wait_days, 3)
	assert_true(fleet.status_condition_4)


## ACC-M08-NPC-C07
func test_turnaround_repairs_all_slots_floors_rates_and_truncates_negative_profit() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = npc(ctx, 11, 20, true)
	fleet.objective_argument = 0
	fleet.goods_id = 10
	fleet.goods_amount = 999
	fleet.item_ids = [-1, -1, -1, -1]
	var ship: FleetShip = fleet.ships[0]
	ship.durability = 3
	ship.max_durability = 20
	var extra: FleetShip = FleetShip.from_dict(ship.to_dict())
	extra.uid = ctx.state.alloc_uid()
	extra.slot = 9
	extra.activity = 0
	extra.durability = 0
	extra.max_durability = 7
	fleet.ships.append(extra)
	ctx.state.port(0).market_rates = [1, 0, 50, 50, 50, 50, 50, 50, 50, 50]
	country(ctx, 1).guild_profit = -25
	var sequence: Array[int] = [2, 2, 1, 0, 0, 0, 0, 0, 0, 0, 1, 2]
	var rng: TestSequenceRng = TestSequenceRng.new(sequence)
	assert_true(NpcBusiness.turnaround(ctx.services.world as WorldService, fleet, rng))
	# 合成货物类别0：槽0额外-2；下限0，与货量无关。
	assert_eq(ctx.state.port(0).market_rates, [0, 0, 49, 50, 50, 50, 50, 50, 50, 50])
	assert_eq([ship.durability, extra.durability], [20, 7], "10槽均复制上限，不看参与位")
	assert_eq(fleet.item_ids, [-1, -1, -1, -1])
	# trunc(-25/10)=-2（不是floor的-3），+1+R3(2)=1。
	assert_eq([fleet.money_hundreds, fleet.goods_id, fleet.goods_amount], [1, -1, 0])
	var bounds: Array[int] = [3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 2, 3]
	assert_eq(rng.bounds, bounds)


## ACC-M08-NPC-C07
func test_turnaround_without_goods_skips_rates_and_item_gate_stops_at_first_nonzero() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = npc(ctx, 11, 20, true)
	fleet.objective_argument = 0
	fleet.goods_id = -1
	fleet.item_ids = [-1, 51, -1, -1]
	country(ctx, 1).guild_profit = 32767
	var rng: TestSequenceRng = TestSequenceRng.new([0, 5, 0, 3, 0])
	assert_true(NpcBusiness.turnaround(ctx.services.world as WorldService, fleet, rng))
	assert_eq(ctx.state.port(0).market_rates, [50, 50, 50, 50, 50, 50, 50, 50, 50, 50])
	var item_55: int = ctx.data.id_of(&"original:item:55")
	assert_eq(fleet.item_ids, [item_55, 51, -1, -1])
	assert_eq(fleet.money_hundreds, 3277)
	assert_eq(rng.bounds, [2, 20, 4, 6, 3])


## ACC-M08-NPC-C07
func test_turnaround_then_selector_then_argument_random_order() -> void:
	# turnaround尾部先写现金，再选择objective，最后才取argument随机。
	var ctx: FlowContext = context()
	var graph: NpcGraph = NpcGraph.new()
	graph.selectors.assign(SELECTOR_WORDS)
	ctx.data._npc_graph = graph
	var fleet: Fleet = npc(ctx, 17, 20, true)
	fleet.objective = 0
	fleet.objective_argument = 0
	fleet.port_wait_days = 1
	var nation: NationState = country(ctx, 1)
	nation.capital_port_id = 0
	nation.strategy_mode = 0
	npc(ctx, 12, 40, true)
	var rng: TestSequenceRng = TestSequenceRng.new([1, 0, 1])
	NpcPortFlow.process(ctx.services.world as WorldService, fleet, rng)
	# 策略0、末位7 → mode8：本国*10+1+R4(1)=12。
	assert_eq([fleet.objective, fleet.objective_argument], [8, 40])
	assert_eq(rng.bounds, [2, 3, 4])
	assert_eq(fleet.money_hundreds, 1)


## ACC-M08-NPC-C12
func test_reaction_only_pirates_above_sixty_or_positions_five_to_nine_and_story_skips() -> void:
	for slot: int in [11, 14, 60, 15, 19, 61, 69]:
		for story: bool in [false, true]:
			var ctx: FlowContext = context()
			var fleet: Fleet = npc(ctx, slot, 20)
			fleet.status_condition_6 = story
			fleet.objective = 5
			fleet.objective_argument = 40
			npc(ctx, 3, 40)
			var rng: TestSequenceRng = TestSequenceRng.new([1])
			var area: Rect2i = NpcRules.window(Vector2i(30, 30))
			NpcReactionRules.reaction(ctx.state, ctx.data, fleet, area, rng)
			var reacts: bool = not story and (slot > 60 or slot % 10 >= 5)
			assert_eq(rng.bounds.size(), 1 if reacts else 0, "slot=%d story=%s" % [slot, story])


## ACC-M08-NPC-C11
func test_daily_give_up_bounds_by_position_and_personality_twenty() -> void:
	# 末位≤6：R15/R30；≥7：R30/R60；结果0回港，非0保持；mode7不进入放弃。
	var rows: Array = [[15, false, 15], [15, true, 30], [17, false, 30], [17, true, 60]]
	rows.append_array([[61, false, 15], [69, true, 60]])
	for row: Array in rows:
		for value: int in [0, 1]:
			var ctx: FlowContext = context()
			var slot: int = row[0]
			var fleet: Fleet = npc(ctx, slot, 20)
			ctx.state.person(20).pursuit_roll_variant = row[1]
			fleet.objective = 6
			fleet.objective_argument = 40
			npc(ctx, 3, 40)
			var rng: TestSequenceRng = TestSequenceRng.new([value])
			NpcReactionRules.reaction(ctx.state, ctx.data, fleet, Rect2i(), rng)
			var bound: int = row[2]
			assert_eq(rng.bounds, [bound] as Array[int], str(row))
			assert_eq(fleet.objective, 0 if value == 0 else 6, str(row))
	var ctx7: FlowContext = context()
	var keep: Fleet = npc(ctx7, 17, 20)
	keep.objective = 7
	keep.objective_argument = 40
	npc(ctx7, 3, 40)
	var none: TestSequenceRng = TestSequenceRng.new([])
	NpcReactionRules.reaction(ctx7.state, ctx7.data, keep, Rect2i(), none)
	assert_eq(none.bounds.size(), 0)


## ACC-M08-NPC-C11
func test_pursuit_invalid_target_redirects_home_and_mode_ten_refreshes() -> void:
	for mode: int in [5, 6, 7, 8, 10]:
		var ctx: FlowContext = context()
		var fleet: Fleet = npc(ctx, 15, 20)
		fleet.objective = mode
		fleet.objective_argument = 40
		var target: Fleet = npc(ctx, 3, 40)
		target.world_x = 1234
		target.world_y = 321
		var area: Rect2i = NpcRules.window(Vector2i(30, 30))
		var rng: TestSequenceRng = TestSequenceRng.new([0])
		NpcReactionRules.pursuit(ctx.state, ctx.data, fleet, area, rng)
		assert_eq([fleet.target_x, fleet.target_y], [1234, 321], "远处R4==0刷新")
		assert_eq(rng.bounds, [4])
		# 目标人物失去active20：回港，不取随机。
		ctx.state.person(40).fleet_interaction_eligible = false
		rng = TestSequenceRng.new([])
		NpcReactionRules.pursuit(ctx.state, ctx.data, fleet, area, rng)
		assert_eq([fleet.objective, fleet.objective_argument], [0, 1])
		assert_eq(rng.bounds.size(), 0)


## ACC-M08-NPC-C13
func test_guard_scan_every_twelfth_tick_ascending_without_break() -> void:
	var ctx: FlowContext = context(24)
	# 海盗守卫不受国家限流，后续候选覆盖先前改派。
	var guard: Fleet = npc(ctx, 65, 20, true)
	guard.objective = 8
	guard.objective_argument = 0
	npc(ctx, 62, 30)
	npc(ctx, 63, 31)
	var first: Fleet = npc(ctx, 13, 40)
	first.objective = 5
	first.objective_argument = 30
	var other: Fleet = npc(ctx, 22, 42)
	other.objective = 6
	other.objective_argument = 1  # 指向非本组目标，跳过。
	var inactive: Fleet = npc(ctx, 23, 43)
	inactive.objective = 7
	inactive.objective_argument = 31
	inactive.status_condition_0 = false
	var last: Fleet = npc(ctx, 24, 41)
	last.objective = 7
	last.objective_argument = 31
	var rng: TestSequenceRng = TestSequenceRng.new([])
	NpcReactionRules.reaction(ctx.state, ctx.data, guard, Rect2i(), rng)
	assert_eq([guard.objective, guard.objective_argument], [5, 41], "末位5≤6→5；不break")
	assert_eq(rng.bounds.size(), 2)
	# bit80：R2==0才改派；非12倍数tick不扫描。
	guard.objective = 8
	guard.objective_argument = 0
	ctx.state.person(20).guard_roll_variant = true
	rng = TestSequenceRng.new([0, 1])
	NpcReactionRules.reaction(ctx.state, ctx.data, guard, Rect2i(), rng)
	assert_eq([guard.objective, guard.objective_argument], [5, 40])
	assert_eq(rng.bounds, [2, 2])
	guard.objective = 9
	ctx.state.calendar.tick = 25
	rng = TestSequenceRng.new([])
	NpcReactionRules.reaction(ctx.state, ctx.data, guard, Rect2i(), rng)
	assert_eq(guard.objective, 9)
	assert_eq(rng.bounds.size(), 0)


## ACC-M08-NPC-C13
func test_national_guard_second_candidate_hits_class_guard_and_resets() -> void:
	var ctx: FlowContext = context(12)
	var guard: Fleet = npc(ctx, 17, 20, true)
	guard.objective = 9
	npc(ctx, 11, 30)
	npc(ctx, 12, 31)
	var first: Fleet = npc(ctx, 23, 40)
	first.objective = 5
	first.objective_argument = 30
	var second: Fleet = npc(ctx, 34, 41)
	second.objective = 6
	second.objective_argument = 31
	NpcReactionRules.reaction(ctx.state, ctx.data, guard, Rect2i(), TestSequenceRng.new([]))
	# 第一候选改派离港后调用者在海计入7..9名额，第二候选触发限流复位。
	assert_eq([guard.objective, guard.objective_argument, guard.port_wait_days], [0, 1, 5])
	assert_false(guard.status_condition_4)


# 参考：按 Windows 地址研究的本地目标合同编写；DOS 等价性未证，ACC-M08-NPC-C14 记为 blocked。
func test_pirate_local_pick_merchants_or_player_and_rank_zero_hero_excluded() -> void:
	for rank: int in [1, 0]:
		var ctx: FlowContext = context()
		ctx.state.hero_fame[0].rank = rank
		ctx.state.player_fleet().port_wait_days = 0
		var pirate: Fleet = npc(ctx, 61, 20)
		pirate.world_x = 40
		pirate.world_y = 40
		pirate.objective = 4
		pirate.objective_argument = ctx.state.player.hero_id
		npc(ctx, 11, 30)
		npc(ctx, 15, 31)  # 末位5不入池。
		npc(ctx, 22, 32)
		npc(ctx, 64, 33)  # 0..59域外。
		var area: Rect2i = NpcRules.window(Vector2i(30, 30))
		var rng: TestSequenceRng = TestSequenceRng.new([1, 0, 1])
		NpcReactionRules.reaction(ctx.state, ctx.data, pirate, area, rng)
		# rank1：池=[玩家,11,22] → 索引1=人物30；rank0排除主角 → [11,22] → 人物32。
		assert_eq([pirate.objective, pirate.objective_argument], [5, 30 if rank == 1 else 32])
		var expected_bounds: Array[int] = [15, 2, 3 if rank == 1 else 2]
		assert_eq(rng.bounds, expected_bounds)


## ACC-M08-NPC-C17
func test_far_contact_first_weaker_same_block_any_position_writes_mode_only() -> void:
	var ctx: FlowContext = context()
	var hunter: Fleet = npc(ctx, 61, 20)
	hunter.objective = 4
	hunter.objective_argument = 77
	hunter.strength = 50
	hunter.world_x = 300
	hunter.world_y = 300
	var rows: Array = [
		[1, 10, Vector2i(330, 300), false],  # 不同24块
		[2, 10, Vector2i(301, 301), true],  # 停港
		[3, 60, Vector2i(302, 302), false],  # 不更弱
		[5, 10, Vector2i(303, 303), false],  # 首个合格：末位5也接受
		[6, 1, Vector2i(304, 304), false],
		[62, 1, Vector2i(305, 305), false],  # 0..59域外
	]
	var fleets: Dictionary[int, Fleet] = {}
	for row: Array in rows:
		var slot: int = row[0]
		var docked: bool = row[3]
		var fleet: Fleet = npc(ctx, slot, 30 + slot, docked)
		fleet.strength = row[1]
		var pos: Vector2i = row[2]
		fleet.world_x = pos.x
		fleet.world_y = pos.y
		fleets[slot] = fleet
	assert_same(NpcRules.encounter_target(ctx.state, hunter, true, ctx.data), fleets[5])
	assert_eq([hunter.objective, hunter.objective_argument], [5, 77])
	# 相等强度不算更弱。
	hunter.objective = 4
	for slot: int in [5, 6]:
		fleets[slot].strength = 50
	assert_null(NpcRules.encounter_target(ctx.state, hunter, true, ctx.data))
	assert_eq(hunter.objective, 4)
	# 模式5..7沿用既有人物目标，不要求更弱。
	hunter.objective = 6
	hunter.objective_argument = 33
	fleets[3].strength = 200
	assert_same(NpcRules.encounter_target(ctx.state, hunter, true, ctx.data), fleets[3])


## ACC-M08-NPC-C16
func test_daily_target_inside_window_does_not_exchange_or_move() -> void:
	var ctx: FlowContext = context()
	ctx.state.world.current_port_id = 0  # 玩家在港：近窗舰队不走提前返回。
	# 末位1..4不反应，避免放弃随机；双方同在近窗的第(2,2)块，玩家在第(1,1)块。
	var hunter: Fleet = npc(ctx, 41, 20)
	hunter.objective = 4
	hunter.strength = 50
	hunter.world_x = 50
	hunter.world_y = 50
	var prey: Fleet = npc(ctx, 3, 30)
	prey.strength = 1
	prey.world_x = 51
	prey.world_y = 51
	var before: Dictionary = prey.to_dict()
	var result: FlowResult = await NpcFlow.daily(ctx, ctx.services.world as WorldService, hunter)
	var dispatched: bool = result.data.get("npc_auto_battle", false)
	assert_false(dispatched)
	assert_eq(hunter.objective, 5)
	assert_eq(NpcRules.position(hunter), Vector2i(50, 50))
	assert_eq(prey.to_dict(), before)


## ACC-M08-NPC-C18
func test_remote_escape_is_strict_less_than_seamanship_and_mode_seven_stays() -> void:
	for draw: int in [49, 50]:
		for mode: int in [5, 7]:
			var ctx: FlowContext = context(18)
			var attacker: Fleet = npc(ctx, 61, 20)
			attacker.objective = mode
			attacker.strength = 30
			attacker.ships[0].durability = 10
			var target: Fleet = npc(ctx, 11, 30)
			target.strength = 10
			target.ships[0].durability = 10
			ctx.state.person(30).seamanship = 50
			var world: WorldService = ctx.services.world
			world.last_dispatch_nation = 6
			var rng: TestSequenceRng = TestSequenceRng.new([draw])
			NpcAutoBattle.run(ctx, world, attacker, target, true, rng)
			var escaped: bool = draw < 50
			assert_eq(attacker.objective, 7 if mode == 7 else 0)
			assert_eq(target.ships[0].durability, 10 if escaped else 7)
			assert_eq(rng.bounds[0], 150)


## ACC-M08-NPC-C21
func test_retire_r10_zero_clears_port_and_active_and_keeps_ship_instances() -> void:
	var ctx: FlowContext = context(18)
	var attacker: Fleet = npc(ctx, 61, 20)
	attacker.objective = 7
	attacker.strength = 30
	attacker.ships[0].durability = 10
	var target: Fleet = npc(ctx, 11, 30)
	target.strength = 25
	target.ships[0].durability = 3
	target.ships[0].crew = 17
	var world: WorldService = ctx.services.world
	world.last_dispatch_nation = 6
	var rng: TestSequenceRng = TestSequenceRng.new([0])
	NpcAutoBattle.run(ctx, world, attacker, target, false, rng)
	# 3==3相等沉船；和0→退场；人像0非通用，R10==0→portFF+active清。
	assert_false(target.status_condition_0)
	assert_eq([target.ships.size(), target.ships[0].durability, target.ships[0].crew], [1, 3, 17])
	var sailor: Person = ctx.state.person(30)
	assert_eq([sailor.port_id, sailor.fleet_interaction_eligible], [-1, false])
	assert_eq([sailor.fleet_link, sailor.raw_fleet_index], [Person.FleetLink.NONE, 255])
	assert_eq(target.admiral_id, -1)
	# 反击入口25//10=2：10-2=8；强度u8((8+4)//5)=2。
	assert_eq([attacker.ships[0].durability, attacker.strength], [8, 2])
	assert_eq(attacker.objective, 0, "目标退场后攻击方回港")
	assert_eq(rng.bounds, [10], "a=6且b=25：外交不取R2")


## ACC-M08-NPC-C23
func test_diplomacy_copy_independent_and_floor_by_context_and_target_group() -> void:
	# [a, b所在槽, 旧N(a)[b], 旧N(b)[a], R2值, 期望N(a)[b], 期望N(b)[a], 期望随机界]
	var rows: Array = [
		[1, 23, 10, 50, 1, 7, 7, [2]],
		[1, 23, 2, 50, 1, 0, 0, [2]],
		[6, 23, 40, 9, 0, 40, 7, [2]],
		[6, 61, 9, 9, 0, 9, 9, []],
	]
	for row: Array in rows:
		var ctx: FlowContext = context()
		var sailor_slot: int = row[1]
		var sailor_fleet: Fleet = npc(ctx, sailor_slot, 30)
		var a: int = row[0]
		var b: int = IntOps.div_trunc(sailor_fleet.slot, 10)
		var left: NationState = country(ctx, a)
		var right: NationState = country(ctx, b)
		left.relations[b] = row[2]
		right.relations[a] = row[3]
		var world: WorldService = ctx.services.world
		world.last_dispatch_nation = a
		var rng: TestSequenceRng = TestSequenceRng.new([row[4]])
		NpcAutoBattle.diplomacy(ctx, world, ctx.state.person(30), rng)
		assert_eq([left.relations[b], right.relations[a]], [row[5], row[6]], str(row))
		var bounds: Array[int] = []
		var raw_bounds: Array = row[7]
		bounds.assign(raw_bounds)
		assert_eq(rng.bounds, bounds, str(row))
	# a<6、b=6：只减N(a)[6]，海盗不复制。
	var ctx2: FlowContext = context()
	npc(ctx2, 61, 30)
	var nation1: NationState = country(ctx2, 1)
	nation1.relations[6] = 5
	var world2: WorldService = ctx2.services.world
	world2.last_dispatch_nation = 1
	NpcAutoBattle.diplomacy(ctx2, world2, ctx2.state.person(30), TestSequenceRng.new([0]))
	assert_eq(nation1.relations[6], 3)


## ACC-M08-NPC-C27
func test_npc_speed_floor_two_caps_and_current_adjustments() -> void:
	var weak: SailingShip = SailingShip.new()
	weak.coefficient = 1
	weak.power = 1
	weak.seamanship = 75
	weak.tacking = 100
	weak.wind_floor_disabled = true
	# 1*1*5/150=0 → 船队下限2；顺流角0/1/7加min(40-2,50)=38；逆流3..5减min(2-1,50)=1。
	assert_eq(NpcRules.speed([weak], 5, 0, 0, 2, 0), 2)
	for angle: int in [0, 1, 7]:
		assert_eq(NpcRules.speed([weak], 5, 0, 0, angle, 50), 40)
	for angle: int in [3, 4, 5]:
		assert_eq(NpcRules.speed([weak], 5, 0, 0, angle, 50), 1)
	for angle: int in [2, 6]:
		assert_eq(NpcRules.speed([weak], 5, 0, 0, angle, 50), 2)
	var strong: SailingShip = SailingShip.new()
	strong.coefficient = 10
	strong.power = 150
	strong.nav_level = 0
	strong.seamanship = 75
	strong.wind_floor_disabled = true
	# 10*150*5=7500/150=50 → 航海等级后封30；×75/75=30。
	assert_eq(NpcRules.ship_speed(strong, 5, 0), 30)
	strong.seamanship = 150
	assert_eq(NpcRules.ship_speed(strong, 5, 0), 40, "×Seamanship/75后封40")
	# 船队取最慢船。
	assert_eq(NpcRules.speed([strong, weak], 5, 0, 0, 2, 0), 2)
	# 无风：无桨帆船返回0；有桨船（风下限3）不为0。
	assert_eq(NpcRules.speed([strong], 0, 0, 0, 2, 0), 0)
	var oared: SailingShip = SailingShip.new()
	oared.coefficient = 10
	oared.power = 30
	oared.seamanship = 75
	oared.wind_floor_disabled = false
	assert_eq(NpcRules.speed([oared], 0, 0, 0, 2, 0), 6)


## ACC-M08-NPC-C29
func test_save_load_mid_wait_and_route_state_continues_identically() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = npc(ctx, 11, 20, true)
	country(ctx, 1).capital_port_id = 5
	fleet.objective = 2
	fleet.objective_argument = 0
	fleet.port_wait_days = 2
	fleet.money_hundreds = 11
	fleet.item_ids = [51, -1, -1, -1]
	fleet.route_nodes = [3, 4, 5, 6]
	fleet.route_filled = [true, true, false, false]
	fleet.route_slot = 1
	var loaded: GameState = GameState.from_dict(ctx.state.to_dict())
	assert_eq(loaded.to_dict(), ctx.state.to_dict())
	var events: EventBus = EventBus.new()
	var copy: FlowContext = FlowContext.new(
		loaded,
		ctx.data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(loaded, ctx.data, events)
	)
	var copy_fleet: Fleet = loaded.fleet(fleet.uid)
	for run: FlowContext in [ctx, copy]:
		var subject: Fleet = fleet if run == ctx else copy_fleet
		for day: int in 2:
			NpcPortFlow.process(
				run.services.world as WorldService, subject, TestSequenceRng.new([0, 2])
			)
	assert_eq(copy_fleet.to_dict(), fleet.to_dict())
	assert_eq(loaded.to_dict(), ctx.state.to_dict())
	assert_eq([fleet.goods_amount, fleet.objective, fleet.port_wait_days], [11, 0, 0])


## ACC-M08-NPC-C30
func test_real_initial_seventy_fleets_have_unique_slots_and_admiral_backlinks() -> void:
	var root: String = OS.get_environment("NEWKOUKAI2_DATA")
	if root.is_empty():
		pending("需本机生成数据，不提交原件派生初态")
		return
	var data: GameData = GameData.load_from(root)
	var state: GameState = GameState.from_dict(data.initial_state())
	var slots: Array[int] = []
	for fleet: Fleet in state.fleets:
		slots.append(fleet.slot)
		assert_true(fleet.objective >= 0 and fleet.objective <= 10, "普通0..9与脚本10")
		if fleet.admiral_id < 0:
			continue
		var person: Person = state.person(fleet.admiral_id)
		assert_not_null(person)
		if person != null and fleet != state.player_fleet():
			assert_eq(person.fleet_uid, fleet.uid, "slot %d 提督回链" % fleet.slot)
	slots.sort()
	var expected: Array[int] = []
	for slot: int in 70:
		expected.append(slot)
	assert_eq(slots, expected)
