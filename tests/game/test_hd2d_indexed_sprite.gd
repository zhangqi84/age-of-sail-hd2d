# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-battle.md §4.3（单挑人物：色板索引 L8 单帧 + 锚点偏移）；hd2d.md §5、§8。
# 合成素材验证读取校验、画布并集、信号时序与翻转；若昂真实素材验证序号还原（sha256 与 RGBA 逐像素）
# 与每角色显存 < 1 MiB、内存 < 20 MiB。
extends GutTest

const FIXTURE: String = "user://test_hd2d_indexed_sprite"
const JOAO_STATES: Array[StringName] = [
	&"idle",
	&"attack_1",
	&"attack_2",
	&"attack_3",
	&"defend_1",
	&"defend_2",
	&"defend_3",
	&"hit",
	&"down",
	&"victory"
]
const ATTACK_PINS: Array[float] = [0.0, 1.0, 1.0, 1.0, 0.0, 0.0]
const ATTACK_PLANTED: Array[bool] = [true, true, false, true, true, false]
const ATTACK_FRONTS: Array[int] = [1, 2, 4, 3, 1, 1]
const ATTACK_FEET: Array[float] = [0.0, 1.0, 2.0, 2.0, 1.0, 0.0]
const JOAO_SOURCE: String = "res://art_source/hd2d/duel_px/joao_frames"
## export_duel.py 手工清除名单里的帧（擦过碎块、火花），与原始帧不同，不拿来逐像素比对。
const ERASED: Array[String] = [
	"attack_2:12",
	"defend_1:15",
	"defend_1:16",
	"defend_2:8",
	"defend_2:9",
	"defend_2:10",
	"defend_2:11",
	"defend_2:12",
	"defend_2:16",
	"defend_2:17",
	"hit:1",
	"hit:6"
]


func before_each() -> void:
	_write_fixture()


## 合成人物：idle 两帧循环，attack 六帧（命中第 2 帧、收招第 4 帧），每帧大小与偏移不同。
## attack 带钉脚数据：pin、planted、front 见 ATTACK_PINS 等（idle 不写，按缺省）。
## lead 三帧过渡段，播完从 attack 第 3 帧接着播（join_frame）。
## tell 两帧循环（待机的起手变体，同长），架势帧为第 1 帧。
func _write_fixture() -> void:
	var root: String = FIXTURE.path_join("hd2d")
	for folder: String in [
		"duel/test/idle", "duel/test/attack", "duel/test/lead", "duel/test/tell"
	]:
		DirAccess.make_dir_recursive_absolute(root.path_join(folder))
	var palette: Image = Image.create_empty(4, 1, false, Image.FORMAT_RGBA8)
	palette.set_pixel(1, 0, Color8(200, 40, 40))
	palette.set_pixel(2, 0, Color8(40, 200, 40))
	palette.set_pixel(3, 0, Color8(40, 40, 200))
	palette.save_png(root.path_join("duel/test/palette.png"))
	var states: Dictionary = {}
	var index: Dictionary = {}
	for state: String in ["idle", "attack", "lead", "tell"]:
		var count: int = {"idle": 2, "attack": 6, "lead": 3, "tell": 2}[state]
		var rows: Array = []
		for number: int in count:
			var size: Vector2i = Vector2i(4 + number, 6)
			var image: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_L8)
			image.set_pixel(1, 1, Color8(1 + number % 3, 1 + number % 3, 1 + number % 3))
			image.set_pixel(0, size.y - 1, Color8(3, 3, 3))
			var path: String = root.path_join("duel/test/%s/%03d.png" % [state, number])
			image.save_png(path)
			var row: Dictionary = {
				"offset": [-2 - number, -6],
				"size": [size.x, size.y],
				"sha256": PackFiles.sha256(path)
			}
			if state == "attack":
				row["pin"] = ATTACK_PINS[number]
				row["planted"] = ATTACK_PLANTED[number]
				row["front"] = ATTACK_FRONTS[number]
				row["feet"] = ATTACK_FEET[number]
			rows.append(row)
		states[state] = {
			"asset_key": "test:duel:" + state,
			"dir": state,
			"frames": count,
			"loop": state in ["idle", "tell"],
			"hit_frame": 2 if state == "attack" else null,
			"return_frame": 4 if state == "attack" else null,
			"frame_list": rows
		}
		if state == "lead":
			states[state]["join_frame"] = 3
		if state == "tell":
			states[state]["key_frame"] = 1
		index["test:duel:" + state] = {
			"dir": "duel/test/" + state,
			"frames": count,
			"manifest": "duel/test/manifest.json",
			"state": state
		}
	var manifest: Dictionary = {
		"facing": "right",
		"height_px": 6,
		"fps": 24,
		"palette":
		{
			"file": "palette.png",
			"sha256": PackFiles.sha256(root.path_join("duel/test/palette.png"))
		},
		"states": states
	}
	_write_json(root.path_join("duel/test/manifest.json"), manifest)
	_write_json(root.path_join("index.json"), {"assets": index})


