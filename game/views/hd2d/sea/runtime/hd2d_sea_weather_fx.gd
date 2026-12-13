# HD-2D 海上视图的天气效果：暴风的雨（粒子）、整屏雨幕、闪电（整屏一亮与远处一道闪电），雾天的整屏雾层。
# 不改 Environment（雾密度、曝光、色调由视图或 Hd2dStage 管）：闪电时视图读 flash_amount() 自己提曝光，
# 或连 lightning 信号。镜头晃动由 camera_shake() 给偏移，视图加到镜头上；无障碍设置关掉时 set_shake_enabled(false)。
# 贴图由视图经美术解析传入（configure 的 textures：rain、lightning、fog_noise），本类不读任何美术路径。
class_name Hd2dSeaWeatherFx
extends Node3D

signal lightning(strength: float)

## 整屏层的层号：在移轴层（-10）之上、GameHud（10）之下，暴风雨不盖住界面。
const SCREEN_LAYER: int = 5
const FLASH_TIME: float = 0.45
## 整屏雨幕与雾层的画布着色器（原为内嵌字符串，迁入时拆成文件）。
const SHEET_SHADER: Shader = preload("hd2d_sea_rain_sheet.gdshader")
const FOG_SHADER: Shader = preload("hd2d_sea_fog_layer.gdshader")

var tier: int = Hd2dSeaQuality.HIGH
var kind: StringName = &"clear"
var night: bool = false
var _view_cells: float = 34.0
var _pitch_deg: float = 30.0
var _focus: Vector3 = Vector3.ZERO
var _shake_on: bool = true
var _rain: GPUParticles3D = null
var _layer: CanvasLayer = null
var _sheet: ColorRect = null
var _flash_rect: ColorRect = null
var _fog: TextureRect = null
var _bolt: Sprite3D = null
var _flash_t: float = 0.0
var _next_flash: float = 4.0
var _t: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## 雾层着色器参数（见 hd2d_sea_fog_layer.gdshader）：海战给 amount、drift、far_bias；
## 海上给旗舰周围的清晰区 clear_radius、clear_soft 与不透明度上限 max_alpha（RC-161），圆心由 place_fog_clear 每帧更新。
func set_fog_params(params: Dictionary) -> void:
	if _fog == null:
		return
	var material: ShaderMaterial = _fog.material
	for key: Variant in params:
		material.set_shader_parameter(StringName(str(key)), params[key])


## 雾层清晰区的圆心跟到旗舰（focus 点）在画面上的位置；雾层不显示或镜头在背后时不更新。
func place_fog_clear(camera: Camera3D) -> void:
	# RC-443：逐帧日志分段 sea_weather_fx（日志关着时不记）
	var started: int = FrameLog.begin()
	_place_fog_clear_body(camera)
	FrameLog.lap(&"sea_weather_fx", started)


func _place_fog_clear_body(camera: Camera3D) -> void:
	if _fog == null or not _fog.visible or camera == null or camera.is_position_behind(_focus):
		return
	var size: Vector2 = camera.get_viewport().get_visible_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var uv: Vector2 = camera.unproject_position(_focus) / size
	(_fog.material as ShaderMaterial).set_shader_parameter(&"clear_center", uv)


## textures：rain（雨滴贴图）、lightning（闪电，横排 3 帧）、fog_noise（雾噪声）；view_cells 为画面宽（格），pitch_deg 镜头俯角。
## rain_particles 为假时不建 3D 雨粒子，只用整屏雨幕、雾层与闪电：海战每场新建天气层，GPU 粒子的着色器随场次
## 累积不回收（#544），所以海战传假（主导 10-26）；海上只建一次，默认照旧。
func configure(
	textures: Dictionary, view_cells: float, pitch_deg: float, rain_particles: bool = true
) -> void:
	LoadingPulse.beat()
	_view_cells = view_cells
	_pitch_deg = pitch_deg
	_rng.seed = 1704
	if rain_particles:
		_build_rain(textures, view_cells)
	_build_screen(textures, pitch_deg)
	_apply()


## 海上镜头缩放时同步调整雨粒子发射盒与裁剪包围盒，避免拉远后边缘无雨。
func set_view_cells(view_cells: float) -> void:
	_view_cells = maxf(10.0, view_cells)
	if _rain == null:
		return
	var half: float = maxf(40.0, _view_cells * 0.85)
	_rain.visibility_aabb = AABB(Vector3(-half, -10, -half), Vector3(half * 2.0, 30, half * 2.0))
	var pm: ParticleProcessMaterial = _rain.process_material as ParticleProcessMaterial
	if pm != null:
		pm.emission_box_extents = Vector3(_view_cells * 0.7, 0.5, _view_cells * 0.6)


func _build_rain(textures: Dictionary, view_cells: float) -> void:
	# 雨：镜头上方一层粒子，随焦点移动
	_rain = GPUParticles3D.new()
	_rain.lifetime = 1.2
	_rain.preprocess = 2.0
	_rain.visibility_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 30, 80))
	var pm: ParticleProcessMaterial = ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(view_cells * 0.7, 0.5, view_cells * 0.6)
	pm.direction = Vector3(0.25, -1, 0)
	pm.spread = 3.0
	pm.initial_velocity_min = 14.0
	pm.initial_velocity_max = 17.0
	pm.gravity = Vector3.ZERO
	_rain.process_material = pm
	var q: QuadMesh = QuadMesh.new()
	q.size = Vector2(8, 32) / 64.0 * 0.9
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_texture = textures.get("rain", null)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	q.material = m
	_rain.draw_pass_1 = q
	add_child(_rain)


