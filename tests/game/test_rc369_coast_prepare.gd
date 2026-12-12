# 需求：HD-2D 海战海岸绘制图（docs/art/hd2d-battle-coast-paintings.md）   验收：无（RC-369 海战开场：岸图解码挪到后台任务，画面不变）
# 开战时岸图解码与侧岸行色原在主线程（BattleCoastPaint.build 里），RC-369 改为建图时按方位与变体先定路径、在后台任务里
# 解码（BattleTerrainJob.decode_coast → BattleCoastPaint.prepare），build 只拿结果。这里核：
# 预定的路径就是 build 最终选用的那张；后台解码出的图与行色和主线程原写法逐字节相同；build 用上了预解码的结果。
# 12-10 夜跑崩溃止血：后台解码这条路（decode_coast → prepare → row_profile）不调 ArtResolver，只认 PNG，
# 遇到 WebP 报错返回空、不回落到 ArtResolver.decode_image。
extends GutTest

const REGION: StringName = &"south_europe"
const WEBP_FIXTURE: String = "user://test_rc369_coast_prepare_fixture.webp"
## 工作线程里执行的函数：BattleTerrainJob.decode_coast 及它调到的 BattleCoastPaint 静态函数。
const WORKER_FUNCS: Dictionary[String, Array] = {
	"res://game/views/hd2d/battle/battle_terrain_job.gd": ["decode_coast"],
	"res://game/views/hd2d/battle/battle_coast_paint.gd": ["prepare", "row_profile"],
}


func _art() -> ArtResolver:
	return ArtResolver.new("res://data", "res://content/art")


func test_prepare_matches_main_thread_decode() -> void:
	var art: ArtResolver = _art()
	var checked: int = 0
	for direction: String in BattleCoastPaint.DIRECTIONS:
		for wanted: int in range(1, BattleCoastPaint.VARIANTS + 1):
			var path: String = BattleCoastPaint.expected_path(art, REGION, wanted, direction)
			if path.is_empty():
				continue
			var picked: Dictionary = BattleCoastPaint.pick_keys(art, REGION, wanted)
			var keys: Dictionary = picked["keys"]
			var key: StringName = keys[direction]
			assert_eq(art.asset_path(key, &"hd2d"), path, "预定路径即 build 选用的那张")
			var prepared: Dictionary = BattleCoastPaint.prepare(path, direction)
			var painting: Image = art.load_image(key, &"hd2d")
			var profile: Image = BattleCoastPaint.row_profile(
				painting, BattleCoastPaint.DIRECTIONS.find(direction)
			)
			var ready_painting: Image = prepared["painting"]
			var ready_profile: Image = prepared["profile"]
			# 大图直接比字节数组（布尔断言，失败时不把十几兆的数组打进日志）。
			var same_painting: bool = ready_painting.get_data() == painting.get_data()
			var same_profile: bool = ready_profile.get_data() == profile.get_data()
			assert_true(same_painting, "%s v%d 图逐字节相同" % [direction, wanted])
			assert_true(same_profile, "%s v%d 行色逐字节相同" % [direction, wanted])
			checked += 1
	if checked == 0:
		pending("没有海岸绘制图")


func test_build_uses_prepared_image() -> void:
	var art: ArtResolver = _art()
	var direction: String = "west"
	var path: String = BattleCoastPaint.expected_path(art, REGION, 1, direction)
	if path.is_empty():
		pending("没有海岸绘制图")
		return
	var prepared: Dictionary = BattleCoastPaint.prepare(path, direction)
	var terrain: BattleTerrain = BattleTerrain.new()
	add_child_autofree(terrain)
	terrain.projection = BattleHexProjection.new(2.5)
	var signed: Image = Image.create_empty(16, 16, false, Image.FORMAT_RF)
	var paint: BattleCoastPaint = BattleCoastPaint.new()
	add_child_autofree(paint)
	paint.build(terrain, signed, art, REGION, Rect2(), direction, {}, null, 1, prepared)
	assert_true(paint.painted, "建出了绘制图")
	assert_eq(paint.chosen, direction)
	var material: ShaderMaterial = (paint.get_child(0) as MeshInstance3D).material_override
	var texture: Texture2D = material.get_shader_parameter("paint_" + direction)
	var painting: Image = prepared["painting"]
	assert_eq(texture.get_size(), Vector2(painting.get_size()), "用上了预解码的那张图")


func after_each() -> void:
	if FileAccess.file_exists(WEBP_FIXTURE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(WEBP_FIXTURE))


func test_worker_path_does_not_touch_art_resolver() -> void:
	for script_path: String in WORKER_FUNCS:
		var source: String = FileAccess.get_file_as_string(script_path)
		for fn_name: String in WORKER_FUNCS[script_path]:
			var body: String = _function_body(source, fn_name)
			assert_false(body.is_empty(), "找到函数 %s" % fn_name)
			assert_false(body.contains("ArtResolver"), "%s 在工作线程里不调 ArtResolver" % fn_name)
	var decode: String = _function_body(
		FileAccess.get_file_as_string("res://game/views/hd2d/battle/battle_terrain_job.gd"),
		"decode_coast"
	)
	assert_true(decode.contains("BattleCoastPaint.prepare("), "decode_coast 仍走 prepare")


func test_prepare_refuses_webp_without_art_resolver() -> void:
	var image: Image = Image.create_empty(8, 8, false, Image.FORMAT_RGB8)
	image.fill(Color(0.2, 0.4, 0.6))
	var webp: PackedByteArray = image.save_webp_to_buffer(false)
	assert_true(ArtResolver.is_webp(webp), "夹具确为 WebP")
	var file: FileAccess = FileAccess.open(WEBP_FIXTURE, FileAccess.WRITE)
	file.store_buffer(webp)
	file.close()
	var prepared: Dictionary = BattleCoastPaint.prepare(WEBP_FIXTURE, "west")
	assert_eq(prepared, {}, "WebP 不在后台解码")
	assert_push_error_count(1, "报错一次，不回落到 ArtResolver")


func test_prepare_empty_file_is_silent() -> void:
	assert_eq(BattleCoastPaint.prepare("res://no/such/coast.png", "west"), {})


## 取 static func fn_name 的函数体（到下一个顶格行为止）。
func _function_body(source: String, fn_name: String) -> String:
	var head: String = "static func %s(" % fn_name
	var start: int = source.find(head)
	if start < 0:
		return ""
	var lines: PackedStringArray = source.substr(start).split("\n")
	var body: PackedStringArray = []
	for i: int in range(1, lines.size()):
		var line: String = lines[i]
		if not line.is_empty() and not line.begins_with("\t") and not line.begins_with(")"):
			break
		body.append(line)
	return "\n".join(body)