func _write_json(path: String, value: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()


func _sprite(resolver: ArtResolver, prefix: String, states: Array[StringName]) -> Hd2dIndexedSprite:
	var sprite: Hd2dIndexedSprite = Hd2dIndexedSprite.new()
	add_child_autofree(sprite)
	sprite.set_process(false)
	assert_true(sprite.load_sequences(resolver, prefix, states), "读入 " + prefix)
	return sprite


func test_canvas_covers_union_and_frame_lands_on_its_offset() -> void:
	var resolver: ArtResolver = ArtResolver.new("user://missing-data", FIXTURE)
	var sprite: Hd2dIndexedSprite = _sprite(resolver, "test:duel", [&"idle", &"attack"])
	# 偏移 x 从 -2 到 -7、宽 4 到 9：并集为 x∈[-7, 2)、y∈[-6, 0)。
	assert_eq(sprite.canvas_origin(), Vector2i(-7, -6))
	assert_eq(sprite.canvas().get_size(), Vector2i(9, 6))
	assert_eq(sprite.video_bytes(), 9 * 6 + 4 * 4, "一张 L8 画布加色板")
	sprite.play(&"attack")
	sprite.advance(3.0 / 24.0 + 0.001)
	assert_eq(sprite.frame, 3)
	# 第 3 帧偏移 (-5, -6)：帧内 (1, 1) 落在画布 (3, 1)，序号 1 + 3 % 3 = 1。
	assert_eq(sprite.canvas().get_pixel(3, 1).r8, 1)
	assert_eq(sprite.canvas().get_pixel(2, 5).r8, 3, "帧内左下角")
	assert_eq(sprite.canvas().get_pixel(0, 0).r8, 0, "帧外透明")
	var rgba: Image = Hd2dIndexedSprite.to_rgba(sprite.decode(&"attack", 3), _fixture_palette())
	assert_eq(rgba.get_pixel(1, 1), Color8(200, 40, 40), "序号 1 还原成色板第 1 色")
	assert_eq(rgba.get_pixel(0, 0).a, 0.0, "序号 0 透明")


## 主导 11-23：单挑人物判遮挡用整段动作各帧的并集，牌位置不随帧抖；并集覆盖每一帧的范围。
func test_sequence_bounds_is_union_of_every_frame() -> void:
	var resolver: ArtResolver = ArtResolver.new("user://missing-data", FIXTURE)
	var sprite: Hd2dIndexedSprite = _sprite(resolver, "test:duel", [&"idle", &"attack"])
	var merged: Rect2 = sprite.sequence_bounds(&"attack")
	assert_gt(merged.size.x, 0.0)
	for index: int in 6:
		var one: Rect2 = sprite.frame_bounds(&"attack", index)
		assert_true(merged.grow(0.0001).encloses(one), "并集包住第 %d 帧" % index)
	assert_eq(sprite.sequence_bounds(&"absent"), Rect2(), "没有这段动作时为空")


func _fixture_palette() -> Image:
	return _png(FIXTURE.path_join("hd2d/duel/test/palette.png"))


func test_signals_fire_on_hit_return_and_end_frames_in_time() -> void:
	var resolver: ArtResolver = ArtResolver.new("user://missing-data", FIXTURE)
	var sprite: Hd2dIndexedSprite = _sprite(resolver, "test:duel", [&"idle", &"attack"])
	watch_signals(sprite)
	sprite.play(&"attack")
	sprite.advance(2.0 / 24.0 - 0.001)
	assert_signal_not_emitted(sprite, "hit_reached", "命中帧前不发")
	sprite.advance(0.002)
	assert_signal_emitted_with_parameters(sprite, "hit_reached", [&"attack"])
	assert_signal_not_emitted(sprite, "returned")
	sprite.advance(2.0 / 24.0)
	assert_signal_emitted_with_parameters(sprite, "returned", [&"attack"])
	assert_signal_not_emitted(sprite, "finished")
	sprite.advance(2.0 / 24.0)
	assert_signal_emitted_with_parameters(sprite, "finished", [&"attack"])
	assert_eq(sprite.frame, 5, "停在最后一帧")
	assert_false(sprite.is_playing())


## 受击过渡（2026-10-30）：过渡段播完从清单 join_frame 接着播下一个动作，中间不发 finished、不重发命中；
## 闪避留下的后撤量从过渡段第 0 帧原样带过来，到过渡段末帧归零；没有过渡段时从头播下一个动作。
func test_play_through_joins_next_state_at_join_frame() -> void:
	var resolver: ArtResolver = ArtResolver.new("user://missing-data", FIXTURE)
	var sprite: Hd2dIndexedSprite = Hd2dIndexedSprite.new()
	add_child_autofree(sprite)
	sprite.set_process(false)
	assert_true(
		sprite.load_sequences(resolver, "test:duel", [&"idle", &"attack"], [&"lead", &"absent"])
	)
	assert_true(sprite.has_state(&"lead"), "可选动作在索引里就读入")
	assert_false(sprite.has_state(&"absent"), "可选动作缺失不算失败")
	sprite.play(&"attack", INF, INF, 0.6)
	sprite.advance(2.0 / 24.0 + 0.001)
	watch_signals(sprite)
	sprite.play_through(&"lead", &"attack")
	assert_eq(sprite.state, &"lead")
	assert_almost_eq(sprite.body_shift(), -0.6, 0.0001, "过渡段第 0 帧保留闪避后撤，不瞬移")
	sprite.advance(2.0 / 24.0 + 0.001)
	assert_almost_eq(sprite.body_shift(), 0.0, 0.0001, "过渡段末帧后撤归零")
	sprite.advance(1.0 / 24.0)
	assert_eq(sprite.state, &"attack")
	assert_eq(sprite.frame, 3, "接 join_frame")
	assert_true(sprite.is_playing())
	assert_signal_not_emitted(sprite, "finished", "过渡段结束不发 finished")
	assert_signal_not_emitted(sprite, "hit_reached", "从 join_frame 起播不补发之前的命中帧")
	sprite.advance(3.0 / 24.0 + 0.001)
	assert_signal_emitted_with_parameters(sprite, "finished", [&"attack"])
	sprite.play_through(&"absent", &"attack")
	assert_eq(sprite.state, &"attack")
	assert_eq(sprite.frame, 0, "没有过渡段时从头播")


func test_large_step_still_emits_each_signal_once_and_speed_scales_time() -> void:
	var resolver: ArtResolver = ArtResolver.new("user://missing-data", FIXTURE)
	var sprite: Hd2dIndexedSprite = _sprite(resolver, "test:duel", [&"idle", &"attack"])
	watch_signals(sprite)
	sprite.play(&"attack")
	sprite.advance(10.0)
	assert_signal_emit_count(sprite, "hit_reached", 1)
	assert_signal_emit_count(sprite, "returned", 1)
	assert_signal_emit_count(sprite, "finished", 1)
	sprite.speed = 2.0
	sprite.play(&"idle")
	sprite.advance(1.0 / 24.0)
	assert_eq(sprite.frame, 0, "循环：2 倍速走过两帧回到第 0 帧")
	sprite.advance(0.5 / 24.0)
	assert_eq(sprite.frame, 1)
	assert_true(sprite.is_playing(), "循环动作不结束")
	assert_signal_emit_count(sprite, "finished", 1)
	sprite.speed = 0.0
	sprite.advance(1.0)
	assert_eq(sprite.frame, 1, "速度 0 停在当前帧")


func test_facing_flips_quad_around_anchor() -> void:
	var resolver: ArtResolver = ArtResolver.new("user://missing-data", FIXTURE)
	var sprite: Hd2dIndexedSprite = _sprite(resolver, "test:duel", [&"idle"])
	var mesh: MeshInstance3D = sprite.get_child(0)
	var quad: QuadMesh = mesh.mesh
	var right: Vector3 = quad.center_offset
	assert_gt(right.y, 0.0, "画布在锚点上方")
	sprite.facing_right = false
	assert_almost_eq(quad.center_offset.x, -right.x, 0.0001, "翻转时绕锚点镜像")
	var material: ShaderMaterial = mesh.material_override
	var flipped: bool = material.get_shader_parameter("flip_h")
	assert_true(flipped)
	# 用户 2026-10-22 定：脚下程序画的半透明椭圆影子，平放在锚点、比人宽、前后扁。
	var shadow: MeshInstance3D = sprite.get_node("Shadow")
	var plane: PlaneMesh = shadow.mesh
	assert_almost_eq(shadow.position.x, 0.0, 0.0001)
	assert_almost_eq(shadow.position.z, 0.0, 0.0001)
	assert_gt(plane.size.x, plane.size.y, "椭圆左右宽、前后扁")
	var shade: ShaderMaterial = shadow.material_override
	var opacity: float = shade.get_shader_parameter("opacity")
	assert_true(opacity > 0.0 and opacity < 1.0, "半透明")


## 钉脚：人物网格按当前帧 pin 平移、影子再加双脚中点（朝前为正，朝左时取反）；缺省的 idle 不平移。
func test_pin_shifts_mesh_and_shadow_along_facing() -> void:
	var resolver: ArtResolver = ArtResolver.new("user://missing-data", FIXTURE)
	var sprite: Hd2dIndexedSprite = _sprite(resolver, "test:duel", [&"idle", &"attack"])
	var mesh: MeshInstance3D = sprite.get_child(0)
	var shadow: MeshInstance3D = sprite.get_node("Shadow")
	sprite.play(&"idle")
	assert_almost_eq(mesh.position.x, 0.0, 0.0001, "idle 没有 pin")
	sprite.play(&"attack")
	sprite.advance(1.0 / 24.0 + 0.001)
	# 身高 6 像素 = 1.5 米，每像素 0.25 米；第 1 帧 pin 1 像素。
	assert_almost_eq(sprite.body_shift(), 0.25, 0.0001)
	assert_almost_eq(mesh.position.x, 0.25, 0.0001, "朝右时向右平移")
	# 影子 = pin 加本帧双脚中点（1 像素）：迈步时影子跟着脚往前走。
	assert_almost_eq(shadow.position.x, 0.5, 0.0001, "影子跟着脚")
	sprite.facing_right = false
	sprite.play(&"attack")
	sprite.advance(1.0 / 24.0 + 0.001)
	assert_almost_eq(mesh.position.x, -0.25, 0.0001, "朝左时向左平移")


## 身体前沿上限：超出的帧按着地段整段后撤，后撤量只在换脚帧（planted 为假）变化。
func test_front_limit_retreats_only_on_switch_frames() -> void:
	var resolver: ArtResolver = ArtResolver.new("user://missing-data", FIXTURE)
	var sprite: Hd2dIndexedSprite = _sprite(resolver, "test:duel", [&"idle", &"attack"])
	assert_almost_eq(sprite.front_meters(&"attack", 2), 1.25, 0.0001, "前沿 4 像素加 pin 1 像素")
	sprite.play(&"attack", 0.5)
	var shifts: Array[float] = []
	var fronts: Array[float] = []
	for number: int in 6:
		if number > 0:
			sprite.advance(1.0 / 24.0)
		assert_eq(sprite.frame, number)
		shifts.append(sprite.body_shift())
		fronts.append(sprite.front_meters())
	# 超出量 0、0.25、0.75、0.5、0、0；着地段 [0, 1]、[2, 4]、[5]，各取段内最大。
	var expected: Array[float] = [-0.25, 0.0, -0.5, -0.5, -0.75, 0.0]
	for number: int in 6:
		assert_almost_eq(shifts[number], expected[number], 0.0001, "第 %d 帧平移" % number)
		assert_true(fronts[number] <= 0.5 + 0.0001, "第 %d 帧前沿不超过上限" % number)
		if number > 0 and ATTACK_PLANTED[number]:
			assert_almost_eq(
				shifts[number] - ATTACK_PINS[number] * 0.25,
				shifts[number - 1] - ATTACK_PINS[number - 1] * 0.25,
				0.0001,
				"第 %d 帧着地，后撤量不变" % number
			)
	sprite.play(&"attack")
	assert_almost_eq(sprite.body_shift(), 0.0, 0.0001, "不给上限时不后撤")


## 闪避后撤：起点为 0，架势帧到满，停 DODGE_HOLD 帧，收招帧回到 0。
func test_dodge_curve_peaks_at_key_frame_and_returns() -> void:
	var sequence: Dictionary = {"frames": range(12), "key_frame": 3, "return_frame": 10}
	var curve: PackedFloat32Array = Hd2dIndexedSprite._dodge_curve(sequence, 0.3)
	assert_eq(curve.size(), 12)
	assert_almost_eq(curve[0], 0.0, 0.0001, "起点不动")
	for index: int in range(3, 3 + Hd2dIndexedSprite.DODGE_HOLD + 1):
		assert_almost_eq(curve[index], 0.3, 0.0001, "第 %d 帧退满" % index)
	assert_almost_eq(curve[10], 0.0, 0.0001, "收招帧回到原位")
	assert_lt(curve[9], 0.3, "收招前缓出")


func test_tampered_frame_fails_checksum_and_loads_nothing() -> void:
	var path: String = FIXTURE.path_join("hd2d/duel/test/attack/001.png")
	var image: Image = Image.create_empty(5, 6, false, Image.FORMAT_L8)
	image.save_png(path)
	var resolver: ArtResolver = ArtResolver.new("user://missing-data", FIXTURE)
	var sprite: Hd2dIndexedSprite = Hd2dIndexedSprite.new()
	add_child_autofree(sprite)
	assert_false(sprite.load_sequences(resolver, "test:duel", [&"idle", &"attack"]))
	assert_eq(sprite.get_child_count(), 0, "缺一个动作就不建节点，视图退回占位")


## 动作包（.nkp，duel_pack.py 同一内容）：把合成人物的逐帧 PNG 打成包，另登记为 packed 人物；
## 两条路径读出的每帧 L8 像素、偏移与帧时序都必须相同。
func test_pack_decodes_same_pixels_and_timing_as_png_frames() -> void:
	_write_pack_fixture()
	var resolver: ArtResolver = ArtResolver.new("user://missing-data", FIXTURE)
	var states: Array[StringName] = [&"idle", &"attack"]
	var png: Hd2dIndexedSprite = _sprite(resolver, "test:duel", states)
	var packed: Hd2dIndexedSprite = _sprite(resolver, "packed:duel", states)
	for state: StringName in states:
		var left: Dictionary = resolver.resolve_palette_frames(StringName("test:duel:" + state))
		var right: Dictionary = resolver.resolve_palette_frames(StringName("packed:duel:" + state))
		var encoding: String = right["encoding"]
		assert_eq(encoding, "deflate")
		for key: String in [
			"offsets",
			"sizes",
			"pins",
			"planted",
			"fronts",
			"reaches",
			"feet",
			"loop",
			"hit_frame",
			"return_frame",
			"fps",
			"height_px",
			"facing"
		]:
			var expected: String = var_to_str(left[key])
			assert_eq(var_to_str(right[key]), expected, "%s 的 %s 一致" % [state, key])
		var left_palette: Image = left["palette"]
		var right_palette: Image = right["palette"]
		assert_eq(right_palette.get_data(), left_palette.get_data(), "色板一致")
		var frames: Array = left["frames"]
		for number: int in frames.size():
			assert_eq(
				packed.decode(state, number).get_data(),
				png.decode(state, number).get_data(),
				"%s 第 %d 帧逐字节一致" % [state, number]
			)
	assert_eq(packed.video_bytes(), png.video_bytes(), "同一张画布，显存不变")


func test_tampered_pack_fails_checksum_and_loads_nothing() -> void:
	_write_pack_fixture()
	var path: String = FIXTURE.path_join("hd2d/duel/packed/attack.nkp")
	var bytes: PackedByteArray = PackFiles.read_bytes(path)
	bytes[bytes.size() - 1] ^= 0xFF
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	var resolver: ArtResolver = ArtResolver.new("user://missing-data", FIXTURE)
	var sprite: Hd2dIndexedSprite = Hd2dIndexedSprite.new()
	add_child_autofree(sprite)
	assert_false(sprite.load_sequences(resolver, "packed:duel", [&"idle", &"attack"]))


## 入库的全部动作包：整包 sha256 与人物清单一致，逐帧 deflate 解压后的像素 sha256 与包索引一致
## （迁移时逐帧与原 PNG 逐字节核对过，见 duel_pack.py migrate；这里长期守住“与迁移前逐像素相同”）。
func test_every_duel_pack_decodes_to_recorded_pixels() -> void:
	var root: String = "res://content/art/hd2d/duel"
	var checked: int = 0
	for slug: String in DirAccess.get_directories_at(root):
		var manifest_path: String = root.path_join(slug).path_join("manifest.json")
		if not PackFiles.exists(manifest_path):
			continue
		var parsed: Variant = JSON.parse_string(PackFiles.read_text(manifest_path))
		if not parsed is Dictionary:
			continue
		var manifest: Dictionary = parsed
		var states: Dictionary = manifest.get("states", {})
		for state: String in states:
			var spec: Dictionary = states[state]
			if not spec.has("pack"):
				continue
			var path: String = root.path_join(slug).path_join(str(spec["pack"]))
			var pack: Dictionary = ArtResolver._read_nkp_frames(path, str(spec.get("sha256", "")))
			var reader: NkpReader = NkpReader.new()
			assert_false(pack.is_empty(), "%s/%s 整包校验" % [slug, state])
			if pack.is_empty() or not reader.open(path):
				continue
			var header: Dictionary = pack["header"]
			var rows: Array = header.get("frame_list", [])
			var frames: Array[PackedByteArray] = pack["frames"]
			var expected_frames: int = spec.get("frames", -1)
			assert_eq(frames.size(), expected_frames, "%s/%s 帧数" % [slug, state])
			for number: int in mini(rows.size(), frames.size()):
				var row: Dictionary = rows[number]
				var size: Array = row["size"]
				var width: int = size[0]
				var height: int = size[1]
				var pixels: PackedByteArray = frames[number].decompress(
					width * height, FileAccess.COMPRESSION_DEFLATE
				)
				if not reader.verify("%03d.l8" % number, pixels):
					fail_test("%s/%s 第 %d 帧像素与包索引 sha256 不符" % [slug, state, number])
				checked += 1
	if checked == 0:
		pending("单挑素材还是逐帧 PNG，尚未迁移成动作包")
		return
	gut.p("核对动作包 %d 帧" % checked)
	assert_gt(checked, 0)


## 把合成人物 test 的逐帧 PNG 按 duel_pack.py 的内容打成 packed 人物的 .nkp 动作包
## （包元数据带帧时序与逐帧清单，条目 palette.rgba 与 000.l8…）。
func _write_pack_fixture() -> void:
	var root: String = FIXTURE.path_join("hd2d")
	DirAccess.make_dir_recursive_absolute(root.path_join("duel/packed"))
	var manifest: Dictionary = JSON.parse_string(
		PackFiles.read_text(root.path_join("duel/test/manifest.json"))
	)
	var palette: Image = Image.new()
	palette.load_png_from_buffer(PackFiles.read_bytes(root.path_join("duel/test/palette.png")))
	palette.convert(Image.FORMAT_RGBA8)
	var index: Dictionary = (
		JSON.parse_string(PackFiles.read_text(root.path_join("index.json")))["assets"]
	)
	var states: Dictionary = {}
	for state: String in manifest["states"]:
		var spec: Dictionary = manifest["states"][state]
		var meta: Dictionary = {"fps": 24, "facing": "right", "height_px": 6}
		meta.merge({"pack": "duel.packed." + state, "kind": "frames", "root": "duel/packed"})
		for key: String in ["loop", "hit_frame", "return_frame"]:
			meta[key] = spec[key]
		var rows: Array = []
		var entries: Array = [["palette.rgba", palette.get_data(), NkpReader.TYPE_RGBA8]]
		var source_rows: Array = spec["frame_list"]
		for number: int in source_rows.size():
			var source_row: Dictionary = source_rows[number]
			var row: Dictionary = source_row.duplicate()
			row.erase("sha256")
			var image: Image = Image.new()
			image.load_png_from_buffer(
				PackFiles.read_bytes(root.path_join("duel/test/%s/%03d.png" % [state, number]))
			)
			image.convert(Image.FORMAT_L8)
			rows.append(row)
			entries.append(["%03d.l8" % number, image.get_data(), NkpReader.TYPE_L8])
		meta["frame_list"] = rows
		var path: String = root.path_join("duel/packed/%s.nkp" % state)
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(_nkp_bytes(meta, entries))
		file.close()
		states[state] = {
			"asset_key": "packed:duel:" + state,
			"pack": "%s.nkp" % state,
			"sha256": PackFiles.sha256(path),
			"frames": rows.size()
		}
		var source_entry: Dictionary = index["test:duel:" + state]
		var entry: Dictionary = source_entry.duplicate()
		entry["manifest"] = "duel/packed/manifest.json"
		index["packed:duel:" + state] = entry
	_write_json(root.path_join("duel/packed/manifest.json"), {"states": states})
	_write_json(root.path_join("index.json"), {"assets": index})


## 最小 .nkp 写包（nkp-format.md 第 2–5 节）：entries 为 [ID, 原文, 类型]，按 ID 升序，一律 deflate。
static func _nkp_bytes(meta: Dictionary, entries: Array) -> PackedByteArray:
	entries.sort_custom(func(a: Array, b: Array) -> bool: return str(a[0]) < str(b[0]))
	var meta_bytes: PackedByteArray = JSON.stringify(meta).to_utf8_buffer()
	var data: PackedByteArray = PackedByteArray()
	var index: PackedByteArray = PackedByteArray()
	for item: Array in entries:
		var raw: PackedByteArray = item[1]
		var kind: int = item[2]
		var stored: PackedByteArray = raw.compress(FileAccess.COMPRESSION_DEFLATE)
		var name: PackedByteArray = str(item[0]).to_utf8_buffer()
		var digest: HashingContext = HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(raw)
		var row: PackedByteArray = PackedByteArray()
		row.resize(2 + name.size() + 20)
		row.encode_u16(0, name.size())
		row.encode_u8(2 + name.size(), NkpReader.CODEC_DEFLATE)
		row.encode_u8(3 + name.size(), kind)
		row.encode_u64(6 + name.size(), NkpReader.HEADER_SIZE + meta_bytes.size() + data.size())
		row.encode_u32(14 + name.size(), stored.size())
		row.encode_u32(18 + name.size(), raw.size())
		for at: int in name.size():
			row[2 + at] = name[at]
		row.append_array(digest.finish())
		index.append_array(row)
		data.append_array(stored)
	var header: PackedByteArray = NkpReader.MAGIC.to_ascii_buffer()
	header.resize(NkpReader.HEADER_SIZE)
	header.encode_u32(8, NkpReader.VERSION)
	header.encode_u32(16, entries.size())
	header.encode_u32(20, meta_bytes.size())
	header.encode_u64(24, NkpReader.HEADER_SIZE + meta_bytes.size() + data.size())
	header.encode_u32(32, index.size())
	header.append_array(meta_bytes)
	header.append_array(data)
	header.append_array(index)
	return header


static func _sha(bytes: PackedByteArray) -> String:
	var digest: HashingContext = HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	return digest.finish().hex_encode()


## 若昂真实素材：每帧 sha256 与清单一致（读取时校验）；序号经色板还原后与制作源帧逐像素相同；
## 一张画布的显存 < 1 MiB，PNG 原文加画布的内存 < 20 MiB。
func test_joao_frames_restore_source_pixels_within_budget() -> void:
	var resolver: ArtResolver = ArtResolver.new()
	var sprite: Hd2dIndexedSprite = Hd2dIndexedSprite.new()
	add_child_autofree(sprite)
	sprite.set_process(false)
	if not sprite.load_sequences(resolver, "original:person:0:duel", JOAO_STATES):
		pending("若昂单挑素材未入库（#410）；缺素材不计为通过")
		return
	assert_lt(sprite.video_bytes(), 1 << 20, "每角色显存 < 1 MiB")
	assert_lt(sprite.memory_bytes(), 20 << 20, "每角色内存 < 20 MiB")
	# 色板取读入的序列（动作包里的 RGBA8 色板，与原 palette.png 同色）。
	var palette: Image = resolver.resolve_palette_frames(&"original:person:0:duel:idle")["palette"]
	if not DirAccess.dir_exists_absolute(JOAO_SOURCE.path_join("attack_1")):
		pending("制作源帧 art_source/hd2d/duel_px/joao_frames 不在本检出；只验了 sha256 与预算")
		return
	var anchor: Vector2i = Vector2i.ZERO
	var anchored: bool = false
	for state: StringName in [&"idle", &"attack_1", &"defend_2", &"hit", &"victory"]:
		for number: int in [0, 12, 30]:
			if ERASED.has("%s:%d" % [state, number]):
				continue
			var decoded: Image = sprite.decode(state, number)
			var source: Image = _png(JOAO_SOURCE.path_join("%s/frame_%03d.png" % [state, number]))
			var shift: Vector2i = _align(decoded, source)
			var restored: Image = Hd2dIndexedSprite.to_rgba(decoded, palette)
			assert_eq(_mismatches(restored, source, shift), 0, "%s 第 %d 帧逐像素一致" % [state, number])
			# 同一锚点：源帧坐标 = 锚点 + 偏移，各帧推出的锚点必须相同（偏移数据可信）。
			var offset: Vector2i = _offset(resolver, state, number)
			if not anchored:
				anchor = shift - offset
				anchored = true
			assert_eq(shift - offset, anchor, "%s 第 %d 帧锚点一致" % [state, number])


## 读 PNG 原文解码成 RGBA8（不经导入，与运行时读帧同一路径）。
func _png(path: String) -> Image:
	var image: Image = Image.new()
	image.load_png_from_buffer(PackFiles.read_bytes(path))
	image.convert(Image.FORMAT_RGBA8)
	return image


func _offset(resolver: ArtResolver, state: StringName, number: int) -> Vector2i:
	var sequence: Dictionary = resolver.resolve_palette_frames(
		StringName("original:person:0:duel:" + state)
	)
	var offsets: Array[Vector2i] = sequence["offsets"]
	return offsets[number]


## 帧在源图里的位置：两者不透明区域左上角之差。
func _align(decoded: Image, source: Image) -> Vector2i:
	var inner: Rect2i = _opaque_index(decoded)
	var outer: Rect2i = source.get_used_rect()
	return outer.position - inner.position


func _opaque_index(image: Image) -> Rect2i:
	var low: Vector2i = image.get_size()
	var high: Vector2i = Vector2i(-1, -1)
	for y: int in image.get_height():
		for x: int in image.get_width():
			if image.get_pixel(x, y).r8 > 0:
				low = low.min(Vector2i(x, y))
				high = high.max(Vector2i(x, y))
	return Rect2i(low, high - low + Vector2i.ONE)


## 帧范围内与源图不同的像素数；帧外的源图须全透明。
func _mismatches(restored: Image, source: Image, shift: Vector2i) -> int:
	var count: int = 0
	for y: int in restored.get_height():
		for x: int in restored.get_width():
			var at: Vector2i = Vector2i(x, y) + shift
			var expected: Color = Color(0, 0, 0, 0)
			if Rect2i(Vector2i.ZERO, source.get_size()).has_point(at):
				expected = source.get_pixelv(at)
			var actual: Color = restored.get_pixel(x, y)
			if expected.a8 == 0 and actual.a8 == 0:
				continue
			if actual.to_rgba32() != expected.to_rgba32():
				count += 1
	if source.get_used_rect().size != _opaque_index(restored).size:
		count += 1
	return count


## 单挑视图：有素材的人物换成索引色精灵（玩家在左、朝右）；交锋播攻方 attack_n，播完回到待机；
## 分出胜负后胜方播 victory。对手原型素材入库后（#484 起）对手也换成索引色精灵，在右、朝左。
func test_duel_view_plays_exchange_and_outcome_on_joao() -> void:
	var host: CombatViewHost = _combat_host(ArtResolver.new())
	host.speed = 8.0
	host.on_event(
		_event(
			&"combat.duel_started",
			{"player_id": 0, "opponent_id": 1, "naval": true, "mode": 1, "player_side": 0}
		)
	)
	var view: Hd2dDuelView = host.duel as Hd2dDuelView
	await view.drain_events()
	var joao: Hd2dIndexedSprite = view.sprites[0]
	if joao == null:
		pending("若昂单挑素材未入库（#410）；缺素材不计为通过")
		host.clear()
		return
	assert_true(joao.facing_right)
	assert_almost_eq(joao.position.x, -1.2, 0.0001, "站位 ±1.2 米")
	assert_false(view.fighters[0].visible, "换下剪影")
	var rival: Hd2dIndexedSprite = view.sprites[1]
	assert_not_null(rival, "对手原型素材已入库，换成索引色精灵")
	if rival == null:
		host.clear()
		return
	assert_false(rival.facing_right, "对手在右、朝左")
	assert_false(view.fighters[1].visible, "对手也换下剪影")
	assert_eq(rival.state, &"idle")
	assert_eq(joao.state, &"idle")
	watch_signals(joao)
	host.on_event(
		_event(
			&"combat.duel_round",
			{"exchange": 0, "balance": 120, "actor": 0, "actions": [2, 1], "damage": 20}
		)
	)
	await view.drain_events()
	assert_signal_emitted_with_parameters(joao, "hit_reached", [&"attack_3"])
	assert_signal_emitted_with_parameters(joao, "finished", [&"attack_3"])
	assert_eq(joao.state, &"idle", "交锋播完回到待机")
	host.on_event(_event(&"combat.duel_ended", {"balance": 200}))
	await view.drain_events()
	assert_eq(joao.state, &"victory", "余额到上限，左边玩家获胜")
	host.clear()
	await get_tree().process_frame


func _combat_host(art: ArtResolver) -> CombatViewHost:
	var battle_session: BattleSession = CombatFixture.session([], fail_test)
	(battle_session.services.combat as CombatService)._battle = battle_session.battle
	var session: GameSession = GameSession.new(
		battle_session.ctx.data, ScriptedInteraction.new([], fail_test), battle_session.ctx.events
	)
	session.ctx = battle_session.ctx
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var text: GameTextBox = GameTextBox.new()
	add_child_autofree(text)
	var host: CombatViewHost = CombatViewHost.new()
	host.views = ViewSet.new(true)
	add_child_autofree(host)
	host.configure(session, GameInteraction.new(ui, text), ui, art)
	return host


func _event(kind: StringName, data: Dictionary = {}) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message


## 起手动作（Q20 待机变体循环）：循环中排队，回到第 0 帧才换；速度为 0 时立刻换并停在架势帧；
## 停住一段时这段帧都显示起始帧；没有这段动作时不动。
func test_queue_loop_switches_at_loop_start_and_holds() -> void:
	var resolver: ArtResolver = ArtResolver.new("user://missing-data", FIXTURE)
	var sprite: Hd2dIndexedSprite = Hd2dIndexedSprite.new()
	add_child_autofree(sprite)
	sprite.set_process(false)
	assert_true(sprite.load_sequences(resolver, "test:duel", [&"idle", &"attack"], [&"tell"]))
	sprite.play(&"idle")
	sprite.advance(1.0 / 24.0 + 0.001)
	assert_eq(sprite.frame, 1)
	sprite.queue_loop(&"tell")
	assert_eq([sprite.state, sprite.queued_loop()], [&"idle", &"tell"], "循环中途不换")
	sprite.advance(1.0 / 24.0)
	assert_eq([sprite.state, sprite.frame], [&"tell", 0], "回到第 0 帧时接上")
	sprite.queue_loop(&"absent")
	assert_eq(sprite.queued_loop(), &"", "没有的动作不排")
	sprite.queue_loop(&"idle", 0, 2)
	sprite.advance(2.0 / 24.0)
	assert_eq([sprite.state, sprite.frame], [&"idle", 0], "一次跨过整圈也算回到开头")
	sprite.advance(1.0 / 24.0)
	assert_eq([sprite.frame, sprite.shown_frame()], [1, 0], "停住的一段显示起始帧")
	sprite.queue_loop(&"idle")
	sprite.advance(1.0 / 24.0)
	sprite.advance(1.0 / 24.0)
	assert_eq([sprite.frame, sprite.shown_frame()], [1, 1], "换回普通待机后不再停住")
	sprite.speed = 0.0
	sprite.queue_loop(&"tell")
	assert_eq([sprite.state, sprite.frame], [&"tell", 1], "速度为 0 时立刻换，停在架势帧")


## 视图：对手扣牌后按类别换待机变体，缺素材时退回待机（技用待机停住代替，停在帧范围外时不停）；出招时不换。
func test_view_tell_picks_variant_or_falls_back_to_idle() -> void:
	var resolver: ArtResolver = ArtResolver.new("user://missing-data", FIXTURE)
	var view: Hd2dDuelView = Hd2dDuelView.new()
	var sprite: Hd2dIndexedSprite = Hd2dIndexedSprite.new()
	add_child_autofree(sprite)
	sprite.set_process(false)
	assert_true(sprite.load_sequences(resolver, "test:duel", [&"idle", &"attack"], [&"tell"]))
	sprite.speed = 0.0
	view.sprites[1] = sprite
	sprite.play(&"idle")
	view.show_tell(&"attack")
	assert_eq(sprite.state, &"idle", "没有 idle_attack 时攻留在待机")
	view.show_tell(&"skill")
	# 合成待机只有两帧，够不着 TELL_HOLD_FROM：不停住也不报错（停住本身由上一个用例验证）。
	assert_eq([sprite.state, sprite.shown_frame()], [&"idle", 0], "没有 idle_skill 时技退回待机")
	view.show_tell(&"")
	assert_eq(sprite.state, &"idle")
	sprite.play(&"attack")
	view.show_tell(&"guard")
	assert_eq(sprite.state, &"attack", "出招、受击时不换")
	view.free()


func test_step_curve_moves_only_on_step_frames_and_returns_on_way_back() -> void:
	# 双脚中点：0→10 迈步（帧 1–2）、站住踹（帧 3–4，命中帧 4）、10→0 迈回（帧 5–6）。
	var feet: Array[float] = [0.0, 5.0, 10.0, 10.0, 10.0, 5.0, 0.0]
	var sequence: Dictionary = {"feet": feet, "hit_frame": 4}
	var curve: PackedFloat32Array = Hd2dIndexedSprite._step_curve(sequence, 0.4, 0)
	assert_almost_eq(curve[1], 0.2, 0.0001, "迈步第一帧送一半")
	assert_almost_eq(curve[2], 0.4, 0.0001, "迈完送满")
	assert_almost_eq(curve[3], 0.4, 0.0001, "站住的帧不再送")
	assert_almost_eq(curve[4], 0.4, 0.0001, "命中帧保持")
	assert_almost_eq(curve[5], 0.2, 0.0001, "迈回时按量退")
	assert_almost_eq(curve[6], 0.0, 0.0001, "迈回完回到原位")
	var later: PackedFloat32Array = Hd2dIndexedSprite._step_curve(sequence, 0.4, 2)
	assert_almost_eq(later[2], 0.0, 0.0001, "起播帧之前的迈步不算")
	assert_almost_eq(later[4], 0.0, 0.0001, "起播后没有往前迈的帧就不送")