func _build_screen(textures: Dictionary, pitch_deg: float) -> void:
	# 闪电
	_bolt = Sprite3D.new()
	_bolt.texture = textures.get("lightning", null)
	_bolt.pixel_size = 2.4 / 64.0
	_bolt.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_bolt.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_bolt.shaded = false
	_bolt.double_sided = true
	_bolt.hframes = 3
	_bolt.modulate = Color(1.6, 1.6, 1.8)
	if _bolt.texture != null:
		_bolt.offset = Vector2(0, _bolt.texture.get_height() / 2.0)
	_bolt.rotation.x = -deg_to_rad(pitch_deg)
	add_child(_bolt)
	# 整屏层：雨幕、闪光、雾
	_layer = CanvasLayer.new()
	_layer.layer = SCREEN_LAYER
	_sheet = _screen_rect()
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = SHEET_SHADER
	_sheet.material = sm
	_layer.add_child(_sheet)
	_fog = TextureRect.new()
	_fog.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fog.texture = textures.get("fog_noise", null)
	_fog.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_fog.stretch_mode = TextureRect.STRETCH_SCALE
	var fm: ShaderMaterial = ShaderMaterial.new()
	fm.shader = FOG_SHADER
	_fog.material = fm
	_layer.add_child(_fog)
	_flash_rect = _screen_rect()
	_flash_rect.color = Color(0.85, 0.9, 1.0, 0.0)
	_layer.add_child(_flash_rect)
	add_child(_layer)


func _screen_rect() -> ColorRect:
	var r: ColorRect = ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func set_tier(t: int) -> void:
	tier = Hd2dSeaQuality.clamp_tier(t)
	_apply()


func set_weather(k: StringName, is_night: bool) -> void:
	kind = k
	night = is_night
	_apply()


func set_shake_enabled(on: bool) -> void:
	_shake_on = on


## 焦点（镜头看着的那一点，世界坐标）：雨跟着它，闪电落在它前方远处
func set_focus_point(p: Vector3) -> void:
	_focus = p
	if _rain != null:
		_rain.position = Vector3(p.x, 12.0, p.z)


## 闪电亮度 0–1（视图据此临时提高曝光）
func flash_amount() -> float:
	if _flash_t <= 0.0:
		return 0.0
	var a: float = clampf(_flash_t / FLASH_TIME, 0.0, 1.0)
	return a * a * (0.6 + 0.4 * sin(_flash_t * 60.0))


## 镜头晃动偏移（世界坐标，格）：暴风时轻微摇晃，闪电时一下
func camera_shake() -> Vector3:
	# RC-443：逐帧日志分段 sea_weather_fx（日志关着时不记）
	var started: int = FrameLog.begin()
	var result: Vector3 = _camera_shake_body()
	FrameLog.lap(&"sea_weather_fx", started)
	return result


func _camera_shake_body() -> Vector3:
	if not _shake_on or kind != &"storm":
		return Vector3.ZERO
	var s: Vector3 = (
		Vector3(sin(_t * 1.7) + 0.5 * sin(_t * 3.1), 0.0, cos(_t * 1.3) + 0.5 * sin(_t * 2.3))
		* 0.035
	)
	return s + Vector3(0.0, 0.0, flash_amount() * 0.05)


func _apply() -> void:
	if _layer == null:
		return
	var storm: bool = kind == &"storm"
	if _rain != null:
		_rain.amount = Hd2dSeaQuality.RAIN[tier]
		_rain.visible = storm
		_rain.emitting = storm
	_sheet.visible = storm
	_fog.visible = kind == &"fog"
	_layer.visible = storm or kind == &"fog"
	if not storm:
		_bolt.visible = false
		_flash_t = 0.0
		_flash_rect.color.a = 0.0


func _process(delta: float) -> void:
	# RC-443：逐帧日志分段 sea_weather_fx（日志关着时不记）
	var started: int = FrameLog.begin()
	_process_body(delta)
	FrameLog.lap(&"sea_weather_fx", started)


func _process_body(delta: float) -> void:
	_t += delta
	if kind != &"storm" or _layer == null:
		return
	# 闪电：每隔 4–11 秒一次，整屏一亮再暗，远处一道闪电
	_next_flash -= delta
	if _next_flash <= 0.0:
		_next_flash = _rng.randf_range(4.0, 11.0)
		_flash_t = FLASH_TIME
		_bolt.position = Vector3(
			_focus.x + _rng.randf_range(-12.0, 12.0), 0.0, _focus.z - _rng.randf_range(5.0, 10.0)
		)
		_bolt.frame = _rng.randi() % 3
		_bolt.visible = true
		lightning.emit(1.0)
	if _flash_t > 0.0:
		_flash_t -= delta
		_flash_rect.color.a = flash_amount() * 0.35
		if _flash_t <= 0.0:
			_bolt.visible = false
			_flash_rect.color.a = 0.0
