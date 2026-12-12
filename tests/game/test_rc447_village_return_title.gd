# 验收：无（RC-447，RCW-0253：村落登陆菜单里点齿轮→返回标题画面→是，问句消失但仍停在村落菜单、时间不走）
# 原因：返回标题的退层靠逐层发取消回到逐步输入，村落、陆地登陆菜单不认取消（原版只能选出航或待机离开），
# 退层原地打转到放弃（RC-386），排好的返回标题被清掉。修法（主导 2026-12-02 选乙）：退层遇到这两个菜单时
# 交一个只供返回标题用的回答（Choice.leave_title），登陆菜单直接返回 RETURN_TO_TITLE（0x88，与海上返回标题
# 同一出口），不走待机那一 tick：不推进时钟、不写自动档、不跑日结与事件。玩家自己的取消键仍然无效。
extends GutTest


class MemoryPlatform:
	extends DesktopPlatformServices
	var backend: MemorySaveBackend = MemorySaveBackend.new()

	func storage() -> SaveBackend:
		return backend


var _main: GameMain
var _leave: LeaveGame
var _platform: MemoryPlatform
var _result: FlowResult
var _size: Vector2i


func before_each() -> void:
	_size = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	_result = null
	_main = GameMain.new()
	_main.views = ViewSet.new()
	_main.content_directory = CityFixture.package()
	_main.injected_data = GameData.load_from(_main.content_directory)
	_platform = MemoryPlatform.new()
	_main.platform = _platform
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
	session.phase = GameFlow.Phase.SEA
	session.save_store = SaveStore.new(_platform.storage(), _main.injected_data, EventBus.new())
	_main.session = session
	_main.presentation.attach_session(session)
	_leave = _main.presentation.leave_game


func after_each() -> void:
	if is_instance_valid(_main):
		await _main.prepare_shutdown()
	get_tree().root.size = _size
	UiScale.configure(1.0, 100)


## 实机步骤：停在登陆菜单 → 齿轮“返回标题画面” → 点“是”。
func _land_and_return(village: bool) -> void:
	var ctx: FlowContext = _main.session.ctx
	var world: WorldService = ctx.services.world
	var landing: LandingFlow = LandingFlow.new(ctx, world, -1, 1)
	var run: Callable = func() -> void: _result = await landing.menu(village)
	run.call()
	await wait_process_frames(10)
	assert_true(_main.ui.active, "停在登陆菜单")
	assert_eq(_main.ui.menu_id, &"world.village" if village else &"world.land")
	_leave.ask_title()
	await wait_process_frames(6)
	await RealInput.click_control(get_tree(), _main.presentation.quit_prompt.yes_button())
	for frame: int in 400:
		if _result != null:
			return
		await get_tree().process_frame


func _snapshot() -> Dictionary:
	var ctx: FlowContext = _main.session.ctx
	return {
		"files": _platform.backend.files.duplicate(true),
		"calendar": ctx.state.calendar.to_dict(),
		"landing": ctx.state.voyage.landing_kind,
	}


func test_village_menu_returns_to_title_without_a_tick() -> void:
	SaveEntryFlow.autosave(_main.session)
	var before: Dictionary = _snapshot()
	var saved: Dictionary = before["files"]
	assert_false(saved.is_empty(), "先有一份自动档")
	await _land_and_return(true)
	assert_not_null(_result, "离开了村落菜单")
	if _result == null:
		return
	assert_eq(_result.kind, FlowResult.Kind.RETURN_TO_TITLE, "回标题")
	assert_eq(_result.value, 0x88, "与海上返回标题同一出口")
	var after: Dictionary = _snapshot()
	# 随机流不比：菜单等键期间按原版取键轮询消耗（UiPort._consume，与答什么无关），回标题后这份状态整个丢弃。
	for key: String in ["files", "calendar", "landing"]:
		var now: String = var_to_str(after[key])
		var was: String = var_to_str(before[key])
		assert_eq(now, was, "%s 与点“是”之前一致（自动档、时钟、登陆待机）" % key)


func test_wild_landing_menu_returns_to_title() -> void:
	await _land_and_return(false)
	assert_not_null(_result, "离开了陆地登陆菜单")
	if _result != null:
		assert_eq(_result.kind, FlowResult.Kind.RETURN_TO_TITLE)


## 玩家自己按取消仍然无效：菜单重新出来，不会离开。
func test_player_cancel_still_does_nothing() -> void:
	var ctx: FlowContext = _main.session.ctx
	var world: WorldService = ctx.services.world
	var landing: LandingFlow = LandingFlow.new(ctx, world, -1, 1)
	var run: Callable = func() -> void: _result = await landing.menu(true)
	run.call()
	await wait_process_frames(10)
	_main.ui.submit(Choice.cancel())
	await wait_process_frames(10)
	assert_null(_result, "取消不离开村落菜单")
	assert_true(_main.ui.active, "菜单重新出来")
	_main.ui.submit(Choice.to_title())
	await wait_process_frames(10)
