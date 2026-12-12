# 需求：REQ-M08-NATION   验收：ACC-M08-NATION
# M3收尾补测：国家与港口周期。期望值按有效合同与中文版本登记手算，不抄被测实现；
# 外交表、补船表取自 SHA 锁定的独立 oracle（tests/oracles/world/nation_vectors.json）。
extends GutTest

const MONTH_STEPS: Array[StringName] = [
	&"world.season_items_monthly",
	&"world.bank_monthly",
	&"world.ports_monthly",
	&"world.nation_profit_monthly",
	&"world.nation_strategy_monthly",
	&"world.relations_monthly",
	&"world.merchant_rebuild_monthly",
	&"world.convoy_rebuild_monthly",
	&"world.voyager_rebuild_monthly",
	&"world.commander_activate_monthly",
	&"world.aid_monthly",
	&"world.free_personnel_monthly",
	&"world.rival_growth_monthly",
	&"world.ships_monthly",
	&"fleet.pay_wages"
]
const MIDNIGHT_STEPS: Array[StringName] = [
	&"world.clear_daily_flags",
	&"calendar.advance_shared_day",
	&"fleet.daily_consumption",
	&"world.ports_daily",
	&"world.special_ports_daily",
	&"world.balm_daily"
]


func _context(with_names: bool = false) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	if with_names:
		var rows: Array[Dictionary] = []
		var entries: Dictionary = {}
		for pair: int in 96:
			var first: String = "dos-zh:NAME.TBL:byte:%08X" % (pair * 26)
			var last: String = "dos-zh:NAME.TBL:byte:%08X" % (pair * 26 + 13)
			rows.append({"nation": pair / 16, "candidate": pair % 16, "first": first, "last": last})
			entries[first] = {"text": "first%d" % pair}
			entries[last] = {"text": "last%d" % pair}
		var accepted: bool = data.call("_load_name_parts", {"entries": entries, "name_parts": rows})
		assert_true(accepted)
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)


## 补船/重启/对手补船夹具：模板槽40..64与若干原版舰队槽。
func _fleet_context(with_names: bool = false) -> FlowContext:
	var ctx: FlowContext = _context(with_names)
	for slot: int in range(40, 65):
		var template: Ship = Ship.from_dict(ctx.state.ships[0].to_dict())
		template.uid = ctx.state.alloc_uid()
		template.slot = slot
		template.type_id = slot - 40
		ctx.state.ships.append(template)
	for slot: int in [1, 2, 5, 7, 8, 11, 17, 61]:
		_add_fleet(ctx, slot)
	return ctx


func _add_fleet(ctx: FlowContext, slot: int) -> Fleet:
	var fleet: Fleet = Fleet.from_dict(ctx.state.fleets[0].to_dict())
	fleet.uid = ctx.state.alloc_uid()
	fleet.slot = slot
	fleet.status_condition_0 = false
	fleet.ships.clear()
	ctx.state.fleets.append(fleet)
	return fleet


func _seven_nations(ctx: FlowContext) -> void:
	ctx.state.nations.clear()
	for identifier: int in range(7):
		var nation: NationState = NationState.from_dict(SyntheticData.record("NationState"))
		nation.id = identifier
		nation.guild_profit = 100
		nation.aggression = 80
		nation.relations.fill(0)
		nation.relation_modes.fill(0)
		nation.allied.fill(false)
		nation.blockaded.fill(false)
		nation.relation_condition_64.fill(false)
		nation.relation_condition_128.fill(false)
		nation.capital_port_id = identifier
		ctx.state.nations.append(nation)


func _fame(ctx: FlowContext) -> HeroFame:
	var row: HeroFame = NationDomain.fame(ctx.state)
	if row == null:
		row = HeroFame.from_dict(SyntheticData.record("HeroFame"))
		row.id = ctx.state.player.hero_id
		ctx.state.hero_fame.append(row)
	row.relations.fill(100)
	return row


func _oracle() -> Dictionary:
	return JSON.parse_string(PackFiles.read_text("res://tests/oracles/world/nation_vectors.json"))


func _port_id(ctx: FlowContext, ordinal: int) -> int:
	return ctx.data.id_of(StringName("original:port:%d" % ordinal))


func _owned_ports(ctx: FlowContext, owner: int, capital: int) -> Array[int]:
	var result: Array[int] = []
	for ordinal: int in 100:
		var identifier: int = _port_id(ctx, ordinal)
		if NationDomain.location(ctx.state, identifier).nation_id == owner and ordinal != capital:
			result.append(identifier)
	return result


