# hd2d.md §11.2：content/hd2d/ 场景描述与光照预设的字段校验——必填、类型、取值范围。
# 读取时校验不过整份拒绝并逐项记 view.hd2d_desc_field，不静默回退；GUT 对入库文件全部校验。
class_name Hd2dDescSchema
extends RefCounted

## 一条规则：[字段路径, 类型, 必填, 下限, 上限]。类型为 number、bool、string、color 或 enum:<a>|<b>。
const COMMON_SCENE: Array = [
	["schema", "number", true, 1, 1],
	["cell_meters", "number", true, 0.25, 4.0],
	["camera.projection", "enum:perspective|orthogonal", true, null, null],
	["camera.yaw_degrees", "number", true, -180.0, 180.0],
	["camera.fov_degrees", "number", true, 10.0, 45.0],
	["camera.distance", "number", true, 3.0, 200.0],
	["camera.ortho_size", "number", false, 1.0, 200.0],
	["camera.pixels_per_meter", "number", true, 16.0, 256.0],
	["camera.snap_focus", "bool", false, null, null],
	["camera.sprite_pixels_per_meter", "number", false, 0.0, 256.0],
	["post.enabled", "bool", true, null, null],
	["post.tilt_shift", "bool", false, null, null],
	["post.tilt_strength", "number", false, 0.0, 8.0],
	["post.focus_band", "number", false, 0.0, 0.5],
	["post.tilt_reference_distance", "number", false, 1.0, 200.0],
	["post.sprite_sharp", "bool", false, null, null],
	["post.glow_intensity", "number", false, 0.0, 4.0],
	["post.glow_bloom", "number", false, 0.0, 1.0],
	["post.native_dof", "bool", false, null, null],
	["post.antialias", "enum:msaa|fxaa", false, null, null],
	["post.native_dof_max_height", "number", false, 0.0, 10000.0],
	["fog.enabled", "bool", true, null, null],
	["fog.density", "number", false, 0.0, 0.1],
	["fog.sky_affect", "number", false, 0.0, 1.0],
]
## 各场景镜头俯角范围：城市为默认游玩镜头规格（40–48°），单挑为侧视低俯角。
const PITCH_RANGES: Dictionary = {
	&"city": [40.0, 48.0],
	&"sea": [30.0, 70.0],
	&"battle": [30.0, 80.0],
	&"duel": [5.0, 30.0],
}
## 文化区依据：图块组直接对应、图块组 3 按坐标拆分、补给港按地理逐港指定、按坐标兜底。
const REGION_SOURCES: Array[String] = ["tileset", "tileset_split", "geography", "coordinate"]
const LIGHT_FIELDS: Array = [
	["sun_color", "color", true, null, null],
	["sun_energy", "number", true, 0.0, 4.0],
	["sun_pitch", "number", true, -90.0, 0.0],
	["sun_yaw", "number", true, -180.0, 180.0],
	["ambient_color", "color", true, null, null],
	["ambient_energy", "number", true, 0.0, 4.0],
	["background_color", "color", true, null, null],
	["fog_color", "color", true, null, null],
	["glow_threshold", "number", true, 0.0, 4.0],
	["sprite_tint", "color", false, null, null],
]
## 城市人物与阳光阴影（hd2d-character-walk.md E1、E2、E7）：都可省，缺项用代码默认值。
const CITY_SPRITES: Array = [
	["sprites.cast_shadow", "bool", false, null, null],
	["sprites.unlit_mix", "number", false, 0.0, 1.0],
	["sprites.lean", "enum:off|stretch", false, null, null],
	["sprites.pixel_aa", "bool", false, null, null],
	["sprites.pixel_snap", "bool", false, null, null],
	["sprites.contact_shadow.width_m", "number", false, 0.0, 4.0],
	["sprites.contact_shadow.depth_m", "number", false, 0.0, 4.0],
	["sprites.contact_shadow.opacity", "number", false, 0.0, 1.0],
	["shadow.bias", "number", false, 0.0, 1.0],
	["shadow.normal_bias", "number", false, 0.0, 10.0],
	["shadow.blur", "number", false, 0.0, 8.0],
]


## 场景描述的问题列表（空表示通过）。未登记俯角范围的场景按 10–90°。
static func check_scene(scene_name: StringName, desc: Dictionary) -> Array[String]:
	var problems: Array[String] = check(desc, COMMON_SCENE)
	var pitch: Array = PITCH_RANGES.get(scene_name, [10.0, 90.0])
	problems.append_array(
		check(desc, [["camera.pitch_degrees", "number", true, pitch[0], pitch[1]]])
	)
	if scene_name == &"sea":
		problems.append_array(_check_sea(desc))
	elif scene_name == &"battle":
		problems.append_array(_check_battle(desc))
	elif scene_name == &"duel":
		problems.append_array(_check_duel(desc))
	elif scene_name == &"city":
		problems.append_array(check(desc, CITY_SPRITES))
	return problems


