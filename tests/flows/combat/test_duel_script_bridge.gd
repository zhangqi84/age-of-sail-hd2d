# 需求：REQ-M10-DUEL   验收：ACC-M10-DUEL
# M3收尾G组：duel/contracts.json script-interface——E8独立单挑不套海战经验与6/7结算。
extends GutTest


func _context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


func _e8(ctx: FlowContext, original: int) -> FlowResult:
	var nodes: Dictionary = {
		"start":
		{"op": "native", "command": "e8", "args": {"scenario": original}, "successors": ["end"]},
		"end": {"op": "end", "successors": []}
	}
	return await EventRunner.new().run(
		ctx, {"nodes": nodes}, {"id": "test", "scope": "personal", "start": "start"}
	)


## ACC-M10-DUEL-C15
func test_e8_starts_at_hundred_reports_midpoint_and_skips_naval_settlement() -> void:
	var answers: Array[Dictionary] = []
	for turn: int in 20:
		answers.append(
			{
				"expect": "duel_input:duel.attack" if turn % 2 == 0 else "duel_input:duel.defend",
				"choose": 0
			}
		)
	var ctx: FlowContext = _context(answers)
	(ctx.services.combat as CombatService).duel_rules = CombatService.DUEL_CLASSIC
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	hero.swordplay = 100
	hero.battle_level = 30
	hero.battle_exp = 0
	var opponent: Person = ctx.state.person(60)
	opponent.swordplay = 0
	opponent.battle_level = 0
	var calendar: Dictionary = ctx.state.calendar.to_dict()
	var started: Array[Dictionary] = []
	var ended: Array[Dictionary] = []
	var listener: Callable = func(event: GameEvent) -> void:
		if event.type == &"combat.duel_started":
			started.append(event.data)
		elif event.type == &"combat.duel_ended":
			ended.append(event.data)
	ctx.events.emitted.connect(listener)
	var result: FlowResult = await _e8(ctx, 60)
	ctx.events.emitted.disconnect(listener)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(started.size(), 1)
	var naval: bool = started[0].naval
	var mode: int = started[0].mode
	var side: int = started[0].player_side
	assert_false(naval)
	assert_eq(mode, 1)
	assert_eq(side, 0)
	# 不领海战经验、不写6/7；余额留给selector6读取。
	assert_eq(hero.battle_exp, 0)
	var code: int = ended[0].result_code
	assert_eq(code, 0)
	var balance: int = ended[0].balance
	assert_gt(balance, 100)
	var combat: CombatService = ctx.services.combat
	assert_eq(combat.get_duel_balance(ctx), balance)
	# 单挑交换不推进模拟时间。
	assert_eq(ctx.state.calendar.to_dict(), calendar)


## ACC-M10-DUEL-C23
func test_e8_without_combat_service_consumes_no_random() -> void:
	var ctx: FlowContext = _context([])
	ctx.services.combat = null
	ctx.rng.main.set_trace(true)
	var before: Dictionary = ctx.state.to_dict()
	var result: FlowResult = await _e8(ctx, 60)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.rng.main.trace().size(), 0)
	assert_eq(ctx.state.to_dict(), before)
