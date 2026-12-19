# hd2d.md §2、§7、§11.2：HD-2D 场景根。WorldEnvironment、CameraAttributes、方向光、镜头，
# 以及画质档位（3D 缩放、阴影、移轴、辉光、雾）。场景几何挂在 world 下。
class_name Hd2dStage
extends Node3D

## 两张 LUT 混合的档数（昼夜连续渐变用，见 _lut_mixed）
const LUT_BLEND_STEPS: int = 16
const TIER_LOW: int = 0
const TIER_MEDIUM: int = 1
const TIER_HIGH: int = 2
const TIER_NAMES: Dictionary = {"low": TIER_LOW, "medium": TIER_MEDIUM, "high": TIER_HIGH}
## §7 档位实际参数：低/中/高。
const SCALE_3D: Array[float] = [0.6, 0.8, 1.0]
const SHADOWS: Array[bool] = [false, true, true]
## 方向光阴影图集边长（像素）：引擎默认 4096²，高档整机显存超出内容预算的桌面 256 MiB，开阴影的档都用 2048²。
const SHADOW_ATLAS: Array[int] = [1024, 2048, 2048]
const POST: Array[bool] = [false, false, true]
## 移轴着色器能接收的人物免模糊矩形数（hd2d_tilt_shift.gdshader 的 MAX_SHARP）。
const MAX_SHARP: int = 16
## 按距离放宽后的焦带上限（画面高度为 1）。
const TILT_BAND_MAX: float = 0.3
const FOG: Array[bool] = [false, true, true]
## 3D 多重采样：只有高档开 2×，中、低档关（靠移轴与后期遮锯齿）。1080p 下 2× MSAA 约占 100 MiB 显存
## （hd2d.md 第 7 节的分档显存预算，主导 2026-10-21 定）。只在换档时改，离开舞台不还原（classic 只画 2D）。
const MSAA: Array[Viewport.MSAA] = [
	Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X
]
const TILT_SHIFT: Shader = preload("res://game/views/hd2d/common/hd2d_tilt_shift.gdshader")
## 组合根按偏好 quality_tier 与 PlatformServices.device_tier() 设定；新舞台按此档位搭建。
static var preferred_tier: int = TIER_HIGH
var environment: Environment
var attributes: CameraAttributesPractical
var sun: DirectionalLight3D
var rig: Hd2dCameraRig
var world: Node3D
var tier: int = TIER_HIGH
var light: Hd2dLightPreset = Hd2dLightPreset.new()
var desc: Dictionary = {}
var tilt_layer: CanvasLayer
var tilt: ColorRect
## 光照 LUT 的来源（hd2d-city.md 第 4.7 节）；为空或素材未到时不做调色。
var art: ArtResolver
## configure 定下的镜头基准距离（米）；不受预热概览或区域缩放等临时改动污染。
var base_distance: float = 0.0
var _holder: WorldEnvironment
## LUT 稳定 ID → 转好的 3D 贴图（解析不到为 null）；混合档位的 ID 为“甲|乙|档”。
var _luts: Dictionary = {}
var _strips: Dictionary[StringName, Image] = {}
var _pending_pairs: Dictionary[String, BlendJob] = {}
var _accept_jobs: bool = false
## “甲|乙” → 两张 LUT 之间各档的展开图（_lut_mixed 用）
var _lut_blends: Dictionary = {}
## configure 定下的整体对比与雾浓（apply_local 在它们之上按比例调）。
var _base_contrast: float = 1.0
var _base_fog: float = 0.006
## 移轴的场景描述原值（强度、焦带、基准距离）；set_distance 按新距离重算。
var _tilt_desc: Vector3 = Vector3(2.0, 0.16, 0.0)
## 移轴强度另乘的系数（城市王宫区拉远时收一档，Hd2dCityCameraZoom）；缺省 1。
var _tilt_scale: float = 1.0