## ACC-M08-NATION-C01
## ACC-M08-NATION-C02
func test_month_end_and_midnight_chains_run_in_contract_order() -> void:
	assert_eq(PeriodicFlow.DAILY_STEPS, MIDNIGHT_STEPS)
	assert_eq(PeriodicFlow.MONTHLY_STEPS, MONTH_STEPS)
	var ctx: FlowContext = _context()
	_seven_nations(ctx)
	_fame(ctx)
	# 船员与补给充足，避免日结补给分支弹出与国家子链无关的提示。
	ctx.state.player_fleet().ships[0].crew = 10
	ctx.state.inventories[0].water = 1000
	ctx.state.inventories[0].food = 1000
	ctx.state.calendar.month = 0
	ctx.state.calendar.day = 30
	ctx.state.calendar.tick = 71
	var result: FlowResult = await ctx.services.calendar.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.CUSTOM, 1, &"test.month_end")
	)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var steps: Array[StringName] = []
	var skipped: Array[StringName] = []
	for event: GameEvent in ctx.events.history():
		if event.type != &"time.periodic_step":
			continue
		steps.append(event.data["step"])
		if event.data["skipped"]:
			skipped.append(event.data["step"])
	var expected: Array[StringName] = MIDNIGHT_STEPS.duplicate()
	expected.append_array(MONTH_STEPS)
	assert_eq(steps, expected, "午夜先于月末；月末利润→目标/策略/目的港→关系→补船→重启→援助→人员→对手")
	assert_eq(skipped, [] as Array[StringName], "装配完整服务时国家子链不得被跳过")
	assert_eq(
		[ctx.state.calendar.month, ctx.state.calendar.day, ctx.state.calendar.tick], [1, 0, 0]
	)


## ACC-M08-NATION-C03
func test_month_lengths_keep_original_february_defect() -> void:
	var normal: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	for offset: int in range(21, 53):
		for month: int in 12:
			assert_eq(CalendarRules.month_days(offset, month), normal[month])
	# 算法年=1500+yearbyte；仅 y%100==0 且 y%400!=0 时二月29日。
	assert_eq(CalendarRules.month_days(0, 1), 29, "1500")
	assert_eq(CalendarRules.month_days(4, 1), 28, "1504公历闰年也不闰")
	assert_eq(CalendarRules.month_days(100, 1), 28, "1600")
	assert_eq(CalendarRules.month_days(200, 1), 29, "1700")


## ACC-M08-NATION-C05
func test_target_ties_lowest_id_default_seven_and_low16_quotient() -> void:
	var nation: NationState = NationState.new()
	nation.id = 2
	nation.aggression = 180
	nation.relations.assign([50, 50, 50, 50, 50, 50, 50])
	var profits: Array[int] = [100, 100, 100, 100, 100, 100, 100]
	var rng: GameRng = GameRng.create_main(42)
	assert_eq(NationMath.target(nation, profits, 100, rng), 0, "全部50分，严格更小保留最低ID")
	assert_eq(rng.seed_state, 42, "180-aggression=0 时 R(0) 不推进")
	# 50*(-2)/100=-1 → u16 65535，不严格小于初值FFFF；中文默认目标7。
	profits.fill(IntOps.u16(-2))
	assert_eq(NationMath.target(nation, profits, 100, rng), 7)
	profits[4] = 0
	assert_eq(NationMath.target(nation, profits, 100, rng), 4)
	# 255*32767/100=83555 → 低16=18019，小于200*10000/100=20000。
	nation.relations.assign([200, 200, 200, 255, 200, 200, 200])
	profits.assign([10000, 10000, 10000, 32767, 10000, 10000, 10000])
	assert_eq(NationMath.target(nation, profits, 100, rng), 3)


## ACC-M08-NATION-C06
func test_target_friendship_gate_boundaries() -> void:
	var nation: NationState = NationState.new()
	nation.id = 0
	nation.aggression = 80
	nation.relations.assign([50, 50, 50, 50, 50, 50, 50])
	var profits: Array[int] = [100, 100, 100, 100, 100, 100, 100]
	# [友好度, R值, 期望]：199<200过门；199<199不过；100<101过；100<99不过；|200-255|=55。
	var cases: Array[Array] = [[0, 99, 7], [1, 99, 1], [99, 0, 7], [101, 0, 1], [255, 0, 1]]
	for row: Array in cases:
		var friendship: int = row[0]
		var draw: int = row[1]
		var expected: int = row[2]
		var rng: TestSequenceRng = TestSequenceRng.new([draw])
		assert_eq(NationMath.target(nation, profits, friendship, rng), expected)
		assert_eq(rng.bounds, [100] as Array[int], "每国恰一次R(180-aggression)")
	# R(1) 仍推进种子（MOD03 RNG：只有上界0不推进）。
	nation.aggression = 179
	var real: GameRng = GameRng.create_main(42)
	assert_eq(NationMath.target(nation, profits, 100, real), 1)
	assert_eq(real.seed_state, IntOps.u32(42 * 0x41c64e6d + 0x3039))


