# 需求：REQ-M07-SUMMARY   验收：ACC-M07-SUMMARY
# 出处：RC-121（情报 → 航海图点了没反应）；原版 MENU26 第 7 项 22CCE..22F75（docs/research/sea-chart-window.md）。
# 全图选格每次轮询耗 R100（网格选择器 1B014），细图只等键（183F9）不取随机；只读，不写测绘与舰队。
extends GutTest


func _context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.world.current_port_id = -1
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


func _chart(world: WorldState, cells: Array[Vector2i]) -> void:
	world.charted_cells.resize(SeaChartRules.ROWS * SeaChartRules.STRIDE)
	world.charted_cells.fill(false)
	for cell: Vector2i in cells:
		world.charted_cells[cell.y * SeaChartRules.STRIDE + cell.x] = true
	world.total_charted = cells.size()


func test_start_cell_is_fleet_cell_and_row_clamped() -> void:
	assert_eq(SeaChartRules.start_cell(Vector2i(1440, 300)), Vector2i(60, 12))
	assert_eq(SeaChartRules.start_cell(Vector2i(2160 + 30, 0)), Vector2i(1, 0), "列按 2160 回绕")
	assert_eq(SeaChartRules.start_cell(Vector2i(0, 1070)), Vector2i(0, 43), "第 44 行夹到 43（原版越界读）")


func test_viewable_needs_any_of_four_and_does_not_wrap_at_last_column() -> void:
	var world: WorldState = WorldState.new()
	_chart(world, [Vector2i(11, 21)])
	assert_true(SeaChartRules.viewable(world, Vector2i(10, 20)), "右下一格测绘过就能看")
	assert_true(SeaChartRules.viewable(world, Vector2i(11, 21)))
	assert_false(SeaChartRules.viewable(world, Vector2i(12, 21)))
	assert_false(SeaChartRules.viewable(world, Vector2i(11, 44)), "光标只到 43 行")
	_chart(world, [Vector2i(0, 5)])
	assert_false(SeaChartRules.viewable(world, Vector2i(89, 5)), "第 89 列右半读行尾填充位，不回绕到第 0 列")
	assert_eq(
		SeaChartRules.quadrants(world, Vector2i(89, 5)),
		[false, true, false, false] as Array[bool],
		"画细图时列回绕（照原版与判定不一致）"
	)


func test_cell_value_round_trips_and_rejects_row_44() -> void:
	var cell: Vector2i = Vector2i(37, 43)
	assert_eq(SeaChartRules.cell_of(SeaChartRules.cell_value(cell)), cell)
	assert_eq(SeaChartRules.cell_of(44 * 90), Vector2i(-1, -1))
	assert_eq(SeaChartRules.cell_of(-1), Vector2i(-1, -1))


func test_select_empty_then_view_detail_then_cancel() -> void:
	var empty: int = SeaChartRules.cell_value(Vector2i(40, 30))
	var seen: Vector2i = Vector2i(10, 20)
	var ctx: FlowContext = _context(
		[
			{"expect": "fleet.information.chart", "choose": empty, "wait_units": 3},
			{"expect": "fleet.information.chart", "choose": SeaChartRules.cell_value(seen)},
			{"expect": "fleet.information.chart_detail", "choose": 0, "wait_units": 7},
			{"expect": "fleet.information.chart", "cancelled": true, "wait_units": 2},
		]
	)
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.world_x = 24 * 5 + 3
	fleet.world_y = 24 * 6 + 1
	_chart(ctx.state.world, [Vector2i(11, 20), Vector2i(5, 6)])
	ctx.state.port_locations[0].known = true
	var before: Dictionary = ctx.state.to_dict()
	var start: Dictionary = before["rng"]
	var seed: int = start["main"]
	var result: FlowResult = await SeaChartFlow.run(ctx, TextRef.ui("common.back"))
	assert_eq(result.kind, FlowResult.Kind.OK)
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.remaining(), 0)
	var first: SeaChartSpec = ui.menus[0]
	assert_eq(first.cell, Vector2i(5, 6), "打开时光标在旗舰所在测绘格")
	assert_eq(first.fleet_position, Vector2i(fleet.world_x, fleet.world_y))
	assert_false(first.detail)
	assert_eq(first.map, ctx.data.world_map())
	assert_eq(first.ports.size(), 1, "只标已知港口")
	# RC-181：港名与港口一一对应；没改名用原版港名文本
	var location: PortLocation = ctx.state.port_locations[0]
	assert_eq(first.port_names.size(), 1)
	assert_eq(first.port_names[0].id, StringName(location.name_text_id))
	assert_eq(first.port_custom, [location.custom_name] as Array[String])
	var retry: SeaChartSpec = ui.menus[1]
	assert_eq(retry.cell, Vector2i(5, 6), "四格都没测绘：静默回选择器，光标退回上一次的单元")
	var detail: SeaChartSpec = ui.menus[2]
	assert_true(detail.detail)
	assert_eq(detail.cell, seen)
	assert_eq(detail.quadrants, [false, true, false, false] as Array[bool])
	var back: SeaChartSpec = ui.menus[3]
	assert_eq(back.cell, seen, "看完细图回全图，光标停在刚看的单元")
	# 选择器三次共 5 单位（3、0、2）各取一次 R100；细图的 7 单位不取。
	var reference: GameRng = GameRng.create_main(seed)
	reference.idle_draws(3 + 0 + 2)
	var after: Dictionary = ctx.state.to_dict()
	var seeds: Dictionary = after["rng"]
	var main: int = seeds["main"]
	assert_eq(main, reference.seed_state)
	after.erase("rng")
	before.erase("rng")
	assert_eq(after, before, "只读")


func test_info_menu_item_7_opens_chart() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "fleet.information", "choose": 7},
			{"expect": "fleet.information.chart", "cancelled": true},
			{"expect": "fleet.information", "cancelled": true},
		]
	)
	_chart(ctx.state.world, [Vector2i(5, 6)])
	Diagnostics.clear()
	var result: FlowResult = await InfoMenuFlow.run(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.remaining(), 0)
	var chart: SeaChartSpec = ui.menus[1]
	assert_eq(chart.title.id, InformationText.menu(InfoMenuFlow.OFFSETS[7]).id, "标题是原版菜单名“航海图”")
	var warnings: Array = Diagnostics.history().filter(
		func(d: Dictionary) -> bool: return d.code == &"fleet.info_window_unwired"
	)
	assert_eq(warnings.size(), 0, "第 7 项不再报未接线")
