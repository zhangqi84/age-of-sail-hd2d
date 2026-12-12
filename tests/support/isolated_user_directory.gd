# 验收：无（#179 GUT 启动钩子；在首条测试前隔离全部 user:// 读写）
# 另：每个测试文件开始前把全局状态复位到运行开始时的值（#575 与批次 14 复验的用例互相影响；
# #1428→#1448：用例靠前面用例漏改 UiSkin 才通过，分片一变就挂）。登记表见 tests/support/global_defaults.gd。
extends GutHookScript

const GlobalDefaults: GDScript = preload("res://tests/support/global_defaults.gd")

## 运行开始时的全局开关（皮肤、指引、输入设备、可替换的表等）。
var defaults: RefCounted = GlobalDefaults.new()
## 运行开始时的窗口尺寸与 UiScale 静态量。用了协调器的测试在收尾改窗口时，协调器还没释放，
## 会按无头窗口 64×64 把 UiScale 重算成 0.05，带到后面的文件里。
var _window_size: Vector2i = Vector2i.ZERO
var _scale_state: Array[float] = []


func run() -> void:
	var original: String = OS.get_user_data_dir()
	# PID 与单调微秒共同区分并行进程、工作树和同进程再次启动的测试。
	var name: String = "NewKoukai2-tests/%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	ProjectSettings.set_setting("application/config/custom_user_dir_name", name)
	var isolated: String = OS.get_user_data_dir()
	if isolated == original or ProjectSettings.globalize_path("user://") != isolated + "/":
		_fail("测试用户目录隔离失败，拒绝运行")
		return
	if _create_directory(isolated) != OK:
		_fail("无法创建测试用户目录，拒绝运行")
		return
	print("TEST_USER_DIRECTORY " + isolated)
	# 真实数据打成 .nkp 后（tools/pack/pack_data.py），用例直接读数据目录的地方经 PackFiles 取包内条目。
	var data_directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if not data_directory.is_empty():
		PackFiles.mount_catalog(data_directory)
	# 现有触控用例按手机模拟设备倍率验证 44pt 下限；默认按有触屏跑，桌面无触屏另由 test_ui_scale_touch 覆盖。
	# 用静态函数而不是 lambda：静态变量里的 lambda 到进程退出才析构，那时 GDScript 已清理，
	# macOS 上会锁已销毁的 recursive_mutex 而 abort（退出码 134）。
	UiScale.touch_probe = _touchscreen
	# DEC-MOVE-CONTINUOUS 第 2 期：城市视图默认连续移动。已有视图用例按逐格补间断言（animation_finished、
	# 点地面当即发第一步），测试里缺省回到逐格；连续移动由 test_hd2d_city_walker 与各用例显式打开。
	Hd2dCityView.continuous_default = false
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	_window_size = tree.root.size
	_scale_state = [
		UiScale.factor,
		UiScale.device_factor,
		UiScale.viewport_factor,
		UiScale.user_factor,
		UiScale._previous_device_factor
	]
	defaults.call(&"capture")
	# test_main 会在用例里单独实例化本钩子验证隔离，那时没有 gut，不订阅。
	var runner: Object = gut
	if runner != null:
		runner.connect(&"start_script", _reset_ui_state)


## 见 run() 里的说明。
static func _touchscreen() -> bool:
	return true


## 在 before_all 之前调用；文件内各用例自己的 before_each 设置不受影响。
func _reset_ui_state(_script: Variant) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var window: Window = tree.root
	window.size = _window_size
	UiScale.factor = _scale_state[0]
	UiScale.device_factor = _scale_state[1]
	UiScale.viewport_factor = _scale_state[2]
	UiScale.user_factor = _scale_state[3]
	UiScale._previous_device_factor = _scale_state[4]
	defaults.call(&"restore")


func _create_directory(path: String) -> Error:
	return DirAccess.make_dir_recursive_absolute(path)


func _fail(message: String) -> void:
	push_error(message)
	abort()
	(Engine.get_main_loop() as SceneTree).quit(1)
