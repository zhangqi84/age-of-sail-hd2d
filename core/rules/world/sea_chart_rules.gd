# RC-121 / NAV-9：MENU26 第 7 项“航海图”的选格判定（docs/research/sea-chart-window.md，中文 22CCE..22F75）。
# 测绘位图 90 列 × 45 行，每格 24×24 世界格，WorldState.charted_cells 行宽 96 位（后 6 位恒为假）。
# 单元一律用测绘列（世界 X / 24）；原版屏幕整体右移 30 列（DS:6D5）只是画法，交表现层。只读，不抽随机。
class_name SeaChartRules
extends RefCounted

const COLUMNS: int = 90
const ROWS: int = 45
const STRIDE: int = 96
## 一个测绘格覆盖的世界格数。
const CELL: int = 24
## DS:6D5 = 1Eh：屏幕列 = (测绘列 + 30) mod 90，美洲在最左。
const DISPLAY_SHIFT: int = 30
## 1B014 光标是 2×2，上下只走 0..43 行。
const LAST_ROW: int = ROWS - 2


## 22D03..22D31：打开时光标左上格就是旗舰所在测绘格。原版 Y ≥ 1056 时会落到第 44 行，2×2 判定越界读
## DS:1004..100F；这里夹到 43（已定位缺陷，原版数据碰不到）。
static func start_cell(position: Vector2i) -> Vector2i:
	@warning_ignore("integer_division")
	var column: int = posmod(position.x, COLUMNS * CELL) / CELL
	@warning_ignore("integer_division")
	var row: int = clampi(position.y / CELL, 0, LAST_ROW)
	return Vector2i(column, row)


## 选格回答的编号：row * 90 + column（同 1B014 的单元号，只是列用测绘列）。
static func cell_value(cell: Vector2i) -> int:
	return cell.y * COLUMNS + cell.x


## 回答编号还原成单元；越界（行超出 0..43）返回 (-1, -1)。
static func cell_of(value: int) -> Vector2i:
	@warning_ignore("integer_division")
	var row: int = value / COLUMNS
	if value < 0 or row > LAST_ROW:
		return Vector2i(-1, -1)
	return Vector2i(value % COLUMNS, row)


## 22D37..22DB1：2×2 中任一格测绘过就能看细图。列不回绕：第 89 列的右半读到行尾填充位（恒为假），
## 只看左半两格，照原版。
static func viewable(world: WorldState, cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= COLUMNS or cell.y < 0 or cell.y > LAST_ROW:
		return false
	for row: int in range(cell.y, cell.y + 2):
		for column: int in range(cell.x, cell.x + 2):
			if _charted(world, row * STRIDE + column):
				return true
	return false


## 22910 模式 0 的逐象限门：[左上, 右上, 左下, 右下] 是否已测绘；画细图时列按 90 回绕（与 viewable 不同，
## 照原版）。没测绘的象限原版平涂海色。
static func quadrants(world: WorldState, cell: Vector2i) -> Array[bool]:
	var result: Array[bool] = []
	for row: int in range(cell.y, cell.y + 2):
		for column: int in range(cell.x, cell.x + 2):
			result.append(_charted(world, row * STRIDE + posmod(column, COLUMNS)))
	return result


static func _charted(world: WorldState, index: int) -> bool:
	return index >= 0 and index < world.charted_cells.size() and world.charted_cells[index]