## 单挑场景（V6）：cast 的主角人物号、海盗国家号、按图块组的对手原型键；deck 甲板尺寸、桅杆与索具位置、杂物摆放。
static func _check_duel(desc: Dictionary) -> Array[String]:
	var problems: Array[String] = check(
		desc,
		[
			["cast.pirate_rival", "string", true, null, null],
			["cast.fallback_rival", "string", true, null, null],
			["deck.width", "number", true, 2.0, 40.0],
			["deck.depth", "number", true, 1.0, 20.0],
			["deck.bulwark_height", "number", true, 0.0, 4.0],
			["deck.texels_per_meter", "number", true, 16.0, 1024.0],
			["deck.front", "number", false, 0.0, 20.0],
			["deck.backdrop.sea", "color", false, null, null],
			["deck.backdrop.sky_horizon", "color", false, null, null],
			["deck.backdrop.sky_top", "color", false, null, null],
			["deck.backdrop.far_ship_distance", "number", false, 0.0, 100.0],
			["deck.backdrop.far_ship_scale", "number", false, 0.1, 4.0],
			["deck.mast.x", "number", true, -20.0, 20.0],
			["deck.mast.z", "number", true, -10.0, 10.0],
			["deck.rigging.x", "number", true, -20.0, 20.0],
			["deck.rigging.z", "number", true, -10.0, 20.0],
		]
	)
	var cast: Dictionary = Hd2dSceneDesc.section(desc, "cast")
	for key: String in ["heroes", "pirate_nations"]:
		var raw: Variant = cast.get(key)
		if not raw is Array:
			problems.append("cast.%s: not an array" % key)
			continue
		var values: Array = raw
		for value: Variant in values:
			if not _non_negative(value):
				problems.append("cast.%s: not a non-negative number" % key)
				break
	var raw_rivals: Variant = cast.get("rivals_by_tileset")
	var rivals: Array = raw_rivals if raw_rivals is Array else []
	if rivals.is_empty():
		problems.append("cast.rivals_by_tileset: not a non-empty array")
	for value: Variant in rivals:
		if not value is String:
			problems.append("cast.rivals_by_tileset: not a string")
			break
	var deck: Dictionary = Hd2dSceneDesc.section(desc, "deck")
	var raw_props: Variant = deck.get("props")
	if not raw_props is Array:
		problems.append("deck.props: not an array")
		return problems
	var props: Array = raw_props
	for index: int in props.size():
		var entry: Dictionary = props[index] if props[index] is Dictionary else {}
		for problem: String in check(
			entry,
			[
				["cell", "number", true, 0, 3],
				["x", "number", true, -20.0, 20.0],
				["z", "number", true, -10.0, 10.0],
			]
		):
			problems.append("deck.props[%d].%s" % [index, problem])
	return problems


static func _non_negative(value: Variant) -> bool:
	if value is int:
		var whole: int = value
		return whole >= 0
	if value is float:
		var real: float = value
		return real >= 0.0
	return false


