# 验收：无（缺陷修复：炮型表表头重建后旧回调仍挂在第一行，改窗口尺寸时报引擎 ERROR；线 2 船厂盘点发现）
# 表头每次重建只留一条重摆连接；旧表头释放后第一行再变尺寸不调用已释放的对象。
extends GutTest

var host: GameUi
var art: ArtResolver


func before_each() -> void:
	GameInputActions.register()
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	await get_tree().process_frame


func _aligns(first: Button) -> int:
	var count: int = 0
	for connection: Dictionary in first.item_rect_changed.get_connections():
		var bound: Callable = connection["callable"]
		if bound.get_method() == &"_align":
			count += 1
	return count


func test_rebuilt_header_keeps_one_align_connection() -> void:
	var options: Array[MenuOption] = []
	for index: int in 3:
		options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	var ui: GameUi = host
	var spec: MenuSpec = MenuSpec.make(&"fleet.cannon", options)
	var open: Callable = func() -> void: await ui.choose(spec)
	open.call()
	await wait_process_frames(3)
	assert_false(ui._buttons.is_empty(), "炮型表有行")
	if ui._buttons.is_empty():
		return
	var first: Button = ui._buttons[0]
	HdRowCells.header(ui, 1.5, Color.BLACK)
	HdRowCells.header(ui, 1.5, Color.BLACK)
	await wait_process_frames(2)
	assert_eq(_aligns(first), 1, "重建两次后第一行只连着当前表头的重摆")
	first.size += Vector2(4, 0)
	await wait_process_frames(2)
	assert_eq(_aligns(first), 1)
	ui.cancel()
	await wait_process_frames(2)