func _init() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.glow_intensity = 0.55
	environment.fog_density = 0.006
	_holder = WorldEnvironment.new()
	_holder.name = "Environment"
	_holder.environment = environment
	attributes = CameraAttributesPractical.new()
	_holder.camera_attributes = attributes
	add_child(_holder)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	add_child(sun)
	world = Node3D.new()
	world.name = "World"
	add_child(world)
	rig = Hd2dCameraRig.new()
	rig.name = "CameraRig"
	add_child(rig)
	# 移轴（§2 移动端景深替代，桌面高档同用）：屏幕纹理着色器，层号低于全部界面层。
	tilt_layer = CanvasLayer.new()
	tilt_layer.name = "TiltShift"
	tilt_layer.layer = -10
	add_child(tilt_layer)
	tilt = ColorRect.new()
	tilt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tilt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = TILT_SHIFT
	tilt.material = material
	tilt_layer.add_child(tilt)
	apply_light(light)
	set_tier(preferred_tier)


func _enter_tree() -> void:
	_accept_jobs = true


func _ready() -> void:
	LoadingPulse.beat()
	rig.make_current()
	_apply_scale()
	get_viewport().size_changed.connect(_apply_dof)
	get_viewport().size_changed.connect(_apply_scale)


func _exit_tree() -> void:
	_accept_jobs = false
	_drain_pending_pairs()
	# 3D 缩放属于视口；离开时还原，不影响下一阶段（classic 只画 2D）。多重采样不还原：classic 不画 3D，
	# 而每改一次 msaa_3d 下一帧要重建渲染缓冲、重编管线（实测约 0.4 秒），同档舞台之间切换时保持不变。
	var viewport: Viewport = get_viewport()
	if viewport != null:
		viewport.scaling_3d_scale = 1.0
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_accept_jobs = false
		_drain_pending_pairs()


## 场景描述：camera、post、fog 三段（hd2d.md §2「后处理参数放在场景描述中」）。
func configure(scene_desc: Dictionary) -> void:
	LoadingPulse.beat()
	desc = scene_desc
	rig.configure(_section("camera"))
	base_distance = rig.distance
	var post: Dictionary = _section("post")
	environment.glow_intensity = Hd2dSceneDesc.number(post, "glow_intensity", 0.55)
	environment.glow_bloom = Hd2dSceneDesc.number(post, "glow_bloom", 0.0)
	if Hd2dSceneDesc.text(post, "glow_blend", "") == "screen":
		environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	if post.has("glow_threshold"):
		environment.glow_hdr_threshold = Hd2dSceneDesc.number(post, "glow_threshold", 1.0)
	environment.adjustment_contrast = Hd2dSceneDesc.number(post, "contrast", 1.0)
	_base_contrast = environment.adjustment_contrast
	environment.ssao_radius = Hd2dSceneDesc.number(post, "ssao_radius", 1.0)
	environment.ssao_intensity = Hd2dSceneDesc.number(post, "ssao_intensity", 2.0)
	_tilt_desc = Vector3(
		Hd2dSceneDesc.number(post, "tilt_strength", 2.0),
		Hd2dSceneDesc.number(post, "focus_band", 0.16),
		Hd2dSceneDesc.number(post, "tilt_reference_distance", 0.0)
	)
	_apply_tilt()
	# 阳光阴影参数（城市人物投影 E2 用）；缺段时保持引擎默认。
	var shadow: Dictionary = _section("shadow")
	sun.shadow_bias = Hd2dSceneDesc.number(shadow, "bias", sun.shadow_bias)
	sun.shadow_normal_bias = Hd2dSceneDesc.number(shadow, "normal_bias", sun.shadow_normal_bias)
	sun.shadow_blur = Hd2dSceneDesc.number(shadow, "blur", sun.shadow_blur)
	var fog: Dictionary = _section("fog")
	environment.fog_density = Hd2dSceneDesc.number(fog, "density", 0.006)
	_base_fog = environment.fog_density
	environment.fog_sky_affect = Hd2dSceneDesc.number(fog, "sky_affect", 0.0)
	set_tier(tier)