## ACC-M08-NATION-C07
func test_pirate_target_low16_maximum_and_r50_gate() -> void:
	var pirate: NationState = NationState.new()
	pirate.id = 6
	pirate.relations.assign([100, 100, 100, 100, 100, 100, 0])
	var profits: Array[int] = [100, 100, 100, 100, 100, 100, 600]
	var rng: TestSequenceRng = TestSequenceRng.new([0])
	assert_eq(NationMath.target(pirate, profits, 100, rng), 0, "全0分，严格更大，初值目标0")
	assert_eq(rng.bounds, [50] as Array[int])
	# c0=(100-0)*700=70000→4464；c1=(100-50)*100=5000；自身6不参与。
	pirate.relations.assign([0, 50, 100, 100, 100, 100, 0])
	profits[0] = 700
	assert_eq(NationMath.target(pirate, profits, 100, TestSequenceRng.new([0])), 1)
	# (100-99)*(-1) → u16 65535 为最大。
	pirate.relations[2] = 99
	profits[2] = IntOps.u16(-1)
	assert_eq(NationMath.target(pirate, profits, 100, TestSequenceRng.new([0])), 2)
	assert_eq(NationMath.target(pirate, profits, 0, TestSequenceRng.new([49])), 7)
	assert_eq(NationMath.target(pirate, profits, 100, TestSequenceRng.new([49])), 2)


## ACC-M08-NATION-C06
## ACC-M08-NATION-C08
func test_plan_runs_all_targets_then_strategies_then_destinations() -> void:
	var ctx: FlowContext = _context()
	_seven_nations(ctx)
	for nation: NationState in ctx.state.nations:
		nation.relations.fill(50)
	ctx.state.nations[6].merchant_port_id = 99
	var row: HeroFame = _fame(ctx)
	row.relations[0] = 0
	ctx.state.person(ctx.state.player.hero_id).nation_id = 0
	for ordinal: int in 100:
		NationDomain.location(ctx.state, _port_id(ctx, ordinal)).nation_id = ordinal % 6
	var rng: TestSequenceRng = TestSequenceRng.new([])
	NationPlan.update(ctx.state, ctx.data, rng)
	var targets: Array[int] = []
	var modes: Array[int] = []
	for nation: NationState in ctx.state.nations:
		targets.append(nation.target_nation)
		modes.append(nation.strategy_mode)
	# 国家0友好度0过门→7（中文无主角同国排除），持久记录不改回0。
	assert_eq(targets, [7, 0, 0, 0, 0, 0, 0] as Array[int])
	assert_eq(modes, [5, 5, 5, 5, 5, 5, 8] as Array[int], "进攻3/6被4/5覆盖；海盗目标非7→8")
	for identifier: int in 6:
		assert_eq(ctx.state.nations[identifier].merchant_port_id, _port_id(ctx, 6))
	assert_eq(ctx.state.nations[6].merchant_port_id, 99, "海盗不进目的港循环")
	var expected: Array[int] = [100, 100, 100, 100, 100, 100, 50]
	expected.append_array([120, 120, 120, 120, 120, 120, 5, 5, 5, 5, 5, 5])
	assert_eq(rng.bounds, expected)
	assert_eq(rng.tags[6], &"world.nation.target")
	assert_eq(rng.tags[7], &"world.nation.strategy")
	assert_eq(rng.tags[13], &"world.nation.destination")


