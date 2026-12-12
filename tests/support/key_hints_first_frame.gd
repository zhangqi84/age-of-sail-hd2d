# RC-422：“跟随输入”的键位提示条首帧用对设备的共用帮手。
# 先用某种设备真实按下一次（经视口 push_input，与玩家同一路径），再打开页面；提示条一出现就记第 0 帧的设备与矩形，
# 然后松开、再跟 SPAN 帧，断言第 0 帧已是该设备的键帽、矩形等于终值。测试里另挂一条常驻提示条代表 HUD 那条，收得到打开前的输入。
class_name KeyHintsFirstFrame
extends RefCounted

const SPAN: int = 12
## 找提示条最多等这么多帧（页面打开可能要经过 choose 的几帧）。
const FIND_LIMIT: int = 30


## open：打开页面（不必等它返回）；hints：返回该页面的 HdKeyHints（还没建好时可返回空）。
static func check(test: GutTest, device: StringName, open: Callable, hints: Callable) -> HdKeyHints:
	var tree: SceneTree = test.get_tree()
	var listener: HdKeyHints = HdKeyHints.new()
	test.add_child_autofree(listener)
	var saved: StringName = HdKeyHints.last_device
	HdKeyHints.last_device = &""
	await tree.process_frame
	_push(test, device, true)
	await tree.process_frame
	open.call()
	var bar: HdKeyHints = null
	for frame: int in FIND_LIMIT:
		await tree.process_frame
		var found: Variant = hints.call()
		if found is HdKeyHints and is_instance_valid(found):
			var candidate: HdKeyHints = found
			if candidate.is_visible_in_tree():
				bar = candidate
				break
	test.assert_not_null(bar, "提示条出现")
	if bar == null:
		_push(test, device, false)
		HdKeyHints.last_device = saved
		return null
	var first: StringName = bar.device
	var rect: Rect2 = bar.get_global_rect()
	_push(test, device, false)
	for frame: int in SPAN:
		await tree.process_frame
	test.assert_eq(first, device, "第 0 帧就是 %s 键帽" % device)
	test.assert_eq(rect, bar.get_global_rect(), "提示条第 0 帧矩形即终值")
	HdKeyHints.last_device = saved
	return bar


## 页面开着时键盘→鼠标→手柄→键盘→鼠标来回切：每次换完宽度跟着键帽变，位置按宿主摆法重摆
##（居中的条中心与安全区中心差 ≤1 像素；靠左的左缘不动，差 ≤1 像素）。
static func cycle(test: GutTest, bar: HdKeyHints) -> void:
	if bar == null:
		return
	var tree: SceneTree = test.get_tree()
	var widths: Dictionary = {}
	for device: StringName in [&"mouse", &"controller", &"keyboard", &"mouse"]:
		_push(test, device, true)
		await tree.process_frame
		_push(test, device, false)
		await tree.process_frame
		await tree.process_frame
		test.assert_eq(bar.device, device, "切到 %s" % device)
		var natural: float = maxf(bar.get_combined_minimum_size().x, bar.min_width * bar._k)
		var want: float = minf(natural, bar._fit_safe.size.x)
		test.assert_almost_eq(bar.size.x, want, 1.0, "%s 宽度跟着键帽" % device)
		widths[device] = bar.size.x
		if is_nan(bar._fit_left):
			var middle: float = bar.position.x + bar.size.x * 0.5
			var target: float = bar._fit_safe.get_center().x
			test.assert_almost_eq(middle, target, 1.0, "%s 条中心与宿主中心差 ≤1 像素" % device)
		else:
			test.assert_almost_eq(bar.position.x, roundf(bar._fit_left), 1.0, "%s 左缘不动" % device)
	test.assert_true(widths.size() >= 2, "切设备确实换了键帽")


## 键盘用 Shift、手柄用左摇杆按下、鼠标用中键：在各页面都不触发动作，只表明“用的是这种设备”。
static func _push(test: GutTest, device: StringName, down: bool) -> void:
	var event: InputEvent
	if device == &"controller":
		var pad: InputEventJoypadButton = InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_LEFT_STICK
		pad.pressed = down
		event = pad
	elif device == &"mouse":
		# 中键：各页面都不接，只表明“用的是鼠标”。
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_MIDDLE
		click.pressed = down
		click.position = Vector2(2, 2)
		click.global_position = Vector2(2, 2)
		event = click
	else:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = KEY_SHIFT
		key.physical_keycode = KEY_SHIFT
		key.pressed = down
		event = key
	test.get_viewport().push_input(event, true)
