# 验收：无（UI-15 翻页铆扣通用部件 RivetScroll，用户 11-21 定全游戏长列表不出竖滚动条；界面行为）
extends GutTest

var art: ArtResolver
var window_size: Vector2i


func before_each() -> void:
	window_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()


func after_each() -> void:
	HdMenuLayout.art = art
	get_window().size = window_size


## 竖向：滚动区放在容器里（VBox），内容比可视区高。
func _vertical(rows: int) -> ScrollContainer:
	# 放在最上层的 CanvasLayer 里，免得 GUT 自己的面板挡住点击。
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 120
	add_child_autofree(layer)
	var holder: VBoxContainer = VBoxContainer.new()
	holder.position = Vector2(100, 100)
	holder.size = Vector2(300, 200)
	layer.add_child(holder)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(300, 200)
	holder.add_child(scroll)
	var list: VBoxContainer = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for index: int in rows:
		var row: Label = Label.new()
		row.text = "行 %d" % index
		row.custom_minimum_size.y = 50
		list.add_child(row)
	return scroll


func test_long_list_hides_native_bar_and_pages_with_rivets() -> void:
	var scroll: ScrollContainer = _vertical(12)
	var rivets: RivetScroll = RivetScroll.attach(scroll, null, false, 150.0)
	await wait_process_frames(4)
	assert_eq(scroll.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_SHOW_NEVER, "原生竖条不出")
	assert_false(scroll.get_v_scroll_bar().visible)
	assert_true(rivets.up.visible and rivets.down.visible, "长列表两颗铆扣都在")
	assert_true(rivets.up.disabled, "开头：往上的铆扣灰")
	assert_false(rivets.down.disabled)
	var rect: Rect2 = scroll.get_global_rect()
	assert_almost_eq(
		rivets.down.get_global_rect().get_center().x, rect.get_center().x, 1.0, "钉在下沿正中"
	)
	assert_almost_eq(rivets.down.get_global_rect().get_center().y, rect.end.y, 1.0, "父节点是容器也不被重排")
	var over: Control = await RealInput.hovered(
		get_tree(), rivets.down.get_viewport(), rivets.down.get_global_rect().get_center()
	)
	assert_eq(over, rivets.down, "指针落在铆扣上")
	assert_true(await RealInput.click_control(get_tree(), rivets.down))
	await wait_process_frames(2)
	assert_eq(scroll.scroll_vertical, 150, "点一下翻 step")
	assert_false(rivets.up.disabled, "翻过之后往上的铆扣亮")


func test_short_list_shows_no_rivets() -> void:
	var scroll: ScrollContainer = _vertical(2)
	var rivets: RivetScroll = RivetScroll.attach(scroll, null)
	await wait_process_frames(4)
	assert_false(rivets.up.visible or rivets.down.visible, "一屏放得下：不出铆扣")


func test_no_art_no_rivets() -> void:
	HdMenuLayout.art = null
	var scroll: ScrollContainer = _vertical(12)
	var rivets: RivetScroll = RivetScroll.attach(scroll, null)
	await wait_process_frames(4)
	assert_false(rivets.down.visible, "经典皮肤（没有美术解析器）不画铆扣")


## 主导 11-22：放不下时可视高度按整行取，最后一行不被切半。
func test_whole_rows_never_cuts_a_row() -> void:
	var list: VBoxContainer = VBoxContainer.new()
	list.add_theme_constant_override(&"separation", 4)
	add_child_autofree(list)
	for index: int in 8:
		var row: Control = Control.new()
		row.custom_minimum_size.y = 50
		list.add_child(row)
	assert_eq(RivetScroll.whole_rows(list, 200.0), 158.0, "三行加两道行距，第四行放不下就不露")
	assert_eq(RivetScroll.whole_rows(list, 1000.0), 1000.0, "放得下时原样")
