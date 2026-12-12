# 需求：REQ-M10-RESULT   验收：ACC-M10-RESULT
# #80评审10：真实外交/剧情接入的结算路径与返港失败诊断。
extends GutTest


class HomeWorld:
	extends WorldService
	var home_calls: Array[int] = []
	var home_ok: bool = true

	func send_battle_fleet_home(uid: int) -> bool:
		home_calls.append(uid)
		return home_ok


func _session(answers: Array[Dictionary] = []) -> BattleSession:
	var session: BattleSession = CombatFixture.session(answers, fail_test)
	session.state.person(session.state.player.hero_id).nation_id = 0
	session.state.nations.clear()
	for id: int in 7:
		var row: NationState = NationState.new()
		row.id = id
		row.relations.assign([50, 50, 50, 50, 50, 50, 50])
		row.blockaded.assign([false, false, false, false, false, false, false])
		row.allied.assign([false, false, false, false, false, false, false])
		row.target_nation = -1
		session.state.nations.append(row)
	var fame: HeroFame = HeroFame.new()
	fame.id = session.state.player.hero_id
	fame.relations.assign([100, 100, 100, 100, 100, 100, 100])
	session.state.hero_fame.assign([fame])
	session.state.settings.enabled_option_6 = true
	var story: StoryService = StoryService.new()
	for scope: String in ["personal", "public"]:
		story.scripts.append(
			{
				"pack": "original",
				"hero_id": 0 if scope == "personal" else -1,
				"script":
				{
					"entries":
					[
						{
							"id": scope,
							"scope": scope,
							"chapter": 0,
							"section": 0,
							"trigger": {"kind": "battle_after", "params": {"opponent_context": 0}},
							"start": "end"
						}
					],
					"nodes": {"end": {"op": "end", "successors": []}}
				}
			}
		)
	session.services.story = story
	return session


func _entries(session: BattleSession) -> Array[String]:
	var entries: Array[String] = []
	for event: GameEvent in session.ctx.events.history():
		if event.type == &"story.event_started":
			entries.append(event.data.entry)
	return entries


## ACC-M10-RESULT-C04、ACC-M10-RESULT-C07
func test_eight_runs_even_diplomacy_and_both_real_a2_banks() -> void:
	var session: BattleSession = _session()
	var expected: GameRng = GameRng.create_main(session.ctx.rng.main.seed_state)
	var relation: int = 50 - expected.roll(5, &"test") - 3
	await OutcomeFlow.run(session, BattleOutcome.make(8))
	assert_eq((session.services.world as WorldService).get_relation(0, 1), relation)
	assert_eq(_entries(session), ["public", "personal"])
	assert_eq(session.battle.log.size(), 0)


## ACC-M10-RESULT-C05
func test_five_and_seven_stop_before_diplomacy_and_a2() -> void:
	for code: int in [5, 7]:
		var session: BattleSession = _session()
		var seed: int = session.ctx.rng.main.seed_state
		var outcome: BattleOutcome = await OutcomeFlow.run(session, BattleOutcome.make(code))
		assert_eq(outcome.flow_result.kind, FlowResult.Kind.GAME_OVER)
		assert_eq((session.services.world as WorldService).get_relation(0, 1), 50)
		assert_eq(_entries(session), [])
		assert_eq(session.ctx.rng.main.seed_state, seed)


## ACC-M10-RESULT-C17
func test_nine_checks_both_return_home_gates_and_diagnoses_failure() -> void:
	for status40: bool in [false, true]:
		for objective: int in [0, 7]:
			var session: BattleSession = _session(
				[{"expect": "show_text:" + String(CombatText.message(566).id)}]
			)
			var world: HomeWorld = HomeWorld.new(
				session.state, session.ctx.data, session.ctx.events
			)
			world.home_ok = false
			session.services.world = world
			var enemy: Fleet = session.state.fleet(session.battle.sides[1].fleet_uid)
			enemy.status_condition_6 = status40
			enemy.objective = objective
			Diagnostics.clear()
			await OutcomeFlow.run(session, BattleOutcome.make(9))
			var expected: bool = not status40 and objective != 7
			assert_eq(world.home_calls.size(), 1 if expected else 0)
			var failures: int = 0
			for record: Dictionary in Diagnostics.history():
				if record.code == &"combat.send_home_failed":
					failures += 1
			assert_eq(failures, 1 if expected else 0)
