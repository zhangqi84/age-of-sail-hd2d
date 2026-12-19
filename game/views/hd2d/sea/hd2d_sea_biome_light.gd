# HD2D-28：海上光照按船所在处的地貌插值（迁自航行 demo 的 _env_apply）。全世界地貌权重场（sea.json biome_light.textures，
# 每张 RGBA 依次是 keys 各档案的权重，半分辨率、东西向首尾相接）在船位双线性取权重，按权重混合各档案对光照预设的修正。
# 只算目标值，不碰节点（write_dof 除外，按算好的移轴强度写舞台景深）；视图负责平滑与写到舞台。权重图缺失（测试环境、素材未入库）时 is_ready() 为假，视图不做修正。
class_name Hd2dSeaBiomeLight
extends RefCounted

var keys: Array[String] = []
var profiles: Dictionary = {}
var world_cells: Vector2 = Vector2(2160, 1080)
var _images: Array[Image] = []


func configure(section: Dictionary, resolver: ArtResolver) -> void:
	LoadingPulse.beat()
	keys.clear()
	_images.clear()
	profiles = Hd2dSceneDesc.section(section, "profiles")
	var raw_keys: Variant = section.get("keys", [])
	for key: Variant in raw_keys if raw_keys is Array else []:
		keys.append(str(key))
	var size: Variant = section.get("world_cells", [])
	var cells: Array = size if size is Array else []
	if cells.size() == 2 and (cells[0] is int or cells[0] is float):
		var width: float = cells[0]
		var height: float = cells[1]
		world_cells = Vector2(width, height)
	if resolver == null:
		return
	var ids: Variant = section.get("textures", [])
	for id: Variant in ids if ids is Array else []:
		var texture: Texture2D = resolver.resolve(StringName(str(id)), &"hd2d") as Texture2D
		if texture == null:
			_images.clear()
			return
		_images.append(texture.get_image())


func is_ready() -> bool:
	return not _images.is_empty() and _images.size() * 4 >= keys.size()


## 世界格坐标（船中心，x 可超出一圈）处各档案的权重，和为 1；未就绪时为空。
func weights_at(center: Vector2) -> PackedFloat32Array:
	# RC-443：逐帧日志分段 sea_biome（日志关着时不记）
	var started: int = FrameLog.begin()
	var result: PackedFloat32Array = _weights_at_body(center)
	FrameLog.lap(&"sea_biome", started)
	return result


func _weights_at_body(center: Vector2) -> PackedFloat32Array:
	var result: PackedFloat32Array = PackedFloat32Array()
	if not is_ready():
		return result
	result.resize(keys.size())
	var width: int = _images[0].get_width()
	var height: int = _images[0].get_height()
	var per_pixel: Vector2 = world_cells / Vector2(width, height)
	var fx: float = fposmod(center.x, world_cells.x) / per_pixel.x - 0.5
	var fy: float = clampf(center.y / per_pixel.y - 0.5, 0.0, height - 1.001)
	var ix: int = floori(fx)
	var iy: int = floori(fy)
	var tx: float = fx - ix
	var ty: float = fy - iy
	var corners: Array[Vector3] = [
		Vector3(0, 0, (1 - tx) * (1 - ty)),
		Vector3(1, 0, tx * (1 - ty)),
		Vector3(0, 1, (1 - tx) * ty),
		Vector3(1, 1, tx * ty),
	]
	for corner: Vector3 in corners:
		var px: int = posmod(ix + int(corner.x), width)
		var py: int = mini(iy + int(corner.y), height - 1)
		for image_index: int in _images.size():
			var pixel: Color = _images[image_index].get_pixel(px, py)
			var channels: Array[float] = [pixel.r, pixel.g, pixel.b, pixel.a]
			for channel: int in 4:
				var key_index: int = image_index * 4 + channel
				if key_index < keys.size():
					result[key_index] += channels[channel] * corner.z
	var total: float = 0.0
	for value: float in result:
		total += value
	for index: int in result.size():
		result[index] /= maxf(total, 1e-6)
	return result


## 世界格坐标处权重最大的档案名（村落标记按它选地基染色）；未就绪时为空串。
func dominant_at(center: Vector2) -> String:
	var weights: PackedFloat32Array = weights_at(center)
	var best: int = -1
	for index: int in weights.size():
		if best < 0 or weights[index] > weights[best]:
			best = index
	return keys[best] if best >= 0 and best < keys.size() else ""


