# hd2d-city.md 9.41（用户 2026-11-09：挂牌要挂在设施所在建筑的外墙上，铁架从墙伸出）。
# 门旁挂牌的铁臂根部落在哪面墙上：按铁臂实际落的那一列量墙面前沿和墙顶，供 Hd2dCitySigns 选挂点。
# 只读城市几何，不改任何状态。
class_name Hd2dCitySignWall
extends RefCounted

## 铁臂根部两侧各量这么宽（米），两列都要是同一面墙，铁臂才不会一半悬在户角外。
const ROOT_HALF: float = 0.06
## 墙面前紧贴的实心体高过这么多（米）就算挡住铁臂（0.4 米岸沿、0.6 米矮台沿不算）。
const ROOT_CLEAR: float = 1.0


## 门位 door 的挂牌铁臂根部在 x（米）时，墙面前沿 z 与墙顶高度（米），即 Vector2(前沿, 墙顶)；
## 那一列在门所在立面上没有墙、两侧不是同一面墙时为 Vector2(NAN, NAN)。
## 墙面前沿与 Hd2dCityGeometry.sign_wall_front 同法（从门所在立面那一行往南走到同一户的最前一格），只是列号取铁臂所在列。
static func face(door: Vector2i, x: float, geometry: Hd2dCityGeometry) -> Vector2:
	var none: Vector2 = Vector2(NAN, NAN)
	var size: float = geometry.cell_size
	var left: Vector2 = _column(door, floori((x - ROOT_HALF) / size), geometry)
	var right: Vector2 = _column(door, floori((x + ROOT_HALF) / size), geometry)
	if is_nan(left.x) or is_nan(right.x) or absf(left.x - right.x) > 0.01:
		return none
	return Vector2(left.x, minf(left.y, right.y))


static func _column(door: Vector2i, column: int, geometry: Hd2dCityGeometry) -> Vector2:
	var none: Vector2 = Vector2(NAN, NAN)
	var map: CityMapDef = geometry.map
	var row: int = geometry.door_face(door).y
	if row < 0 or column < 0 or column >= map.width or not geometry.is_solid(Vector2i(column, row)):
		return none
	var houses: Hd2dCityHouses = geometry.houses
	var owner: Variant = houses._covered.get(Vector2i(column, row))
	while row + 1 < map.height and geometry.is_solid(Vector2i(column, row + 1)):
		var next: Vector2i = Vector2i(column, row + 1)
		if houses.yards.has(next) or (owner != null and houses._covered.get(next) != owner):
			break
		row += 1
	var cell: Vector2i = Vector2i(column, row)
	var ahead: Vector2i = cell + Vector2i(0, 1)
	if (
		ahead.y < map.height
		and geometry.is_solid(ahead)
		and not houses.yards.has(ahead)
		and geometry.height(ahead) > ROOT_CLEAR
	):
		# 墙面前紧贴着别的实心体（另一户、未分户的盒体）：铁臂会插进去。
		return none
	var top: float = geometry.height(cell)
	if houses._covered.has(cell):
		var house: Hd2dCityHouses.House = houses._covered[cell]
		top = house.eave
	return Vector2((row + 1.0) * geometry.cell_size - houses.front_recess(cell), top)
