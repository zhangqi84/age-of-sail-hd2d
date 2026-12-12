# 需求：REQ-M10-INIT   验收：ACC-M10-INIT
# 中文14005..14086采样公式、BD30窗口原点与装载器27F62写满72×72（docs/research/battle-terrain-window.md）。
# 期望按公式手算世界坐标，不由被测实现生成。
extends GutTest

const WIDTH: int = 2160
const HEIGHT: int = 1080

var _map: WorldMapDef


func before_all() -> void:
	var tiles: PackedByteArray = []
	tiles.resize(WIDTH * HEIGHT)
	for y: int in HEIGHT:
		for x: int in WIDTH:
			tiles[y * WIDTH + x] = _value(x, y)
	_map = WorldMapDef.new(WIDTH, HEIGHT, tiles)


func before_each() -> void:
	Diagnostics.clear()


static func _value(x: int, y: int) -> int:
	return (x + 3 * y) % 251


func _expected(x0: int, y0: int) -> PackedByteArray:
	var result: PackedByteArray = []
	for y: int in range(y0, y0 + 6):
		for x: int in range(x0, x0 + 6):
			var column: int = posmod(x, WIDTH)
			result.append(255 if y < 0 or y >= HEIGHT else _value(column, y))
	return result


func _outside_count() -> int:
	var count: int = 0
	for row: Dictionary in Diagnostics.history():
		if row["code"] == &"combat.terrain_outside_window":
			count += 1
	return count


func test_interior_matches_world_tiles() -> void:
	# 玩家(360,540)：窗口原点(336,504)；防守(365,545)起点为世界(363,543)。
	var samples: PackedByteArray = BattleTerrainSampler.sample(
		_map, Vector2i(360, 540), Vector2i(365, 545)
	)
	assert_eq(samples, _expected(363, 543))
	assert_eq(_outside_count(), 0)


func test_former_48_window_edge_now_inside() -> void:
	# 窗内第3列、第66行起：旧口径（中间48×48）会拒绝，72窗内应正常取样。
	var samples: PackedByteArray = BattleTerrainSampler.sample(
		_map, Vector2i(360, 540), Vector2i(341, 572)
	)
	assert_eq(samples, _expected(339, 570))
	assert_eq(_outside_count(), 0)


## ACC-M10-INIT-C23
func test_strip_seam_outside_window_uses_world_tiles() -> void:
	# 玩家(719,540)：bx=28夹到27，窗口(648,504)；防守在窗内第71列，起点第69列，越窗3列。
	var samples: PackedByteArray = BattleTerrainSampler.sample(
		_map, Vector2i(719, 540), Vector2i(719, 540)
	)
	assert_eq(samples.size(), 36)
	assert_eq(samples, _expected(717, 538))
	assert_eq(_outside_count(), 1)


## ACC-M10-INIT-C23
func test_world_wraps_east_west() -> void:
	# 第3条带最东：窗口(2088,504)，起点2157，越过2160绕回0..2。
	var samples: PackedByteArray = BattleTerrainSampler.sample(
		_map, Vector2i(2159, 540), Vector2i(2159, 540)
	)
	assert_eq(samples, _expected(2157, 538))
	assert_eq(_outside_count(), 1)


## ACC-M10-INIT-C23
func test_map_top_rows_are_land_sentinel() -> void:
	# 玩家(360,0)：by=-1夹到0；防守(360,0)起点第-2行，出图两行按WorldMapDef越界哨兵255。
	var samples: PackedByteArray = BattleTerrainSampler.sample(
		_map, Vector2i(360, 0), Vector2i(360, 0)
	)
	assert_eq(samples, _expected(358, -2))
	assert_eq(samples[0], 255)
	assert_eq(samples[12], _value(358, 0))
	assert_eq(_outside_count(), 1)


func test_missing_map_returns_empty() -> void:
	assert_eq(BattleTerrainSampler.sample(null, Vector2i(360, 540), Vector2i(360, 540)).size(), 0)
