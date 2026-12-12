# 需求：单挑新手引导（local/duel-review/新手引导分镜-甲板读招.md）   验收：无（用户 11-14 RC11 实机反馈回归）
# 出处：用户在 RC11 看到单挑教学“文字说明和底图都是错乱的”。港内剧情单挑（伦敦）进新手引导时，
# 舞台借的是港口街景，教学却讲“把对手逼到他身后的船舷”、陪练是老水手，文字和画面对不上。
# 改为教学期间固定用甲板，教学结束进正式单挑再换回港口街景；接舷单挑一直是甲板。
extends GutTest


func _data() -> GameData:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not DirAccess.dir_exists_absolute(directory):
		pending("真实内容须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	return GameData.load_from(directory)


func _host(data: GameData) -> CombatViewHost:
	var battle_session: BattleSession = CombatFixture.session([], fail_test)
	(battle_session.services.combat as CombatService)._battle = battle_session.battle
	# 里斯本港内：剧情单挑借港口街景。
	var state: GameState = GameState.new_game(data, 0)
	state.world.current_port_id = 0
	battle_session.ctx.data = data
	battle_session.ctx.state = state
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), battle_session.ctx.events
	)
	session.ctx = battle_session.ctx
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var text: GameTextBox = GameTextBox.new()
	add_child_autofree(text)
	var host: CombatViewHost = CombatViewHost.new()
	host.views = ViewSet.new(true)
	add_child_autofree(host)
	host.configure(session, GameInteraction.new(ui, text), ui, ArtResolver.new())
	return host


func _send(host: CombatViewHost, kind: StringName, data: Dictionary) -> Hd2dDuelView:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	host.on_event(message)
	var view: Hd2dDuelView = host.duel as Hd2dDuelView
	await view.drain_events()
	await get_tree().process_frame
	return view


func _roots(view: Hd2dDuelView) -> int:
	var count: int = 0
	for child: Node in view.board.stage.world.get_children():
		if child.name == &"DuelDeck" or child.name == &"CitySideFraming":
			count += 1
	return count


func test_port_story_duel_tutorial_runs_on_deck_then_returns_to_street() -> void:
	var data: GameData = _data()
	if data == null:
		return
	var host: CombatViewHost = _host(data)
	var started: Dictionary = {
		"player_id": 0, "opponent_id": 1, "naval": false, "mode": 0, "player_side": 0
	}
	var view: Hd2dDuelView = await _send(host, &"combat.duel_started", started)
	assert_eq(view.stage_root.name, &"CitySideFraming", "港内剧情单挑开打借港口街景")
	view = await _send(host, &"combat.duel_tutorial", {"active": true, "pack": "old_sailor"})
	assert_eq(view.stage_root.name, &"DuelDeck", "新手引导在甲板上讲（逼到船舷、老水手陪练）")
	assert_eq(_roots(view), 1, "换舞台后只留一个舞台根节点")
	view = await _send(host, &"combat.duel_tutorial", {"active": false, "pack": ""})
	assert_eq(view.stage_root.name, &"CitySideFraming", "教学结束进正式单挑换回港口街景")
	assert_eq(_roots(view), 1, "换回后旧甲板已释放")
	host.clear()
	await get_tree().process_frame


func test_naval_duel_tutorial_stays_on_deck() -> void:
	var data: GameData = _data()
	if data == null:
		return
	var host: CombatViewHost = _host(data)
	var started: Dictionary = {
		"player_id": 0, "opponent_id": 1, "naval": true, "mode": 1, "player_side": 0
	}
	var view: Hd2dDuelView = await _send(host, &"combat.duel_started", started)
	assert_eq(view.stage_root.name, &"DuelDeck")
	view = await _send(host, &"combat.duel_tutorial", {"active": true, "pack": "old_sailor"})
	assert_eq(view.stage_root.name, &"DuelDeck")
	view = await _send(host, &"combat.duel_tutorial", {"active": false, "pack": ""})
	assert_eq(view.stage_root.name, &"DuelDeck", "接舷单挑教学前后都是甲板")
	host.clear()
	await get_tree().process_frame
