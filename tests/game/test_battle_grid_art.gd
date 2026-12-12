# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-033（RC1 严格走查报 view.hd2d_placeholder key=battle_grid decals=0、battle_wind_vane）：
# 海战格子贴花与风向标的美术已由 #443 入库，正式解析器（严格模式）应全部取到，不再记占位。
extends GutTest


func test_grid_decals_and_wind_vane_resolve_in_strict_mode() -> void:
	var art: ArtResolver = ArtResolver.new()
	art.strict = true
	var grid: BattleGrid = BattleGrid.new()
	add_child_autofree(grid)
	grid.configure(2.5, art)
	var bits: int = grid.shader_material.get_shader_parameter("textures_on")
	assert_eq(bits, 63, "六种格子贴花都取到美术图")
	var vane: BattleWindVane = BattleWindVane.new()
	add_child_autofree(vane)
	vane.configure(art)
	assert_not_null(vane.dial.texture, "风向标盘底")
	assert_not_null(vane.needle.texture, "风向标指针")


## 金线海图：航线取曲线后点数变多、末端让出罗盘；清标记时航线和光标样式一起清。
func test_route_is_rounded_and_cleared() -> void:
	var grid: BattleGrid = BattleGrid.new()
	add_child_autofree(grid)
	var cells: Array[Vector2i] = [
		Vector2i(10, 10), Vector2i(10, 9), Vector2i(11, 9), Vector2i(12, 8)
	]
	grid.set_route(cells)
	var count: int = grid.shader_material.get_shader_parameter("route_n")
	assert_gt(count, cells.size(), "取曲线")
	assert_lte(count, BattleGrid.ROUTE_MAX)
	var points: PackedVector2Array = grid.shader_material.get_shader_parameter("route")
	var goal: Vector2 = Vector2(12.5, 8.5 * BattleGrid.ROUND_Y)
	assert_gt(points[count - 1].distance_to(goal), 0.2, "末端让出罗盘")
	grid.set_cursor_style(BattleGrid.CURSOR_BLOCKED)
	grid.set_range(cells, BattleGrid.RANGE_MOVE)
	var moving: bool = grid.shader_material.get_shader_parameter("move_on")
	assert_true(moving)
	grid.clear_marks()
	count = grid.shader_material.get_shader_parameter("route_n")
	assert_eq(count, 0)
	var style: int = grid.shader_material.get_shader_parameter("cursor_style")
	assert_eq(style, BattleGrid.CURSOR_PLAIN)
	moving = grid.shader_material.get_shader_parameter("move_on")
	assert_false(moving)


func test_short_route_keeps_an_arrow() -> void:
	var grid: BattleGrid = BattleGrid.new()
	add_child_autofree(grid)
	var cells: Array[Vector2i] = [Vector2i(10, 10), Vector2i(10, 9)]
	grid.set_route(cells)
	var count: int = grid.shader_material.get_shader_parameter("route_n")
	assert_eq(count, 2, "一步也有航线")
	var none: Array[Vector2i] = [Vector2i(10, 10)]
	grid.set_route(none)
	count = grid.shader_material.get_shader_parameter("route_n")
	assert_eq(count, 0)
