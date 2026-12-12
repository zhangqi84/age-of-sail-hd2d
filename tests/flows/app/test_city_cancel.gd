# 需求：REQ-M11-APP、REQ-M05-CITY   验收：ACC-M11-APP、ACC-M05-CITY
# #273：真实城市取消不能结束主循环；测试结束使用显式平台退出，不能借用取消。
extends GutTest

var completed: bool = false
var returned: FlowResult


class CancelMoveInput:
	extends ScriptedInteraction
	var session: GameSession
	var tree: SceneTree
	var calls: int = 0
	var before_cancel: Dictionary
	var after_cancel: Dictionary

	func city_input() -> CityCommand:
		calls += 1
		if calls == 1:
			before_cancel = session.ctx.state.to_dict()
		if calls == 3:
			after_cancel = session.ctx.state.to_dict()
		await tree.process_frame
		var command: CityCommand = CityCommand.new()
		if calls <= 2:
			command.cancelled = true
		elif calls == 3:
			command.action = &"move"
			command.value = 1
		else:
			# 只终止测试的活动协程，模拟退出保护点的 owner 失效顺序。
			session.abandon_for_quit()
			command.cancelled = true
		return command


class ResultCity:
	extends CityService
	var answer: FlowResult
	var calls: int = 0

	func run_walk(_ctx: FlowContext, _port: int) -> CityExit:
		calls += 1
		# 旧代码未知 phase 会重试同一阶段；第二次明确回标题使红测也有界。
		if calls > 1:
			return CityExit.interrupted(FlowResult.make(FlowResult.Kind.RETURN_TO_TITLE))
		return CityExit.interrupted(answer)


class UnavailableInput:
	extends ScriptedInteraction
	var ctx: FlowContext
	var calls: int = 0

	func city_input() -> CityCommand:
		calls += 1
		if calls > 1:
			ctx.state = GameState.new()  # 红测保险：若错误重试，明确使旧 owner 失效。
		var command: CityCommand = CityCommand.new()
		command.action = &"unavailable"
		command.cancelled = true
		return command


class MissingCityInput:
	extends ScriptedInteraction
	var calls: int = 0
	var ctx: FlowContext

	func city_input() -> CityCommand:
		calls += 1
		if calls > 1:
			ctx.state = GameState.new()  # 若错误重试则有界终止，不能把红测变成忙循环。
		return null


func before_each() -> void:
	completed = false
	returned = null
	Diagnostics.clear()


func _session(input: Interaction, start_phase: int = GameFlow.Phase.PORT) -> GameSession:
	var session: GameSession = GameSession.new(
		GameData.load_from(CityFixture.package()), input, EventBus.new()
	)
	assert_true(session.reset_title())
	session.ctx.state.world.current_port_id = 0
	session.save_store = SaveStore.new(MemorySaveBackend.new(), session.data, session.events)
	var entered: Array[bool] = [false]
	var owner: WeakRef = weakref(session)
	session.events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type == &"app.phase_changed" and not entered[0]:
				entered[0] = true
				var active: GameSession = owner.get_ref()
				GameFlow.change(active, start_phase)
	)
	return session


func _run(session: GameSession) -> void:
	returned = await GameFlow.run(session)
	completed = true


func _wait_finished(session: GameSession) -> void:
	for frame: int in 20:
		if completed:
			return
		await get_tree().process_frame
	if not completed:
		session.abandon_for_quit()
		fail_test("主循环未在显式退出后结束")


func test_cancel_twice_then_move_stays_in_game_until_explicit_quit() -> void:
	var input: CancelMoveInput = CancelMoveInput.new([], fail_test)
	input.tree = get_tree()
	var session: GameSession = _session(input)
	input.session = session
	_run(session)
	for frame: int in 10:
		if completed or input.calls >= 3:
			break
		await get_tree().process_frame
	assert_false(completed, "普通取消后 GameFlow 必须仍等待城市输入")
	assert_gte(input.calls, 3)
	assert_eq(input.after_cancel, input.before_cancel, "取消不改变完整状态和三个随机源")
	await _wait_finished(session)
	assert_eq(returned.value, 0x80)
	assert_eq(session.phase, GameFlow.Phase.QUIT)
	var moved: int = 0
	for event: GameEvent in session.events.history():
		if event.type == &"city.moved":
			moved += 1
	assert_eq(moved, 1, "取消后的真实方向输入仍可移动")
	input.session = null


