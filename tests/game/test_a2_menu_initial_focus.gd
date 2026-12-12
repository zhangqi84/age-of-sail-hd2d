# 验收：无（A2 城市 07 界面细节：子画面关闭后焦点回原行，无对应 ACC 条目）
# MenuSpec.initial_focus 指定选项值时焦点落到那一行；灰掉或没指定时照常落第一个可用行。
extends HdReleaseTest


func test_initial_focus_lands_on_given_row() -> void:
	var host: GameUi = _menu(9)
	await wait_process_frames(5)
	assert_same(get_viewport().gui_get_focus_owner(), host._buttons[3], "焦点回到值 9 那一行")
	host.release_for_quit()
	host.free()


func test_without_initial_focus_lands_on_first_row() -> void:
	var host: GameUi = _menu(-1)
	await wait_process_frames(5)
	assert_same(get_viewport().gui_get_focus_owner(), host._buttons[0])
	host.release_for_quit()
	host.free()


func test_disabled_initial_row_falls_back_to_first_enabled() -> void:
	var host: GameUi = _menu(7)
	await wait_process_frames(5)
	assert_same(get_viewport().gui_get_focus_owner(), host._buttons[0], "灰行不接焦点")
	host.release_for_quit()
	host.free()


## 情报菜单的样子：值 0、1、7（灰）、9 四行。
func _menu(focus: int) -> GameUi:
	var host: GameUi = GameUi.new()
	add_child(host)
	host.text_service = TextService.load_from("res://content/text")
	var spec: MenuSpec = MenuSpec.make(&"fleet.information")
	for value: int in [0, 1, 7, 9]:
		spec.options.append(MenuOption.make(value, TextRef.ui("common.confirm"), value != 7))
	spec.initial_focus = focus
	host.choose(spec)
	return host
