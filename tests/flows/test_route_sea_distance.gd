# 需求：#322 第 9 项口径 B   验收：ACC-X-NATURAL-ROUTES
# 路线推进器手动航行用的海上距离场（tests/scenarios/route/sea_distance.gd）。
# 只替推进器挑方向，不进入游戏规则；这里核对它与 MoveRules 的可通行、东西绕回一致。
extends GutTest

const WATER: int = 0
const LAND: int = 0x40


func open_map(width: int, height: int) -> PackedByteArray:
	var tiles: PackedByteArray = []
	tiles.resize(width * height)
	tiles.fill(WATER)
	return tiles


func wall(tiles: PackedByteArray, width: int, height: int, column: int) -> void:
	for y: int in height:
		tiles[y * width + column] = LAND


## 中间一道陆地墙：从西侧去东侧只能跨东西接缝绕过去，右邻按接缝绕回。
func test_field_wraps_across_the_seam() -> void:
	var tiles: PackedByteArray = open_map(40, 12)
	wall(tiles, 40, 12, 20)
	var map: WorldMapDef = WorldMapDef.new(40, 12, tiles)
	var field: SeaDistance = SeaDistance.new(map)
	var target: Vector2i = Vector2i(30, 6)
	field.build(target, Vector2i(5, 6), PackedByteArray(), [target])
	# 墙 x=20 让 x=19 也不可通行（2×2 船体），往东只能经接缝：5→0→39→30 共 15 步。
	assert_eq(field.value(Vector2i(5, 6)), 15)
	assert_eq(MoveRules.passable(map, Vector2i(19, 6)), false)
	assert_eq(field.value(Vector2i(19, 6)), -1)
	assert_eq(field.value(Vector2i(4, 6)), 14)
	assert_true(field.descent(Vector2i(5, 6)) in [5, 6, 7], "下降方向朝西，经接缝")


## 最东一列按接缝绕回判可通行（MoveRules.step 跨接缝按 map.width 取模）。
func test_east_column_is_open_when_seam_side_is_water() -> void:
	var map: WorldMapDef = WorldMapDef.new(16, 8, open_map(16, 8))
	var field: SeaDistance = SeaDistance.new(map)
	var target: Vector2i = Vector2i(2, 3)
	field.build(target, Vector2i(15, 3), PackedByteArray(), [target])
	assert_eq(field.value(Vector2i(15, 3)), 3)


## 缩短量：只列出比船位更近的方向，已实测走不动的方向跳过。
func test_gains_lists_only_descending_unblocked_headings() -> void:
	var map: WorldMapDef = WorldMapDef.new(30, 30, open_map(30, 30))
	var field: SeaDistance = SeaDistance.new(map)
	var target: Vector2i = Vector2i(15, 25)
	field.build(target, Vector2i(15, 5), PackedByteArray(), [target])
	# 8 邻距离下正南、西南、东南都缩短 1。
	assert_eq(field.gains(Vector2i(15, 5)), {3: 1, 4: 1, 5: 1})
	assert_eq(field.gains(Vector2i(15, 5), [4]), {3: 1, 5: 1})


## 暴风区块每步记 STORM_COST：同一终点，标了暴风的区块里距离变大，绕得开就绕开。
func test_storm_regions_raise_cost() -> void:
	var width: int = SeaDistance.REGION * 4
	var height: int = SeaDistance.REGION * 3
	var tiles: PackedByteArray = open_map(width, height)
	wall(tiles, width, height, 250)  # 挡住经东西接缝绕行
	var map: WorldMapDef = WorldMapDef.new(width, height, tiles)
	var calm: SeaDistance = SeaDistance.new(map)
	var stormy: SeaDistance = SeaDistance.new(map, calm)
	var storm: PackedByteArray = []
	storm.resize(SeaDistance.REGION_COLUMNS * 15)
	storm[1] = 1  # 第 0、1 行第 1 列区块（x 72..143，y 0..143）
	storm[SeaDistance.REGION_COLUMNS + 1] = 1
	var ship: Vector2i = Vector2i(10, 30)
	var target: Vector2i = Vector2i(120, 30)
	calm.build(target, ship, PackedByteArray(), [target])
	stormy.build(target, ship, storm, [target])
	assert_eq(calm.value(ship), 110)
	assert_gt(stormy.value(ship), calm.value(ship))
	# 硬穿暴风区要走 49 格暴风（每格多记 STORM_COST-1）；距离场的值不超过这条路。
	assert_lte(stormy.value(ship), 110 + 49 * (SeaDistance.STORM_COST - 1))