## 移轴按镜头距离缩放（城市镜头 D 档，hd2d.md §5）：给了基准距离时，强度乘 基准 ÷ 距离（模糊相对物体大小不变），
## 焦带乘 距离 ÷ 基准（拉远后多看到的建筑留在焦带里），焦带上限 TILT_BAND_MAX。configure 与 set_distance 时算。
func _apply_tilt() -> void:
	var strength: float = _tilt_desc.x * _tilt_scale
	var band: float = _tilt_desc.y
	var reference: float = _tilt_desc.z
	if reference > 0.0:
		strength *= reference / rig.distance
		band = minf(TILT_BAND_MAX, band * rig.distance / reference)
	(tilt.material as ShaderMaterial).set_shader_parameter("strength", strength)
	(tilt.material as ShaderMaterial).set_shader_parameter("focus_band", band)


## 改镜头距离（城市王宫区拉远 Hd2dCityCameraZoom）：移轴、景深随距离重算；rescale 为真时再按新距离重算
## 3D 渲染缩放（#556 人物贴图密度下限）——缩放一变就重建渲染缓冲，过渡中途不算，只在到位时算一次。
## tilt_scale：移轴强度另乘的系数（拉远时画面上沿的城头与旗不糊，主导 r7）。
func set_distance(value: float, rescale: bool, tilt_scale: float = 1.0) -> void:
	rig.distance = maxf(1.0, value)
	_tilt_scale = tilt_scale
	rig.focus_on(rig.focus)
	_apply_tilt()
	_apply_dof()
	if rescale:
		_apply_scale()


## 偏好 quality_tier（low/medium/high）优先，未设置时用平台 device_tier()。
static func tier_from(preference: Variant, device_tier: int) -> int:
	if preference is String and TIER_NAMES.has(preference):
		return TIER_NAMES[preference]
	return clampi(device_tier, TIER_LOW, TIER_HIGH)


func set_tier(value: int) -> void:
	tier = clampi(value, TIER_LOW, TIER_HIGH)
	sun.shadow_enabled = SHADOWS[tier] and light.shadows
	RenderingServer.directional_shadow_atlas_set_size(SHADOW_ATLAS[tier], true)
	var mobile: bool = RenderingServer.get_current_rendering_method() == "mobile"
	var post_enabled: bool = POST[tier] and Hd2dSceneDesc.flag(_section("post"), "enabled", true)
	environment.glow_enabled = post_enabled and not mobile
	# SSAO 只在后期开启的档位（高档）且场景描述要求时打开；Mobile 渲染器不支持。
	environment.ssao_enabled = (
		post_enabled and not mobile and Hd2dSceneDesc.flag(_section("post"), "ssao", false)
	)
	(tilt.material as ShaderMaterial).set_shader_parameter("cheap_glow", post_enabled and mobile)
	tilt.visible = post_enabled and Hd2dSceneDesc.flag(_section("post"), "tilt_shift", true)
	environment.fog_enabled = FOG[tier] and Hd2dSceneDesc.flag(_section("fog"), "enabled", true)
	_apply_dof()
	_apply_scale()


## 原生景深：后期开启的档位且场景描述 post.native_dof 打开时开；post.native_dof_max_height 大于 0 时，
## 视口高度超过它就关（海上：用户 2026-10-24 定 1440p 及以上关景深保 60 帧，1080p 保留）。窗口改尺寸时重算。
func _apply_dof() -> void:
	var post: Dictionary = _section("post")
	var native_dof: bool = (
		POST[tier]
		and Hd2dSceneDesc.flag(post, "enabled", true)
		and Hd2dSceneDesc.flag(post, "native_dof", false)
	)
	var limit: float = Hd2dSceneDesc.number(post, "native_dof_max_height", 0.0)
	if native_dof and limit > 0.0 and is_inside_tree():
		native_dof = get_viewport().get_visible_rect().size.y <= limit
	attributes.dof_blur_far_enabled = native_dof
	attributes.dof_blur_near_enabled = native_dof
	attributes.dof_blur_far_distance = rig.distance + 12.0
	attributes.dof_blur_near_distance = maxf(1.0, rig.distance - 12.0)


func apply_light(preset: Hd2dLightPreset) -> void:
	# RC-443：逐帧日志分段 stage_apply_light（日志关着时不记）
	var started: int = FrameLog.begin()
	_apply_light_body(preset)
	FrameLog.lap(&"stage_apply_light", started)