## 海战场景（V5）：船模换算、识别环与旗舰标记色、格线、冒烟着火阈值、炮弹飞行、海水调色、岸上城镇。
static func _check_battle(desc: Dictionary) -> Array[String]:
	var rules: Array = [
		["ships.meters_per_unit", "number", true, 1.0, 100.0],
		["ships.min_units", "number", true, 0.2, 8.0],
		["ships.max_units", "number", true, 0.5, 8.0],
		["ships.ally_ring", "color", true, null, null],
		["ships.enemy_ring", "color", true, null, null],
		["ships.flagship_mark", "color", true, null, null],
		["ships.sway_gain", "number", false, 0.0, 4.0],
		["ships.hull_foam", "number", false, 0.0, 1.0],
		["grid.line_alpha", "number", true, 0.0, 1.0],
		["framing.focus_x_cells", "number", false, -12.0, 12.0],
		["framing.focus_y_cells", "number", false, -12.0, 12.0],
		["damage.smoke_percent", "number", true, 0, 100],
		["damage.fire_percent", "number", true, 0, 100],
		["damage.wear_percent", "number", false, 0, 100],
		["shot.flight_seconds_per_cell", "number", true, 0.0, 1.0],
		["shot.arc_cells", "number", true, 0.0, 4.0],
		["shot.fx_scale", "number", true, 0.25, 6.0],
		["shot.particles", "bool", false, null, null],
		["shot.particle_scale", "number", false, 0.5, 3.0],
		["shot.hit_shake_cells", "number", false, 0.0, 0.5],
		["water.grade_r", "number", false, 0.0, 2.0],
		["water.grade_g", "number", false, 0.0, 2.0],
		["water.grade_b", "number", false, 0.0, 2.0],
		["camera_follow.lean", "number", false, 0.0, 1.0],
		["camera_follow.max_cells", "number", false, 0.0, 4.0],
		["camera_follow.board_zoom", "number", false, 0.5, 1.0],
		["sink.seconds", "number", false, 0.1, 6.0],
		["sink.heel_share", "number", false, 0.0, 0.9],
		["sink.block_seconds", "number", false, -1.0, 6.0],
		["sink.heel_degrees", "number", false, 0.0, 60.0],
		["sink.pitch_degrees", "number", false, 0.0, 80.0],
		["sink.vortex_cells", "number", false, 0.0, 6.0],
		["sink.vortex_alpha", "number", false, 0.0, 1.0],
		["sink.splashes", "number", false, 0.0, 16.0],
		["sink.splash_height", "number", false, 0.0, 2.0],
		["sink.foam_cells", "number", false, 0.0, 6.0],
		["sink.smoke_follow", "bool", false, null, null],
		["sink.debris", "number", false, 0.0, 32.0],
		["sink.debris_seconds", "number", false, 0.1, 10.0],
		["sink.debris_cells", "number", false, 0.05, 2.0],
		["sink.debris_reach", "number", false, 0.0, 4.0],
		["water.storm", "number", false, 0.0, 1.0],
		["water.spark", "number", false, 0.0, 4.0],
		["water.spark_focus", "number", false, 0.0, 8.0],
		["fog_layer.amount", "number", false, 0.0, 1.0],
		["fog_layer.drift_x", "number", false, -0.2, 0.2],
		["fog_layer.drift_y", "number", false, -0.2, 0.2],
		["fog_layer.far_bias", "number", false, 0.0, 1.0],
		["town.band_cells", "number", false, 1.0, 20.0],
		["town.spacing_cells", "number", false, 0.2, 4.0],
		["town.density", "number", false, 0.0, 1.0],
		["town.size_min_cells", "number", false, 0.05, 2.0],
		["town.size_max_cells", "number", false, 0.05, 2.0],
		["town.tile_units", "number", false, 0.05, 10.0],
		["town.max_houses", "number", false, 0, 5000],
		["town.layout", "string", false, null, null],
		["town.clusters", "number", false, 1, 8],
		["town.radius_cells", "number", false, 1.0, 20.0],
		["town.steep", "number", false, 0.0, 99.0],
		["town.flat_ratio", "number", false, 0.0, 1.0],
		["town.wall_b_ratio", "number", false, 0.0, 1.0],
		["land.rise_per_cell", "number", false, 0.0, 4.0],
		["land.rise_max", "number", false, 0.0, 16.0],
		["land.relief", "number", false, 0.0, 4.0],
		["land.grass", "number", false, 0.0, 1.0],
		["land.slope_rock", "number", false, 0.0, 1.0],
		["land.slope_shade", "number", false, 0.0, 1.0],
		["land.slope_from", "number", false, 0.0, 1.0],
		["land.slope_to", "number", false, 0.0, 1.0],
		["land.profile", "string", false, null, null],
		["land.cliff_from", "number", false, 0.0, 4.0],
		["land.cliff_to", "number", false, 0.0, 6.0],
		["land.cliff_height", "number", false, 0.0, 8.0],
		["land.terrace_to", "number", false, 0.0, 12.0],
		["land.terrace_rise", "number", false, 0.0, 4.0],
		["land.hill_rise", "number", false, 0.0, 6.0],
		["land.land_a", "color", false, null, null],
		["land.land_b", "color", false, null, null],
		["framing.land_bias_x_cells", "number", false, 0.0, 12.0],
		["framing.land_bias_y_cells", "number", false, 0.0, 12.0],
		["land.zone", "bool", false, null, null],
		["land.slope_tint", "color", false, null, null],
		["land.walls", "bool", false, null, null],
		["land.edge_fade", "number", false, 0.0, 2.0],
		["land.edge_foam", "number", false, 0.0, 1.0],
		["land.wall_jag", "number", false, 0.0, 1.0],
		["land.step_at", "number", false, 0.0, 12.0],
		["land.step_height", "number", false, 0.0, 8.0],
		["land.zone_forest_from", "number", false, 0.0, 30.0],
		["land.zone_band", "number", false, 0.0, 8.0],
		["trees.from_cells", "number", false, 0.0, 30.0],
		["trees.to_cells", "number", false, 0.0, 60.0],
		["trees.terrace_to", "number", false, 0.0, 30.0],
		["trees.spacing_cells", "number", false, 0.1, 4.0],
		["trees.density", "number", false, 0.0, 1.0],
		["trees.height_min_cells", "number", false, 0.05, 3.0],
		["trees.height_max_cells", "number", false, 0.05, 3.0],
		["trees.house_clearance_cells", "number", false, 0.0, 3.0],
		["sun.yaw_degrees", "number", false, -360.0, 360.0],
		["sun.pitch_degrees", "number", false, -90.0, 0.0],
	]
	# land.fallback：整张绘制图缺图时退回的程序地形参数，字段与 land 段相同。
	for rule: Array in rules.duplicate():
		var path: String = rule[0]
		if path.begins_with("land.") and path != "land.fallback":
			var copy: Array = rule.duplicate()
			copy[0] = "land.fallback." + path.substr(5)
			rules.append(copy)
	return check(desc, rules)