## 光照目标：在预设上按权重修正。weather 为 clear / storm / calm / fog；权重为空时就是预设本身。
func target(
	preset: Hd2dLightPreset,
	weights: PackedFloat32Array,
	weather: StringName,
	cycle: Hd2dSeaDaylight
) -> Dictionary:
	# 地区暖光只在日间占主导。晨昏保留低角度光色，夜间和恶劣天气回到各自预设。
	# 不用 preset.key 切换高光，避免跨过两段中点时整片海突然闪亮。
	var night: float = cycle.night_amount()
	var day: float = cycle.amount(&"day")
	var sun: Color = _color(weights, "sun_color", preset.sun_color)
	var ambient: Color = _color(weights, "amb_color", preset.ambient_color)
	var glare: Color = _color(weights, "glare_color", Color(1.0, 0.85, 0.6))
	var result: Dictionary = {
		"sun_color": preset.sun_color.lerp(sun, day),
		"ambient_color": preset.ambient_color.lerp(ambient, day),
		"background_color": _color(weights, "sky_color", preset.background_color),
		"sun_energy": preset.sun_energy * lerpf(1.0, _number(weights, "sun_energy", 1.0), day),
		"exposure": preset.exposure * _number(weights, "env_exposure", 1.0),
		"saturation": lerpf(_number(weights, "env_saturation", 1.0), 0.96, night),
		"tilt": _number(weights, "tilt", 1.0),
		"glare": _number(weights, "glare", 0.0) * (1.0 - night - cycle.weather_weight),
		"glare_color": glare.lerp(Color("85a8e3"), night),
		"spark_gain": lerpf(0.46, 0.28, night),
		"fog": 1.0 if weather in [&"fog", &"storm"] else _number(weights, "fog", 1.0),
	}
	return result


## 两个目标之间插值（k 为 0–1）。
static func blend(from: Dictionary, to: Dictionary, k: float) -> Dictionary:
	if from.is_empty():
		return to.duplicate()
	var result: Dictionary = {}
	for key: Variant in to:
		var a: Variant = from.get(key, to[key])
		var b: Variant = to[key]
		if a is Color and b is Color:
			var start: Color = a
			var end: Color = b
			result[key] = start.lerp(end, k)
		elif (a is float or a is int) and (b is float or b is int):
			var start_value: float = a
			var end_value: float = b
			result[key] = lerpf(start_value, end_value, k)
		else:
			result[key] = b
	return result


func _profile(index: int) -> Dictionary:
	return Hd2dSceneDesc.section(profiles, keys[index]) if index < keys.size() else {}


## 按权重混合各档案的颜色；档案缺项时用 fallback 参与混合。
func _color(weights: PackedFloat32Array, field: String, fallback: Color) -> Color:
	var mixed: Color = Color(0, 0, 0, 0)
	for index: int in weights.size():
		if weights[index] < 0.0005:
			continue
		mixed += Hd2dSceneDesc.color(_profile(index), field, fallback) * weights[index]
	return Color(mixed.r, mixed.g, mixed.b) if not weights.is_empty() else fallback


## 按权重混合各档案的数值；档案缺项时用 fallback 参与混合。
func _number(weights: PackedFloat32Array, field: String, fallback: float) -> float:
	if weights.is_empty():
		return fallback
	var mixed: float = 0.0
	for index: int in weights.size():
		mixed += weights[index] * Hd2dSceneDesc.number(_profile(index), field, fallback)
	return mixed


## 原生景深（高档，迁自 Hd2dSeaView）：焦点在船，远近焦距按画面宽的比例并按俯角折算，地貌 tilt 越大景深越浅（demo 的移轴写法）。
static func write_dof(stage: Hd2dStage, dof: Dictionary, view_cells: float, tilt: float) -> void:
	# RC-443：逐帧日志分段 sea_light_write（日志关着时不记）
	var started: int = FrameLog.begin()
	_write_dof_body(stage, dof, view_cells, tilt)
	FrameLog.lap(&"sea_light_write", started)


static func _write_dof_body(
	stage: Hd2dStage, dof: Dictionary, view_cells: float, tilt: float
) -> void:
	var attributes: CameraAttributesPractical = stage.attributes
	if dof.is_empty() or not attributes.dof_blur_far_enabled:
		return
	var distance: float = stage.rig.distance
	var reference: float = deg_to_rad(Hd2dSceneDesc.number(dof, "reference_pitch", 30.0))
	var dk: float = cos(deg_to_rad(stage.rig.pitch_degrees)) / cos(reference)
	var span: float = view_cells * dk
	var safe_tilt: float = maxf(0.1, tilt)
	attributes.dof_blur_far_distance = (
		distance + span * Hd2dSceneDesc.number(dof, "far", 0.18) / safe_tilt
	)
	attributes.dof_blur_far_transition = span * Hd2dSceneDesc.number(dof, "far_transition", 0.35)
	attributes.dof_blur_near_distance = (
		distance - span * Hd2dSceneDesc.number(dof, "near", 0.2) / safe_tilt
	)
	var near: Array[float] = Hd2dSceneDesc.tiers(
		{"near": dof.get("near_transition", [0.15, 0.3, 0.3])}, "near", [0.15, 0.3, 0.3]
	)
	var ramp: float = clampf((tilt - 1.0) / 0.5, 0.0, 1.0)
	attributes.dof_blur_near_transition = span * lerpf(near[0], near[1], ramp)
	attributes.dof_blur_amount = Hd2dSceneDesc.number(dof, "amount", 0.11) * tilt