func _apply_light_body(preset: Hd2dLightPreset) -> void:
	light = preset
	sun.light_color = preset.sun_color
	sun.light_energy = preset.sun_energy
	sun.shadow_enabled = SHADOWS[tier] and preset.shadows
	environment.tonemap_exposure = preset.exposure
	sun.rotation_degrees = Vector3(preset.sun_pitch_degrees, preset.sun_yaw_degrees, 0)
	environment.ambient_light_color = preset.ambient_color
	environment.ambient_light_energy = preset.ambient_energy
	environment.background_color = preset.background_color
	environment.fog_light_color = preset.fog_color
	if not _section("post").has("glow_threshold"):
		environment.glow_hdr_threshold = preset.glow_threshold
	if art != null:
		set_lut(_lut_mixed(preset) if preset.lut_to != &"" else _lut_of(preset.lut_id()))


## 每个任务只处理两张独立像素副本。主线程在首次使用该组合或舞台退出时回收。
class BlendJob:
	var task: int
	var strips: Array[Image] = []

	func run(a: Image, b: Image) -> void:
		strips = Hd2dStage.lut_blend_strips(a, b, LUT_BLEND_STEPS)


func _strip(id: StringName) -> Image:
	if not _strips.has(id):
		var tex := art.resolve_keeping_pixels(id) as Texture2D
		var pixels := WorkerSyncGuard.kept_pixels(tex)
		if pixels == null:
			tex = art.resolve(id, &"hd2d") as Texture2D
			pixels = tex.get_image() if tex != null else null
		_strips[id] = pixels.duplicate() as Image if pixels != null else null
	return _strips[id]


func prepare_pair(a: StringName, b: StringName) -> void:
	var pair: String = "%s|%s" % [a, b]
	if (
		not _accept_jobs
		or not is_inside_tree()
		or art == null
		or _lut_blends.has(pair)
		or _pending_pairs.has(pair)
	):
		return
	var left := _strip(a)
	var right := _strip(b)
	if left == null or right == null:
		return
	var job := BlendJob.new()
	_pending_pairs[pair] = job
	job.task = WorkerThreadPool.add_task(job.run.bind(left.duplicate(), right.duplicate()))


func _drain_pending_pairs() -> void:
	for pair: String in _pending_pairs.keys():
		_collect_pair(pair)


func _collect_pair(pair: String) -> void:
	if _pending_pairs.has(pair):
		var job: BlendJob = _pending_pairs[pair]
		WorkerThreadPool.wait_for_task_completion(job.task)
		_lut_blends[pair] = job.strips
		_pending_pairs.erase(pair)


func _lut_of(id: StringName) -> Texture3D:
	if not _luts.has(id):
		_luts[id] = _volume(lut_image_slices(_strip(id)))
	return _luts[id]


## 混合预设的 LUT：两张展开图之间取 LUT_BLEND_STEPS 档里最近的一档（第 k 档比重 (k + 0.5) / 档数），
## 两端直接用原图；每对 LUT 第一次用到时一次算出全部档位并缓存。
func _lut_mixed(preset: Hd2dLightPreset) -> Texture3D:
	var weight: float = preset.lut_weight
	var half: float = 0.5 / LUT_BLEND_STEPS
	if preset.lut_from == preset.lut_to or weight <= half:
		return _lut_of(preset.lut_from)
	if weight >= 1.0 - half:
		return _lut_of(preset.lut_to)
	var step: int = clampi(floori(weight * LUT_BLEND_STEPS), 0, LUT_BLEND_STEPS - 1)
	var id: StringName = StringName("%s|%s|%d" % [preset.lut_from, preset.lut_to, step])
	if _luts.has(id):
		return _luts[id]
	var pair: String = "%s|%s" % [preset.lut_from, preset.lut_to]
	_collect_pair(pair)
	if not _lut_blends.has(pair):
		var from: Image = _strip(preset.lut_from)
		var to: Image = _strip(preset.lut_to)
		var strips: Array[Image] = []
		if from != null and to != null:
			strips = lut_blend_strips(from, to, LUT_BLEND_STEPS)
		_lut_blends[pair] = strips
	var blended: Array[Image] = _lut_blends[pair]
	if blended.is_empty():
		return _lut_of(preset.lut_main())
	# 混合结果就在 CPU 上，直接切片。避免创建临时显存贴图再同步读回。
	_luts[id] = _volume(lut_image_slices(blended[step]))
	return _luts[id]