## 海上场景（V3）各层参数：区块边长与三档加载半径、海面边长与各天气色、雾密度与摇晃、港口档位边长、船模比例与旗色。
static func _check_sea(desc: Dictionary) -> Array[String]:
	var problems: Array[String] = check(
		desc,
		[
			["terrain.chunk_cells", "number", true, 4, 128],
			["terrain.land_height", "number", true, 0.0, 8.0],
			["terrain.colors.land", "color", true, null, null],
			["terrain.colors.port", "color", true, null, null],
			["surface.size_cells", "number", true, 24, 1024],
			["weather.storm_shake_meters", "number", true, 0.0, 2.0],
			["weather.shake_default", "bool", true, null, null],
			["weather.view_cells", "number", true, 8.0, 200.0],
			["weather.textures.rain", "string", true, null, null],
			["weather.textures.lightning", "string", true, null, null],
			["weather.textures.fog_noise", "string", true, null, null],
			["fleets.npc_color", "color", true, null, null],
			["ports.color", "color", true, null, null],
			["ports.default_size", "enum:supply|small|medium|large", true, null, null],
			["ships.min_cells", "number", true, 0.3, 4.0],
			["ships.max_cells", "number", true, 0.5, 8.0],
			["ships.default_type", "number", true, 0, 255],
			["ships.player_flag", "color", true, null, null],
			["ships.npc_flag", "color", true, null, null],
			["ships.pirate_flag", "color", true, null, null],
			["weather.flash_exposure", "number", true, 0.0, 4.0],
			["weather.fog_factor.fog", "number", true, 0.0, 10.0],
			["weather.fog_factor.storm", "number", true, 0.0, 10.0],
			["weather.fog_factor.clear", "number", true, 0.0, 10.0],
			["weather.fog_sky_affect.fog", "number", true, 0.0, 1.0],
			["weather.fog_sky_affect.other", "number", true, 0.0, 1.0],
			["shadow.splits", "number", true, 1, 4],
			["shadow.split_1", "number", true, 0.0, 1.0],
			["shadow.extra_cells", "number", true, 0.0, 10.0],
			["shadow.fade_start", "number", true, 0.0, 1.0],
			["shadow.blur", "number", true, 0.0, 10.0],
			["post.vignette", "number", true, 0.0, 1.0],
			["ports.plaque", "string", true, null, null],
			["ports.plaque_scale", "number", true, 0.1, 8.0],
			["ports.night_light.color", "color", true, null, null],
			["ports.night_light.energy", "number", true, 0.0, 16.0],
			["ports.night_light.range", "number", true, 0.1, 32.0],
			["ports.night_light.height", "number", true, 0.0, 16.0],
			["ports.night_light.offset", "number", true, -8.0, 8.0],
			["ports.night_light.lantern.radius", "number", true, 0.0, 2.0],
			["ports.night_light.lantern.emission", "number", true, 0.0, 64.0],
			["ports.night_light.lantern.height", "number", true, -4.0, 4.0],
			["ports.night_light.lantern.offset", "number", true, -4.0, 4.0],
			["ports.night_light.lantern.spread", "number", true, 0.0, 4.0],
			["ports.night_light.halo.color", "color", true, null, null],
			["ports.night_light.halo.strength", "number", true, 0.0, 4.0],
			["ports.night_light.halo.radius", "number", true, 0.1, 16.0],
			["ports.night_light.halo.inner", "number", true, 0.0, 16.0],
			["markers.destination", "string", true, null, null],
			["markers.cursor", "string", true, null, null],
			["markers.frames", "number", true, 1, 64],
			["markers.frame_seconds", "number", true, 0.05, 10.0],
			["markers.destination_cells", "number", true, 0.1, 16.0],
			["markers.cursor_cells", "number", true, 0.1, 16.0],
			["markers.lift", "number", true, 0.0, 4.0],
			["port_labels.limit", "number", true, 0, 16],
			["port_labels.lift_cells", "number", true, 0.0, 16.0],
			["port_labels.fade_seconds", "number", true, 0.0, 5.0],
			["port_labels.font_size", "number", true, 8, 64],
			["port_labels.pick_reach", "number", true, 0, 8],
			["port_labels.show_cells", "number", true, 0.0, 24.0],
			["port_labels.hide_cells", "number", true, 0.0, 24.0],
			["loading.color", "color", true, null, null],
			["loading.hold_frames", "number", true, 0, 60],
			["biome_light.refresh_seconds", "number", true, 0.05, 10.0],
			["biome_light.blend_rate", "number", true, 0.01, 100.0],
		]
	)
	for path: String in [
		"ships.length_m",
		"ships.nation_flags",
		"biome_light.world_cells",
		"biome_light.textures",
		"biome_light.keys"
	]:
		var found: Array = _lookup(desc, path)
		var item: Variant = null if found.is_empty() else found[0]
		var list: Array = item if item is Array else []
		if list.is_empty():
			problems.append("%s: needs a non-empty list" % path)
	for kind: String in ["clear", "storm", "calm", "fog"]:
		problems.append_array(
			check(desc, [["surface.colors.%s" % kind, "color", true, null, null]])
		)
	for size: String in ["supply", "small", "medium", "large"]:
		problems.append_array(
			check(desc, [["ports.size_meters.%s" % size, "number", true, 0.1, 8.0]])
		)
	for path: String in ["terrain.radius_chunks"]:
		var found: Array = _lookup(desc, path)
		var tiers: Array = found[0] if not found.is_empty() and found[0] is Array else []
		if tiers.size() != 3:
			problems.append("%s: needs 3 tiers" % path)
			continue
		for item: Variant in tiers:
			if not (item is int or item is float) or item < 0:
				problems.append("%s: not a non-negative number" % path)
	return problems


