# 需求：REQ-M11-APP、REQ-M11-PERSIST、REQ-M12-F4
# 验收：ACC-M11-APP、ACC-M11-PERSIST、ACC-X-F4-ZH、ACC-M12-F4
extends GutTest


class EndingWorld:
	extends WorldService
	var calls: int = 0

	func npc_day_slot(_ctx: FlowContext) -> FlowResult:
		calls += 1
		var result: FlowResult = FlowResult.make(FlowResult.Kind.GAME_OVER, 0)
		result.data["reason"] = "ending"
		return result


class ReplacingTextInteraction:
	extends ScriptedInteraction
	var session_ref: WeakRef
	var replacement: GameState

	func show_text(ref: TextRef) -> Choice:
		var answer: Choice = await super.show_text(ref)
		if ref.id == &"test:route.0":
			var session: GameSession = session_ref.get_ref()
			session.adopt(replacement)
		return answer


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
	var expanded: Array[Dictionary] = []
	for answer: Dictionary in answers:
		expanded.append(answer)
		if (
			str(answer.get("expect", ""))
			in ["show_text:ui:ending.career.ennobled", "show_text:ui:ending.career.retired"]
		):
			for key: String in [
				"title",
				"name",
				"rank",
				"money",
				"deposit",
				"debt",
				"ships",
				"discoveries",
				"duration"
			]:
				expanded.append({"expect": "show_text:ui:ending.stats." + key})
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new(expanded, fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	session.save_store = SaveStore.new(MemorySaveBackend.new())
	session.timestamp_clock = func() -> int: return 123
	return session


func _line(identifier: String, layout: String) -> Dictionary:
	return {"text_id": "test:" + identifier, "layout": layout, "image": -1}


## ACC-M11-PERSIST-C04：仅覆盖本函数明确断言的合成边界。
func test_six_main_routes_save_cancel_still_play_then_return_without_rng_draws() -> void:
	# ACC-X-F4-ZH / ACC-M12-F4：六F4分别746→取消存档→路由→历史→回标题。
	for hero: int in range(6):
		var session: GameSession = _session(
			[
				{"expect": "show_text:" + String(EndingFlow.SAVE_MESSAGE)},
				{"expect": "app.save", "cancelled": true},
				{"expect": "show_text:test:route.%d" % hero, "cancelled": true},
				{"expect": "show_text:test:history"}
			]
		)
		var trigger: FlowResult = FlowResult.make(FlowResult.Kind.GAME_OVER, hero)
		var before: Array[int] = _seeds(session)
		var result: FlowResult = await EndingFlow.run(session, trigger)
		assert_eq(result.kind, FlowResult.Kind.RETURN_TO_TITLE)
		assert_eq(_seeds(session), before)
		assert_false(session.ctx.state.settings.enabled_option_1)
		assert_false(session.ctx.state.settings.enabled_option_6)
		assert_eq((session.interaction as ScriptedInteraction).remaining(), 0)
		# 缺口 #9：无演出层时文字视图同样按原版 END 换曲：对白曲 → 历史前换收尾曲 → 淡出 78h。
		assert_eq(_music_trail(session), ["music:1", "line:0", "music:2", "line:1", "stop:120"])


func _music_trail(session: GameSession) -> Array[String]:
	var trail: Array[String] = []
	for event: GameEvent in session.ctx.events.history():
		var data: Dictionary = event.data
		if event.type == &"audio.music":
			var track: int = data["track"]
			trail.append("music:%d" % track)
		elif event.type == &"audio.stop":
			var fade: int = data["fade_count"]
			trail.append("stop:%d" % fade)
		elif event.type == &"app.ending_line":
			var index: int = data["index"]
			trail.append("line:%d" % index)
	return trail


## ACC-M11-PERSIST-C05：仅覆盖本函数明确断言的合成边界。
func test_ending_save_no_reselect_then_yes_preserves_state_and_resume_point() -> void:
	# ACC-M11-PERSIST：No返回选槽；Yes存档；状态匹配确认写入时状态。
	var session: GameSession = _session(
		[
			{"expect": "show_text:" + String(EndingFlow.SAVE_MESSAGE)},
			{"expect": "app.save", "choose": 0},
			{"expect": "confirm:ui:save.new_confirm", "choose": 0},
			{"expect": "app.save", "choose": 0},
			{"expect": "confirm:ui:save.new_confirm", "choose": 1},
			{"expect": "show_text:test:route.0"},
			{"expect": "show_text:test:history"}
		]
	)
	session.ctx.state.settings.enabled_option_1 = false
	session.ctx.state.settings.enabled_option_6 = false
	session.ctx.state.world.current_port_id = 0
	var before: Dictionary = session.ctx.state.to_dict()
	await EndingFlow.run(session, FlowResult.make(FlowResult.Kind.GAME_OVER, 0))
	var loaded: SaveLoadResult = session.save_store.load("slot_01")
	assert_eq(loaded.error, OK)
	assert_eq(loaded.state.to_dict(), before)
	assert_eq(loaded.data.kind, &"ending")
	assert_eq(loaded.data.resume_point, &"port")
	assert_true(SaveEntryFlow.adopt_loaded(session, loaded))
	assert_false(session.ctx.state.settings.enabled_option_6)
	assert_eq(session.resume_point, &"port")


## ACC-M11-PERSIST-C08：仅覆盖本函数明确断言的合成边界。
func test_duke_masks_and_bound_extra_then_modern_career_card() -> void:
	# ACC-M12-F4：0F只清02；已绑定原籍进入175D并显示现代收尾。
	var session: GameSession = _session(
		[
			{"expect": "show_text:" + String(EndingFlow.SAVE_MESSAGE)},
			{"expect": "app.save", "cancelled": true},
			{"expect": "show_text:test:duke"},
			{"expect": "show_text:ui:ending.career.title"},
			{"expect": "show_text:ui:ending.career.ennobled"}
		]
	)
	session.ctx.state.settings.enabled_option_6 = true
	session.ctx.state.person(session.ctx.state.player.hero_id).nation_id = 0
	await EndingFlow.run(session, FlowResult.make(FlowResult.Kind.GAME_OVER, 0x0f))
	assert_false(session.ctx.state.settings.enabled_option_1)
	assert_true(session.ctx.state.settings.enabled_option_6)
	assert_eq((session.interaction as ScriptedInteraction).remaining(), 0)


func test_failures_show_only_original_terminal_messages_no_save_or_performance() -> void:
	# ACC-M11-APP：18/19/1A单终止消息，无存档/现代生涯卡，直接回标题。
	for param: int in [0x18, 0x19, 0x1a]:
		var session: GameSession = _session(
			[{"expect": "show_text:" + str(EndingFlow.TERMINAL_MESSAGES[param])}]
		)
		var before: Array[int] = _seeds(session)
		var result: FlowResult = await EndingFlow.run(
			session, FlowResult.make(FlowResult.Kind.GAME_OVER, param)
		)
		assert_eq(result.kind, FlowResult.Kind.RETURN_TO_TITLE)
		assert_eq(_seeds(session), before)
		assert_true((session.interaction as ScriptedInteraction).menus.is_empty())


## ACC-M11-PERSIST-C20：原1016及现代新增保存/生涯顺序。
func test_retirement_message_keeps_original_year_end_date_and_offers_save() -> void:
	# ACC-M11-APP / ACC-M04-CLOCK-C07：年已加为53，消息保持1554/12/31。
	var session: GameSession = _session(
		[
			{"expect": "show_text:" + str(EndingFlow.TERMINAL_MESSAGES[0x10])},
			{"expect": "app.save", "cancelled": true},
			{"expect": "show_text:ui:ending.career.title"},
			{"expect": "show_text:ui:ending.career.retired"}
		]
	)
	session.ctx.state.calendar.year_offset = 53
	session.ctx.state.calendar.month = 0
	session.ctx.state.calendar.day = 0
	await EndingFlow.run(session, FlowResult.make(FlowResult.Kind.GAME_OVER, 0x10))
	var input: ScriptedInteraction = session.interaction
	assert_eq(input.texts[0].args.slice(0, 3), [54, 12, 31])
	assert_eq(input.menus.size(), 1)


## ACC-M11-PERSIST-C07：仅覆盖本函数明确断言的合成边界。
func test_f4_battle_unwind_does_not_catch_up_or_write_after_snapshot() -> void:
	# ACC-X-F4-ZH：时隙尚未追赶，战后F4立即返回，GameState逐字段不变。
	var session: GameSession = _session([])
	session.ctx.state.calendar.tick += 5
	var before: Dictionary = session.ctx.state.to_dict()
	var trigger: FlowResult = FlowResult.make(FlowResult.Kind.GAME_OVER, 0)
	trigger.data["reason"] = "ending"
	var result: FlowResult = await session.ctx.services.calendar.finish_battle(session.ctx, trigger)
	assert_same(result, trigger)
	# CombatService与VoyageFlow父层会分别透传同一个结束结果。
	result = await session.ctx.services.calendar.finish_battle(session.ctx, result)
	assert_same(result, trigger)
	assert_eq(session.ctx.state.to_dict(), before)


## ACC-M11-PERSIST-C06：仅覆盖本函数明确断言的合成边界。
func test_ending_save_failure_reports_once_and_still_continues() -> void:
	# ACC-M11-PERSIST：写入失败提示一次，然后照常演出，不重新选槽。
	var session: GameSession = _session(
		[
			{"expect": "show_text:" + String(EndingFlow.SAVE_MESSAGE)},
			{"expect": "app.save", "choose": 0},
			{"expect": "confirm:ui:save.new_confirm", "choose": 1},
			{"expect": "show_text:ui:save.write_failed"},
			{"expect": "show_text:test:route.0"},
			{"expect": "show_text:test:history"}
		]
	)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.fail_write = true
	session.save_store = SaveStore.new(backend)
	var result: FlowResult = await EndingFlow.run(
		session, FlowResult.make(FlowResult.Kind.GAME_OVER, 0)
	)
	assert_eq(result.kind, FlowResult.Kind.RETURN_TO_TITLE)
	assert_eq((session.interaction as ScriptedInteraction).menus.size(), 1)
	assert_true(backend.files.is_empty())


## ACC-M11-PERSIST-C09：仅覆盖本函数明确断言的合成边界。
func test_duke_changed_nationality_still_shows_original_extra() -> void:
	# ACC-M11-APP：现代化改动（RC-200）：改投他国的主角也显示175D授爵五句，仍提供保存与现代收尾。
	var session: GameSession = _session(
		[
			{"expect": "show_text:" + String(EndingFlow.SAVE_MESSAGE)},
			{"expect": "app.save", "cancelled": true},
			{"expect": "show_text:test:duke"},
			{"expect": "show_text:ui:ending.career.title"},
			{"expect": "show_text:ui:ending.career.ennobled"}
		]
	)
	var hero: Person = session.ctx.state.person(session.ctx.state.player.hero_id)
	hero.nation_id = 5
	await EndingFlow.run(session, FlowResult.make(FlowResult.Kind.GAME_OVER, 0x0f))
	assert_eq((session.interaction as ScriptedInteraction).remaining(), 0)
	assert_eq(EndingFlow.duke_nation(hero), 5, "君主头像按现属国")
	hero.nation_id = 9
	var native: int = EndingFlow.DUKE_NATIONALITIES[hero.id]
	assert_eq(EndingFlow.duke_nation(hero), native, "六国外退回原籍")


## ACC-M11-PERSIST-C07：仅覆盖本函数明确断言的合成边界。
func test_strategic_catchup_stops_at_first_f4_without_later_slots() -> void:
	# ACC-X-F4-ZH：战略时隙内海战F4也不能继续处理下一槽。
	var session: GameSession = _session([])
	var world: EndingWorld = EndingWorld.new(session.ctx.state, session.data, session.events)
	session.ctx.services.world = world
	var schedule: DaySchedule = DaySchedule.new()
	schedule.restore(0)
	var before: Dictionary = session.ctx.state.to_dict()
	var result: FlowResult = await schedule.catch_up(session.ctx, 5)
	assert_eq(result.kind, FlowResult.Kind.GAME_OVER)
	assert_eq(world.calls, 1)
	assert_eq(session.ctx.state.to_dict(), before)


func test_ending_catalog_query_returns_independent_copy() -> void:
	# ACC-M11-APP：调用方不能改变已校验的路线表。
	var session: GameSession = _session([])
	var copy: Dictionary = session.data.ending_sequences()
	var routes: Dictionary = copy["routes"]
	routes.clear()
	var original: Dictionary = session.data.ending_sequences()["routes"]
	assert_eq(original.size(), 6)


func _seeds(session: GameSession) -> Array[int]:
	return [
		session.ctx.rng.main.seed_state,
		session.ctx.rng.story.seed_state,
		session.ctx.rng.ext.seed_state
	]


func test_presenter_receives_only_core_spec_and_complete_does_not_replay() -> void:
	var session: GameSession = _session(
		[
			{"expect": "show_text:" + String(EndingFlow.SAVE_MESSAGE)},
			{"expect": "app.save", "cancelled": true}
		]
	)
	var received: Array[Dictionary] = []
	session.ending_presenter = func(spec: Dictionary) -> bool:
		received.append(spec)
		return true
	var result: FlowResult = await EndingFlow.run(
		session, FlowResult.make(FlowResult.Kind.GAME_OVER, 0)
	)
	assert_eq(result.kind, FlowResult.Kind.RETURN_TO_TITLE)
	assert_eq(received.size(), 1)
	assert_eq(received[0].keys(), ["kind", "param", "hero", "key", "lines", "music_switch"])
	assert_eq(str(received[0]["key"]), "main_0")
	var switch_at: int = received[0]["music_switch"]
	assert_eq(switch_at, 1, "路线 1 句之后换收尾曲")
	assert_eq(str(received[0]["kind"]), "main")
	var lines: Array = received[0]["lines"]
	assert_eq(lines.size(), 2)
	for line: Dictionary in lines:
		assert_eq(line.keys(), ["text", "layout", "image"])
		assert_true(line["text"] is TextRef)
		assert_eq(typeof(line["image"]), TYPE_STRING)
	assert_eq((session.interaction as ScriptedInteraction).texts.size(), 1)


func test_presenter_false_returns_title_once_without_replay_or_state_write() -> void:
	var session: GameSession = _session(
		[
			{"expect": "show_text:" + String(EndingFlow.SAVE_MESSAGE)},
			{"expect": "app.save", "cancelled": true}
		]
	)
	var snapshots: Array[Dictionary] = []
	session.ending_presenter = func(_spec: Dictionary) -> bool:
		snapshots.append(session.ctx.state.to_dict())
		return false
	Diagnostics.clear()
	var result: FlowResult = await EndingFlow.run(
		session, FlowResult.make(FlowResult.Kind.GAME_OVER, 0)
	)
	assert_eq(result.kind, FlowResult.Kind.RETURN_TO_TITLE)
	assert_eq(snapshots.size(), 1)
	assert_eq(session.ctx.state.to_dict(), snapshots[0])
	assert_eq((session.interaction as ScriptedInteraction).texts.size(), 1)
	var warnings: int = 0
	for diagnostic: Dictionary in Diagnostics.history():
		if diagnostic["code"] == &"ending.presentation_interrupted":
			warnings += 1
	assert_eq(warnings, 1)
	session.ending_presenter = Callable()


func test_career_presenter_includes_read_only_statistics_for_both_entries() -> void:
	for param: int in [0x0f, 0x10]:
		var first: String = (
			String(EndingFlow.SAVE_MESSAGE)
			if param == 0x0f
			else str(EndingFlow.TERMINAL_MESSAGES[param])
		)
		var session: GameSession = _session(
			[{"expect": "show_text:" + first}, {"expect": "app.save", "cancelled": true}]
		)
		var received: Array[Dictionary] = []
		session.ending_presenter = func(spec: Dictionary) -> bool:
			received.append(spec)
			return true
		var before: Array[int] = _seeds(session)
		await EndingFlow.run(session, FlowResult.make(FlowResult.Kind.GAME_OVER, param))
		assert_eq(received.size(), 1)
		assert_eq(str(received[0]["kind"]), "career")
		var actual_param: int = received[0]["param"]
		assert_eq(actual_param, param)
		var ids: Array[StringName] = []
		var lines: Array = received[0]["lines"]
		for line: Dictionary in lines:
			var ref: TextRef = line["text"]
			ids.append(ref.id)
		for key: String in [
			"title", "name", "rank", "money", "deposit", "debt", "discoveries", "ships", "duration"
		]:
			assert_has(ids, StringName("ui:ending.stats." + key))
		assert_eq(_seeds(session), before)
		assert_eq((session.interaction as ScriptedInteraction).menus.size(), 1)


## ACC-M11-PERSIST-C21：owner替换优先于表现完成结果。
func test_presenter_adopt_overrides_both_true_and_false_completion() -> void:
	for completed: bool in [true, false]:
		for param: int in [0, 0x10]:
			var first: String = (
				String(EndingFlow.SAVE_MESSAGE)
				if param == 0
				else str(EndingFlow.TERMINAL_MESSAGES[param])
			)
			var session: GameSession = _session(
				[{"expect": "show_text:" + first}, {"expect": "app.save", "cancelled": true}]
			)
			var next: GameState = GameState.template_state(session.data)
			var expected: Dictionary = next.to_dict()
			session.ending_presenter = func(_spec: Dictionary) -> bool:
				session.adopt(next)
				return completed
			var result: FlowResult = await EndingFlow.run(
				session, FlowResult.make(FlowResult.Kind.GAME_OVER, param)
			)
			assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
			assert_same(session.ctx.state, next)
			assert_eq(next.to_dict(), expected)
			session.ending_presenter = Callable()


func test_unbound_text_owner_replacement_stops_without_title_reset() -> void:
	var session: GameSession = _session(
		[
			{"expect": "show_text:" + String(EndingFlow.SAVE_MESSAGE)},
			{"expect": "app.save", "cancelled": true}
		]
	)
	var next: GameState = GameState.template_state(session.data)
	var expected: Dictionary = next.to_dict()
	var replace: Callable = func(event: GameEvent) -> void:
		if event.type == &"app.ending_line":
			session.adopt(next)
	session.events.emitted.connect(replace)
	var result: FlowResult = await EndingFlow.run(
		session, FlowResult.make(FlowResult.Kind.GAME_OVER, 0)
	)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_same(session.ctx.state, next)
	assert_eq(next.to_dict(), expected)
	assert_eq((session.interaction as ScriptedInteraction).texts.size(), 1)
	session.events.emitted.disconnect(replace)


func test_career_statistics_values_signed_bank_and_completed_months_do_not_mutate() -> void:
	var session: GameSession = _session([])
	var state: GameState = session.ctx.state
	state.player.money = 12345
	state.player.bank_hundreds = -2
	state.player.bank_remainder = 50
	state.calendar.year_offset = 2
	state.calendar.month = 1
	state.calendar.day = 0
	var initial: Dictionary = session.data.initial_state()
	var initial_calendar: Dictionary = initial["calendar"]
	initial_calendar["year_offset"] = 0
	initial_calendar["month"] = 0
	initial_calendar["day"] = 1
	session.data._initial = initial
	var before: Dictionary = state.to_dict()
	var values: Dictionary = {}
	for ref: TextRef in EndingFlow.career_statistics(session.ctx, 0x0f):
		values[ref.id] = ref.args
	var money: Array = values[&"ui:ending.stats.money"]
	var deposit: Array = values[&"ui:ending.stats.deposit"]
	var debt: Array = values[&"ui:ending.stats.debt"]
	var duration: Array = values[&"ui:ending.stats.duration"]
	assert_eq(money, [12345])
	assert_eq(deposit, [0])
	assert_eq(debt, [150])
	assert_eq(duration, [2, 0])
	assert_eq(state.to_dict(), before)
	state.player.bank_hundreds = 3
	state.player.bank_remainder = 25
	# C2：真实退休状态——年结已把year_offset加到53、月日归零（显示1554/1/1）。
	# 时长按实际日历：起点1501/1/2，经635个完整月；原1016消息仍另报12/31。
	state.calendar.year_offset = 53
	state.calendar.month = 0
	state.calendar.day = 0
	values.clear()
	for ref: TextRef in EndingFlow.career_statistics(session.ctx, 0x10):
		values[ref.id] = ref.args
	deposit = values[&"ui:ending.stats.deposit"]
	debt = values[&"ui:ending.stats.debt"]
	duration = values[&"ui:ending.stats.duration"]
	assert_eq(deposit, [325])
	assert_eq(debt, [0])
	assert_eq(duration, [52, 11])
	assert_eq(EndingFlow.terminal_arguments(state, 0x10).slice(0, 3), [54, 12, 31])


## ACC-M11-PERSIST-C21：实际show_text等待返回时采用新状态。
func test_unbound_show_text_adopt_returns_load_and_preserves_new_state() -> void:
	var session: GameSession = _session([])
	var input: ReplacingTextInteraction = ReplacingTextInteraction.new(
		[
			{"expect": "show_text:" + String(EndingFlow.SAVE_MESSAGE)},
			{"expect": "app.save", "cancelled": true},
			{"expect": "show_text:test:route.0"}
		],
		fail_test
	)
	input.session_ref = weakref(session)
	input.replacement = GameState.template_state(session.data)
	var expected: Dictionary = input.replacement.to_dict()
	session.interaction = input
	session.ctx.ui = UiPort.new(input, session.ctx.rng)
	var result: FlowResult = await EndingFlow.run(
		session, FlowResult.make(FlowResult.Kind.GAME_OVER, 0)
	)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_same(session.ctx.state, input.replacement)
	assert_eq(input.replacement.to_dict(), expected)
	assert_eq(input.texts.size(), 2)


## C6：内容包新增人物ID与终止参数同值时，F4来源仍走主线路线，不误判为终止。
func test_f4_route_for_pack_hero_sharing_terminal_value_is_not_terminal() -> void:
	for param: int in [0x10, 0x18, 0x19, 0x1a]:
		var session: GameSession = _session(
			[
				{"expect": "show_text:" + String(EndingFlow.SAVE_MESSAGE)},
				{"expect": "app.save", "cancelled": true},
				{"expect": "show_text:test:route.%d" % param},
				{"expect": "show_text:test:history"}
			]
		)
		var routes: Dictionary = session.data._ending_sequences["routes"]
		routes[str(param)] = [_line("route.%d" % param, "upper")]
		var trigger: FlowResult = FlowResult.make(FlowResult.Kind.GAME_OVER, param)
		trigger.data["reason"] = "ending"
		var result: FlowResult = await EndingFlow.run(session, trigger)
		assert_eq(result.kind, FlowResult.Kind.RETURN_TO_TITLE)
		assert_eq((session.interaction as ScriptedInteraction).remaining(), 0)
	# 非F4来源的同值参数仍是原版终止。
	var terminal: GameSession = _session(
		[{"expect": "show_text:" + str(EndingFlow.TERMINAL_MESSAGES[0x18])}]
	)
	var terminal_routes: Dictionary = terminal.data._ending_sequences["routes"]
	terminal_routes["24"] = [_line("route.24", "upper")]
	await EndingFlow.run(terminal, FlowResult.make(FlowResult.Kind.GAME_OVER, 0x18))
	assert_eq((terminal.interaction as ScriptedInteraction).remaining(), 0)


## C1：退休存档写终局标记；读回直接重放生涯画面后回标题，不进入游戏阶段。
func test_retirement_save_reload_replays_career_then_returns_title() -> void:
	var played: Array[Dictionary] = [
		{"expect": "show_text:ui:ending.career.title"},
		{"expect": "show_text:ui:ending.career.retired"}
	]
	var script: Array[Dictionary] = [
		{"expect": "show_text:" + str(EndingFlow.TERMINAL_MESSAGES[0x10])},
		{"expect": "app.save", "choose": 0},
		{"expect": "confirm:ui:save.new_confirm", "choose": 1}
	]
	script.append_array(played)
	var session: GameSession = _session(script)
	# 真实退休快照：年结把year_offset加到53、月日归零。
	session.ctx.state.calendar.year_offset = 53
	session.ctx.state.calendar.month = 0
	session.ctx.state.calendar.day = 0
	await EndingFlow.run(session, FlowResult.make(FlowResult.Kind.GAME_OVER, 0x10))
	var loaded: SaveLoadResult = session.save_store.load("slot_01")
	assert_eq(loaded.error, OK)
	assert_eq(loaded.data.kind, &"ending")
	assert_eq(loaded.data.ending, {"param": 0x10, "source": "terminal"})
	var listed: SaveMenuSpec = SaveEntryFlow.build_menu(session, true)
	assert_eq(listed.options[0].label.id, &"ui:save.ending_slot")
	var replay: Array[Dictionary] = [
		{"expect": "app.title", "choose": 0},
		{"expect": "app.load", "choose": 0},
		{"expect": "confirm:ui:save.load_ending_confirm", "choose": 1}
	]
	replay.append_array(played)
	replay.append_array(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		]
	)
	var reader: GameSession = _session(replay)
	reader.save_store = session.save_store
	reader.suspend_checked = true
	var phases: Array[int] = []
	var watch: Callable = func(event: GameEvent) -> void:
		if event.type == &"app.phase_changed":
			var phase: int = event.data["phase"]
			phases.append(phase)
	reader.events.emitted.connect(watch)
	var result: FlowResult = await GameFlow.run(reader)
	reader.events.emitted.disconnect(watch)
	assert_eq(result.value, 0x80)
	assert_eq(
		phases,
		[GameFlow.Phase.TITLE, GameFlow.Phase.ENDING, GameFlow.Phase.TITLE, GameFlow.Phase.QUIT]
	)
	assert_true(reader.ending_resume.is_empty())
	assert_eq((reader.interaction as ScriptedInteraction).remaining(), 0)
	_check_terminal_mark_schema()


