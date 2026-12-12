# 需求：HD-2D 海战地形（hd2d.md §11.4 V5）   验收：无（地形场计算搬移到 BattleTerrainFields 的长期比对）
# 出处：battle_terrain.gd 贴 1000 行上限，地形场计算整段搬到 BattleTerrainFields（纯搬移）。固定几组规则地形输入下，
# fields_for 各张输出图的校验和须与搬移前的 main（5c7a8029e）逐项相同；以后改地形场算法时同步更新这里的期望值。
# 2026-11-27 RC-424：绘制岸图下地面在岸线距离约 1.3 格内留在水面下（PAINT_GROUND_SHELF），west_painted 的 hmap、height
# 随之更新（服务器取值）；其余各项不变。
# 浮点图按 1/4096 量化后再算校验和，避开不同处理器末位舍入的差别（期望值按服务器 Windows 口径取）。
extends GutTest

const KEYS: Array[String] = ["hmap", "coast", "depth", "height", "inland", "signed", "hex"]
const EXPECTED: Dictionary = {
	"open_sea":
	{
		"hmap": "289x257:37fd1d7c15a2a4cf4f5c8a0ca3881730",
		"coast": "144x128:18747fcb2508eeec79415b32f63f3654",
		"depth": "144x128:8708d245b34d526c9cce1ebbd2c71ae8",
		"height": "289x257:c9dd5e0ec8f8ed41b37eb11d221d771a",
		"inland": "144x128:f5d8d2bfbbca26e64933760e2833fd91",
		"signed": "144x128:f5d8d2bfbbca26e64933760e2833fd91",
		"hex": "null",
	},
	"island":
	{
		"hmap": "289x257:9585c5bbff641ade68270f3fb0c7d45c",
		"coast": "144x128:497594512c6a429094b94add712d03f1",
		"depth": "144x128:22f57c35c3716ec0186a7386aafb83b0",
		"height": "289x257:f5b9e7dcb86a578dc4d31055a47d5e56",
		"inland": "144x128:f8b098bdaf4605fc5e80b1417de0fcb5",
		"signed": "144x128:f8b098bdaf4605fc5e80b1417de0fcb5",
		"hex": "null",
	},
	"west_painted":
	{
		"hmap": "289x257:0af82d9861f0955adc85a2d6cbc6a8a9",
		"coast": "144x128:d2c50068b5f6b4a893e2456817f4efa7",
		"depth": "144x128:2582c02dcad4ad91ddab0dea4883fb7b",
		"height": "289x257:46844dd5023e01bb01ff302e6d6f37da",
		"inland": "144x128:924a3f1b847f038dfcfa1c3dc86181d7",
		"signed": "144x128:557af4a870c1b22ed70f898207e22996",
		"hex": "288x256:b79cbce8e4c6281be1379a344947644c",
	},
	"north_terrace":
	{
		"hmap": "289x257:5f7c21d3a068ce237ddbc310966835c0",
		"coast": "144x128:08f8b2dfe449409f504a20a255ce9c8f",
		"depth": "144x128:4eeb7489def6bef66c993d8f78f0a70c",
		"height": "289x257:7739cf870c9a07ecdb4497060b793768",
		"inland": "144x128:e89078510c861d56cb9a625f594b2b83",
		"signed": "144x128:b6905764f0d6006f6e39aed973688805",
		"hex": "null",
	},
}


func test_fields_match_before_move() -> void:
	var cases: Dictionary = _cases()
	for name: String in cases:
		var case: Array = cases[name]
		var classes: PackedByteArray = case[0]
		var land: Dictionary = case[1]
		var fields: Dictionary = BattleTerrainFields.fields_for(classes, 2.5, land)
		for key: String in KEYS:
			var got: String = _checksum(fields.get(key))
			print("FIELDS_SUM %s %s %s" % [name, key, got])
			if EXPECTED.has(name):
				var want: Dictionary = EXPECTED[name]
				var expected: String = want.get(key, "")
				assert_eq(got, expected, "%s %s" % [name, key])
		var any_land: bool = fields["any_land"]
		assert_eq(any_land, name != "open_sea", name + " any_land")
	assert_false(EXPECTED.is_empty(), "期望值已写入")


func _cases() -> Dictionary:
	var open_sea: PackedByteArray = _water()
	var island: PackedByteArray = _water()
	for y: int in range(10, 20):
		for x: int in range(30, 40):
			island[y * BattleMap.WIDTH + x] = CombatService.TerrainClass.LAND
	# 陆地在西、岸线参差（纵向岸，绘制岸图）。
	var west: PackedByteArray = _water()
	for y: int in BattleMap.HEIGHT:
		for x: int in 12 + (y * 7 % 5) - 2:
			west[y * BattleMap.WIDTH + x] = CombatService.TerrainClass.LAND
	# 陆地在北、横向岸，台地剖面。
	var north: PackedByteArray = _water()
	for y: int in 14:
		for x: int in BattleMap.WIDTH:
			north[y * BattleMap.WIDTH + x] = (
				CombatService.TerrainClass.COAST if y == 13 else CombatService.TerrainClass.LAND
			)
	var terrace: Dictionary = {
		"profile": "terrace",
		"cliff_from": 0.25,
		"cliff_to": 0.75,
		"cliff_height": 3.2,
		"terrace_to": 4.0,
		"terrace_rise": 0.3,
		"hill_rise": 1.6,
		"rise_max": 14.0,
		"relief": 1.4,
		"step_at": 3.6,
		"step_height": 2.2,
	}
	return {
		"open_sea": [open_sea, {}],
		"island": [island, {}],
		"west_painted": [west, {"profile": "painted"}],
		"north_terrace": [north, terrace],
	}


func _water() -> PackedByteArray:
	var classes: PackedByteArray = []
	classes.resize(BattleMap.WIDTH * BattleMap.HEIGHT)
	classes.fill(CombatService.TerrainClass.WATER)
	return classes


func _checksum(value: Variant) -> String:
	if value == null:
		return "null"
	var image: Image = value
	var bytes: PackedByteArray = image.get_data()
	if image.get_format() == Image.FORMAT_RF:
		var floats: PackedFloat32Array = bytes.to_float32_array()
		var ints: PackedInt32Array = []
		ints.resize(floats.size())
		for index: int in floats.size():
			ints[index] = roundi(floats[index] * 4096.0)
		bytes = ints.to_byte_array()
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_MD5)
	context.update(bytes)
	return "%dx%d:%s" % [image.get_width(), image.get_height(), context.finish().hex_encode()]