func test_unhandled_results_recover_to_title_with_diagnostic_instead_of_returning() -> void:
	for kind: FlowResult.Kind in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
		var input: ScriptedInteraction = ScriptedInteraction.new(
			[
				{"expect": "app.title", "choose": 3},
				{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
			],
			fail_test
		)
		var session: GameSession = _session(input)
		var city: ResultCity = ResultCity.new()
		city.answer = FlowResult.make(kind)
		session.ctx.services.city = city
		var result: FlowResult = await GameFlow.run(session)
		assert_eq(result.value, 0x80)
		assert_eq(session.phase, GameFlow.Phase.QUIT)
		assert_eq(city.calls, 1)
		assert_eq(input.remaining(), 0)
		assert_true(
			Diagnostics.history().any(
				func(row: Dictionary) -> bool: return row.code == &"app.phase_unhandled_result"
			)
		)


func test_unknown_phase_result_is_not_retried_silently() -> void:
	var input: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		fail_test
	)
	var session: GameSession = _session(input)
	var city: ResultCity = ResultCity.new()
	city.answer = FlowResult.make()
	city.answer.data["phase"] = "unknown"
	session.ctx.services.city = city
	var result: FlowResult = await GameFlow.run(session)
	assert_eq(result.value, 0x80)
	assert_eq(city.calls, 1)
	assert_true(
		Diagnostics.history().any(
			func(row: Dictionary) -> bool: return row.code == &"app.phase_unknown_target"
		)
	)


func test_invalid_phase_and_missing_result_recover_explicitly() -> void:
	for invalid_phase: bool in [false, true]:
		var input: ScriptedInteraction = ScriptedInteraction.new(
			[
				{"expect": "app.title", "choose": 3},
				{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
			],
			fail_test
		)
		var session: GameSession = _session(input, 777 if invalid_phase else GameFlow.Phase.PORT)
		var city: ResultCity = ResultCity.new()
		session.ctx.services.city = city
		var result: FlowResult = await GameFlow.run(session)
		assert_eq(result.value, 0x80)
		assert_eq(session.phase, GameFlow.Phase.QUIT)
		assert_eq(city.calls, 0 if invalid_phase else 1)
		var expected: StringName = (
			&"app.phase_invalid" if invalid_phase else &"app.phase_missing_result"
		)
		assert_true(
			Diagnostics.history().any(func(row: Dictionary) -> bool: return row.code == expected)
		)


func test_frozen_recording_end_is_explicit_and_not_an_interior_cancel() -> void:
	var input: ScenarioInteraction = ScenarioInteraction.new(
		[{"expect": "city_input", "cancelled": true}, {"expect": "city_input", "cancelled": true}],
		fail_test,
		get_tree()
	)
	var boundaries: Array[int] = []
	input.recording_end = func() -> void: boundaries.append(input.answer_index)
	assert_true((await input.city_input()).cancelled)
	assert_true(boundaries.is_empty(), "录制中途的取消不能结束场景")
	assert_true((await input.city_input()).cancelled)
	assert_eq(boundaries, [2] as Array[int])
	input.recording_end = Callable()


func test_missing_city_view_returns_diagnostic_without_spinning_on_cancel() -> void:
	var input: UnavailableInput = UnavailableInput.new([], fail_test)
	var session: GameSession = _session(input)
	input.ctx = session.ctx
	var result: CityExit = await session.ctx.services.city.run_walk(session.ctx, 0)
	assert_eq(result.kind, CityExit.Kind.INTERRUPTED)
	assert_eq(result.flow_result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(input.calls, 1)
	assert_true(
		Diagnostics.history().any(
			func(row: Dictionary) -> bool: return row.code == &"city.input_unavailable"
		)
	)
	input.ctx = null


func test_missing_city_answer_reaches_unavailable_exit_without_retry() -> void:
	var input: MissingCityInput = MissingCityInput.new([], fail_test)
	var session: GameSession = _session(input)
	input.ctx = session.ctx
	var result: CityExit = await session.ctx.services.city.run_walk(session.ctx, 0)
	assert_eq(input.calls, 1)
	assert_eq(result.kind, CityExit.Kind.INTERRUPTED)
	assert_eq(result.flow_result.kind, FlowResult.Kind.CANCELLED)
	assert_true(
		Diagnostics.history().any(
			func(row: Dictionary) -> bool: return row.code == &"ui.missing_answer"
		)
	)
	assert_true(
		Diagnostics.history().any(
			func(row: Dictionary) -> bool: return row.code == &"city.input_unavailable"
		)
	)
	input.ctx = null
