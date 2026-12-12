# 验收：无（主导 2026-10-26 定：44pt 物理触控下限只在有触屏时加；桌面鼠标、手柄按设计稿尺寸）
# 有触屏（手机、触屏笔记本）照旧夹到 44pt 物理尺寸；无触屏只按界面倍率换算，高倍屏上按钮不再被撑高。
extends GutTest

var probe: Callable
var original_size: Vector2i
var scale_state: Array[float] = []
var art: ArtResolver


func before_each() -> void:
	probe = UiScale.touch_probe
	original_size = get_window().size
	art = HdMenuLayout.art
	scale_state = [
		UiScale.factor,
		UiScale.device_factor,
		UiScale.viewport_factor,
		UiScale.user_factor,
		UiScale._previous_device_factor
	]


func after_each() -> void:
	UiScale.touch_probe = probe
	get_window().size = original_size
	HdMenuLayout.art = art
	await get_tree().process_frame
	UiScale.factor = scale_state[0]
	UiScale.device_factor = scale_state[1]
	UiScale.viewport_factor = scale_state[2]
	UiScale.user_factor = scale_state[3]
	UiScale._previous_device_factor = scale_state[4]


func test_target_keeps_physical_minimum_with_touchscreen() -> void:
	_touch(true)
	UiScale.configure(2.0, 100, Vector2(1920, 1080))
	assert_eq(UiScale.factor, 1.5)
	assert_eq(UiScale.target(), 88.0, "Retina 触屏：44pt × 设备倍率 2")
	assert_eq(UiScale.target(32.0), 88.0, "小于 44pt 的设计值也夹到物理下限")
	UiScale.configure(3.0, 100, Vector2(1280, 720))
	assert_eq(UiScale.target(), 132.0, "手机 3 倍屏")


func test_target_follows_design_without_touchscreen() -> void:
	_touch(false)
	UiScale.configure(2.0, 100, Vector2(1920, 1080))
	assert_eq(UiScale.target(), 66.0, "无触屏只按界面倍率：44 × 1.5")
	assert_eq(UiScale.target(32.0), 48.0, "设计值小于 44pt 时不再夹到物理尺寸")
	UiScale.configure(1.0, 125, Vector2(1280, 720))
	assert_eq(UiScale.target(), 55.0, "偏好缩放仍生效")


func test_rescaled_buttons_follow_touch_probe() -> void:
	var button: Button = Button.new()
	add_child_autofree(button)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	UiScale.control_minimum(button, Vector2(120, 32))
	_touch(false)
	UiScale.configure(2.0, 100, Vector2(1920, 1080))
	UiScale.rescale_controls(button, 1.5)
	assert_eq(button.custom_minimum_size, Vector2(180, 66), "无触屏：只夹到 44 × 界面倍率")
	_touch(true)
	UiScale.rescale_controls(button, 1.0)
	assert_eq(button.custom_minimum_size, Vector2(180, 88), "有触屏：高度夹到 44pt 物理尺寸")


## A4 志-1 B 日志本：按钮按设计稿尺寸（1920 档“返回”64、翻页钮 48）。
## Retina 无触屏时不被撑到 88；有触屏时按 44pt 物理下限（设备倍率 2 即 88）。
func test_voyage_log_buttons_match_design_on_retina_desktop() -> void:
	HdMenuLayout.art = ArtResolver.new()
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	get_window().size = Vector2i(1920, 1080)
	for touch: bool in [false, true]:
		_touch(touch)
		UiScale.configure(2.0, 100, Vector2(1920, 1080))
		var spec: VoyageLogSpec = VoyageLogSpec.new()
		spec.id = VoyageLogView.MENU
		spec.title = TextRef.ui("log.entry")
		var answers: Array[Choice] = []
		var task: Callable = func() -> void: answers.append(await host.choose(spec))
		task.call()
		await wait_process_frames(2)
		var view: VoyageLogView = host.voyage_log
		view._relayout()
		await wait_process_frames(1)
		# A4 日志本：“返回”按设计高 64、书页下角翻页钮 48；有触屏时都补到 44pt 物理下限。
		var sizes: Dictionary = {view._back: 64.0, view._previous: 48.0, view._next: 48.0}
		for button: Button in sizes:
			var expected: float = 88.0 if touch else sizes[button]
			assert_almost_eq(button.size.y, expected, 1.0, "触屏 %s：按钮高" % touch)
		host.cancel()
		await wait_process_frames(1)


func _touch(available: bool) -> void:
	UiScale.touch_probe = func() -> bool: return available
