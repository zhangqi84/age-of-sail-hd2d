# 验收：无（RC-210 旅馆闲聊名牌缺陷回归）
# 旅馆闲聊选到船队里的人，说完回名单时立绘关掉，那句话还留在框里，名牌不能退回“店员”；
# 等换页或收页再退回设施称呼。
extends GutTest


func test_nameplate_keeps_speaker_while_line_stays() -> void:
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	view.open_facility(ArtResolver.new(), &"lodge", 0, "贝鲁特", "旅馆", "", 0, &"beirut", "店员")
	var page: Array[int] = [7]
	view.page_token = func() -> int: return page[0]
	view.set_dialog_speaker(true, "阿兰", &"person:1")
	assert_eq(view.nameplate.text, "阿兰")
	view.set_dialog_speaker(false, "")
	assert_eq(view.nameplate.text, "阿兰", "那句还在框里，名牌留着说话人")
	view._process(0.0)
	assert_eq(view.nameplate.text, "阿兰", "同一页不变")
	page[0] = 8
	view._process(0.0)
	assert_eq(view.nameplate.text, "店员", "换页后退回设施称呼")


func test_no_page_switches_at_once() -> void:
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	view.open_facility(ArtResolver.new(), &"lodge", 0, "贝鲁特", "旅馆", "", 0, &"beirut", "店员")
	view.page_token = func() -> int: return 0
	view.set_dialog_speaker(true, "阿兰", &"person:1")
	view.set_dialog_speaker(false, "")
	assert_eq(view.nameplate.text, "店员", "框里没有字时立刻退回")


func test_new_speaker_replaces_held_one() -> void:
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	view.open_facility(ArtResolver.new(), &"lodge", 0, "贝鲁特", "旅馆", "", 0, &"beirut", "店员")
	view.page_token = func() -> int: return 3
	view.set_dialog_speaker(true, "阿兰", &"person:1")
	view.set_dialog_speaker(false, "")
	view.set_dialog_speaker(true, "卡特琳娜", &"person:2")
	assert_eq(view.nameplate.text, "卡特琳娜")
	view._process(0.0)
	assert_eq(view.nameplate.text, "卡特琳娜", "已换人，不再套用留着的旧状态")
