# hd2d-city.md 第 9 节分户：宫殿主体（landmarks.palace.whole）。原版的宫殿立面有一排凸出的柱子，按南沿对齐切块会把
# 宫殿切成一条条 3 格宽的窄块，各成一户（一排小四坡顶）；进深再按 max_depth 切，后半截屋面剩成整片平顶（RC-051：
# 伊斯坦布尔北沿宫殿）。这里从宫殿大门往北取一整块矩形当主体，整块一户。纯网格计算，不抽随机。
class_name Hd2dCityPalaceBody
extends RefCounted

## 主体以外零头格压到的高度缺省值（米），landmarks.palace.rest_height。
const REST_HEIGHT: float = 1.0
## 往北扩展时，一行在大门所在连续段里的宽度不小于南沿那行宽度的这个比例才并入主体。
const MIN_ROW_SHARE: float = 0.6


## 主体矩形：从门面 face 往南走到簇的南沿一行，取那行包含门的连续段；再逐行往北，与该行的连续段取交集，
## 交集不小于南沿宽度的 MIN_ROW_SHARE 就并入。filled 为簇的格（含补平的空地与门位凹口）。门面不在簇里时为空。
static func rect(filled: Dictionary, face: Vector2i) -> Rect2i:
	if not filled.has(face):
		return Rect2i()
	var front: int = face.y
	while filled.has(Vector2i(face.x, front + 1)):
		front += 1
	var base: Vector2i = _run(filled, front, face.x)
	var span: Vector2i = base
	var top: int = front
	while true:
		var row: Vector2i = _run(filled, top - 1, face.x)
		var low: int = maxi(span.x, row.x)
		var high: int = mini(span.y, row.y)
		if high - low < (base.y - base.x) * MIN_ROW_SHARE:
			break
		span = Vector2i(low, high)
		top -= 1
	return Rect2i(span.x, top, span.y - span.x, front - top + 1)


## filled 加上夹在簇里的图块道具格（原版宫殿屋面上每隔几格一个塔尖 finial，映射表把它当道具，不算建筑，
## 屋面行因此被切成一段段）：立体格、带道具、左右或上下两侧都在簇里的并入。归户后道具不再单独立。
static func absorb(geometry: Hd2dCityGeometry, filled: Dictionary) -> Dictionary:
	var result: Dictionary = filled.duplicate()
	var low: Vector2i = Vector2i(geometry.map.width, geometry.map.height)
	var high: Vector2i = Vector2i(-1, -1)
	for cell: Vector2i in filled:
		low = low.min(cell)
		high = high.max(cell)
	for y: int in range(low.y, high.y + 1):
		for x: int in range(low.x, high.x + 1):
			var cell: Vector2i = Vector2i(x, y)
			if (
				filled.has(cell)
				or not geometry.is_solid(cell)
				or geometry.tile_prop(cell).is_empty()
			):
				continue
			var across: bool = (
				filled.has(cell + Vector2i.LEFT) and filled.has(cell + Vector2i.RIGHT)
			)
			var along: bool = filled.has(cell + Vector2i.UP) and filled.has(cell + Vector2i.DOWN)
			if across or along:
				result[cell] = true
	return result


## 主体 body 以外的簇格 → 压到的高度：立面前凸出的一排柱脚、北沿栏杆柱原版是 4 米高的单格墙，不另成户，
## 压成 rule.rest_height 米的矮台（用户 2026-10-30：柱脚改矮）。
static func rest(inside: Dictionary, body: Rect2i, rule: Dictionary) -> Dictionary:
	var height: float = Hd2dSceneDesc.number(rule, "rest_height", REST_HEIGHT)
	var result: Dictionary = {}
	for cell: Vector2i in inside:
		if not body.has_point(cell):
			result[cell] = height
	return result


## 把 rest 给出的格写进逐格缓存（Hd2dCityHouses.lower_leftovers 调用）；已压得更低、本来就不高于目标的格不动。
static func lower(geometry: Hd2dCityGeometry, memo: Hd2dCityCellMemo, cells: Dictionary) -> void:
	for cell: Vector2i in cells:
		var height: float = cells[cell]
		var known: float = memo.height(cell)
		var current: float = geometry.height(cell) if is_nan(known) else known
		if geometry.is_solid(cell) and current > height:
			memo.remember_height(cell, height)


## 第 y 行里包含 x 的连续段 [起, 止)；x 不在簇里时为空段。
static func _run(filled: Dictionary, y: int, x: int) -> Vector2i:
	if not filled.has(Vector2i(x, y)):
		return Vector2i(x, x)
	var low: int = x
	var high: int = x + 1
	while filled.has(Vector2i(low - 1, y)):
		low -= 1
	while filled.has(Vector2i(high, y)):
		high += 1
	return Vector2i(low, high)