## 光照预设：Hd2dLightPreset 用到的每个键都要有完整一组参数。
static func check_lights(presets: Dictionary, keys: Array[StringName]) -> Array[String]:
	var problems: Array[String] = check(presets, [["schema", "number", true, 1, 1]])
	for key: StringName in keys:
		var rules: Array = []
		for rule: Array in LIGHT_FIELDS:
			rules.append(["presets.%s.%s" % [key, rule[0]], rule[1], rule[2], rule[3], rule[4]])
		problems.append_array(check(presets, rules))
	return problems


## 图块映射表 tileset_<n>.json：每行 id、category、height（米）、part；类别须在 categories 里有占位色；
## 类别与图块行可带材质键 material、顶面材质键 top、贴花键 decal（字符串），类别可带植被键列表 flora；
## 图块行可带 door_leaf（left|right），标出原版画的门扇左、右半；可带 isolated（字段同图块行、都可省），
## 四邻都不是立体盒体时覆盖本行（见 Hd2dCityGeometry._row）。
static func check_tileset(desc: Dictionary) -> Array[String]:
	var problems: Array[String] = check(
		desc, [["schema", "number", true, 1, 1], ["tileset", "number", true, 0, 255]]
	)
	var categories: Dictionary = Hd2dSceneDesc.section(desc, "categories")
	if categories.is_empty():
		problems.append("categories: missing")
	for key: Variant in categories:
		var fields: Array = [["%s.color" % key, "color", true, null, null]]
		for field: String in ["material", "top", "decal"]:
			fields.append(["%s.%s" % [key, field], "string", false, null, null])
		problems.append_array(check(categories, fields))
		var entry: Dictionary = Hd2dSceneDesc.section(categories, str(key))
		var flora: Variant = entry.get("flora", [])
		if not flora is Array:
			problems.append("%s.flora: not an array" % key)
			continue
		var keys: Array = flora
		for item: Variant in keys:
			if not item is String:
				problems.append("%s.flora: not a string list" % key)
	var rows: Variant = desc.get("tiles")
	if not rows is Array:
		problems.append("tiles: not an array")
		return problems
	var tiles: Array = rows
	for index: int in tiles.size():
		var row: Variant = tiles[index]
		if not row is Dictionary:
			problems.append("tiles[%d]: not an object" % index)
			continue
		var tile: Dictionary = row
		var rules: Array = [
			["id", "number", true, 0, 65535],
			["category", "string", true, null, null],
			["height", "number", true, 0.0, 30.0],
			["part", "enum:plane|box", true, null, null],
			["prop", "string", false, null, null],
			["material", "string", false, null, null],
			["decal", "string", false, null, null],
			["top", "string", false, null, null],
			["door_leaf", "enum:left|right", false, null, null],
			["anchor", "bool", false, null, null],
		]
		for problem: String in check(tile, rules):
			problems.append("tiles[%d].%s" % [index, problem])
		var lone: Variant = tile.get("isolated", {})
		if not lone is Dictionary:
			problems.append("tiles[%d].isolated: not an object" % index)
		else:
			var override: Dictionary = lone
			var optional: Array = []
			for rule: Array in rules.slice(1):
				optional.append([rule[0], rule[1], false, rule[3], rule[4]])
			for problem: String in check(override, optional):
				problems.append("tiles[%d].isolated.%s" % [index, problem])
			var other: Variant = override.get("category")
			if other is String and not categories.has(other):
				problems.append("tiles[%d].isolated.category: unknown %s" % [index, other])
		var category: Variant = tile.get("category")
		if category is String and not categories.has(category):
			problems.append("tiles[%d].category: unknown %s" % [index, category])
	return problems


