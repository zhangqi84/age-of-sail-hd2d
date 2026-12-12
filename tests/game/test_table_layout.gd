# 验收：无（主导 10-26 派单：王宫势力状况、主公情报等表格只显示一行）
# 表格外框按选项数撑开，至少 TableLayout.MIN_ROWS 行；挡住主角时先横向让开，不压成一行。
extends GutTest

var original_size: Vector2i


func before_each() -> void:
	original_size = get_window().size
	get_window().size = Vector2i(1920, 1080)


func after_each() -> void:
	get_window().size = original_size


func _table(rows: int) -> TableMenuSpec:
	var table: TableMenuSpec = TableMenuSpec.new()
	table.id = &"fixture.table"
	table.title = TextRef.ui("common.confirm")
	table.columns = [TextRef.ui("common.yes")]
	for index: int in rows:
		table.options.append(MenuOption.make(index, TextRef.ui("common.yes")))
		table.cells.append([TextRef.ui("common.yes")])
	return table


func _host() -> GameUi:
	var host: GameUi = GameUi.new()
	host.text_service = TextService.new()
	add_child_autofree(host)
	return host


func test_table_beside_player_keeps_at_least_eight_rows() -> void:
	var host: GameUi = _host()
	var player: Rect2 = Rect2(Vector2(930, 380), Vector2(64, 96))
	host.set_avoid_rect(player)
	host.choose(_table(3))
	for frame: int in 3:
		await get_tree().process_frame
	assert_gte(host._table_panel.rows_per_page, TableLayout.MIN_ROWS)
	assert_false(host._panel.get_rect().intersects(player), "表格不压住主角")
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	assert_true(safe.encloses(host._panel.get_rect()))
	host.cancel()


func test_long_table_grows_with_option_count() -> void:
	var host: GameUi = _host()
	host.choose(_table(10))
	for frame: int in 3:
		await get_tree().process_frame
	assert_gte(host._table_panel.rows_per_page, 10)
	host.cancel()


func test_facility_table_grows_below_submenu_area() -> void:
	var host: GameUi = _host()
	host.choose(_table(12))
	for frame: int in 3:
		await get_tree().process_frame
	var area: Rect2 = Rect2(Vector2(16, 136), Vector2(560, 448))
	var size: Vector2 = TableLayout.facility_size(host, area)
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	assert_gt(size.y, area.size.y)
	assert_lte(area.position.y + size.y, safe.end.y)
	host._panel.size = size
	TableLayout.fit_rows(host)
	assert_gte(host._table_panel.rows_per_page, TableLayout.MIN_ROWS)
	host.cancel()


func test_empty_table_explains_itself() -> void:
	var host: GameUi = _host()
	var table: TableMenuSpec = _table(0)
	table.empty_text = TextRef.ui("item.none")
	host.choose(table)
	for frame: int in 3:
		await get_tree().process_frame
	var empty: Label = host._table_panel.find_child("EmptyText", true, false) as Label
	assert_not_null(empty, "空表有说明")
	assert_true(empty.is_visible_in_tree())
	host.cancel()