## C1用户决定：主线与0F结局存档照原版不写标记，读回按resume_point进入港口/海上继续。
func test_main_and_duke_ending_saves_resume_play_like_original() -> void:
	for param: int in [0, 0x0f]:
		var script: Array[Dictionary] = [
			{"expect": "show_text:" + String(EndingFlow.SAVE_MESSAGE)},
			{"expect": "app.save", "choose": 0},
			{"expect": "confirm:ui:save.new_confirm", "choose": 1}
		]
		if param == 0:
			script.append_array(
				[{"expect": "show_text:test:route.0"}, {"expect": "show_text:test:history"}]
			)
		else:
			script.append_array(
				[
					{"expect": "show_text:test:duke"},
					{"expect": "show_text:ui:ending.career.title"},
					{"expect": "show_text:ui:ending.career.ennobled"}
				]
			)
		var session: GameSession = _session(script)
		session.ctx.state.person(session.ctx.state.player.hero_id).nation_id = 5
		var at_sea: bool = param == 0x0f
		session.ctx.state.world.current_port_id = -1 if at_sea else 0
		var trigger: FlowResult = FlowResult.make(FlowResult.Kind.GAME_OVER, param)
		trigger.data["reason"] = "ending"
		await EndingFlow.run(session, trigger)
		assert_eq((session.interaction as ScriptedInteraction).remaining(), 0)
		var loaded: SaveLoadResult = session.save_store.load("slot_01")
		assert_eq(loaded.error, OK)
		assert_eq(loaded.data.kind, &"ending")
		assert_true(loaded.data.ending.is_empty())
		assert_false(loaded.state.settings.enabled_option_1, "原版清02h保持")
		var listed: SaveMenuSpec = SaveEntryFlow.build_menu(session, true)
		assert_eq(listed.options[0].label.id, &"ui:save.summary")
		assert_true(SaveEntryFlow.adopt_loaded(session, loaded))
		assert_true(session.ending_resume.is_empty())
		assert_null(EndingFlow.replay_trigger(session.ending_resume))
		assert_eq(session.resume_point, &"sea" if at_sea else &"port")


## C1：终局标记为可选字段；普通存档不写该键，非ending或非退休参数带标记视为损坏。
func _check_terminal_mark_schema() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var plain: Dictionary = SaveData.capture(state, 1, &"manual", &"port").to_dict()
	assert_false(plain.has("ending"))
	assert_true(SaveData.from_dict(plain).ending.is_empty())
	var old_ending: Dictionary = SaveData.capture(state, 1, &"ending", &"port").to_dict()
	assert_false(old_ending.has("ending"), "旧结局存档没有标记，照常读取")
	assert_not_null(SaveData.from_dict(old_ending))
	var marked: Dictionary = (
		SaveData.capture(state, 1, &"ending", &"sea", EndingFlow.terminal_mark(0x10)).to_dict()
	)
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(marked))
	var round_trip: SaveData = SaveData.from_dict(parsed)
	assert_eq(round_trip.ending, {"param": 0x10, "source": "terminal"})
	marked["kind"] = "manual"
	assert_null(SaveData.from_dict(marked))
	# 标记只接受退休参数。
	marked["kind"] = "ending"
	marked["ending"] = {"param": 0, "source": "terminal"}
	assert_null(SaveData.from_dict(marked))