## 城市道具摆放规则 city_props.json：间隔、矮盒体上限，每条规则一个类别、取样间隔与非空道具键列表；
## tile_props 每个映射表道具键一种摆法（box_top、ground、footprint 或 cluster_model：整簇一件 glb，带 model、cols、rows）。
static func check_props(desc: Dictionary) -> Array[String]:
	var problems: Array[String] = check(
		desc,
		[
			["schema", "number", true, 1, 1],
			["spacing", "number", true, 0, 16],
			["max_box_height", "number", true, 0.0, 4.0],
		]
	)
	var flora: Dictionary = Hd2dSceneDesc.section(desc, "flora")
	if not flora.is_empty():
		var flora_fields: Array = [
			["large_cluster_cells", "number", true, 1, 100000],
			["large_cluster_every", "number", true, 1, 64],
		]
		for problem: String in check(flora, flora_fields):
			problems.append("flora.%s" % problem)
	var local: Dictionary = Hd2dSceneDesc.section(desc, "local_props")
	if not local.is_empty():
		problems.append_array(check(local, [["spacing", "number", true, 0, 16]]))
		var placements: Dictionary = Hd2dSceneDesc.section(local, "placements")
		for kind: Variant in placements:
			var place_fields: Array = [
				["%s.every" % kind, "number", true, 1, 256],
				["%s.beside_walk" % kind, "bool", false, null, null],
				["%s.wall_radius" % kind, "number", false, 0, 8],
				["%s.open_radius" % kind, "number", false, 0, 8],
			]
			problems.append_array(check(placements, place_fields))
		var regions: Dictionary = Hd2dSceneDesc.section(local, "regions")
		for name: Variant in regions:
			var assigned: Dictionary = Hd2dSceneDesc.section(regions, str(name))
			for key: Variant in assigned:
				if not placements.has(assigned[key]):
					problems.append("local_props.regions.%s.%s: unknown placement" % [name, key])
	var tile_props: Dictionary = Hd2dSceneDesc.section(desc, "tile_props")
	for key: Variant in tile_props:
		var fields: Array = [
			["%s.mount" % key, "enum:box_top|ground|footprint|cluster_model", true, null, null],
			["%s.model" % key, "string", false, null, null],
			["%s.cols" % key, "number", false, 1, 16],
			["%s.tilt_degrees" % key, "number", false, 0.0, 90.0],
			["%s.split_columns" % key, "number", false, 1, 16],
			["%s.rows" % key, "number", false, 1, 32],
			["%s.long_key" % key, "string", false, null, null],
			["%s.long_min_rows" % key, "number", false, 1, 32],
			["%s.region_fallback" % key, "bool", false, null, null],
		]
		problems.append_array(check(tile_props, fields))
	var scatter: Variant = desc.get("decal_scatter", [])
	if not scatter is Array:
		problems.append("decal_scatter: not an array")
	else:
		var entries: Array = scatter
		for index: int in entries.size():
			var entry: Variant = entries[index]
			if not entry is Dictionary:
				problems.append("decal_scatter[%d]: not an object" % index)
				continue
			var item: Dictionary = entry
			var fields: Array = [
				["decal", "string", true, null, null],
				["on", "enum:facade", true, null, null],
				["every", "number", true, 1, 256],
				["spacing", "number", true, 0, 32],
				["min_row", "number", false, 0, 16],
			]
			for problem: String in check(item, fields):
				problems.append("decal_scatter[%d].%s" % [index, problem])
			if not item.get("categories") is Array:
				problems.append("decal_scatter[%d].categories: not an array" % index)
	problems.append_array(_check_chimneys(Hd2dSceneDesc.section(desc, "chimneys")))
	problems.append_array(_check_tile_models(Hd2dSceneDesc.section(desc, "tile_models")))
	for problem: String in check(
		Hd2dSceneDesc.section(desc, "moored_ships"),
		[
			["ship_type", "number", false, 0, 255],
			["heading", "number", false, 0, 7],
			["min_cells", "number", false, 1, 16],
			["max_cells", "number", false, 2, 32],
			["fill", "number", false, 0.1, 2.0],
			["lift", "number", false, -2.0, 2.0],
			["flag", "color", false, null, null],
		]
	):
		problems.append("moored_ships.%s" % problem)
	var rules: Variant = desc.get("rules")
	if not rules is Array:
		problems.append("rules: not an array")
		return problems
	var list: Array = rules
	for index: int in list.size():
		var raw: Variant = list[index]
		if not raw is Dictionary:
			problems.append("rules[%d]: not an object" % index)
			continue
		var rule: Dictionary = raw
		var fields: Array = [
			["category", "string", true, null, null], ["every", "number", true, 1, 64]
		]
		for problem: String in check(rule, fields):
			problems.append("rules[%d].%s" % [index, problem])
		var props: Variant = rule.get("props")
		var keys: Array = props if props is Array else []
		if keys.is_empty():
			problems.append("rules[%d].props: empty" % index)
		for key: Variant in keys:
			if not key is String:
				problems.append("rules[%d].props: not a string list" % index)
	return problems


