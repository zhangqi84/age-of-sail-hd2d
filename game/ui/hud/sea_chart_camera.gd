# RC-181（DEC-MODERNIZE）：航海图全图的取景、缩放与平移。原版全图固定显示整个世界（90×45 测绘格，
# 美洲在最左），已探索的地中海只占一小块。现在打开时按已探索范围加边距自动取景，可缩放、可拖动平移。
# 坐标用“显示 UV”：x = 显示列 ÷ 90（显示列 = 测绘列 + 30，左右回绕），y = 行 ÷ 45。地图区与世界同为 2:1，
# 横竖用同一倍率。只管换算，不画图。
class_name SeaChartCamera
extends RefCounted

## 最大倍率：一屏约 5.6×2.8 个测绘格（细图是 2×2）
const MAX_ZOOM: float = 16.0
## 滚轮、按钮一次缩放的倍数
const STEP: float = 1.25
## 自动取景四周留的边距（测绘格）
const MARGIN: float = 1.5

var zoom: float = 1.0
## 画面中心（显示 UV）
var center: Vector2 = Vector2(0.5, 0.5)


## 着色器用：画面 UV → 世界 UV 的起点与跨度（世界 UV 的 x 不含原版的 30 列右移）。
func region() -> Vector4:
	var half: float = 0.5 / zoom
	var shift: float = float(SeaChartRules.DISPLAY_SHIFT) / SeaChartRules.COLUMNS
	return Vector4(center.x - half - shift, center.y - half, 1.0 / zoom, 1.0 / zoom)


## 显示 UV → 地图区内的画面坐标；x 取离画面中心最近的那一份（回绕）。
func to_screen(display: Vector2, size: Vector2) -> Vector2:
	var dx: float = fposmod(display.x - center.x + 0.5, 1.0) - 0.5
	return Vector2((dx * zoom + 0.5) * size.x, ((display.y - center.y) * zoom + 0.5) * size.y)


## 地图区内的画面坐标 → 显示 UV（x 回绕到 0..1）。
func to_display(local: Vector2, size: Vector2) -> Vector2:
	var raw: Vector2 = _unwrapped(local, size)
	return Vector2(fposmod(raw.x, 1.0), raw.y)


## 以画面上 local 处为不动点缩放 factor 倍（滚轮、捏合在指针处缩放；按钮、手柄在画面中心）。
func zoom_at(factor: float, local: Vector2, size: Vector2) -> void:
	var anchor: Vector2 = _unwrapped(local, size)
	zoom = clampf(zoom * factor, 1.0, MAX_ZOOM)
	var offset: Vector2 = Vector2(local.x / size.x - 0.5, local.y / size.y - 0.5) / zoom
	center = anchor - offset
	_clamp()


## 拖动平移：地图跟着指针走 delta 像素。
func pan(delta: Vector2, size: Vector2) -> void:
	center -= Vector2(delta.x / size.x, delta.y / size.y) / zoom
	_clamp()


## 让显示 UV 矩形 rect 落在画面里（四周至少留 inset 比例）；已在画面里不动。
func ensure_visible(rect: Rect2, inset: float = 0.05) -> void:
	var half: float = 0.5 / zoom - inset / zoom
	var dx: float = fposmod(rect.get_center().x - center.x + 0.5, 1.0) - 0.5
	var reach: Vector2 = rect.size * 0.5
	if dx - reach.x < -half:
		center.x += dx - reach.x + half
	elif dx + reach.x > half:
		center.x += dx + reach.x - half
	var dy: float = rect.get_center().y - center.y
	if dy - reach.y < -half:
		center.y += dy - reach.y + half
	elif dy + reach.y > half:
		center.y += dy + reach.y - half
	_clamp()


## 自动取景：cells 为要框进来的测绘格（显示列、行）。横向找出最长的一段空列（回绕），其余就是要显示的范围；
## 加 MARGIN 边距后按能放下的最大倍率取景（不超过 MAX_ZOOM）。没有格时显示整个世界。
func fit(cells: Array[Vector2i]) -> void:
	zoom = 1.0
	center = Vector2(0.5, 0.5)
	if cells.is_empty():
		return
	var columns: int = SeaChartRules.COLUMNS
	var used: Array[bool] = []
	used.resize(columns)
	used.fill(false)
	var top: int = SeaChartRules.ROWS
	var bottom: int = -1
	for cell: Vector2i in cells:
		used[posmod(cell.x, columns)] = true
		top = mini(top, cell.y)
		bottom = maxi(bottom, cell.y)
	# 最长的一段空列（回绕）：从它之后开始数，占用范围最短
	var gap_start: int = 0
	var gap_length: int = 0
	for start: int in columns:
		if used[start] or used[posmod(start - 1, columns)] == false:
			continue
		var length: int = 0
		while length < columns and not used[posmod(start + length, columns)]:
			length += 1
		if length > gap_length:
			gap_start = start
			gap_length = length
	var first: int = posmod(gap_start + gap_length, columns)
	var span: float = float(columns - gap_length) + MARGIN * 2.0
	var height: float = float(bottom - top + 1) + MARGIN * 2.0
	zoom = clampf(minf(columns / span, SeaChartRules.ROWS / height), 1.0, MAX_ZOOM)
	var middle: float = first + (columns - gap_length) * 0.5
	center = Vector2(middle / columns, (top + (bottom - top + 1) * 0.5) / SeaChartRules.ROWS)
	_clamp()


func _unwrapped(local: Vector2, size: Vector2) -> Vector2:
	return center + Vector2(local.x / size.x - 0.5, local.y / size.y - 0.5) / zoom


func _clamp() -> void:
	center.x = fposmod(center.x, 1.0)
	var half: float = 0.5 / zoom
	center.y = clampf(center.y, half, 1.0 - half)
