# 验收：无（A4 航海图未测绘区纹样的摆放规则：用户 2026-11-18 选 图-1 A＋图-3 B，纯装饰不透露地形）
extends GutTest

const AREA: Rect2 = Rect2(0, 0, 1000, 500)


## 左半边未测绘、右半边已测绘的假地图：显示 UV 与屏幕按 AREA 线性换算。
func _free(rect: Rect2) -> bool:
	return rect.end.x <= 500.0


func _to_screen(display: Vector2) -> Vector2:
	return display * AREA.size


func _to_display(screen: Vector2) -> Vector2:
	return screen / AREA.size


func _sizes() -> Dictionary:
	return {
		"wind_west": Vector2(200, 120),
		"cloud": Vector2(180, 70),
		"whale_a": Vector2(160, 80),
		"wave_a": Vector2(150, 20),
	}


func _place(decor: ChartDecor, taken: Array[Rect2], settle: bool) -> Dictionary[String, Rect2]:
	return decor.place(_sizes(), AREA, _free, taken, _to_screen, _to_display, 10.0, settle)


func test_only_in_uncharted_and_each_once_without_overlap() -> void:
	var decor: ChartDecor = ChartDecor.new()
	var placed: Dictionary[String, Rect2] = _place(decor, [], true)
	assert_eq(placed.size(), 4, "四件都摆得下")
	var rects: Array = placed.values()
	for index: int in rects.size():
		var rect: Rect2 = rects[index]
		assert_lte(rect.end.x, 500.0, "只摆在未测绘的左半边")
		assert_true(AREA.encloses(rect))
		for other: int in range(index + 1, rects.size()):
			var next: Rect2 = rects[other]
			assert_false(rect.intersects(next), "纹样之间不相叠")


func test_avoids_taken_rects() -> void:
	var decor: ChartDecor = ChartDecor.new()
	var label: Rect2 = Rect2(100, 100, 300, 300)
	var placed: Dictionary[String, Rect2] = _place(decor, [label], true)
	for rect: Rect2 in placed.values():
		assert_false(rect.intersects(label), "避开港名牌、船位、钮组")


func test_valid_pieces_stay_put_and_dragging_does_not_refill() -> void:
	var decor: ChartDecor = ChartDecor.new()
	var first: Dictionary[String, Rect2] = _place(decor, [], true)
	var again: Dictionary[String, Rect2] = _place(decor, [], true)
	assert_eq(again, first, "取景不变时纹样不动")
	# 一块纸牌压到风神上：拖动中只拿掉它，不补摆；松手后补到别处。
	var blocker: Rect2 = first["wind_west"].grow(-10.0)
	var dragging: Dictionary[String, Rect2] = _place(decor, [blocker], false)
	assert_false(dragging.has("wind_west"), "拖动中拿掉不合法的")
	assert_eq(dragging.size(), first.size() - 1, "其余留着")
	var settled: Dictionary[String, Rect2] = _place(decor, [blocker], true)
	assert_true(settled.has("wind_west"), "静止后补摆")
	assert_false(settled["wind_west"].intersects(blocker))


func test_nothing_when_no_room() -> void:
	var decor: ChartDecor = ChartDecor.new()
	var none: Callable = func(_rect: Rect2) -> bool: return false
	var placed: Dictionary[String, Rect2] = decor.place(
		_sizes(), AREA, none, [], _to_screen, _to_display, 10.0, true
	)
	assert_true(placed.is_empty(), "全部已测绘时一件不摆")


func test_grid_marks_cells_touching_charted_points() -> void:
	var charted: Callable = func(point: Vector2) -> bool: return point.x >= 50.0
	var grid: Dictionary = ChartDecor.free_grid(Vector2(100, 40), 20.0, charted)
	assert_true(ChartDecor.grid_free(grid, Rect2(0, 0, 40, 40)), "左边两列空")
	assert_false(ChartDecor.grid_free(grid, Rect2(0, 0, 60, 20)), "盖到第三列（含已测绘点）就不空")
	assert_true(ChartDecor.rect_free(Rect2(0, 0, 45, 30), 20.0, charted))
	assert_false(ChartDecor.rect_free(Rect2(0, 0, 55, 30), 20.0, charted))
