# 验收：无（A4 结局演出 core 侧，主导 11-14 派：名牌认人、已看标记、回标题短讯、统计卡结构化字段）
# 核对：结局前存档写成才挂短讯并在进标题时发出一次；放完才算看过；统计卡数值同整句统计；结局名牌经 StageResolver。
extends GutTest


func _session(answers: Array[Dictionary]) -> GameSession:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var lines: Dictionary = {}
	for hero: int in range(6):
		lines[str(hero)] = [_line("route.%d" % hero, "upper")]
	data._ending_sequences = {
		"routes": lines,
		"history": [_line("history", "narration")],
		"extra_175d": [_line("duke", "lower")]
	}
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new(answers, fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	session.save_store = SaveStore.new(MemorySaveBackend.new())
	session.timestamp_clock = func() -> int: return 123
	return session


func _line(identifier: String, layout: String) -> Dictionary:
	return {"text_id": "test:" + identifier, "layout": layout, "image": -1}


## A4 结-13：主线、爵位到顶结局前存档写成才挂回标题短讯；取消存档不挂，退休（存档不能继续）不挂。
## 进标题时 TitleFlow 发 app.title_notice 后清空。
func test_a4_title_notice_only_after_written_main_or_duke_save() -> void:
	for param: int in [0, 0x0f]:
		var session: GameSession = _session(
			[
				{"expect": "show_text:" + String(EndingFlow.SAVE_MESSAGE)},
				{"expect": "app.save", "choose": 0},
				{"expect": "confirm:ui:save.new_confirm", "choose": 1},
				{"expect": "app.title", "choose": 1},
			]
		)
		session.ending_presenter = func(_spec: Dictionary) -> bool: return true
		await EndingFlow.run(session, FlowResult.make(FlowResult.Kind.GAME_OVER, param))
		assert_not_null(session.title_notice, "参数 %d 存过档" % param)
		if session.title_notice == null:
			continue
		assert_eq(session.title_notice.id, &"ui:title.notice.ending_save")
		var save_menu: SaveMenuSpec = (session.interaction as ScriptedInteraction).menus[0]
		assert_eq(save_menu.title.id, &"ui:ending.save.title", "结局前保存换标题")
		assert_eq(save_menu.note.id, &"ui:ending.save.note")
		session.ctx.events.set_history_enabled(true)
		await _title_once(session)
		assert_null(session.title_notice, "发出后清空")
		var notices: Array[TextRef] = []
		for event: GameEvent in session.ctx.events.history():
			if event.type == &"app.title_notice":
				var text: TextRef = event.data["text"]
				notices.append(text)
		assert_eq(notices.size(), 1)
	var cancelled: Array[Dictionary] = [
		{"expect": "show_text:" + String(EndingFlow.SAVE_MESSAGE)},
		{"expect": "app.save", "cancelled": true},
	]
	var retired: Array[Dictionary] = [
		{"expect": "show_text:" + str(EndingFlow.TERMINAL_MESSAGES[0x10])},
		{"expect": "app.save", "choose": 0},
		{"expect": "confirm:ui:save.new_confirm", "choose": 1},
	]
	for param: int in [0, 0x10]:
		var session: GameSession = _session(cancelled if param == 0 else retired)
		session.ending_presenter = func(_spec: Dictionary) -> bool: return true
		await EndingFlow.run(session, FlowResult.make(FlowResult.Kind.GAME_OVER, param))
		assert_null(session.title_notice, "参数 %d：没存或存档不能继续" % param)


func _title_once(session: GameSession) -> void:
	await TitleFlow.run(session)


## A4：放完才算看过（发 app.ending_seen，键按种类）；演出被中途结束不发。
func test_a4_ending_seen_only_when_presentation_completes() -> void:
	var cases: Array[Array] = [[0, true, "main_0"], [3, true, "main_3"], [0x0f, true, "ennobled"]]
	cases.append([0x10, true, "retired"])
	cases.append([0, false, ""])
	for entry: Array in cases:
		var param: int = entry[0]
		var completed: bool = entry[1]
		var first: String = (
			str(EndingFlow.TERMINAL_MESSAGES[0x10])
			if param == 0x10
			else String(EndingFlow.SAVE_MESSAGE)
		)
		var session: GameSession = _session(
			[{"expect": "show_text:" + first}, {"expect": "app.save", "cancelled": true}]
		)
		session.ctx.events.set_history_enabled(true)
		var keys: Array[String] = []
		session.ending_presenter = func(spec: Dictionary) -> bool:
			keys.append(str(spec["key"]))
			return completed
		await EndingFlow.run(session, FlowResult.make(FlowResult.Kind.GAME_OVER, param))
		var seen: Array[String] = []
		for event: GameEvent in session.ctx.events.history():
			if event.type == &"app.ending_seen":
				seen.append(str(event.data["key"]))
		var expected: String = entry[2]
		assert_eq(seen, [expected] as Array[String] if completed else [] as Array[String])
		assert_eq(keys.size(), 1)
		if completed:
			assert_eq(keys[0], expected)


## A4 结-11：生涯结局 spec 带统计卡；数值与整句统计同一组数字，金额拆金块金币，只读。
func test_a4_career_card_rows_match_statistics() -> void:
	var session: GameSession = _session([])
	var state: GameState = session.ctx.state
	state.player.money = 3_012_480
	state.player.bank_hundreds = 800
	state.player.bank_remainder = 0
	var before: Dictionary = state.to_dict()
	var card: Dictionary = EndingFlow.career_card(session.ctx, state, 0x10)
	assert_eq(state.to_dict(), before, "只读")
	var date: TextRef = card["date"]
	assert_eq(date.id, &"ui:ending.career.retired")
	var hero: int = card["hero"]
	assert_eq(hero, state.player.hero_id)
	var keys: Array[String] = []
	var values: Dictionary = {}
	for row: Dictionary in card["rows"]:
		var key: String = row["key"]
		keys.append(key)
		var label: TextRef = row["label"]
		assert_eq(label.id, StringName("ui:ending.stats.label." + key))
		values[key] = row["value"]
	assert_eq(
		keys, ["money", "deposit", "debt", "discoveries", "ships", "duration"] as Array[String]
	)
	var money: TextRef = values["money"]
	assert_eq(money.id, DisplayFormat.purse(3_012_480).id, "持有金钱拆金块、金币")
	assert_eq(money.args, DisplayFormat.purse(3_012_480).args)
	var deposit: TextRef = values["deposit"]
	assert_eq(deposit.args, DisplayFormat.purse(80000).args)
	var statistics: Dictionary = {}
	for ref: TextRef in EndingFlow.career_statistics(session.ctx, 0x10):
		statistics[ref.id] = ref.args
	var ships: TextRef = values["ships"]
	var ship_args: Array = statistics[&"ui:ending.stats.ships"]
	assert_eq(ships.args, ship_args)
	var duration: TextRef = values["duration"]
	var duration_args: Array = statistics[&"ui:ending.stats.duration"]
	assert_eq(duration.args, duration_args)
	# 没有爵位不写“没有”；有爵位才出爵位名。
	var fame: HeroFame = null
	for entry: HeroFame in state.hero_fame:
		if entry.id == state.player.hero_id:
			fame = entry
	if fame != null:
		fame.rank = 0
		assert_false(EndingFlow.career_card(session.ctx, state, 0x10).has("rank"), "无爵位不出爵位")
		fame.rank = 1
		assert_true(EndingFlow.career_card(session.ctx, state, 0x10).has("rank"), "有爵位出爵位")
	assert_eq(EndingFlow.ending_key(4, false), "main_4")
	assert_eq(EndingFlow.ending_key(0x18, true), "", "失败结束没有键")


## A4 结-04：结局对白名牌经 StageResolver 认人：主角取首名（改过名用自定义名），配角按图号表，
## 授爵君主取该国君主名人，旁白不挂名牌。
func test_a4_ending_speaker_names() -> void:
	var session: GameSession = _session([])
	var state: GameState = session.ctx.state
	var stage: StageResolver = StageResolver.new()
	var narration: StageCue = stage.ending_line(state, -1)
	assert_eq(narration.kind, StageCue.Kind.NARRATION)
	assert_false(narration.has_name())
	var hero: Person = state.person(0)
	hero.custom_first_name = "阿明"
	var cue: StageCue = stage.ending_line(state, 0)
	assert_eq(cue.kind, StageCue.Kind.HERO if state.player.hero_id == 0 else StageCue.Kind.PERSON)
	assert_eq(str(cue.name), "阿明", "玩家起的名字")
	for image: int in StageResolver.ENDING_NAMES:
		var named: StageCue = stage.ending_line(state, image)
		assert_eq(named.kind, StageCue.Kind.NAMED)
		assert_eq(_name_id(named), StageResolver.ENDING_NAMES[image])
	assert_eq(
		_name_id(stage.ending_line(state, 12)),
		_name_id(stage.ending_line(state, 17)),
		"12、17 都是莱昂·法雷尔公爵"
	)
	var monarch: StageCue = stage.ending_line(state, 6 + 3)
	assert_eq(monarch.kind, StageCue.Kind.NOTABLE)
	for entry: Notable in state.notables:
		if entry.id == DialogPortrait.king_notable(3) and not entry.name_text_id.is_empty():
			assert_eq(_name_id(monarch), StringName(entry.name_text_id))
	assert_eq(stage.ending_line(state, 99).kind, StageCue.Kind.UNKNOWN)


func _name_id(cue: StageCue) -> StringName:
	if not cue.name is TextRef:
		return &""
	var ref: TextRef = cue.name
	return ref.id