## ACC-M08-NATION-C09
func test_strategy_profit_bound_and_offensive_fallthrough() -> void:
	var nation: NationState = NationState.new()
	nation.id = 1
	nation.aggression = 50
	nation.guild_profit = 200
	var rng: TestSequenceRng = TestSequenceRng.new([49])
	assert_eq(NationMath.strategy(nation, 100, rng), 5)
	assert_eq(rng.bounds, [90] as Array[int])
	nation.guild_profit = 100
	rng = TestSequenceRng.new([49])
	assert_eq(NationMath.strategy(nation, 200, rng), 4)
	assert_eq(rng.bounds, [120] as Array[int])
	rng = TestSequenceRng.new([50, 2])
	assert_eq(NationMath.strategy(nation, 200, rng), 2, "aggression>roll 不成立→R3")
	assert_eq(rng.bounds, [120, 3] as Array[int])
	rng = TestSequenceRng.new([50, 0])
	assert_eq(NationMath.strategy(nation, 100, rng), 0, "相等利润用R120")
	assert_eq(rng.bounds, [120, 3] as Array[int])
	nation.guild_profit = IntOps.u16(-1)
	rng = TestSequenceRng.new([0])
	assert_eq(NationMath.strategy(nation, 0, rng), 4, "signed16：-1<0")
	assert_eq(rng.bounds, [120] as Array[int])
	var pirate: NationState = NationState.new()
	pirate.id = 6
	pirate.target_nation = 7
	rng = TestSequenceRng.new([])
	assert_eq(NationMath.strategy(pirate, 0, rng), 7)
	pirate.target_nation = 0
	assert_eq(NationMath.strategy(pirate, 0, rng), 8)
	assert_eq(rng.bounds, [] as Array[int])


## ACC-M08-NATION-C10
func test_destination_mode_candidate_predicates() -> void:
	var ctx: FlowContext = _context()
	_seven_nations(ctx)
	for ordinal: int in 100:
		NationDomain.location(ctx.state, _port_id(ctx, ordinal)).nation_id = ordinal % 7
	ctx.state.person(ctx.state.player.hero_id).nation_id = 2
	var nation: NationState = ctx.state.nations[1]
	nation.target_nation = 3
	var neutral: Array[int] = []
	for ordinal: int in 100:
		if ordinal % 7 == 6:
			neutral.append(_port_id(ctx, ordinal))
	var middle: Array[int] = []
	for ordinal: int in range(75, 93):
		middle.append(_port_id(ctx, ordinal))
	assert_eq(NationPlan.eligible_ports(ctx.state, ctx.data, nation, 0), neutral)
	assert_eq(NationPlan.eligible_ports(ctx.state, ctx.data, nation, 6), neutral)
	assert_eq(NationPlan.eligible_ports(ctx.state, ctx.data, nation, 1), _owned_ports(ctx, 1, 1))
	assert_eq(NationPlan.eligible_ports(ctx.state, ctx.data, nation, 2), middle)
	assert_eq(NationPlan.eligible_ports(ctx.state, ctx.data, nation, 3), _owned_ports(ctx, 2, 2))
	assert_eq(NationPlan.eligible_ports(ctx.state, ctx.data, nation, 4), _owned_ports(ctx, 3, 3))
	assert_eq(NationPlan.eligible_ports(ctx.state, ctx.data, nation, 5), _owned_ports(ctx, 3, 3))
	nation.target_nation = 7
	assert_eq(NationPlan.eligible_ports(ctx.state, ctx.data, nation, 4), _owned_ports(ctx, 2, 2))


## ACC-M08-NATION-C11
func test_destination_restarts_scan_and_temporary_fallback_keeps_strategy() -> void:
	var ctx: FlowContext = _context()
	_seven_nations(ctx)
	var nation: NationState = ctx.state.nations[1]
	nation.strategy_mode = 2
	var draws: Array[int] = []
	draws.resize(18)
	draws.fill(1)
	draws.append_array([1, 0])
	var rng: TestSequenceRng = TestSequenceRng.new(draws)
	assert_eq(NationPlan.destination(ctx.state, ctx.data, nation, rng), _port_id(ctx, 76))
	assert_eq(rng.bounds.size(), 20, "18候选全失败后从75重扫，无固定重试上限")
	for ordinal: int in 100:
		NationDomain.location(ctx.state, _port_id(ctx, ordinal)).nation_id = 1
	ctx.state.person(ctx.state.player.hero_id).nation_id = 4
	nation = ctx.state.nations[2]
	# 0无中立港→1本国无港→2固定75..92。
	nation.strategy_mode = 0
	rng = TestSequenceRng.new([0])
	assert_eq(NationPlan.destination(ctx.state, ctx.data, nation, rng), _port_id(ctx, 75))
	assert_eq(nation.strategy_mode, 0)
	assert_eq(rng.bounds, [5] as Array[int])
	NationDomain.location(ctx.state, _port_id(ctx, 10)).nation_id = 6
	for mode: int in [3, 4, 5]:
		nation.strategy_mode = mode
		nation.target_nation = 4
		rng = TestSequenceRng.new([0])
		var selected: int = NationPlan.destination(ctx.state, ctx.data, nation, rng)
		assert_eq(selected, _port_id(ctx, 10), "3/4/5无候选临时改0")
		assert_eq(nation.strategy_mode, mode)


