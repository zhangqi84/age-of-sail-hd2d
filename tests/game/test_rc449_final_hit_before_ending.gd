# 需求：REQ-M13-PRESENT   验收：无（RC-449：RC22 实机导致游戏结束的那次接舷没有演出就转了结局；主导 12-03 定修法）
# 判负（5、7）不出消息、直接返回 GAME_OVER，GameFlow 当帧换结局舞台，海战视图里还没放完的最后一击被结局画面盖住。
# 修法：OutcomeFlow 在 5、7 返回前经演出钩子 outcome_drain 排空海战、单挑视图（只放已排队的演出，不出声、不加画面、
# 帧数 0 不额外等待）。这里核：真组合根里一次接舷杀光水手判负、炮击打沉旗舰判负，换结局舞台那一刻演出已放完；
# 排空期间不接受玩家输入；钩子返回与结算返回同一帧；钩子只在 5、7 调用一次、期间不发音效，其余结果（含胜利）不调用。
extends GutTest

var main: GameMain


func _boot() -> void:
	var packed: PackedScene = load("res://game/main.tscn")
	main = packed.instantiate() as GameMain
	main.injected_data = GameData.load_from(SyntheticData.write_package())
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		fail_test
	)
	add_child_autofree(main)
	await get_tree().process_frame
	await get_tree().process_frame


func after_each() -> void:
	FrameLog.detail_on = false
	FrameLog._steps.clear()


func shown(id: int) -> Dictionary:
	return {"expect": "show_text:" + String(CombatText.message(id).id)}


## 钩子只在判负 5、7 调用一次（帧数 0），期间不发音效；其余结果（胜利 0、4、6 等）不调用，音乐请求照旧。
func test_drain_hook_only_for_defeat_codes_and_silent() -> void:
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
		session.battle.sides[1].units[0].durability = 0
		var cues: Array[String] = []
		var sounds_during: Array[int] = [0]
		var inside: Array[bool] = [false]
		var count_sfx: Callable = func(event: GameEvent) -> void:
			if inside[0] and event.type in [&"audio.sfx", &"audio.sfx_clear"]:
				sounds_during[0] += 1
		session.ctx.events.emitted.connect(count_sfx)
		session.ctx.combat_presentation = func(cue: StringName, data: Dictionary) -> void:
			inside[0] = true
			var frames: int = data.get("frame_count", -1)
			cues.append("%s:%d" % [cue, frames])
			inside[0] = false
		var outcome: BattleOutcome = BattleOutcome.make(code)
		outcome.pre_result = -1
		outcome = await OutcomeFlow.run(session, outcome)
		var expected: Array[String] = []
		if code in [5, 7]:
			expected.append("outcome_drain:0")
		assert_eq(cues, expected, "结果 %d 的演出钩子调用" % code)
		assert_eq(sounds_during[0], 0, "结果 %d 排空期间不发音效" % code)
		var requests: Array[int] = []
		for event: GameEvent in session.ctx.events.history():
			if event.type == &"audio.music":
				var track: int = event.data["track"]
				requests.append(track)
		var music: Array[int] = []
		if code in [0, 4, 6]:
			music = [0x15, 0x11]
		elif code in [5, 7]:
			music = [0x14]
		assert_eq(requests, music, "结果 %d 音乐请求不变" % code)


## 真组合根：敌舰一次接舷杀光我方旗舰水手判负，换结局舞台那一刻接舷演出（绳索、刀光）已放完。
func test_lethal_boarding_plays_before_ending_stage() -> void:
	var probe: Dictionary = await _defeat(false)
	if probe.is_empty():
		return
	var steps: Dictionary = probe["steps"]
	assert_true(steps.has(&"battle_board_rope"), "换结局舞台前接舷绳索已播")
	assert_true(steps.has(&"battle_board_slash"), "换结局舞台前刀光已播")


## 真组合根：敌舰炮击打沉我方旗舰判负，换结局舞台那一刻沉船演出已放完（演出队列已空，见 _defeat）。
func test_lethal_cannon_plays_before_ending_stage() -> void:
	var probe: Dictionary = await _defeat(true)
	if probe.is_empty():
		return
	var sunk: bool = probe["sunk"]
	assert_true(sunk, "前提：我方旗舰被打沉（有沉船演出要放）")


