# 验收：无（RC-423 界面回归；进设施时的文字框第 0 帧就是设施版式，不先画全宽默认框）
# 出处：线 8 首帧普查（晚驱动时序，合入 #1693 后）：进设施时的问候文字框第 0 帧是全宽默认 (24,802) 1872×254，
# 下一帧才变设施版式 1152×184；内层第 0 帧右移 188、高 132→88。设施画面要等协调器下一帧 _process 才投影，
# 文字框路径没在显示前投影。修法：文字框换页（page_changed，显示与排版之后、同帧上屏前）先投影设施画面（FacilityChrome.present_early）。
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


## 文字框外框与内层各节点的矩形（线 8 普查看到外框与内层 HBox 都在第 0 帧不同）。
func _rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	_collect(box._panel, rects)
	return rects


## 翻页箭头那一行上下浮动是动画，不比。
func _collect(node: Node, rects: Array[Rect2]) -> void:
	if node == box._advance_row:
		return
	var control: Control = node as Control
	if control != null and control.is_visible_in_tree():
		rects.append(control.get_global_rect())
	for child: Node in node.get_children():
		_collect(child, rects)


## 进设施时先出一句问候（菜单未打开）：第 0 帧画出的文字框外框与内层就该是终值。
## 取样在下一帧开头，即进设施那一帧渲染出的状态。
func _check(pixels: Vector2i, facility: StringName) -> void:
	await _stage(pixels)
	var greeting: FormattedText = FormattedText.new()
	greeting.text = "欢迎光临。"
	# 实机里进设施、出问候可落在协调器本帧 _process 之后（流程协程由后处理的节点推进），
	# 协调器要到下一帧才投影，中间先渲染一帧。用排在协调器之后处理的节点触发同样的时机。
	var late: Late = Late.new()
	late.process_priority = coordinator.process_priority + 1000
	late.run = func() -> void:
		session.ctx.services.economy.begin_facility(facility, 0)
		box._start(greeting)
	canvas.add_child(late)
	while not late.done:
		await get_tree().process_frame
	# 此刻是下一帧开头，取到的是上一帧（进设施那一帧）渲染出的状态。
	var label: String = "%s %s" % [pixels, facility]
	assert_true(ui.facility_view.visible, label + "：第 0 帧设施画面已投影")
	assert_true(box.is_panel_visible(), label + "：文字框已显示")
	var first: Array[Rect2] = _rects()
	for frame: int in 12:
		await get_tree().process_frame
	assert_eq(first, _rects(), label + "：第 0 帧文字框外框与内层矩形就是终值")
	_teardown()
	await get_tree().process_frame


func test_greeting_box_settles_on_frame_zero_1920() -> void:
	for facility: StringName in FACILITIES:
		await _check(SIZES[0], facility)


func test_greeting_box_settles_on_frame_zero_1280() -> void:
	for facility: StringName in FACILITIES:
		await _check(SIZES[1], facility)