## ACC-M08-NATION-C14
func test_relation_bucket_boundaries_and_signed_halving() -> void:
	var table: Array = _oracle().diplomacy_table
	var cases: Array[Array] = [[0, 0], [30, 0], [31, 1], [70, 1], [71, 2], [110, 2]]
	for row: Array in cases:
		var relation: int = row[0]
		var bucket: int = row[1]
		var rng: TestSequenceRng = TestSequenceRng.new([])
		var expected: int = table[(4 * bucket + 3) * 3 + 0]
		assert_eq(NationMath.classify(100, 100, relation, 32, rng), expected)
		assert_eq(rng.bounds, [] as Array[int])
	var outside: TestSequenceRng = TestSequenceRng.new([])
	assert_eq(NationMath.classify(100, 100, 111, 32, outside), -1, "111起越36格表，不夹回")
	assert_eq(outside.bounds, [] as Array[int])
	# 65535→s16 -1；-1/2截断为0 > -1，得 own-half 分支0（向下取整会落到分支1）。
	var first_cell: int = table[0]
	assert_eq(NationMath.classify(65535, 65535, 0, 32, TestSequenceRng.new([])), first_cell)


## ACC-M08-NATION-C16
func test_ordered_pairs_read_earlier_relation_updates() -> void:
	var ctx: FlowContext = _context()
	_seven_nations(ctx)
	ctx.state.nations[0].guild_profit = 150
	ctx.state.nations[1].relations[0] = 25
	ctx.state.nations[2].relations[0] = 250
	var rng: TestSequenceRng = TestSequenceRng.new([3, 3, 0, 0, 0, 1])
	NationDiplomacy.run(ctx, ctx.services.world as WorldService, rng)
	# (0,b)：g2/b0/s2 → 1，双向=u8(反向+R5+3)。
	assert_eq([ctx.state.nations[0].relations[1], ctx.state.nations[1].relations[0]], [31, 31])
	assert_eq([ctx.state.nations[0].relations[2], ctx.state.nations[2].relations[0]], [0, 0])
	assert_eq(ctx.state.nations[0].relations[3], 3)
	# (1,0)读已更新的31→桶1→代码10，R10=1：31>31不成立→0；若读旧25则无随机。
	assert_eq(rng.bounds, [5, 5, 5, 5, 5, 10] as Array[int])
	assert_eq(ctx.state.nations[1].relation_modes[0], 0)
	assert_eq(ctx.state.nations[0].relation_modes[0], 0)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M08-NATION-C17
func test_blockade_high_flag_status_does_not_dispatch_transfer() -> void:
	var ctx: FlowContext = _context()
	_seven_nations(ctx)
	ctx.state.nations[0].guild_profit = 250
	ctx.state.nations[0].relations[1] = 40
	ctx.state.nations[0].blockaded[1] = true
	var owners: Array[int] = []
	for location: PortLocation in ctx.state.port_locations:
		location.nation_id = 1
		owners.append(1)
	ctx.events.clear_history()
	var rng: TestSequenceRng = TestSequenceRng.new([])
	NationDiplomacy.run(ctx, ctx.services.world as WorldService, rng)
	assert_eq(ctx.state.nations[0].relation_modes[1], 4, "g0/b1/s1 → 4")
	assert_true(ctx.state.nations[0].blockaded[1])
	assert_eq(rng.bounds, [] as Array[int], "整字节0x14≠4，不取R50")
	var after: Array[int] = []
	for location: PortLocation in ctx.state.port_locations:
		after.append(location.nation_id)
	assert_eq(after, owners)
	assert_eq(ctx.events.history().size(), 0)


