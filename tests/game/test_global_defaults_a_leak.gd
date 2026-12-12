# 验收：无（测试隔离自检：#1428→#1448 用例互相“借光”的根治，主导 11-19 派）
# 本脚本故意把全局状态改掉且不还原；排在它后面的 test_global_defaults_b_check 应读到默认值。
# 两个文件不在同一分片时后者照样成立（新进程本来就是默认值），同片时检验预钩子的逐脚本复位。
extends GutTest


func test_leaks_global_state_on_purpose() -> void:
	Hd2dCityWayfinding.enabled = false
	Hd2dSeaWayfinding.enabled = false
	TravelInput.show_touch_panel = not TravelInput.show_touch_panel
	HdMenuLayout.hide_back = true
	Engine.time_scale = 3.0
	assert_false(Hd2dCityWayfinding.enabled, "本脚本里确实关掉了城市指引")
