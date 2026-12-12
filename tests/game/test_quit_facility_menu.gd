# 验收：无（退出崩溃回归：非保护点正式退出要展开挂起的流程，进程正常结束）
extends GutTest


func test_quit_with_facility_menu_open_exits_cleanly() -> void:
	var run: Dictionary = GodotSubprocess.run_script("res://tests/game/quit_facility_menu_probe.gd")
	var text: String = run["output"]
	var code: int = run["code"]
	var timed_out: bool = run["timed_out"]
	assert_false(timed_out, text)
	assert_string_contains(text, "NK2_QUIT_PROBE menu=", "退出前停在设施菜单（非保护点）")
	assert_eq(code, 0, text)
	assert_false(text.contains("SCRIPT ERROR") or text.contains("ERROR:"), "展开时业务不报错：" + text)
	# 崩不崩还看脚本加载顺序；挂起的流程协程连带会话泄漏到退出才是根因，直接验会话已释放。
	assert_string_contains(text, "NK2_QUIT_PROBE session_alive=false", "退出时会话已释放")
