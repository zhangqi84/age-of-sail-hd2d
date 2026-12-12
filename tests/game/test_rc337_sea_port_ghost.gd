# 验收：无（RC-337 / RCW-0190 界面残留回归；海上纸面板快照只陪委任港名单）
# 出处：RC13 测试报告：打开“航海→委任”名单，收起指令列、右键关掉名单后点海面开航，“航海”面板的快照
# 独自留在左侧，直到下一次靠港问句才消失。名单作答或返回时撤快照；快照只在名单面板显示时露出。
extends GutTest

var host: GameUi
var saved: Array = []


func before_each() -> void:
	GameInputActions.ensure()
	get_tree().root.size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	saved = [
		HdMenuLayout.art,
		HdMenuLayout.anchor,
		HdMenuLayout.bottom_align,
		HdMenuLayout.hide_back,
		HdMenuLayout.row_height,
	]
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.anchor = Rect2(150, 150, 360, 600)
	HdMenuLayout.bottom_align = false
	HdMenuLayout.hide_back = true
	HdMenuLayout.row_height = 60.0
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = saved[0]
	HdMenuLayout.anchor = saved[1]
	HdMenuLayout.bottom_align = saved[2]
	HdMenuLayout.hide_back = saved[3]
	HdMenuLayout.row_height = saved[4]
	UiScale.configure(1.0, 100)
	await get_tree().process_frame


func _open(key: StringName, count: int) -> void:
	var options: Array[MenuOption] = []
	for index: int in count:
		options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	var task: Callable = func() -> void: await host.choose(MenuSpec.make(key, options))
	task.call()
	await wait_process_frames(3)


## 无头运行拍不到画面，手放一张快照，接法与 HdNumberGhost._capture_port 相同（跟着面板显隐）。
func _fake_ghost() -> TextureRect:
	var ghost: TextureRect = TextureRect.new()
	ghost.name = HdNumberGhost.PORT_NAME
	ghost.hide()
	host._panel.get_parent().add_child(ghost)
	return ghost


func test_cancel_port_list_releases_sail_ghost() -> void:
	await _open(&"voyage.auto_port", 4)
	var ghost: TextureRect = _fake_ghost()
	assert_eq(HdNumberGhost.port_ghost(host), ghost, "前提：名单旁留着“航海”面板快照")
	host.cancel()
	await get_tree().process_frame
	assert_false(is_instance_valid(ghost) and ghost.is_inside_tree(), "右键关掉名单时撤掉快照")
	assert_null(HdNumberGhost.port_ghost(host))


func test_pick_port_releases_sail_ghost() -> void:
	await _open(&"voyage.auto_port", 4)
	var ghost: TextureRect = _fake_ghost()
	host.submit(Choice.answer(1))
	await get_tree().process_frame
	assert_false(is_instance_valid(ghost) and ghost.is_inside_tree(), "选定目的港开航后撤掉快照")


## 名单面板没显示时（如指令列已收起）快照不单独露出。
func test_ghost_hidden_while_list_panel_hidden() -> void:
	await _open(&"voyage.auto_port", 4)
	var ghost: TextureRect = _fake_ghost()
	host._panel.hide()
	SeaSubPanel.place(host, Rect2(Vector2.ZERO, Vector2(1920, 1080)), 1.0)
	assert_false(ghost.visible, "面板收着时摆位不把快照单独显示出来")
	host._panel.show()
	SeaSubPanel.place(host, Rect2(Vector2.ZERO, Vector2(1920, 1080)), 1.0)
	assert_true(ghost.visible, "名单面板在时快照陪着")
