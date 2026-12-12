# 验收：无（RC-411 #1722 复查：批量主题覆盖之后排版同步读最小尺寸，防线 5 在 #1723 遇到的换小尺寸撑高缩不回）
# 批量主题覆盖包住字号与行样式之后，排版紧接着同步读最小尺寸、设面板尺寸；批量覆盖若推迟最小尺寸更新，大换小会撑高。
# 港内羊皮纸子菜单与带分列的选船表：开着菜单把窗口 1920 换 1280（及换回），面板与每行、每格的位置尺寸
# 与在该尺寸下新开的菜单一致。
extends HdReleaseTest

var host: GameUi
var saved: Array = []


func before_each() -> void:
	screen = Vector2i(1920, 1080)
	await super.before_each()
	saved = [
		HdMenuLayout.art,
		HdMenuLayout.anchor,
		HdMenuLayout.bottom_align,
		HdMenuLayout.row_height,
		HdMenuLayout.port_title,
	]
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.anchor = Rect2(1200, 128, 360, 800)
	HdMenuLayout.bottom_align = true
	HdMenuLayout.row_height = 60.0
	HdMenuLayout.port_title = "情报"
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = saved[0]
	HdMenuLayout.anchor = saved[1]
	HdMenuLayout.bottom_align = saved[2]
	HdMenuLayout.row_height = saved[3]
	HdMenuLayout.port_title = saved[4]
	await super.after_each()


func test_port_submenu_resize_matches_fresh_open() -> void:
	await _check(&"fleet.information", 10, false)


func test_ship_table_resize_matches_fresh_open() -> void:
	await _check(HdSubPanel.SHIP_LIST, 22, true)


func _check(key: StringName, count: int, cells: bool) -> void:
	for pair: Array in [
		[Vector2i(1920, 1080), Vector2i(1280, 720)], [Vector2i(1280, 720), Vector2i(1920, 1080)]
	]:
		var from: Vector2i = pair[0]
		var to: Vector2i = pair[1]
		await use_size(from)
		await _open(key, count, cells)
		assert_true(host._panel.get_theme_stylebox(&"panel") is StyleBoxTexture, "纸面板")
		await _resize(to)
		var resized: Array[Rect2] = _rects()
		host.release_for_quit()
		await wait_process_frames(2)
		await _open(key, count, cells)
		var fresh: Array[Rect2] = _rects()
		host.release_for_quit()
		await wait_process_frames(2)
		assert_eq(resized.size(), fresh.size(), "%s %s→%s：节点数一致" % [key, from, to])
		for index: int in mini(resized.size(), fresh.size()):
			var a: Rect2 = resized[index]
			var b: Rect2 = fresh[index]
			assert_true(
				a.position.distance_to(b.position) < 0.5 and a.size.distance_to(b.size) < 0.5,
				"%s %s→%s：第 %d 项 %s 与新开 %s 一致" % [key, from, to, index, a, b]
			)


## 同游戏里改窗口（GameUiCoordinator._refresh_scale 与设置改缩放）：按新窗口算倍率、按比例缩放已建控件、重排菜单。
func _resize(size: Vector2i) -> void:
	var previous: float = UiScale.factor
	screen = size
	get_window().size = size
	UiScale.configure(1.0, 100, Vector2(size))
	UiScale.rescale_controls(host._root, UiScale.factor / previous)
	host._layout()
	await wait_process_frames(2)


func _open(key: StringName, count: int, cells: bool) -> void:
	var options: Array[MenuOption] = []
	for index: int in count:
		var option: MenuOption = MenuOption.make(index, TextRef.ui("common.yes"))
		if cells:
			option.cells = [
				TextRef.ui("fleet.ship_cell.unknown"),
				TextRef.ui("fleet.ship_cell.durability", [70 + index, 80]),
				TextRef.ui("fleet.ship_cell.count", [18 + index]),
			]
		options.append(option)
	var task: Callable = func() -> void: await host.choose(MenuSpec.make(key, options))
	task.call()
	await wait_process_frames(3)


## 面板、每行、每行的分列格（全局矩形）。
func _rects() -> Array[Rect2]:
	var rects: Array[Rect2] = [host._panel.get_global_rect()]
	for button: Button in host._buttons:
		rects.append(button.get_global_rect())
		var row: Node = button.get_node_or_null(NodePath(HdRowCells.NODE))
		if row != null:
			for cell: Node in row.get_children():
				rects.append((cell as Control).get_global_rect())
	return rects
