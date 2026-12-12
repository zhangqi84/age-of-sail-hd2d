# 验收：无（RC-421 界面回归；进设施后第一个菜单第 0 帧就排在设施位置，不先闪默认大框）
# 出处：线 4 查 RC-415 时逐帧记录：进设施后第一个根菜单那一帧面板可见、在 GameUi 默认版式（1920 下居中 840×914），
# 下一帧才排到设施位置。设施画面原本在协调器下一帧 _process 才投影；改为菜单排版前（menu_requested）先投影。
extends GutTest

## 走查器覆盖的十个设施。
const FACILITIES: Array[StringName] = [
	&"market",
	&"pub",
	&"shipyard",
	&"harbor",
	&"bank",
	&"church",
	&"guild",
	&"item_shop",
	&"lodge",
	&"fortune",
]
const SIZES: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1280, 720)]


## 在自己的 _process 里执行一次 run（处理顺序排在协调器之后）。
class Late:
	extends Node
	var run: Callable
	var done: bool = false

	func _process(_delta: float) -> void:
		if not done:
			done = true
			run.call()


var canvas: SubViewport
var ui: GameUi
var box: GameTextBox
var coordinator: GameUiCoordinator
var session: GameSession


func after_each() -> void:
	_teardown()
	UiScale.configure(1.0, 100)
	await get_tree().process_frame


func _teardown() -> void:
	if is_instance_valid(canvas):
		ui.release_for_quit()
		box.release_for_quit()
		canvas.queue_free()


func _stage(pixels: Vector2i) -> void:
	canvas = SubViewport.new()
	canvas.size = pixels
	add_child(canvas)
	ui = GameUi.new()
	box = GameTextBox.new()
	coordinator = GameUiCoordinator.new()
	canvas.add_child(ui)
	canvas.add_child(box)
	canvas.add_child(coordinator)
	var directory: String = CityFixture.package()
	var store: AppSettings = AppSettings.new(MemorySaveBackend.new())
	coordinator.configure(ui, box, store, store.load_settings(), directory, ArtResolver.new())
	UiScale.configure(1.0, 100, Vector2(pixels))
	session = GameSession.new(
		GameData.load_from(directory), GameInteraction.new(ui, box), EventBus.new()
	)
	assert_true(session.reset_title())
	coordinator.attach_session(session)
	for frame: int in 2:
		await get_tree().process_frame


func _rects() -> Array[Rect2]:
	var rects: Array[Rect2] = [ui._panel.get_global_rect()]
	for button: Button in ui._buttons:
		rects.append(button.get_global_rect())
	return rects


## 进设施与打开根菜单在同一帧（无开场白时即如此）：第 0 帧画出的面板与各行就该是终值。
## 取样在下一帧开头，即进设施那一帧渲染出的状态。
func _check(pixels: Vector2i, facility: StringName) -> void:
	await _stage(pixels)
	var menu: MenuSpec = MenuSpec.make(StringName("facility." + String(facility)))
	for index: int in 4:
		menu.options.append(MenuOption.make(index, TextRef.ui("common.confirm")))
	# 实机里进设施、开菜单可落在协调器本帧 _process 之后（流程协程由后处理的节点推进），
	# 协调器要到下一帧才投影，中间先渲染一帧。用排在协调器之后处理的节点触发同样的时机。
	var late: Late = Late.new()
	late.process_priority = coordinator.process_priority + 1000
	late.run = func() -> void:
		session.ctx.services.economy.begin_facility(facility, 0)
		ui.choose(menu)
	canvas.add_child(late)
	while not late.done:
		await get_tree().process_frame
	# 此刻是下一帧开头，取到的是上一帧（进设施那一帧）渲染出的状态。
	assert_true(late.done, "前提：已在协调器之后进设施、开菜单")
	var label: String = "%s %s" % [pixels, facility]
	assert_true(ui.facility_view.visible, label + "：第 0 帧设施画面已投影")
	assert_true(ui._panel.is_visible_in_tree(), label + "：菜单已显示")
	var first: Array[Rect2] = _rects()
	for frame: int in 12:
		await get_tree().process_frame
	assert_eq(first, _rects(), label + "：第 0 帧面板与各行矩形就是终值")
	_teardown()
	session.ctx.services.economy.end_facility()
	await get_tree().process_frame


func test_first_menu_settles_on_frame_zero_1920() -> void:
	for facility: StringName in FACILITIES:
		await _check(SIZES[0], facility)


func test_first_menu_settles_on_frame_zero_1280() -> void:
	for facility: StringName in FACILITIES:
		await _check(SIZES[1], facility)
