# #74：遭遇门属于K10，对话/逃跑/投降与战斗清算委托K12。
class_name EncounterFlow
extends RefCounted


static func run(
	ctx: FlowContext,
	world: WorldService,
	attacker: Fleet,
	target: Fleet,
	remote: bool = false,
	rng: GameRng = null
) -> FlowResult:
	var result: FlowResult = FlowResult.make()
	result.data["encounter_detected"] = true
	# MOD08 exchange 1FA60..1FAAA：判定写入不属于K12；先18..53门，远处玩家直接退出。
	if ctx.state.calendar.tick < 18 or ctx.state.calendar.tick >= 54:
		return result
	if target == ctx.state.player_fleet():
		if remote:
			return result
		if not attacker.status_condition_6 and NpcMissionRules.rank(ctx.state) == 0:
			NpcMissionRules.home(ctx.state, ctx.data, attacker)
			return result
	# mode4→5已在near/far-contact完成；NPC互战仍不冒充玩家海战。
	if ctx.state.player_fleet() not in [attacker, target]:
		NpcAutoBattle.run(ctx, world, attacker, target, remote, rng)
		result.data["npc_auto_battle"] = true
		return result
	if ctx.services.combat == null:
		world.warn_once(&"world.encounter_combat_unwired")
	elif ctx.services.combat is CombatService:
		var setup: BattleSetup = BattleSetup.new()
		setup.attacker_fleet_uid = attacker.uid
		setup.defender_fleet_uid = target.uid
		var owner: GameState = ctx.state
		var outcome: BattleOutcome = await (ctx.services.combat as CombatService).run_battle(
			ctx, setup
		)
		result = outcome.flow_result
		result.data["encounter_detected"] = true
		result.data["battle_result"] = outcome.result_code
		if (
			target == owner.player_fleet()
			and ctx.state == owner
			and result.kind == FlowResult.Kind.OK
		):
			_after_player_battle(ctx, attacker, rng)
		return result
	else:
		world.warn_once(&"world.encounter_contract_unwired")
	ctx.events.emit(
		&"world.encounter_skipped",
		{"attacker_uid": attacker.uid, "target_uid": target.uid, "remote": remote}
	)
	return result


## NAV-21 / 中文1FA50..1FA71：与玩家海战后，攻击者仍活动、不带40、目标不是7时抽R3，为0返航（1FA26）。
static func _after_player_battle(ctx: FlowContext, attacker: Fleet, rng: GameRng) -> void:
	if (
		not attacker.status_condition_0
		or attacker.status_condition_6
		or attacker.objective == 7
		or ctx.state.fleet(attacker.uid) != attacker
	):
		return
	var stream: GameRng = rng if rng != null else NpcFlow.stream(ctx, attacker)
	if stream.roll(3, &"world.npc.post_battle_home") == 0:
		NpcMissionRules.home(ctx.state, ctx.data, attacker)