## 搭真组合根的海战，让敌舰对我方旗舰做致命一击（接舷或炮击），照 CombatService 的顺序结算、发 combat.ended，
## 再像 GameFlow 那样当帧换结局舞台。返回换舞台那一刻的分段；顺带核排空期间不接受输入、钩子返回不多停一帧。
func _defeat(cannon: bool) -> Dictionary:
	await _boot()
	var battle: BattleSession = CombatFixture.session([], fail_test)
	main.session.ctx = battle.ctx
	battle.ctx.sfx_wait = main.session.sfx_wait
	var combat: CombatService = battle.services.combat as CombatService
	combat._battle = battle.battle
	main.switch_stage(GameFlow.Phase.SEA)
	var host: CombatViewHost = main.combat_host
	host.speed = 1.0
	battle.ctx.events.emitted.connect(host.on_event)
	var own: BattleUnit = battle.battle.sides[0].units[0]
	var enemy: BattleUnit = battle.battle.sides[1].units[0]
	battle.state.person(enemy.captain_id).swordplay = 0
	battle.state.person(battle.state.player.hero_id).swordplay = 100
	if cannon:
		own.durability = 1
		for direction: int in 6:
			enemy.direction = direction
			if CombatGeometry.can_shoot(enemy, own.position):
				break
		assert_true(CombatGeometry.can_shoot(enemy, own.position), "前提：敌舰能炮击我方旗舰")
	else:
		battle.battle.map.tiles[AiScores.index(enemy.position)] &= ~(0x20 << 1)
		enemy.position = CombatGeometry.neighbor(own.position, 1)
		battle.battle.map.tiles[AiScores.index(enemy.position)] |= 0x20 << 1
		own.crew = 1
	var sunk: Array[bool] = [false]
	var on_sunk: Callable = func(event: GameEvent) -> void:
		if event.type == &"combat.ship_sunk":
			sunk[0] = true
	battle.ctx.events.emitted.connect(on_sunk)
	battle.ctx.events.emit(&"combat.started", {})
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	assert_not_null(view)
	if view == null:
		return {}
	await view.drain_events()
	# 排空期间每帧试着送指令、按确认键：都不该被接受，面板也不在等输入。
	var accepted: Array[int] = [0]
	var waiting: Array[int] = [0]
	var draining: Array[bool] = [false]
	var poke: Callable = func() -> void:
		if not draining[0] or not is_instance_valid(view):
			return
		if view.submit_command(&"wait", 0) or view.submit_command(&"attack", 0):
			accepted[0] += 1
		if is_instance_valid(host.battle_hud) and host.battle_hud.is_waiting():
			waiting[0] += 1
		var enter: InputEventKey = InputEventKey.new()
		enter.keycode = KEY_ENTER
		enter.physical_keycode = KEY_ENTER
		enter.pressed = true
		get_viewport().push_input(enter)
	get_tree().process_frame.connect(poke)
	var hook_done: Array[int] = [-1]
	battle.ctx.combat_presentation = func(cue: StringName, data: Dictionary) -> void:
		draining[0] = cue == &"outcome_drain"
		await main._present_combat_sfx(cue, data)
		if cue == &"outcome_drain":
			draining[0] = false
			hook_done[0] = Engine.get_process_frames()
	FrameLog.detail_on = true
	FrameLog._steps.clear()
	var code: int = -1
	for attempt: int in 20:
		var attacked: bool = await AttackFlow.run(battle, enemy, own)
		assert_true(attacked, "前提：致命一击执行了")
		code = ResultRules.check(battle.battle)
		if code >= 0:
			break
	assert_eq(code, 5, "我方旗舰失能判负")
	var outcome: BattleOutcome = await OutcomeFlow.run(battle, BattleOutcome.make(code))
	var returned: int = Engine.get_process_frames()
	assert_eq(outcome.flow_result.kind, FlowResult.Kind.GAME_OVER)
	battle.ctx.events.emit(
		&"combat.ended", {"result_code": code, "outcome": "defeat", "sunk": 0, "captured": 0}
	)
	var at_switch: Dictionary = FrameLog._steps.duplicate()
	var queue_empty: bool = view._queue.is_empty()
	main.switch_stage(GameFlow.Phase.ENDING)
	get_tree().process_frame.disconnect(poke)
	assert_true(queue_empty, "换结局舞台时海战视图的演出队列已放完")
	assert_eq(hook_done[0], returned, "排空后同一帧结算返回，不多停一帧")
	assert_eq(accepted[0], 0, "排空期间不接受指令")
	assert_eq(waiting[0], 0, "排空期间面板不在等输入")
	for frame: int in 5:
		await get_tree().process_frame
	battle.ctx.events.emitted.disconnect(host.on_event)
	battle.ctx.events.emitted.disconnect(on_sunk)
	return {"steps": at_switch, "sunk": sunk[0]}
