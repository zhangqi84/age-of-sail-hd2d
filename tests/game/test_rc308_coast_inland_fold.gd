# 需求：HD-2D 海战海岸绘制图（docs/art/hd2d-battle-coast-paintings.md §5）   验收：无（RC-308 回归）
# 出处：RCW-0180（RC10 实机 P2）塞维利亚近海海战，镜头往北推后上方沙岸左侧一大片成了水平拉伸条纹：
# 整场只用一张方位图，画布往内陆只有 12.5～13 格，离挑中的岸线更远的陆地被夹到画布边缘一列横向铺开。
# 改为超出画布的内陆在 [INLAND_FROM, 画布内陆边] 来回镜像取图；着色器 fold_inland 与 BattleCoastPaint.fold_inland 同一算法。
extends GutTest

const SHADER_PATH: String = "res://game/views/hd2d/battle/battle_coast_paint.gdshader"


## 着色器里离岸格数换成画布坐标（离岸方向那一维），同 battle_coast_paint.gdshader。
func _across_uv(a: float, direction: String) -> float:
	match direction:
		"east":
			return (384.0 + a * 128.0) / 2048.0
		"west":
			return (1664.0 - a * 128.0) / 2048.0
		"north":
			return (900.0 - a * 72.0) / 1024.0
	return (124.0 + a * 72.0) / 1024.0


func test_far_inland_stays_inside_canvas() -> void:
	for direction: String in BattleCoastPaint.DIRECTIONS:
		var previous: float = BattleCoastPaint.fold_inland(0.0, direction)
		var distinct: Dictionary = {}
		var step: float = 0.05
		var a: float = 0.0
		while a <= 120.0:
			var folded: float = BattleCoastPaint.fold_inland(a, direction)
			var uv: float = _across_uv(folded, direction)
			assert_between(uv, 0.001, 0.999, "%s 离岸 %.2f 格仍取在画布内（%.4f）" % [direction, a, uv])
			assert_almost_eq(folded, previous, step * 1.01, "%s 离岸 %.2f 格处取图连续" % [direction, a])
			if a > 14.0:
				distinct[snappedf(folded, 0.5)] = true
			previous = folded
			a += step
		# 夹边时远处内陆全取同一列；镜像后会走遍画布内陆段。
		assert_gt(distinct.size(), 15, "%s 画布外的内陆不再钉在一列" % direction)


func test_inside_canvas_unchanged() -> void:
	for direction: String in BattleCoastPaint.DIRECTIONS:
		for a: float in [-4.0, -1.0, 0.0, 0.5, 3.0, 8.0, 12.0]:
			assert_eq(
				BattleCoastPaint.fold_inland(a, direction), a, "%s 画布内 %.1f 格不变" % [direction, a]
			)


func test_shader_folds_inland() -> void:
	var code: String = (load(SHADER_PATH) as Shader).code
	assert_string_contains(code, "ax = fold_inland(ax,", "着色器在取图前折回内陆")
	assert_string_contains(code, "uniform float inland_from", "折回起点由脚本下发")


## RC-308 复现（RCW-0217，RC15）：挑中岸线海那一侧的陆地原先全取沙滩一行，拉成条纹；镜像取图（11-23 补拍）
## 在接缝处仍有横条纹、崖壁与房屋倒置。现在陆地没断开时正向平铺内陆。
func test_unbroken_land_uses_upright_inland_tile() -> void:
	for a: float in [-40.0, -5.0, -0.5, 0.3, 2.0]:
		assert_almost_eq(BattleCoastPaint.behind_weight(a, a + 4.0), 1.0, 0.0001, "a=%.1f 内陆平铺" % a)
		var m: float = BattleCoastPaint.inland_tile(a)
		assert_between(m, 7.0, 8.8, "取图避开 7 格以内的城堡、灯塔")
		if m < 8.7:
			assert_gt(BattleCoastPaint.inland_tile(a + 0.05), m, "正向，不镜像")


func test_chosen_coast_unchanged() -> void:
	for a: float in [-1.0, 0.0, 0.5, 1.5, 3.0]:
		var weight: float = BattleCoastPaint.behind_weight(a, a - 0.5)
		assert_almost_eq(weight, 0.0, 0.0001, "岸线与规则一致处不变 a=%.1f" % a)
	assert_almost_eq(BattleCoastPaint.behind_weight(4.0, 20.0), 0.0, 0.0001, "挑中岸线的内陆不变")


func test_shader_tiles_inland() -> void:
	var code: String = (load(SHADER_PATH) as Shader).code
	assert_string_contains(code, "smoothstep(0.4, 0.8, gap)")
	assert_string_contains(code, "mod(a - inland_from, inland_tile) + tile_from")
	assert_string_contains(code, "const float inland_tile = 1.8;")
	assert_string_contains(code, "const float tile_from = 7.0;")


## RC-308 续（主导 11-23 核图）：与挑中岸线不同向的岸边不沿用横岸图，改为干净的沙滩过渡，不拉丝。
func test_perpendicular_coast_uses_plain_transition() -> void:
	for a: float in [-6.0, 5.0, 10.0]:
		assert_almost_eq(BattleCoastPaint.side_weight(a, 0.3, 0.0), 1.0, 0.0001, "岸线错开处 a=%.1f" % a)
	for a: float in [0.2, 1.5, 4.0]:
		assert_almost_eq(BattleCoastPaint.side_weight(a, a - 0.5, 0.0), 0.0, 0.0001, "岸线相符处照原样")
	var code: String = (load(SHADER_PATH) as Shader).code
	assert_almost_eq(BattleCoastPaint.side_weight(1.0, 1.3, 1.0), 0.0, 0.0001, "同向岸参差一格以内，崖脚沙滩照原样")
	assert_string_contains(
		code, "max(smoothstep(mix(0.4, 0.9, same), mix(0.9, 1.3, same), abs(gap)), turned)"
	)
	assert_string_contains(code, "vec3 row_color(float ax)")


## 侧岸过渡色：四个方位的岸图都按离岸 -2～2 格取行平均，海在前、陆在后。
func test_row_profile_orientation() -> void:
	var zeros: Array[int] = [384, 1664, 900, 124]
	for direction: int in 4:
		var size: Vector2i = Vector2i(2048, 2048) if direction <= 1 else Vector2i(2048, 1024)
		var image: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
		image.fill(Color.BLUE)
		var zero: int = zeros[direction]
		var land: Rect2i = [
			Rect2i(zero, 0, size.x - zero, size.y),
			Rect2i(0, 0, zero, size.y),
			Rect2i(0, 0, size.x, zero),
			Rect2i(0, zero, size.x, size.y - zero),
		][direction]
		image.fill_rect(land, Color.RED)
		var row: Image = BattleCoastPaint.row_profile(image, direction)
		assert_eq(row.get_size(), Vector2i(64, 1))
		assert_eq(row.get_pixel(20, 0), Color.BLUE, "方位 %d 海侧" % direction)
		assert_eq(row.get_pixel(44, 0), Color.RED, "方位 %d 陆侧" % direction)


func test_every_biome_has_sand_color() -> void:
	for biome: String in BattleCoastPaint.BIOMES.values():
		assert_true(BattleCoastPaint.SAND.has(biome), "%s 有侧岸沙色" % biome)
	assert_true(BattleCoastPaint.SAND.has(BattleCoastPaint.FALLBACK_BIOME))
