# 验收：无（测试隔离自检：#1428→#1448 用例互相“借光”的根治，主导 11-19 派）
# 每个测试脚本开始前，预钩子（tests/support/isolated_user_directory.gd）把全局开关恢复成运行开始时的值；
# 前一个脚本（如 test_global_defaults_a_leak）漏改的状态不会带进来。
extends GutTest

const GlobalDefaults: GDScript = preload("res://tests/support/global_defaults.gd")

var _touch_panel: bool = false


func before_all() -> void:
	# 在任何用例改动之前记下进脚本时的值（预钩子已复位过）。
	_touch_panel = TravelInput.show_touch_panel


func test_script_starts_with_default_switches() -> void:
	assert_true(Hd2dCityWayfinding.enabled, "城市指引默认开，不是前面漏下的关")
	assert_true(Hd2dSeaWayfinding.enabled, "海上指引默认开")
	assert_false(HdMenuLayout.hide_back)
	assert_eq(Engine.time_scale, 1.0)


func test_hook_is_wired_to_every_script() -> void:
	var hook: Object = gut.get_pre_run_script_instance()
	if hook == null:
		pending("没有经 .gutconfig.json 的预钩子运行")
		return
	assert_true(gut.is_connected(&"start_script", Callable(hook, &"_reset_ui_state")))
	var defaults: Object = hook.get(&"defaults")
	var city: bool = defaults.call(&"value_of", Hd2dCityWayfinding, &"enabled")
	assert_true(city, "运行开始时记下的是城市指引开")
	var touch: bool = defaults.call(&"value_of", TravelInput, &"show_touch_panel")
	assert_eq(touch, _touch_panel, "触屏面板开关复位成运行开始时的值")


## 预钩子复位的就是这个函数：改乱以后调一次，全部回到运行开始时的值（与分片无关地检验）。
func test_reset_restores_leaked_state() -> void:
	var hook: Object = gut.get_pre_run_script_instance()
	if hook == null:
		pending("没有经 .gutconfig.json 的预钩子运行")
		return
	var scale: float = UiScale.factor
	Hd2dCityWayfinding.enabled = false
	Hd2dCityView.continuous_default = true
	HdMenuLayout.port_title = "漏下的标题"
	StoryModernInserts.rows = [{"event": 1}] as Array[Dictionary]
	UiScale.factor = scale * 2.0
	Engine.time_scale = 4.0
	Input.action_press(&"ui_accept")
	var saved_focus: Callable = UiScale.focus_probe
	UiScale.focus_probe = func() -> bool: return true
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	Input.parse_input_event(press)
	Input.flush_buffered_events()
	ModelCpuData.readbacks = 5
	Hd2dTaskWait.limit_ms = 50
	assert_true(Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	assert_true(UiScale.pointer_held())
	assert_gte(UiScale._held_since, 0)
	hook.call(&"_reset_ui_state", null)
	assert_true(Hd2dCityWayfinding.enabled)
	assert_false(Hd2dCityView.continuous_default, "测试里城市默认逐格（运行开始时预钩子定的）")
	assert_eq(HdMenuLayout.port_title, "")
	assert_true(StoryModernInserts.rows.is_empty())
	assert_eq(UiScale.factor, scale)
	assert_eq(Engine.time_scale, 1.0)
	assert_false(Input.is_action_pressed(&"ui_accept"), "按下没放开的动作不带到下一个脚本")
	assert_false(Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), "按下没抬起的鼠标键不带到下一个脚本")
	assert_eq(UiScale._held_since, -1, "复位后按住起始时间戳直接由快照清零（先于 pointer_held 查询校验）")
	assert_false(UiScale.pointer_held(), "复位后 UiScale 不再误判指针按着")
	assert_eq(ModelCpuData.readbacks, 0, "全局模型读回计数复位")
	assert_eq(Hd2dTaskWait.limit_ms, Hd2dTaskWait.LIMIT_MS, "全局任务等待上限复位")
	UiScale.focus_probe = saved_focus


func test_snapshot_is_a_copy() -> void:
	var defaults: RefCounted = GlobalDefaults.new()
	defaults.call(&"capture")
	ShipArt.overrides[999] = null
	defaults.call(&"restore")
	assert_false(ShipArt.overrides.has(999), "字典类开关复位成副本，改动不回写到快照")