## 设施挂牌参数 city_signs.json（方案 B 铁架挂牌的 3D 低模，尺寸为米；docs/art/sign-models.md）。
static func check_signs(desc: Dictionary) -> Array[String]:
	var problems: Array[String] = check(
		desc,
		[
			["schema", "number", true, 1, 1],
			["icon.id", "string", true, null, null],
			["icon.fallback_id", "string", false, null, null],
			["icon.size_px", "number", true, 8, 1024],
			["icon.pixels_per_meter", "number", true, 16, 256],
			["hang.side_offset_m", "number", true, -4.0, 4.0],
			["hang.arm.height_m", "number", true, 0.5, 8.0],
			["hang.arm.length_m", "number", true, 0.1, 3.0],
			["hang.arm.thickness_m", "number", true, 0.005, 0.5],
			["hang.arm.color", "color", true, null, null],
			["hang.brace.from_height_m", "number", true, 0.5, 8.0],
			["hang.brace.to_height_m", "number", true, 0.5, 8.0],
			["hang.brace.length_m", "number", true, 0.05, 3.0],
			["hang.brace.angle_rad", "number", true, -1.6, 1.6],
			["hang.brace.thickness_m", "number", true, 0.005, 0.5],
			["hang.chains.length_m", "number", true, 0.0, 2.0],
			["hang.chains.thickness_m", "number", true, 0.005, 0.5],
			["hang.board.width_m", "number", true, 0.1, 4.0],
			["hang.board.height_m", "number", true, 0.1, 4.0],
			["hang.board.center_height_m", "number", true, 0.2, 8.0],
			["hang.board.out_from_wall_m", "number", true, 0.0, 4.0],
			["hang.board.thickness_m", "number", true, 0.005, 0.5],
			["hang.board.cast_shadow", "bool", true, null, null],
			["hang.board.edge_color", "color", true, null, null],
			["hang.crossbar.length_m", "number", true, 0.05, 4.0],
			["hang.crossbar.thickness_m", "number", true, 0.005, 0.5],
			["hang.rings.outer_diameter_m", "number", true, 0.005, 0.5],
			["hang.rings.section_m", "number", true, 0.001, 0.2],
			["face.id", "string", true, null, null],
			["materials.wood", "string", true, null, null],
			["materials.iron", "string", true, null, null],
		]
	)
	for path: String in ["keys", "hang.chains.x_offsets_m"]:
		var found: Array = _lookup(desc, path)
		if found.is_empty() or not found[0] is Array:
			problems.append("%s: not an array" % path)
			continue
		var items: Array = found[0]
		for item: Variant in items:
			var kind: String = "string" if path == "keys" else "number"
			if not _type_problem(item, kind).is_empty():
				problems.append("%s: item not a %s" % [path, kind])
	return problems


## 文化区表 culture_regions.json：regions 为键表，ports 的每个值都要在 regions 里。
static func check_regions(desc: Dictionary) -> Array[String]:
	var problems: Array[String] = check(desc, [["schema", "number", true, 1, 1]])
	var raw_regions: Variant = desc.get("regions")
	var raw_ports: Variant = desc.get("ports")
	if not raw_regions is Array or not raw_ports is Dictionary:
		problems.append("regions/ports: missing")
		return problems
	var regions: Array = raw_regions
	var ports: Dictionary = raw_ports
	for key: Variant in ports:
		var value: Variant = ports[key]
		if not value is String or not regions.has(value):
			problems.append("ports.%s: unknown region" % key)
	var sources: Dictionary = Hd2dSceneDesc.section(desc, "sources")
	for key: Variant in sources:
		var value: Variant = sources[key]
		if not value is String or not REGION_SOURCES.has(value):
			problems.append("sources.%s: not one of %s" % [key, REGION_SOURCES])
	return problems


## port_climate.json：ports 的值须是 climates 里登记的气候键。
static func check_climate(desc: Dictionary) -> Array[String]:
	var problems: Array[String] = check(desc, [["schema", "number", true, 1, 1]])
	var raw_climates: Variant = desc.get("climates")
	var raw_ports: Variant = desc.get("ports")
	if not raw_climates is Array or not raw_ports is Dictionary:
		problems.append("climates/ports: missing")
		return problems
	var climates: Array = raw_climates
	var ports: Dictionary = raw_ports
	for key: Variant in ports:
		var value: Variant = ports[key]
		if not value is String or not climates.has(value):
			problems.append("ports.%s: unknown climate" % key)
	return problems


## resident_clerks.json（RC-346）：residents 为“人物立绘键 → 专用店员图键”；
## keep_own_face（RC-396，可省）为没有专用图也照旧用本人脸的人物立绘键。
static func check_resident_clerks(desc: Dictionary) -> Array[String]:
	var problems: Array[String] = check(desc, [["schema", "number", true, 1, 1]])
	var raw: Variant = desc.get("residents")
	if not raw is Dictionary:
		problems.append("residents: missing")
		return problems
	var residents: Dictionary = raw
	for key: Variant in residents:
		var value: Variant = residents[key]
		var portrait: String = key if key is String else ""
		var clerk: String = value if value is String else ""
		if not portrait.begins_with("original:portrait:"):
			problems.append("residents.%s: key must be a portrait id" % key)
		elif not clerk.begins_with("modern:clerk:"):
			problems.append("residents.%s: value must be a clerk art id" % key)
	var keep: Variant = desc.get("keep_own_face", [])
	if not keep is Array:
		problems.append("keep_own_face: must be a list")
		return problems
	var keep_list: Array = keep
	for entry: Variant in keep_list:
		var kept: String = entry if entry is String else ""
		if not kept.begins_with("original:portrait:"):
			problems.append("keep_own_face: %s must be a portrait id" % str(entry))
	return problems


