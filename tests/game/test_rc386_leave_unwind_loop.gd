# 验收：无（RC-386：酒馆分配水手里“返回标题画面”→“是”：退层取消问句又回到选船，循环退不出，排好的返回命令还留着）
# 退层时同一句问话取消后又问一遍，就答“是”退出去（进度本来就要放弃）；真退不出时清掉排队命令，
# 不会过一阵突然回标题。平时按取消照旧等于“否”。
extends GutTest


class MemoryPlatform:
	extends DesktopPlatformServices
	var backend: MemorySaveBackend = MemorySaveBackend.new()

	func storage() -> SaveBackend:
		return backend


var _main: GameMain
var _leave: LeaveGame
var _done: bool = false
var _size: Vector2i


func before_each() -> void:
	_size = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	_done = false
	_main = GameMain.new()
	_main.views = ViewSet.new()
	_main.content_directory = CityFixture.package()
	_main.injected_data = GameData.load_from(_main.content_directory)
	_main.platform = MemoryPlatform.new()
	_main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		fail_test
	)
	add_child_autofree(_main)
	await wait_process_frames(6)
	var session: GameSession = GameSession.new(
		_main.injected_data, _main.interaction, EventBus.new()
	)
	session.adopt(GameState.from_dict(_main.injected_data.initial_state()))
	session.phase = GameFlow.Phase.PORT
	_main.session = session
	_main.presentation.attach_session(session)
	_leave = _main.presentation.leave_game


func after_each() -> void:
	if is_instance_valid(_main):
		await _main.prepare_shutdown()
	get_tree().root.size = _size
	UiScale.configure(1.0, 100)


func _answer_yes() -> void:
	_leave.ask_title()
	await wait_process_frames(6)
	await RealInput.click_control(get_tree(), _main.presentation.quit_prompt.yes_button())


func _wait_done() -> void:
	for frame: int in 300:
		if _done:
			return
		await get_tree().process_frame


func test_return_title_leaves_crew_distribution() -> void:
	var ctx: FlowContext = _main.session.ctx
	var run: Callable = func() -> void:
		await PubCrewDistributionFlow.run(ctx, 10, false, 5)
		_done = true
	run.call()
	await wait_process_frames(10)
	assert_true(_main.ui.active, "停在选船")
	await _answer_yes()
	await _wait_done()
	assert_true(_done, "退出了分配水手")


func test_return_title_leaves_crew_reassign() -> void:
	var ctx: FlowContext = _main.session.ctx
	var run: Callable = func() -> void:
		await CrewAssignFlow.run_reassign(ctx, ctx.services.fleet, CrewRules.new(4, 60))
		_done = true
	run.call()
	await wait_process_frames(10)
	await _answer_yes()
	await _wait_done()
	assert_true(_done, "退出了水手再分配")


func test_cancel_without_return_still_means_no() -> void:
	var ctx: FlowContext = _main.session.ctx
	var run: Callable = func() -> void:
		await PubCrewDistributionFlow.run(ctx, 10, false, 5)
		_done = true
	run.call()
	for round: int in 4:
		await wait_process_frames(10)
		_main.ui.submit(Choice.cancel())
	await wait_process_frames(10)
	assert_false(_done, "玩家自己取消问句仍是“否”，回到选船")
	_main.ui.submit(Choice.cancel())
	await wait_process_frames(10)
	_main.ui.submit(Choice.answer(1))
	await wait_process_frames(10)


## 怎么取消都重新打开的菜单：放弃之后排好的命令不留着。
func test_giving_up_clears_queued_command() -> void:
	var loop: Callable = func() -> void:
		while not _done:
			await _main.interaction.choose(MenuSpec.make(&"test.sticky", _options()))
	loop.call()
	await wait_process_frames(10)
	await _answer_yes()
	for frame: int in 400:
		await get_tree().process_frame
		if _leave._unwinding <= 0:
			break
	assert_eq(_main.interaction._queued_step_action, &"", "放弃后不留返回标题")
	_done = true
	_main.ui.submit(Choice.answer(0))


func _options() -> Array[MenuOption]:
	var options: Array[MenuOption] = []
	options.append(MenuOption.make(0, TextRef.ui("common.yes")))
	return options