## 两张同尺寸展开图之间的 steps 档混合（第 k 档比重 (k + 0.5) / steps）：把两张图各压成一行叠成两行，
## 用引擎的双线性缩放把高度放大到 steps × 2，中间那 steps 行就是均匀分布的混合结果（逐像素插值都在引擎里做）。
static func lut_blend_strips(from: Image, to: Image, steps: int) -> Array[Image]:
	var result: Array[Image] = []
	var a: Image = from.duplicate() as Image
	var b: Image = to.duplicate() as Image
	a.convert(Image.FORMAT_RGB8)
	b.convert(Image.FORMAT_RGB8)
	if a.get_size() != b.get_size() or steps < 1:
		return result
	var width: int = a.get_width()
	var height: int = a.get_height()
	var data: PackedByteArray = a.get_data()
	data.append_array(b.get_data())
	var rows: Image = Image.create_from_data(width * height, 2, false, Image.FORMAT_RGB8, data)
	rows.resize(width * height, steps * 2, Image.INTERPOLATE_BILINEAR)
	var all: PackedByteArray = rows.get_data()
	var row: int = width * height * 3
	for step: int in steps:
		var line: int = step + steps / 2
		var bytes: PackedByteArray = all.slice(line * row, (line + 1) * row)
		result.append(Image.create_from_data(width, height, false, Image.FORMAT_RGB8, bytes))
	return result


## 本地光照修正（Hd2dLightPreset.local_tweak）里舞台这一份：contrast、saturation 乘到场景描述的整体对比、饱和上，
## fog_scale 乘雾浓；空表还原。和 LUT 同在色彩校正里，LUT 照常套。
func apply_local(tweak: Dictionary) -> void:
	environment.adjustment_contrast = _base_contrast * Hd2dSceneDesc.number(tweak, "contrast", 1.0)
	environment.adjustment_saturation = Hd2dSceneDesc.number(tweak, "saturation", 1.0)
	environment.fog_density = _base_fog * Hd2dSceneDesc.number(tweak, "fog_scale", 1.0)
	set_lut(environment.adjustment_color_correction as Texture3D)


## 调色查找表：环境的色彩校正（色调映射之后）；null 时关闭。
func set_lut(lut: Texture3D) -> void:
	environment.adjustment_enabled = (
		lut != null
		or not is_equal_approx(environment.adjustment_contrast, 1.0)
		or not is_equal_approx(environment.adjustment_saturation, 1.0)
	)
	environment.adjustment_color_correction = lut


## 1024×32 展开的 32³ LUT（x = 蓝片号 × 32 + 红，y = 绿）转成 3D 贴图：第 b 层是第 b 片。
## 尺寸不符时为 null。
static func lut_texture(strip: Texture2D) -> Texture3D:
	return _volume(lut_slices(strip))


static func _volume(slices: Array[Image]) -> Texture3D:
	if slices.is_empty():
		return null
	var side: int = slices.size()
	var texture: ImageTexture3D = ImageTexture3D.new()
	if texture.create(Image.FORMAT_RGB8, side, side, side, false, slices) != OK:
		return null
	return texture


## 展开图切成按蓝色分层的切片（每片 x = 红、y = 绿）；不是 N²×N 时为空表。
static func lut_slices(strip: Texture2D) -> Array[Image]:
	return lut_image_slices(strip.get_image() if strip != null else null)


static func lut_image_slices(image: Image) -> Array[Image]:
	var slices: Array[Image] = []
	if image == null:
		return slices
	var side: int = image.get_height()
	if side < 2 or image.get_width() != side * side:
		return slices
	image.convert(Image.FORMAT_RGB8)
	for blue: int in side:
		slices.append(image.get_region(Rect2i(blue * side, 0, side, side)))
	return slices


## 镜头对准逻辑焦点（世界坐标）；深度雾与景深随焦点距离。
func focus_on(point: Vector3) -> void:
	rig.focus_on(point)


