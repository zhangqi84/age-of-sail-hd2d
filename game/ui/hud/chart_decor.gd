# A4 航海图：未测绘区的古海图纹样（用户 2026-11-18 选 图-1 A＋图-3 B：羊皮纸面板，未测绘区加云雾、鲸、海蛇、
# 风神纹样）。纯装饰，不透露地形：只摆进未测绘区（向内收 INSET），避开港名牌、船位、光标与缩放钮组；
# 每种一屏最多一次，按 ORDER 先摆大件（风神、云、鲸、海蛇），浪纹填空隙，每件取离已摆纹样最远的位置。
# 纹样随地图走：位置记成显示坐标（0..1 的显示 UV），大小按屏幕固定（缩放不变大小）；平移、缩放后
# 仍然合法的保留不动，不合法的拿掉，静止时（不在拖动中）再给空出来的补位。切图未入库时一件也不摆。
class_name ChartDecor
extends RefCounted

## 切图键名（ui:hd2d.chart.decor.<名>）与 1920 设计宽度；先大件后浪纹。宽度照定稿帧 图-02、03 上的相对大小
## （风神约 280、云 225、鲸 190～200、海蛇 150）；留白放不下的那件这一屏就不摆，不缩小硬塞。
const ORDER: Array[Array] = [
	["wind_west", 280.0],
	["wind_east", 280.0],
	["cloud", 225.0],
	["whale_a", 190.0],
	["serpent", 150.0],
	["whale_b", 200.0],
	["wave_long", 300.0],
	["wave_a", 200.0],
	["wave_c", 190.0],
	["wave_b", 150.0],
	["wave_d", 140.0],
]
## 未测绘区向内收的设计像素（美术摆放规则）。
const INSET: float = 22.0
## 候选位置的网格步长（设计像素）。
const STEP: float = 24.0

## 名 → 中心的显示 UV。
var anchors: Dictionary[String, Vector2] = {}


## 摆放（纯计算，便于用例直接测）。
## sizes：名 → 屏幕大小（没有切图的不列）；area：可摆的屏幕矩形（已内收）；
## free：屏幕矩形 → 是否整块落在未测绘区；taken：要避开的屏幕矩形；
## to_screen / to_display：显示 UV ↔ 屏幕坐标；step：候选网格步长（屏幕像素）；settle：为真时给空位补摆。
## 返回 名 → 屏幕矩形。
func place(
	sizes: Dictionary,
	area: Rect2,
	free: Callable,
	taken: Array[Rect2],
	to_screen: Callable,
	to_display: Callable,
	step: float,
	settle: bool
) -> Dictionary[String, Rect2]:
	var placed: Dictionary[String, Rect2] = {}
	var blocked: Array[Rect2] = taken.duplicate()
	# 先留下仍然合法的。
	for row: Array in ORDER:
		var name: String = row[0]
		if not anchors.has(name) or not sizes.has(name):
			continue
		var size: Vector2 = sizes[name]
		var center: Vector2 = to_screen.call(anchors[name])
		var rect: Rect2 = Rect2(center - size * 0.5, size)
		if _fits(rect, area, free, blocked):
			placed[name] = rect
			blocked.append(rect)
		else:
			anchors.erase(name)
	if not settle:
		return placed
	for row: Array in ORDER:
		var name: String = row[0]
		if placed.has(name) or not sizes.has(name):
			continue
		var size: Vector2 = sizes[name]
		var best: Rect2 = Rect2()
		var best_score: float = -1.0
		var y: float = area.position.y
		while y + size.y <= area.end.y:
			var x: float = area.position.x
			while x + size.x <= area.end.x:
				var rect: Rect2 = Rect2(Vector2(x, y), size)
				if _fits(rect, area, free, blocked):
					var score: float = _spread(rect, placed, area)
					if score > best_score:
						best_score = score
						best = rect
				x += step
			y += step
		if best_score >= 0.0:
			placed[name] = best
			blocked.append(best)
			anchors[name] = to_display.call(best.get_center())
	return placed


func clear() -> void:
	anchors.clear()


static func _fits(rect: Rect2, area: Rect2, free: Callable, blocked: Array[Rect2]) -> bool:
	if not area.encloses(rect):
		return false
	for other: Rect2 in blocked:
		if other.intersects(rect):
			return false
	return free.call(rect)


## 离已摆纹样最近的距离（一件都没摆时取离区域中心的距离，先占大块空白的中间偏外）。
static func _spread(rect: Rect2, placed: Dictionary[String, Rect2], area: Rect2) -> float:
	var center: Vector2 = rect.get_center()
	if placed.is_empty():
		return area.size.length() - center.distance_to(area.get_center())
	var nearest: float = INF
	for other: Rect2 in placed.values():
		nearest = minf(nearest, center.distance_to(other.get_center()))
	return nearest


## 矩形里按半步长取样（含四边），charted（屏幕点 → 是否已测绘）都为假才算空。
static func rect_free(rect: Rect2, step: float, charted: Callable) -> bool:
	var half: float = step * 0.5
	var y: float = rect.position.y
	while true:
		var x: float = rect.position.x
		while true:
			if charted.call(Vector2(minf(x, rect.end.x), minf(y, rect.end.y))):
				return false
			if x >= rect.end.x:
				break
			x += half
		if y >= rect.end.y:
			break
		y += half
	return true


## 屏幕格网（步长 step，铺满 size）：每格的四角、四边中点与中心都未测绘才算空。
## 测绘格在屏幕上至少约 0.8 个步长宽，九点取样不会漏掉格内的已测绘格。
static func free_grid(size: Vector2, step: float, charted: Callable) -> Dictionary:
	var columns: int = ceili(size.x / step)
	var rows: int = ceili(size.y / step)
	var cells: PackedByteArray = PackedByteArray()
	cells.resize(columns * rows)
	for row: int in rows:
		for column: int in columns:
			var origin: Vector2 = Vector2(column, row) * step
			var empty: bool = true
			for fy: float in [0.0, 0.5, 1.0]:
				for fx: float in [0.0, 0.5, 1.0]:
					if charted.call(origin + Vector2(fx, fy) * step):
						empty = false
						break
				if not empty:
					break
			cells[row * columns + column] = 1 if empty else 0
	return {"cells": cells, "columns": columns, "rows": rows, "step": step}


## 矩形盖到的格网格子全空才算空。
static func grid_free(grid: Dictionary, rect: Rect2) -> bool:
	var step: float = grid["step"]
	var columns: int = grid["columns"]
	var rows: int = grid["rows"]
	var cells: PackedByteArray = grid["cells"]
	var left: int = maxi(0, floori(rect.position.x / step))
	var top: int = maxi(0, floori(rect.position.y / step))
	var right: int = mini(columns - 1, ceili(rect.end.x / step) - 1)
	var bottom: int = mini(rows - 1, ceili(rect.end.y / step) - 1)
	for row: int in range(top, bottom + 1):
		for column: int in range(left, right + 1):
			if cells[row * columns + column] == 0:
				return false
	return true
