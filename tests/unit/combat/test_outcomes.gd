# 需求：REQ-M10-RESULT   验收：ACC-M10-RESULT
# 十种结算码独立路径；普通外交另由test_diplomacy验证。
extends GutTest


func shown(id: int) -> Dictionary:
	return {"expect": "show_text:" + String(CombatText.message(id).id)}


## ACC-M10-RESULT-C03、ACC-M10-RESULT-C07
func test_all_result_codes_keep_terminal_and_log_boundaries() -> void:
	for code: int in 10:
		var answers: Array[Dictionary] = []
		match code:
			0, 4, 6:
				answers = [shown(833), shown(560)]
				if code != 0:
					answers.append(shown(831))
			1:
				answers = [shown(563)]
			2:
				answers = [shown(565), shown(835)]
			3:
				answers = [shown(564)]
			9:
				answers = [shown(566)]
		var session: BattleSession = CombatFixture.session(answers, fail_test)
		session.services.story = StoryService.new()
		session.services.world = null
		# 无可俘获船，仍执行现金奖励；与支持舰队不混合。
		session.battle.sides[1].units[0].durability = 0
		session.battle.sides[0].units[0].ammunition = 7
		var outcome: BattleOutcome = BattleOutcome.make(code)
		outcome.pre_result = -1
		outcome = await OutcomeFlow.run(session, outcome)
		assert_eq(session.state.inventories[0].ammunition, 7, "code%d剩弹" % code)
		assert_eq(
			outcome.flow_result.kind,
			FlowResult.Kind.GAME_OVER if code in [5, 7] else FlowResult.Kind.OK,
			"code%d终止" % code
		)
		assert_eq(session.battle.log.size(), 0 if code in [5, 7, 8] else 1, "code%d日志" % code)
		var requests: Array[int] = []
		for event: GameEvent in session.ctx.events.history():
			if event.type == &"audio.music":
				var track: int = event.data["track"]
				requests.append(track)
		var expected: Array[int] = []
		if code in [0, 4, 6]:
			expected = [0x15, 0x11]
		elif code in [5, 7]:
			expected = [0x14]
		assert_eq(requests, expected, "中文15879十结果音乐边界%d" % code)


## ACC-M10-RESULT-C05
func test_defeat_does_not_release_ship_or_run_post_hook() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	session.state.player_fleet().ships[0].activity = 0
	var ship: Ship = session.state.ships[0]
	var before: Dictionary = ship.to_dict()
	var result: BattleOutcome = await OutcomeFlow.run(session, BattleOutcome.make(5))
	assert_eq(result.flow_result.kind, FlowResult.Kind.GAME_OVER)
	assert_eq(ship.to_dict(), before)


## ACC-M10-RESULT-C04
func test_cancel_eight_releases_lost_ship_and_preserves_identity() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	session.services.world = null
	session.services.story = StoryService.new()
	session.state.player_fleet().ships[0].activity = 0
	var ship: Ship = session.state.ships[0]
	var uid: int = ship.uid
	await OutcomeFlow.run(session, BattleOutcome.make(8))
	assert_same(session.state.ship(uid), ship)
	assert_eq(ship.type_id, -1)
	assert_eq(session.battle.log.size(), 0)