func camera() -> Camera3D:
	return rig.camera


## 移轴焦带的屏幕行（0 顶、1 底；hd2d-character-walk.md E6 由城市视图按主角所在行给），限在 0.2–0.8。
func set_tilt_focus(row: float) -> void:
	(tilt.material as ShaderMaterial).set_shader_parameter("focus_center", clampf(row, 0.2, 0.8))


## 人物免模糊（post.sprite_sharp）：每个人物贴图整张画布在屏幕上的矩形（UV，0–1）与当前帧贴图，按下标一一对应；
## 视图每帧给，最多 MAX_SHARP 个。移轴着色器按贴图 alpha 只让人物本身不模糊。
func set_sharp_sprites(rects: Array[Rect2], textures: Array[Texture2D]) -> void:
	var packed: PackedVector4Array = PackedVector4Array()
	var bound: Array[Texture2D] = []
	for index: int in mini(mini(rects.size(), textures.size()), MAX_SHARP):
		var rect: Rect2 = rects[index]
		packed.append(Vector4(rect.position.x, rect.position.y, rect.end.x, rect.end.y))
		bound.append(textures[index])
	var material: ShaderMaterial = tilt.material as ShaderMaterial
	material.set_shader_parameter("sharp_count", packed.size())
	if not packed.is_empty():
		material.set_shader_parameter("sharp_rects", packed)
		material.set_shader_parameter("sharp_textures", bound)


## 场景描述是否要求人物不受移轴模糊（post.sprite_sharp；用户 2026-10-25 选定，缺省开）。
func sprite_sharp() -> bool:
	return Hd2dSceneDesc.flag(_section("post"), "sprite_sharp", true)


func tilt_focus() -> float:
	var row: float = (tilt.material as ShaderMaterial).get_shader_parameter("focus_center")
	return row


## 本档开多重采样时，场景描述 post.antialias 为 fxaa 的舞台改用屏幕空间 FXAA（海上：1080p 省约 2–3 ms、
## 约 66 MiB 显存，1440p 约 117 MiB；docs/release/perf.md）。没写或为 msaa 时照旧。
func _apply_scale() -> void:
	if is_inside_tree():
		var msaa: Viewport.MSAA = MSAA[tier]
		var screen: Viewport.ScreenSpaceAA = Viewport.SCREEN_SPACE_AA_DISABLED
		if (
			msaa != Viewport.MSAA_DISABLED
			and Hd2dSceneDesc.text(_section("post"), "antialias", "msaa") == "fxaa"
		):
			msaa = Viewport.MSAA_DISABLED
			screen = Viewport.SCREEN_SPACE_AA_FXAA
		get_viewport().scaling_3d_scale = render_scale()
		get_viewport().msaa_3d = msaa
		get_viewport().screen_space_aa = screen


## 本档的 3D 缩放（#556）：场景描述 camera.sprite_pixels_per_meter 给出人物贴图密度时，保证镜头焦点处每个贴图像素
## 至少占 1 个 3D 渲染像素，否则最近邻采样会丢掉描边像素、轮廓闪动；低档缩放按窗口高度抬到刚好够，不超过 1。
func render_scale() -> float:
	var density: float = Hd2dSceneDesc.number(_section("camera"), "sprite_pixels_per_meter", 0.0)
	var height: float = get_viewport().get_visible_rect().size.y if is_inside_tree() else 0.0
	return floor_scale(SCALE_3D[tier], height, rig.distance, rig.camera.fov, density)


## 3D 渲染高度下限 2 × 距离 × tan(竖向视野 / 2) × 贴图每米像素（每个贴图像素占 1 个渲染像素）对应的缩放，
## 与档位缩放 base 取大，不超过 1；窗口高度或密度不明时用 base。
static func floor_scale(
	base: float, height: float, distance: float, fov_degrees: float, density: float
) -> float:
	if density <= 0.0 or height <= 0.0:
		return base
	var needed: float = 2.0 * distance * tan(deg_to_rad(fov_degrees) * 0.5) * density
	return clampf(needed / height, base, 1.0)


func _section(key: String) -> Dictionary:
	return Hd2dSceneDesc.section(desc, key)
