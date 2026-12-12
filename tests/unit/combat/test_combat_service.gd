# 需求：REQ-M10-COMMAND   验收：ACC-M10-COMMAND
# 真实K12服务编排 + 合成状态；不把人工场景当原版完整回放。
extends GutTest


func setup_of(session: BattleSession) -> BattleSetup:
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = session.battle.sides[0].fleet_uid
	setup.defender_fleet_uid = session.battle.sides[1].fleet_uid
	setup.terrain_samples.resize(36)
	var player: Fleet = session.state.player_fleet()
	var enemy: Fleet = session.state.fleet(setup.defender_fleet_uid)
	player.world_x = 100
	player.world_y = 100
	enemy.world_x = 101
	enemy.world_y = 100
	player.heading = 0
	enemy.heading = 0
	session.services.story = StoryService.new()
	return setup


## ACC-M10-INIT-C26、ACC-M10-RESULT-C02、ACC-M10-RESULT-C38、ACC-M10-COMMAND-C34
func test_full_service_runs_one_round_then_night_and_clears_transient_state() -> void:
	var session: BattleSession = CombatFixture.session(
		[
			{"expect": "show_text:dos-zh:MESSAGE.DAT:byte:00005B62"},
			{"expect": "show_text:dos-zh:MESSAGE.DAT:byte:00005B97"},
			{"expect": "battle_input:combat.command", "action": "wait"},
			{"expect": "confirm:dos-zh:MESSAGE.DAT:byte:0000578E", "choose": 1},
			{"expect": "show_text:dos-zh:MESSAGE.DAT:byte:00003EC9"}
		],
		fail_test
	)
	var setup: BattleSetup = setup_of(session)
	session.state.calendar.tick = 62
	# 按真实采用状态方式重建日历，不把20时隙旧调度器当62的新会话。
	session.services.calendar = CalendarService.new(session.state)
	var service: CombatService = session.services.combat as CombatService
	var result: BattleOutcome = await service.run_battle(session.ctx, setup)
	assert_eq(result.result_code, 1)
	assert_eq(result.flow_result.kind, FlowResult.Kind.OK)
	assert_eq(session.state.calendar.tick, 63)
	assert_null(service.get_battle_state())
	var rounds: int = 0
	for event: GameEvent in session.ctx.events.history():
		if event.type == &"combat.round":
			rounds += 1
	assert_eq(rounds, 40)
	var kinds: Array[StringName] = []
	for event: GameEvent in session.ctx.events.history():
		kinds.append(event.type)
	assert_has(kinds, &"combat.started")
	assert_lt(kinds.find(&"combat.preparing"), kinds.find(&"combat.started"))
	assert_eq(kinds[-1], &"combat.ended")


## ACC-M10-RESULT-C18
func test_pre_f8_occurs_after_initial_random_but_before_dialogue() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var setup: BattleSetup = setup_of(session)
	session.state.settings.enabled_option_6 = true
	session.services.story.scripts = [
		{
			"pack": "original",
			"hero_id": session.state.player.hero_id,
			"script":
			{
				"entries":
				[
					{
						"id": "cancel",
						"scope": "personal",
						"chapter": 0,
						"section": 0,
						"trigger": {"kind": "battle_before", "params": {"opponent_context": 1}},
						"start": "end"
					}
				],
				"nodes": {"end": {"op": "native", "command": "f8", "args": {}, "successors": []}}
			}
		}
	]
	session.ctx.rng.main.set_trace(true)
	var service: CombatService = session.services.combat as CombatService
	var result: BattleOutcome = await service.run_battle(session.ctx, setup)
	assert_eq(result.result_code, 8)
	assert_eq(result.flow_result.kind, FlowResult.Kind.OK)
	assert_eq(result.pre_result, -1)
	var tags: Array[StringName] = []
	for entry: RngTraceEntry in session.ctx.rng.main.trace():
		tags.append(entry.tag)
	assert_true(tags.has(&"combat.wind_strength"))
	assert_true(tags.has(&"combat.wind_direction"))
	assert_false(tags.has(&"combat.pre_flee"))
	assert_eq(session.state.calendar.tick, 20)


## ACC-M10-INIT-C22
func test_invalid_setup_rejects_before_random_or_state_write() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var service: CombatService = session.services.combat as CombatService
	var before: Dictionary = session.state.to_dict()
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = session.state.player_fleet().uid
	setup.defender_fleet_uid = setup.attacker_fleet_uid
	var result: BattleOutcome = await service.run_battle(session.ctx, setup)
	assert_eq(result.flow_result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(session.state.to_dict(), before)


## ACC-M10-RESULT-C38、ACC-M10-COMMAND-C44
func test_started_listener_replacement_does_not_touch_new_state_or_call_ui() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var setup: BattleSetup = setup_of(session)
	var replacement: BattleSession = CombatFixture.session([], fail_test)
	var before: Dictionary = replacement.state.to_dict()
	session.ctx.events.emitted.connect(
		func(event: GameEvent) -> void:
			# 开战入口发的是 combat.preparing（combat.started 改在战前对话选定交战之后发）。
			if event.type == &"combat.preparing":
				session.ctx.state = replacement.state
				session.ctx.services = replacement.services
	)
	var service: CombatService = session.services.combat as CombatService
	var result: BattleOutcome = await service.run_battle(session.ctx, setup)
	assert_eq(result.flow_result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(replacement.state.to_dict(), before)
	assert_null(service.get_battle_state())
	for connection: Dictionary in session.ctx.events.emitted.get_connections():
		var callback: Callable = connection["callable"]
		session.ctx.events.emitted.disconnect(callback)


## ACC-M10-COMMAND-C45
func test_missing_attack_captain_rejects_before_random_and_damage() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var attacker: BattleUnit = session.battle.sides[0].units[0]
	var target: BattleUnit = session.battle.sides[1].units[0]
	target.position = CombatGeometry.neighbor(attacker.position, 0)
	target.captain_id = 99999
	var before: Dictionary = session.state.to_dict()
	assert_false(await AttackFlow.run(session, attacker, target))
	assert_eq(target.crew, 100)
	assert_eq(attacker.crew, 100)
	assert_eq(session.state.to_dict(), before)
	assert_eq(session.result.kind, FlowResult.Kind.CANCELLED)