## city_props.json 的 chimneys：取样间隔、间距、类别列表，烟囱身尺寸（米），各区帽形（hip、gable、pots、dome、lip；none 为不放）。
static func _check_chimneys(chimneys: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	if chimneys.is_empty():
		return problems
	var fields: Array = [
		["every", "number", true, 1, 256],
		["spacing", "number", true, 0, 32],
		["body.width", "number", true, 0.1, 1.0],
		["body.rise", "number", true, 0.1, 4.0],
		["body.sink", "number", true, 0.0, 2.0],
		["body.flue", "number", true, 0.0, 1.0],
	]
	for problem: String in check(chimneys, fields):
		problems.append("chimneys.%s" % problem)
	if not chimneys.get("categories") is Array:
		problems.append("chimneys.categories: not an array")
	var regions: Dictionary = Hd2dSceneDesc.section(chimneys, "regions")
	for key: Variant in regions:
		for problem: String in check(
			regions, [[str(key), "enum:hip|gable|pots|dome|lip|none", true, null, null]]
		):
			problems.append("chimneys.regions.%s" % problem)
	return problems


## city_props.json 的 tile_models：每键一张 regions 表，值是部件数组，或指向同表另一区的区名；部件尺寸单位米。
static func _check_tile_models(models: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	var part_fields: Array = [
		["material", "string", true, null, null],
		["color", "color", false, null, null],
		["shape", "enum:box|sphere", false, null, null],
		["w", "number", true, 0.005, 8.0],
		["d", "number", false, 0.005, 8.0],
		["h", "number", false, 0.005, 8.0],
		["bottom", "number", true, 0.0, 8.0],
		["x", "number", false, -2.0, 2.0],
		["z", "number", false, -2.0, 2.0],
	]
	for key: Variant in models:
		if str(key) == "note":
			continue
		var regions: Dictionary = Hd2dSceneDesc.section(
			Hd2dSceneDesc.section(models, str(key)), "regions"
		)
		if regions.is_empty():
			problems.append("tile_models.%s.regions: missing" % key)
		for name: Variant in regions:
			var value: Variant = regions[name]
			var where: String = "tile_models.%s.regions.%s" % [key, name]
			if value is String:
				if not regions.get(value) is Array:
					problems.append("%s: unknown region %s" % [where, value])
				continue
			if not value is Array:
				problems.append("%s: not an array" % where)
				continue
			var parts: Array = value
			for index: int in parts.size():
				var part: Variant = parts[index]
				if not part is Dictionary:
					problems.append("%s[%d]: not an object" % [where, index])
					continue
				var entry: Dictionary = part
				for problem: String in check(entry, part_fields):
					problems.append("%s[%d].%s" % [where, index, problem])
	return problems


static func check(source: Dictionary, rules: Array) -> Array[String]:
	var problems: Array[String] = []
	for rule: Array in rules:
		var path: String = rule[0]
		var kind: String = rule[1]
		var required: bool = rule[2]
		var found: Array = _lookup(source, path)
		if found.is_empty():
			if required:
				problems.append("%s: missing" % path)
			continue
		var value: Variant = found[0]
		var reason: String = _type_problem(value, kind)
		if reason.is_empty() and kind == "number" and rule[3] != null:
			var number: float = value
			var low: float = rule[3]
			var high: float = rule[4]
			if number < low or number > high:
				reason = "out of range %s..%s" % [low, high]
		if not reason.is_empty():
			problems.append("%s: %s" % [path, reason])
	return problems


## 按点分路径取值；路径不存在时返回空数组，存在时返回 [值]（值本身可以是 null）。
static func _lookup(source: Dictionary, path: String) -> Array:
	var current: Variant = source
	for part: String in path.split("."):
		if not current is Dictionary:
			return []
		var table: Dictionary = current
		if not table.has(part):
			return []
		current = table[part]
	return [current]


static func _type_problem(value: Variant, kind: String) -> String:
	if kind == "number":
		return "" if value is float or value is int else "not a number"
	if kind == "bool":
		return "" if value is bool else "not a bool"
	if kind == "string":
		return "" if value is String else "not a string"
	if kind == "color":
		if not value is String:
			return "not a color string"
		var html: String = value
		return "" if Color.html_is_valid(html) else "invalid color"
	if kind.begins_with("enum:"):
		var allowed: PackedStringArray = kind.trim_prefix("enum:").split("|")
		if not value is String:
			return "not one of %s" % allowed
		var choice: String = value
		return "" if allowed.has(choice) else "not one of %s" % allowed
	return "unknown rule type"
