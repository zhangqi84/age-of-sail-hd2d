# 需求：REQ-M08-NPC   验收：ACC-M08-NPC
# NAV-21：与玩家海战后的攻击者返航抽签（中文1FA50..1FA71）；STORY-20：战后结束本tick扫描。夹具同 test_npc.gd。
extends GutTest


class FixedCombat:
	extends CombatService
	var code: int = 4
	var kind: FlowResult.Kind = FlowResult.Kind.OK
	var attackers: Array[int] = []

	func run_battle(_ctx: FlowContext, setup: BattleSetup) -> BattleOutcome:
		attackers.append(setup.attacker_fleet_uid)
		return BattleOutcome.make(code, FlowResult.make(kind))


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var tiles: PackedByteArray = []
	tiles.resize(2160 * 1080)
	data._world_map = WorldMapDef.new(2160, 1080, tiles)
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = -1
	state.player_fleet().world_x = 30
	state.player_fleet().world_y = 30
	for fleet: Fleet in state.fleets:
		fleet.status_condition_0 = fleet == state.player_fleet()
	state.rng.main.set_trace(true)
	state.rng.ext.set_trace(true)
	var events: EventBus = EventBus.new()
	# K10隔离测试显式关闭K12；Services默认已在#72接入真实战斗。
	var services: Services = Services.for_state(state, data, events)
	services.combat = null
	return FlowContext.new(state, data, ScriptedInteraction.new([], fail_test), events, services)


func npc(ctx: FlowContext, slot: int = 1) -> Fleet:
	var fleet: Fleet = Fleet.from_dict(ctx.state.player_fleet().to_dict())
	fleet.uid = 80000 + slot
	fleet.slot = slot
	fleet.admiral_id = 1
	fleet.status_condition_0 = true
	fleet.status_condition_4 = false
	fleet.status_condition_5 = false
	fleet.status_condition_6 = false
	fleet.objective = 9
	fleet.target_x = 40
	fleet.target_y = 40
	fleet.route_filled = [false, false, false, false]
	fleet.route_nodes = [0, 0, 0, 0]
	ctx.state.fleets.append(fleet)
	return fleet


## ACC-M08-NPC-C19
## NAV-21 / 中文1FA50..1FA71：战后攻击者仍活动、不带40、目标不是7时抽一次R3，为0返航。
func test_surviving_attacker_returns_home_when_post_battle_r3_is_zero() -> void:
	var homes: int = 0
	var stays: int = 0
	for attempt: int in 12:
		var ctx: FlowContext = context()
		ctx.services.combat = FixedCombat.new()
		var fleet: Fleet = npc(ctx)
		fleet.objective = 5
		fleet.home_port_id = 1
		ctx.state.calendar.tick = 18
		ctx.state.hero_fame[0].rank = 1
		for skip: int in attempt:
			ctx.rng.main.roll(7, &"test.advance")
		var mark: int = ctx.rng.main.trace().size()
		await EncounterFlow.run(
			ctx, ctx.services.world as WorldService, fleet, ctx.state.player_fleet()
		)
		var draws: Array[RngTraceEntry] = ctx.rng.main.trace().slice(mark)
		assert_eq(draws.size(), 1)
		assert_eq(draws[0].tag, &"world.npc.post_battle_home")
		assert_eq(draws[0].bound, 3)
		if draws[0].value == 0:
			homes += 1
			assert_eq(fleet.objective, 0)
		else:
			stays += 1
			assert_eq(fleet.objective, 5)
	assert_gt(homes, 0)
	assert_gt(stays, 0)


## ACC-M08-NPC-C19
func test_post_battle_return_skips_story40_mode7_inactive_and_non_ok() -> void:
	for case: int in 4:
		var ctx: FlowContext = context()
		var combat: FixedCombat = FixedCombat.new()
		ctx.services.combat = combat
		var fleet: Fleet = npc(ctx)
		fleet.objective = 7 if case == 1 else 5
		fleet.status_condition_6 = case == 0
		fleet.status_condition_0 = case != 2
		if case == 3:
			combat.kind = FlowResult.Kind.GAME_OVER
		ctx.state.calendar.tick = 18
		ctx.state.hero_fame[0].rank = 1
		var mark: int = ctx.rng.main.trace().size()
		await EncounterFlow.run(
			ctx, ctx.services.world as WorldService, fleet, ctx.state.player_fleet()
		)
		assert_eq(ctx.rng.main.trace().size(), mark, "情形%d不抽R3" % case)


## STORY-20 / c2ea-dispatch-context.md §五：近处扫描中与玩家海战后，本tick剩余舰队不再判定；
## 没有开打的遭遇（K12未接入）仍继续扫描后续舰队。
func test_near_scan_stops_after_player_battle() -> void:
	for wired: bool in [true, false]:
		var ctx: FlowContext = context()
		var combat: FixedCombat = FixedCombat.new()
		if wired:
			ctx.services.combat = combat
		var first: Fleet = npc(ctx, 1)
		var second: Fleet = npc(ctx, 2)
		for fleet: Fleet in [first, second]:
			fleet.objective = 4
			fleet.status_condition_6 = true
		ctx.state.calendar.tick = 18
		ctx.state.hero_fame[0].rank = 1
		var result: FlowResult = await NpcFlow.near(ctx, ctx.services.world as WorldService)
		assert_eq(result.kind, FlowResult.Kind.OK)
		if wired:
			assert_eq(combat.attackers, [first.uid] as Array[int], "只打第一场")
			assert_eq(second.objective, 4, "第二支舰队本tick未判定")
		else:
			assert_eq(first.objective, 5)
			assert_eq(second.objective, 5, "未开打时继续扫描第二支舰队")
