# MOD08:DOS:EXPLORE:RULE:chart：90x45有效格，每行96位；6位尾部保持不变。
class_name ChartRules
extends RefCounted


static func mark(world: WorldState, cell: Vector2i, report: bool = true) -> void:
	if cell.y < 0 or cell.y >= 45:
		return
	var index: int = cell.y * 96 + posmod(cell.x, 90)
	if index >= world.charted_cells.size() or world.charted_cells[index]:
		return
	world.charted_cells[index] = true
	world.total_charted = IntOps.u16(world.total_charted + 1)
	if report:
		world.unreported_charted = IntOps.u16(world.unreported_charted + 1)


static func initialize(world: WorldState) -> void:
	for row: int in range(8, 18):
		for column: int in range(4, 17):
			mark(world, Vector2i(column, row), false)


static func reveal(world: WorldState, pos: Vector2i) -> void:
	var cell: Vector2i = Vector2i(IntOps.div_trunc(pos.x, 24), IntOps.div_trunc(pos.y, 24))
	for row: int in range(cell.y - 1, cell.y + 2):
		for column: int in range(cell.x - 1, cell.x + 2):
			mark(world, Vector2i(column, row))


static func finish(world: WorldState) -> void:
	for row: int in 45:
		for column: int in 90:
			var index: int = row * 96 + column
			if index < world.charted_cells.size():
				world.charted_cells[index] = true