## ACC-M08-NATION-C20
func test_transfer_is_resynchronized_from_unnormalized_support_at_midnight() -> void:
	var ctx: FlowContext = _context()
	_seven_nations(ctx)
	for ordinal: int in 100:
		var identifier: int = _port_id(ctx, ordinal)
		NationDomain.location(ctx.state, identifier).nation_id = 1
		NationDomain.location(ctx.state, identifier).selected = false
		var port: PortState = ctx.state.port(identifier)
		port.support.fill(0)
		port.support[1] = 77
		port.order_days = 255
	var world: WorldService = ctx.services.world
	var left: NationState = ctx.state.nations[0]
	assert_true(
		NationDiplomacy.transfer(ctx, world, left, ctx.state.nations[1], TestSequenceRng.new([5]))
	)
	var moved: int = _port_id(ctx, 99)
	assert_eq(world.get_port_owner(moved), 0)
	assert_eq(ctx.state.port(moved).support[0], 85)
	assert_eq(ctx.state.port(moved).support[1], 77, "其他份额不归一化")
	ctx.rng.main.set_trace(true)
	var result: FlowResult = await world.ports_daily(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(world.get_port_owner(moved), 1, "国家1份额仍≥75，次日午夜按升序改回")
	assert_eq(left.event_port_ids[0], 99, "事件港保留")
	assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-NATION-C21
## ACC-M08-NATION-C22
func test_midnight_owner_thresholds_bit08_and_recovery_rates() -> void:
	var ctx: FlowContext = _context()
	_seven_nations(ctx)
	for ordinal: int in 100:
		var identifier: int = _port_id(ctx, ordinal)
		var location: PortLocation = NationDomain.location(ctx.state, identifier)
		location.nation_id = 6
		location.selected = false
		var port: PortState = ctx.state.port(identifier)
		port.support.fill(0)
		port.order_days = 255
		port.commerce = 200
	var setup: Array[Array] = [
		# ordinal, 初始控制, 支持(国家:值), 商业
		[41, 6, {2: 75}, 100],
		[42, 6, {3: 75}, 149],
		[43, 6, {4: 74}, 100],
		[44, 1, {1: 74, 5: 75}, 200],
		[45, 0, {0: 74}, 200]
	]
	for row: Array in setup:
		var ordinal: int = row[0]
		var owner: int = row[1]
		var shares: Dictionary = row[2]
		var commerce: int = row[3]
		var identifier: int = _port_id(ctx, ordinal)
		NationDomain.location(ctx.state, identifier).nation_id = owner
		for country: int in shares:
			var share: int = shares[country]
			ctx.state.port(identifier).support[country] = share
		ctx.state.port(identifier).commerce = commerce
	var recovered: int = _port_id(ctx, 60)
	NationDomain.location(ctx.state, recovered).selected = true
	ctx.state.port(recovered).commerce = 150
	ctx.state.port(recovered).market_rates.assign([95, 100, 0, 50, 50, 50, 50, 50, 50, 50])
	var waiting: int = _port_id(ctx, 61)
	NationDomain.location(ctx.state, waiting).selected = true
	ctx.state.port(waiting).commerce = 149
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	var world: WorldService = ctx.services.world
	var result: FlowResult = await world.ports_daily(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var owners: Array[int] = []
	var selected: Array[bool] = []
	for ordinal: int in [41, 42, 43, 44, 45]:
		owners.append(world.get_port_owner(_port_id(ctx, ordinal)))
		selected.append(NationDomain.location(ctx.state, _port_id(ctx, ordinal)).selected)
	assert_eq(owners, [2, 3, 6, 5, 6] as Array[int])
	assert_eq(selected, [false, true, false, false, false] as Array[bool], "只有>41且商业<150置bit08")
	assert_false(NationDomain.location(ctx.state, recovered).selected)
	assert_eq(
		ctx.state.port(recovered).market_rates,
		[100, 100, 10, 60, 60, 60, 60, 60, 60, 60] as Array[int]
	)
	assert_true(NationDomain.location(ctx.state, waiting).selected)
	assert_eq(rng.bounds.size(), 10, "只有恢复港10次R5；归属变更不取随机")


## ACC-M08-NATION-C28
func test_refill_tier_boundaries_follow_country_zero_profit() -> void:
	var tables: Array = _oracle().refill_tables
	var cases: Array[Array] = [[499, 0], [500, 1], [1000, 2], [1500, 2]]
	for row: Array in cases:
		var ctx: FlowContext = _fleet_context()
		var fleet: Fleet = NationDomain.fleet_at(ctx.state, 1)
		ctx.state.fleets = [ctx.state.player_fleet(), fleet]
		BattleWorldCommit.nation(ctx.state, 0).guild_profit = row[0]
		NationRebuild.run(ctx, 0, TestSequenceRng.new([1, 0]))
		var packed: int = tables[0][row[1]]
		assert_eq(fleet.ships.size(), 10, "预算P0/50+5≥14覆盖整支舰队")
		assert_eq(fleet.ships[0].raw_ship_index, 40 + ((packed >> 4) & 15))
		assert_eq(fleet.ships[0].cannon_type, 4)


## ACC-M08-NATION-C30
func test_strength_refresh_byte_projection_and_zero_sum() -> void:
	var fleet: Fleet = Fleet.new()
	var cases: Array[Array] = [
		[[[1, 1]], 1, true],
		[[[1, 0], [0, 500]], 0, false],
		[[[1, 1276]], 0, true],
		[[[1, 1270], [1, 0]], 254, true]
	]
	for row: Array in cases:
		fleet.status_condition_0 = true
		fleet.ships.clear()
		var raw: Array = row[0]
		for index: int in raw.size():
			var pair: Array = raw[index]
			var ship: FleetShip = FleetShip.new()
			ship.slot = index
			ship.activity = pair[0]
			ship.durability = pair[1]
			fleet.ships.append(ship)
		NationRebuild.refresh(fleet)
		var strength: int = row[1]
		var active: bool = row[2]
		assert_eq(fleet.strength, strength)
		assert_eq(fleet.status_condition_0, active, "只有参与耐久和为0才清active")


## ACC-M08-NATION-C33
## ACC-M08-NATION-C34
func test_relaunch_pirate_reuse_new_branches_and_written_fields() -> void:
	var ctx: FlowContext = _fleet_context(true)
	_seven_nations(ctx)
	var pirate: Fleet = NationDomain.fleet_at(ctx.state, 61)
	var national: Fleet = NationDomain.fleet_at(ctx.state, 1)
	ctx.state.fleets = [ctx.state.player_fleet(), pirate]
	assert_true(ctx.services.fleet.fill_world_ship(pirate.uid, 0, 40, 1))
	pirate.ships[0].max_durability = 40
	pirate.ships[0].durability = 40
	for person: Person in NationDomain.persons(ctx.state, ctx.data, 6):
		person.fleet_link = Person.FleetLink.NONE
		person.fleet_uid = -1
		person.fleet_interaction_eligible = true
		person.affinity_group = 1
		person.nation_id = 0
	var reused: Person = ctx.state.person(9)
	reused.affinity_group = 2
	reused.nation_id = 3
	pirate.goods_id = 3
	pirate.goods_amount = 9
	pirate.item_ids.fill(5)
	var rng: TestSequenceRng = TestSequenceRng.new([0, 0, 2, 9])
	NationRelaunch.run(ctx, rng)
	assert_eq(rng.bounds, [2, 2, 3, 10] as Array[int], "海盗复用不看国籍，只看性格&3>=2")
	var capital: PortDef = ctx.data.port(6)
	assert_eq(pirate.admiral_id, 9)
	assert_eq(
		[reused.fleet_uid, reused.port_id, reused.post], [pirate.uid, -1, Person.Post.ADMIRAL]
	)
	assert_eq([pirate.world_x, pirate.world_y], [capital.world_x, capital.world_y])
	assert_eq([pirate.home_port_id, pirate.objective], [6, 0])
	assert_eq(pirate.money_hundreds, 100 / 10 + 1 + 2)
	assert_eq([pirate.goods_id, pirate.goods_amount], [-1, 0])
	for item: int in pirate.item_ids:
		assert_eq(item, -1)
	assert_eq(pirate.port_wait_days, 9 + 5)
	assert_eq(
		[
			pirate.status_condition_0,
			pirate.status_condition_1,
			pirate.status_condition_2,
			pirate.status_condition_3,
			pirate.status_condition_4,
			pirate.status_condition_5,
			pirate.status_condition_6,
			pirate.status_condition_7
		],
		[true, false, false, false, true, true, false, false],
		"标志31"
	)
	assert_eq(pirate.strength, (40 + 4) / 5)
	# 海盗新建：首个未用人物，R6国籍、性格2。
	pirate.status_condition_0 = false
	var fresh: Person = ctx.state.person(12)
	fresh.fleet_interaction_eligible = false
	rng = TestSequenceRng.new([0, 1, 3])
	NationRelaunch.run(ctx, rng)
	assert_eq(rng.bounds.slice(0, 4), [2, 2, 6, 16] as Array[int])
	assert_eq(rng.bounds.slice(-2), [3, 10] as Array[int])
	assert_eq([fresh.nation_id, fresh.affinity_group, pirate.admiral_id], [3, 2, 12])
	# 国家新建：R2性格，无R6。
	ctx.state.fleets = [ctx.state.player_fleet(), national]
	assert_true(ctx.services.fleet.fill_world_ship(national.uid, 0, 40, 1))
	var second: Person = ctx.state.person(13)
	second.fleet_interaction_eligible = false
	rng = TestSequenceRng.new([0, 1, 1])
	NationRelaunch.run(ctx, rng)
	assert_eq(rng.bounds.slice(0, 4), [2, 2, 2, 16] as Array[int])
	assert_eq([second.nation_id, second.affinity_group, national.admiral_id], [0, 1, 13])
	ctx.state.fleets.append(pirate)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M08-NATION-C38
func test_unemployed_move_clips_to_port_96() -> void:
	var ctx: FlowContext = _context()
	for person: Person in ctx.state.persons:
		person.fleet_interaction_eligible = true
		person.stationary_unemployed = true
	var rows: Array[Array] = [[6, 1], [7, 95], [8, 99], [9, 50], [10, -1]]
	for row: Array in rows:
		var identifier: int = row[0]
		var ordinal: int = row[1]
		var person: Person = ctx.state.person(identifier)
		person.stationary_unemployed = false
		person.fleet_link = Person.FleetLink.NONE
		person.port_id = -1 if ordinal < 0 else _port_id(ctx, ordinal)
	var rng: TestSequenceRng = TestSequenceRng.new([0, 0, 0, 4, 0, 0, 1])
	NationPersonnel.monthly(ctx, rng)
	assert_eq(rng.bounds, [3, 5, 3, 5, 3, 5, 3] as Array[int], "港FF者不进R3门")
	var ports: Array[int] = []
	for row: Array in rows:
		var identifier: int = row[0]
		ports.append(ctx.state.person(identifier).port_id)
	assert_eq(
		ports,
		(
			[_port_id(ctx, 0), _port_id(ctx, 96), _port_id(ctx, 96), _port_id(ctx, 50), -1]
			as Array[int]
		)
	)


## ACC-M08-NATION-C41
## ACC-M08-NATION-C42
func test_weaker_rival_has_no_gate_draw_and_replace_slot_priority() -> void:
	var fleet: Fleet = Fleet.new()
	for slot: int in 10:
		var ship: FleetShip = FleetShip.new()
		ship.slot = slot
		ship.activity = 1
		ship.raw_ship_index = [50, 45, 47, 45, 60, 61, 62, 63, 64, 49][slot]
		fleet.ships.append(ship)
	assert_eq(NationRivals.replace_slot(fleet), 1, "最小实例，平分取首")
	fleet.ships[3].activity = 0
	assert_eq(NationRivals.replace_slot(fleet), 3, "非活跃槽优先")
	fleet.ships.remove_at(2)
	assert_eq(NationRivals.replace_slot(fleet), 2)
	var kinds: Array[int] = []
	for ordinal: int in 6:
		kinds.append(NationRivals.kind_for(ordinal, fleet))
	assert_eq(kinds, [0, 1, 2, 0, 0, 3] as Array[int])
	var ctx: FlowContext = _fleet_context()
	var rival: Fleet = NationDomain.fleet_at(ctx.state, 1)
	for other: Person in ctx.state.persons:
		if other.id == ctx.state.player.hero_id:
			continue
		other.fleet_link = Person.FleetLink.NONE
		other.fleet_uid = -1
	var person: Person = ctx.state.person(1)
	person.fleet_link = Person.FleetLink.FLEET
	person.fleet_uid = rival.uid
	ctx.state.player_fleet().ships[0].durability = 100
	var rng: TestSequenceRng = TestSequenceRng.new([2])
	NationRivals.ships(ctx, rng)
	assert_eq(rng.bounds, [3] as Array[int], "弱者不取强弱门R3，只取炮型R3")
	assert_eq(rival.ships.size(), 1)
	assert_eq(rival.ships[0].cannon_type, 3)


## ACC-M08-NATION-C43
func test_month_chain_save_load_continues_identically() -> void:
	var first: FlowContext = _fleet_context(true)
	_seven_nations(first)
	_fame(first)
	first.state.meta.persist_content_packs = true
	var periodic: PeriodicFlow = PeriodicFlow.new()
	var result: FlowResult = await periodic.run(first, PeriodicFlow.MONTHLY_STEPS)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), first.data)
	assert_eq(store.save("slot_01", SaveData.capture(first.state, 0)), OK)
	var loaded: GameState = store.load("slot_01").state
	assert_eq(loaded.to_dict(), first.state.to_dict())
	var events: EventBus = EventBus.new()
	var second: FlowContext = FlowContext.new(
		loaded,
		first.data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(loaded, first.data, events)
	)
	var seed: int = first.state.rng.main.seed_state
	result = await periodic.run(first, PeriodicFlow.MONTHLY_STEPS)
	assert_eq(result.kind, FlowResult.Kind.OK)
	result = await PeriodicFlow.new().run(second, PeriodicFlow.MONTHLY_STEPS)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_ne(first.state.rng.main.seed_state, seed, "第二个月确有随机消费")
	assert_eq(loaded.to_dict(), first.state.to_dict(), "读档后继续与不存档继续逐字段一致")
