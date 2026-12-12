# docs/art/hd2d-battle-fx-particles.md：海战着火、冒烟、炮烟、炮口火光的粒子版。用户 2026-10-24 嫌原来的单张序列帧
# “太差劲了，一点都不自然”，改用粒子加离线模拟渲染的序列帧（Unity Labs，CC0，hd2d:fx:particle_*）；10-25 用户认可
# 美术第二轮试做（§4），参数按 §4.1 转成粒子：烟边升边顺风飘、边胀大边变淡变亮，火舌分 mix 打底与 add 叠加两层，
# 焰心与甲板火光、火星、火上黑烟，炮口火光沿炮管拉长并带光晕与火星，炮烟从炮口连续拖出后随风散开。
# 只做画面，不读规则状态、不碰规则随机流：粒子用固定种子，截图可复现。缺图时 available() 为假，播放器退回单张序列帧。
# 用 CPUParticles3D 而不用 GPUParticles3D（#544，10-25 带窗口 --verbose 对照）：GPU 粒子每建一个发射器，引擎就新建
# 一个粒子着色器且不回收，同一进程打 2 场海战漏 9 个、4 场漏 21 个，随场次累积；即使处理材质跨场次共用也照漏。
# CPU 粒子不建 GPU 粒子着色器，序列帧、颜色表、缩放曲线、阻尼、重力用法相同；每个发射器最多二十几个粒子，CPU 开销可忽略。
class_name BattleFxParticles
extends RefCounted

## 序列帧键 → 美术键（content/art/hd2d/fx/particles/manifest.json）。
const KEYS: Dictionary = {
	"smoke_roll": &"hd2d:fx:particle_smoke_roll",
	"flame": &"hd2d:fx:particle_flame",
	"flash_burst": &"hd2d:fx:particle_flash_burst",
	"ember": &"hd2d:fx:particle_ember",
	"glow": &"hd2d:fx:particle_glow",
}
## 序列帧清单（相对美术根目录）。换序列帧或调参数只改图与清单，不改代码：
## 序列帧项（KEYS）有 hframes、vframes 网格，quad_cells 公告板宽高（格），anim_speed 一个寿命内放几遍序列，
## lifetime 寿命（秒），blend 为 add 时叠加混合，mean_brightness 平均亮度（烟的调制色 = 目标亮度 ÷ 平均亮度）。
## 特效项（damage_smoke、fire_flame 等，见 DEFAULTS）写在同一个 assets 里，同名字段盖在代码取值上。
const MANIFEST: String = "hd2d/fx/particles/manifest.json"
## 清单缺项时的取值：序列帧项为当前贴图的取值，特效项为 §4.1 的参数（距离单位为格，时间单位为秒）。
## amount 为低（手机）、中、高三档的粒子数；base 指向另一特效项，只写不同的字段。
const DEFAULTS: Dictionary = {
	"smoke_roll":
	{
		"hframes": 8,
		"vframes": 8,
		"quad_cells": [0.82, 0.82],
		"anim_speed": 0.8,
		"lifetime": 3.2,
		"blend": "mix",
		"mean_brightness": 0.5
	},
	"flame":
	{"hframes": 16, "vframes": 4, "quad_cells": [0.425, 0.85], "lifetime": 1.0, "blend": "add"},
	"flash_burst":
	{"hframes": 3, "vframes": 2, "quad_cells": [1.1, 0.55], "lifetime": 0.32, "blend": "add"},
	"ember": {"quad_cells": [0.06, 0.06], "lifetime": 1.3, "blend": "add"},
	"glow": {"quad_cells": [0.64, 0.64], "blend": "add"},
	# 受损冒烟：均匀错开发射；上升与顺风飘的曲线为年龄的 rise_power、drift_power 次方，左右摆动振幅为年龄 × sway；
	# 大小按年龄的 size_power 次方变大；不透明度前 fade_in 淡入、之后 opacity × (1 − 年龄)^opacity_power；
	# 亮度按年龄的 brightness_power 次方变亮，乘色偏 tint；起始帧在前 anim_offset 里随机。
	"damage_smoke":
	{
		"texture": "smoke_roll",
		"amount": [6, 12, 18],
		"lifetime": 3.2,
		"jitter_cells": 0.03,
		"rise_cells": 1.1,
		"rise_power": 0.85,
		"drift_cells": 0.67,
		"drift_power": 1.3,
		"sway_cells": 0.05,
		"size_cells": [0.16, 0.82],
		"size_power": 0.7,
		"fade_in": 0.08,
		"opacity": 0.78,
		"opacity_power": 1.4,
		"brightness": [0.2, 0.66],
		"brightness_power": 0.8,
		"tint": [1.0, 0.97, 0.94],
		"anim_offset": 0.2
	},
	# 火上黑烟：同受损冒烟，发射点在火高的 above 处。
	"fire_smoke":
	{
		"base": "damage_smoke",
		"amount": [5, 9, 14],
		"lifetime": 2.8,
		"above": 0.3,
		"rise_cells": 1.0,
		"drift_cells": 0.54,
		"size_cells": [0.18, 0.66],
		"brightness": [0.16, 0.44],
		"opacity": 0.72
	},
	# 火舌：amount 簇横向均布在 width_cells 宽里；每簇高 height_cells 内随机，宽为高 × aspect，两侧两簇再乘 edge_scale；
	# 每簇按 fps 循环 frames 帧，相邻两簇起始帧错开 stagger 帧；lift 为火焰底部在帧里离底边的比例；
	# layers 每簇画几层（先 mix 勾轮廓、再 add 发亮），tint 为 [r, g, b, 不透明度]。
	"fire_flame":
	{
		"texture": "flame",
		"amount": [3, 5, 5],
		"width_cells": 0.36,
		"height_cells": [0.58, 0.89],
		"aspect": 0.45,
		"edge_scale": 0.7,
		"fps": 30.0,
		"frames": 64,
		"stagger": 13,
		"lift": 0.16,
		"layers":
		[
			{"blend": "mix", "tint": [0.95, 0.42, 0.15, 0.9]},
			{"blend": "add", "tint": [0.66, 0.48, 0.3, 1.0]}
		]
	},
	# 焰心、甲板与船身火光：柔光，size_cells 宽高，中心在火高的 at 处，color × gain。
	"fire_core":
	{
		"texture": "glow",
		"size_cells": [0.32, 0.19],
		"at": 0.15,
		"color": [1.0, 0.85, 0.55],
		"gain": 0.35
	},
	"deck_glow":
	{
		"texture": "glow",
		"size_cells": [1.9, 0.54],
		"at": 0.0,
		"color": [1.0, 0.55, 0.18],
		"gain": 0.28
	},
	# 火星：寿命 lifetime_range 内随机，在火高的 at 处、火宽范围内发射；上升 rise_cells、顺风飘 drift_cells。
	"fire_ember":
	{
		"texture": "ember",
		"amount": [8, 15, 22],
		"lifetime_range": [0.9, 1.7],
		"at": 0.4,
		"rise_cells": [0.5, 1.0],
		"drift_cells": 0.36,
		"sway_cells": 0.05,
		"colors": [[1.0, 0.75, 0.35], [1.0, 0.35, 0.05]],
		"opacity_power": 1.2
	},
	# 炮口火光：一个粒子放一遍序列；大小随时间 scale 变化，中心在炮口前方 ahead × 大小处（大小取公告板宽）；
	# 不透明度 opacity × (1 − t)^opacity_power（超过 1 按 1）；glows 为光晕层 [宽, 高, r, g, b, 增益]，随火光淡出。
	# 美术 10-25 核对截图：火光要贴着船舷，ahead 由 §4.1 的 0.45 收到 0.12（播放器的炮口点本就在船舷外）。
	# 美术 10-25 第三版核对：§4.1 的 0.84×0.47 是换算笔误，火光实为 1.1×0.55 格；外层光晕也沿炮管拉长到 0.5×0.28。
	"muzzle_flash":
	{
		"texture": "flash_burst",
		"lifetime": 0.32,
		"anim_speed": 1.0,
		"scale": [0.8, 1.2],
		"ahead": 0.12,
		"color": [1.35, 0.85, 0.45],
		"opacity": 1.2,
		"opacity_power": 0.7,
		"glows": [[0.5, 0.28, 1.0, 0.7, 0.35, 1.1], [0.13, 0.09, 1.0, 0.95, 0.8, 1.2]]
	},
	# 炮口火星：沿炮管 spread 度内喷出，速度 speed_cells，下坠 fall_cells（格/秒²）。
	"muzzle_spark":
	{
		"texture": "ember",
		"amount": [4, 8, 12],
		"lifetime": 0.32,
		"spread": 26.0,
		"speed_cells": [0.5, 1.8],
		"fall_cells": 0.27,
		"colors": [[1.0, 0.85, 0.5], [1.0, 0.45, 0.1]]
	},
	# 炮烟：emit_seconds 内陆续发射，沿炮管 spread 度；初速 speed_cells 从小到大，按 damping 指数阻尼停在
	# 初速 ÷ damping 处（见 cannon_smoke）；另随风飘 drift_cells、往上 rise_cells（格/秒）；
	# 大小 size_base + size_grow × (1 − e^(−size_rate·t)) + 随机 size_random；不透明度 fade_seconds 淡入、之后
	# opacity × (1 − 年龄)^opacity_power；亮度在 brightness 里随机，前 warm_seconds 色偏从 warm 渐变到白。
	# 美术 10-25 核对截图：炮烟偏白偏实，亮度由 §4.1 的 0.78–0.88 降到 0.68–0.77、不透明度 0.85 降到 0.7。
	"cannon_smoke":
	{
		"texture": "smoke_roll",
		"amount": [5, 9, 13],
		"bands": 3,
		"lifetime": 3.2,
		"emit_seconds": 0.3,
		"spread": 23.0,
		"speed_cells": [0.27, 4.0],
		"damping": 4.0,
		"stop_seconds": 0.5,
		"drift_cells": 0.125,
		"rise_cells": 0.09,
		"size_base": 0.11,
		"size_grow": 0.3,
		"size_rate": 1.6,
		"size_random": 0.07,
		"fade_seconds": 0.05,
		"opacity": 0.7,
		"opacity_power": 1.2,
		"brightness": [0.68, 0.77],
		"warm": [1.12, 1.02, 0.92],
		"warm_seconds": 0.35,
		"anim_offset": 0.125
	},
}
## 颜色表、缩放曲线的采样点（年龄 0–1）。
const SAMPLES: Array[float] = [0.0, 0.05, 0.12, 0.2, 0.3, 0.45, 0.6, 0.75, 0.9, 1.0]

var cell: float = 2.5
var tier: int = Hd2dStage.TIER_HIGH
## 风（世界 xz，长度为 0–1 的风力）：烟、火星往下风飘（飘多远按清单，不随风力变）。
var wind: Vector2 = Vector2.ZERO
var _textures: Dictionary = {}
var _materials: Dictionary = {}
var _specs: Dictionary = {}


func _init(art: ArtResolver, cell_size: float, quality: int) -> void:
	cell = cell_size
	tier = clampi(quality, Hd2dStage.TIER_LOW, Hd2dStage.TIER_HIGH)
	if art == null:
		return
	var parsed: Variant = JSON.parse_string(
		PackFiles.read_text(art.art_directory.path_join(MANIFEST))
	)
	if parsed is Dictionary:
		var root: Dictionary = parsed
		var assets: Variant = root.get("assets", {})
		if assets is Dictionary:
			_specs = assets
	for key: String in KEYS:
		var id: StringName = KEYS[key]
		var texture: Texture2D = art.resolve(id, &"hd2d") as Texture2D
		if texture != null:
			_textures[key] = texture


## 几套序列帧都在时才用粒子版。
func available() -> bool:
	return _textures.size() == KEYS.size()


## 无头运行（DisplayServer 为 headless，渲染器是 Dummy）。粒子版改用 CPUParticles3D 后无头也照常用粒子（#544）；
## 海岸图压缩等仍按它跳过显卡相关的步骤。
static func headless() -> bool:
	return DisplayServer.get_name() == "headless"


## 受损冒烟（循环）：从甲板升起的烟柱，顺风斜飘。seed_value 让每艘船的烟不同步。
func damage_smoke(seed_value: int) -> CPUParticles3D:
	return _column("damage_smoke", seed_value)


## 着火（循环）：返回容器，子节点为火舌（每簇每层一个粒子）、焰心与甲板火光、火星、火上黑烟。
func fire(seed_value: int) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Fire"
	var flame: Dictionary = spec("fire_flame")
	var count: int = _amount(flame)
	var width: float = Hd2dSceneDesc.number(flame, "width_cells", 0.36)
	var heights: Vector2 = _pair(flame, "height_cells", Vector2(0.58, 0.89))
	var edge: float = Hd2dSceneDesc.number(flame, "edge_scale", 0.7)
	var frames: float = maxf(1.0, Hd2dSceneDesc.number(flame, "frames", 64.0))
	var stagger: float = Hd2dSceneDesc.number(flame, "stagger", 13.0)
	var layers: Array[Dictionary] = _layers(flame)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = absi(seed_value)
	var total: float = 0.0
	for index: int in count:
		var x: float = 0.0 if count == 1 else (float(index) / (count - 1) - 0.5) * width
		var height: float = rng.randf_range(heights.x, heights.y)
		if count > 2 and (index == 0 or index == count - 1):
			height *= edge
		total += height
		var offset: float = fmod(index * stagger, frames) / frames
		for layer: int in layers.size():
			var tongue: CPUParticles3D = _flame(seed_value + index, height, offset, layers[layer])
			tongue.name = "Flame_%d_%d" % [index, layer]
			tongue.position = Vector3(x, 0.0, 0.0) * cell
			root.add_child(tongue)
	var fire_height: float = total / maxi(1, count)
	root.add_child(_glow("deck_glow", fire_height))
	root.add_child(_glow("fire_core", fire_height))
	root.add_child(_embers(seed_value + 29, fire_height, width))
	var smoke: CPUParticles3D = _column("fire_smoke", seed_value + 17)
	smoke.position.y = Hd2dSceneDesc.number(spec("fire_smoke"), "above", 0.3) * fire_height * cell
	root.add_child(smoke)
	return root


## 炮口火光（一次性）：heading 为炮口朝向（世界 xz），screen_angle 为它在画面上的角度（度，顺时针为正，
## 0 朝右；公告板粒子的转角约定），火光沿炮管拉长。返回容器：火光、光晕、火星。
func muzzle_flash(seed_value: int, heading: Vector2, screen_angle: float) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "MuzzleFlash"
	var entry: Dictionary = spec("muzzle_flash")
	var asset: Dictionary = spec("flash_burst")
	var quad: Vector2 = _pair(asset, "quad_cells", Vector2(1.1, 0.55))
	var ahead: Vector3 = (
		Vector3(heading.x, 0.0, heading.y)
		* Hd2dSceneDesc.number(entry, "ahead", 0.45)
		* quad.x
		* cell
	)
	var power: float = Hd2dSceneDesc.number(entry, "opacity_power", 0.7)
	var peak: float = Hd2dSceneDesc.number(entry, "opacity", 1.2)
	var flash: CPUParticles3D = _emitter("muzzle_flash", 1, seed_value, quad)
	_still(flash, screen_angle)
	flash.one_shot = true
	var grow: Vector2 = _pair(entry, "scale", Vector2(0.8, 1.2))
	flash.scale_amount_curve = _power_curve(grow.x, grow.y, 1.0)
	flash.color_ramp = _fade_ramp(_color(entry, "color", Color(1.35, 0.85, 0.45)), peak, power)
	flash.position = ahead
	root.add_child(flash)
	var glows: Array = _rows(entry.get("glows", []), 6)
	for index: int in glows.size():
		var row: Array = glows[index]
		var w: float = row[0]
		var h: float = row[1]
		var red: float = row[2]
		var green: float = row[3]
		var blue: float = row[4]
		var gain: float = row[5]
		var halo: CPUParticles3D = _emitter(
			"muzzle_flash", 1, seed_value, Vector2(w, h), {"texture": "glow", "blend": "add"}
		)
		halo.name = "Particles_muzzle_glow_%d" % index
		halo.anim_speed_min = 0.0
		halo.anim_speed_max = 0.0
		_still(halo, screen_angle)
		halo.one_shot = true
		halo.color_ramp = _fade_ramp(Color(red * gain, green * gain, blue * gain), 1.0, power)
		halo.position = ahead
		root.add_child(halo)
	root.add_child(_muzzle_sparks(seed_value + 7, heading))
	return root


## 炮烟（一次性）：沿 heading（世界 xz，炮口朝外）连续拖出、迅速停下、慢慢胀大并随风散开。size 为整体大小倍数。
## 美术要求初速按发射序号从小到大，烟才会从炮口连续拖出；CPU 粒子不能按序号给初速，改为按初速分 bands 段、
## 每段一个发射器，段内随机，合起来初速均匀铺开。指数阻尼（停在 初速 ÷ damping 处）用线性阻尼换算：
## 最快一颗 stop_seconds 内停下，每段的发射速度取 √(2 × 线性阻尼 × 停止距离)，停下的位置与指数阻尼相同；
## 停下以后阻尼曲线归零，随风飘、上浮用重力近似。
func cannon_smoke(heading: Vector2, size: float, seed_value: int) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "CannonSmoke"
	var entry: Dictionary = spec("cannon_smoke")
	var life: float = maxf(0.1, Hd2dSceneDesc.number(entry, "lifetime", 3.2))
	var total: int = _amount(entry)
	var bands: int = clampi(int(Hd2dSceneDesc.number(entry, "bands", 3.0)), 1, total)
	var speeds: Vector2 = _pair(entry, "speed_cells", Vector2(0.27, 4.0))
	var damping: float = maxf(0.01, Hd2dSceneDesc.number(entry, "damping", 4.0))
	var stop: float = clampf(Hd2dSceneDesc.number(entry, "stop_seconds", 0.5), 0.05, life * 0.5)
	var farthest: float = speeds.y / damping
	var linear: float = 2.0 * farthest / (stop * stop)
	var base: float = Hd2dSceneDesc.number(entry, "size_base", 0.11)
	var grow: float = Hd2dSceneDesc.number(entry, "size_grow", 0.3)
	var rate: float = Hd2dSceneDesc.number(entry, "size_rate", 1.6)
	var largest: float = base + grow * (1.0 - exp(-rate * life))
	var points: Array[Vector2] = []
	for age: float in SAMPLES:
		points.append(Vector2(age, (base + grow * (1.0 - exp(-rate * age * life))) / largest))
	var curve: Curve = _curve(points)
	var drift: Vector3 = (
		_downwind() * Hd2dSceneDesc.number(entry, "drift_cells", 0.125)
		+ Vector3.UP * Hd2dSceneDesc.number(entry, "rise_cells", 0.09)
	)
	var tail: float = life - stop
	var ramp: Gradient = _cannon_ramp(entry, life)
	var shade: Gradient = _shade(entry)
	var random: float = Hd2dSceneDesc.number(entry, "size_random", 0.07)
	for band: int in bands:
		var amount: int = int(float(total) / bands) + (1 if band < total % bands else 0)
		var emitter: CPUParticles3D = _emitter(
			"cannon_smoke", amount, seed_value + band * 101, Vector2.ONE * largest * size
		)
		emitter.name = "Particles_cannon_smoke_%d" % band
		emitter.one_shot = true
		emitter.explosiveness = clampf(
			1.0 - Hd2dSceneDesc.number(entry, "emit_seconds", 0.3) / life, 0.0, 1.0
		)
		emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINT
		emitter.direction = Vector3(heading.x, 0.1, heading.y).normalized()
		emitter.spread = Hd2dSceneDesc.number(entry, "spread", 23.0)
		var low: float = lerpf(speeds.x, speeds.y, float(band) / bands)
		var high: float = lerpf(speeds.x, speeds.y, float(band + 1) / bands)
		emitter.initial_velocity_min = sqrt(2.0 * linear * low / damping) * cell
		emitter.initial_velocity_max = sqrt(2.0 * linear * high / damping) * cell
		emitter.damping_min = linear * cell
		emitter.damping_max = linear * cell
		emitter.damping_curve = _curve(
			[
				Vector2(0.0, 1.0),
				Vector2(stop / life, 1.0),
				Vector2(minf(1.0, stop / life * 1.2), 0.0)
			]
		)
		# 匀速飘 drift 格/秒换成停下以后的匀加速：剩余时间里走完同样的距离。
		emitter.gravity = drift * (2.0 * life / (tail * tail)) * cell
		emitter.angle_min = -180.0
		emitter.angle_max = 180.0
		emitter.scale_amount_min = 1.0
		emitter.scale_amount_max = 1.0 + random / largest
		emitter.scale_amount_curve = curve
		emitter.color_ramp = ramp
		emitter.color_initial_ramp = shade
		emitter.anim_offset_max = Hd2dSceneDesc.number(entry, "anim_offset", 0.125)
		emitter.draw_order = CPUParticles3D.DRAW_ORDER_LIFETIME
		root.add_child(emitter)
	return root


## 容器或单个粒子里的所有粒子发射器（调速、预热、发射用）。
static func emitters_of(node: Node) -> Array[CPUParticles3D]:
	var result: Array[CPUParticles3D] = []
	if node is CPUParticles3D:
		result.append(node as CPUParticles3D)
	for child: Node in node.find_children("*", "CPUParticles3D", true, false):
		result.append(child as CPUParticles3D)
	return result


## 特效项或序列帧项的取值：代码取值（含 base 指向的项）上盖清单项。
func spec(key: String) -> Dictionary:
	var fallback: Dictionary = DEFAULTS.get(key, {})
	var result: Dictionary = {}
	var base: String = Hd2dSceneDesc.text(fallback, "base", "")
	if not base.is_empty() and base != key:
		result = spec(base)
	result.merge(fallback, true)
	var raw: Variant = _specs.get(key, {})
	if raw is Dictionary:
		var given: Dictionary = raw
		result.merge(given, true)
	return result


## 烟柱（受损冒烟、火上黑烟）：上升与顺风飘各用“初速 + 匀加速”拟合年龄的幂曲线（年龄 0.5 处对齐）。
func _column(key: String, seed_value: int) -> CPUParticles3D:
	var entry: Dictionary = spec(key)
	var life: float = maxf(0.1, Hd2dSceneDesc.number(entry, "lifetime", 3.2))
	var size: Vector2 = _pair(entry, "size_cells", Vector2(0.16, 0.82))
	var emitter: CPUParticles3D = _emitter(key, _amount(entry), seed_value, Vector2.ONE * size.y)
	emitter.explosiveness = 0.0
	var jitter: float = Hd2dSceneDesc.number(entry, "jitter_cells", 0.03)
	emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emitter.emission_box_extents = Vector3(jitter, 0.001, jitter) * cell
	var rise: float = Hd2dSceneDesc.number(entry, "rise_cells", 1.1)
	var up: Vector2 = _fit(rise, Hd2dSceneDesc.number(entry, "rise_power", 0.85), life)
	var side: Vector2 = _fit(
		Hd2dSceneDesc.number(entry, "drift_cells", 0.67),
		Hd2dSceneDesc.number(entry, "drift_power", 1.3),
		life
	)
	var downwind: Vector3 = _downwind()
	var velocity: Vector3 = Vector3.UP * up.x + downwind * side.x
	emitter.direction = velocity.normalized() if velocity.length() > 0.0001 else Vector3.UP
	emitter.initial_velocity_min = velocity.length() * cell
	emitter.initial_velocity_max = velocity.length() * cell
	emitter.spread = rad_to_deg(
		atan2(Hd2dSceneDesc.number(entry, "sway_cells", 0.05), maxf(rise, 0.01))
	)
	emitter.gravity = (Vector3.UP * up.y + downwind * side.y) * cell
	emitter.angle_min = -180.0
	emitter.angle_max = 180.0
	emitter.scale_amount_curve = _power_curve(
		size.x / maxf(size.y, 0.001), 1.0, Hd2dSceneDesc.number(entry, "size_power", 0.7)
	)
	emitter.color_ramp = _smoke_ramp(entry)
	emitter.anim_offset_max = Hd2dSceneDesc.number(entry, "anim_offset", 0.2)
	emitter.draw_order = CPUParticles3D.DRAW_ORDER_LIFETIME
	return emitter


## 一簇火舌的一层：一个粒子钉在原地，寿命恰好放完一遍循环，帧随寿命循环推进（offset 为起始帧比例）。
func _flame(seed_value: int, height: float, offset: float, layer: Dictionary) -> CPUParticles3D:
	var entry: Dictionary = spec("fire_flame")
	var size: Vector2 = Vector2(height * Hd2dSceneDesc.number(entry, "aspect", 0.45), height)
	var emitter: CPUParticles3D = _emitter("fire_flame", 1, seed_value, size, layer, true)
	emitter.lifetime = (
		maxf(1.0, Hd2dSceneDesc.number(entry, "frames", 64.0))
		/ maxf(1.0, Hd2dSceneDesc.number(entry, "fps", 30.0))
	)
	emitter.anim_speed_min = 1.0
	emitter.anim_speed_max = 1.0
	emitter.anim_offset_min = offset
	emitter.anim_offset_max = offset
	_still(emitter, 0.0)
	# 火焰底部在帧里离底边 lift 处：公告板中心上移半高减去它，底部贴甲板。
	var quad: QuadMesh = emitter.mesh as QuadMesh
	quad.center_offset.y = quad.size.y * (0.5 - Hd2dSceneDesc.number(entry, "lift", 0.16))
	return emitter


## 柔光（焰心、甲板火光）：一块不动的公告板，不是粒子。
func _glow(key: String, fire_height: float) -> MeshInstance3D:
	var entry: Dictionary = spec(key)
	var size: Vector2 = _pair(entry, "size_cells", Vector2(0.64, 0.64))
	var gain: float = Hd2dSceneDesc.number(entry, "gain", 1.0)
	var color: Color = _color(entry, "color", Color.WHITE)
	var tint: Color = Color(color.r * gain, color.g * gain, color.b * gain, 1.0)
	var quad: QuadMesh = QuadMesh.new()
	quad.size = size * cell
	quad.material = _material(
		Hd2dSceneDesc.text(entry, "texture", "glow"), "add", tint, false, false
	)
	var mesh: MeshInstance3D = MeshInstance3D.new()
	mesh.name = "Glow_" + key
	mesh.mesh = quad
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.position.y = Hd2dSceneDesc.number(entry, "at", 0.0) * fire_height * cell
	return mesh


## 火星：在火高 at 处、火宽范围内发射，往上飘、顺风飘，颜色由黄转红并淡出。
func _embers(seed_value: int, fire_height: float, width: float) -> CPUParticles3D:
	var entry: Dictionary = spec("fire_ember")
	var asset: Dictionary = spec("ember")
	var emitter: CPUParticles3D = _emitter(
		"fire_ember", _amount(entry), seed_value, _pair(asset, "quad_cells", Vector2(0.06, 0.06))
	)
	var lives: Vector2 = _pair(entry, "lifetime_range", Vector2(0.9, 1.7))
	emitter.lifetime = maxf(0.05, lives.y)
	emitter.lifetime_randomness = clampf(1.0 - lives.x / maxf(lives.y, 0.001), 0.0, 1.0)
	emitter.explosiveness = 0.0
	emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emitter.emission_box_extents = Vector3(width * 0.5, 0.001, 0.02) * cell
	emitter.position.y = Hd2dSceneDesc.number(entry, "at", 0.4) * fire_height * cell
	var mean: float = (lives.x + lives.y) * 0.5
	var rise: Vector2 = _pair(entry, "rise_cells", Vector2(0.5, 1.0))
	emitter.direction = Vector3.UP
	emitter.initial_velocity_min = rise.x / mean * cell
	emitter.initial_velocity_max = rise.y / mean * cell
	emitter.spread = rad_to_deg(
		atan2(Hd2dSceneDesc.number(entry, "sway_cells", 0.05), maxf(rise.x, 0.01))
	)
	emitter.gravity = (
		_downwind()
		* (2.0 * Hd2dSceneDesc.number(entry, "drift_cells", 0.36) / (mean * mean))
		* cell
	)
	emitter.anim_speed_min = 0.0
	emitter.anim_speed_max = 0.0
	emitter.color_ramp = _ember_ramp(entry, Hd2dSceneDesc.number(entry, "opacity_power", 1.2))
	return emitter


func _muzzle_sparks(seed_value: int, heading: Vector2) -> CPUParticles3D:
	var entry: Dictionary = spec("muzzle_spark")
	var asset: Dictionary = spec(Hd2dSceneDesc.text(entry, "texture", "ember"))
	var emitter: CPUParticles3D = _emitter(
		"muzzle_spark", _amount(entry), seed_value, _pair(asset, "quad_cells", Vector2(0.06, 0.06))
	)
	emitter.one_shot = true
	emitter.explosiveness = 1.0
	emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINT
	emitter.direction = Vector3(heading.x, 0.05, heading.y).normalized()
	emitter.spread = Hd2dSceneDesc.number(entry, "spread", 26.0)
	var speed: Vector2 = _pair(entry, "speed_cells", Vector2(0.5, 1.8))
	emitter.initial_velocity_min = speed.x * cell
	emitter.initial_velocity_max = speed.y * cell
	emitter.gravity = Vector3.DOWN * Hd2dSceneDesc.number(entry, "fall_cells", 0.27) * cell
	emitter.anim_speed_min = 0.0
	emitter.anim_speed_max = 0.0
	emitter.color_ramp = _ember_ramp(entry, 1.0)
	return emitter


## 公共部分：粒子数、寿命、序列帧播放、固定种子、公告板网格与材质。effect 为特效项，其 texture 指向序列帧项；
## size_cells 为公告板宽高（格）；layer 可覆盖 texture、blend、tint（火舌分层）。
func _emitter(
	effect: String,
	amount: int,
	seed_value: int,
	size_cells: Vector2,
	layer: Dictionary = {},
	loop: bool = false
) -> CPUParticles3D:
	var entry: Dictionary = spec(effect)
	var source: String = Hd2dSceneDesc.text(
		layer, "texture", Hd2dSceneDesc.text(entry, "texture", effect)
	)
	var asset: Dictionary = spec(source)
	var emitter: CPUParticles3D = CPUParticles3D.new()
	emitter.name = "Particles_" + effect
	emitter.amount = maxi(1, amount)
	emitter.lifetime = maxf(
		0.05, Hd2dSceneDesc.number(entry, "lifetime", Hd2dSceneDesc.number(asset, "lifetime", 1.0))
	)
	var speed: float = Hd2dSceneDesc.number(
		entry, "anim_speed", Hd2dSceneDesc.number(asset, "anim_speed", 1.0)
	)
	emitter.anim_speed_min = speed
	emitter.anim_speed_max = speed
	emitter.anim_offset_min = 0.0
	emitter.anim_offset_max = 0.0
	emitter.use_fixed_seed = true
	emitter.seed = absi(seed_value) & 0x7fffffff
	emitter.emitting = true
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.visibility_aabb = AABB(Vector3(-3.0, -1.0, -3.0) * cell, Vector3(6.0, 6.0, 6.0) * cell)
	emitter.direction = Vector3.UP
	emitter.spread = 0.0
	emitter.initial_velocity_min = 0.0
	emitter.initial_velocity_max = 0.0
	emitter.gravity = Vector3.ZERO
	var quad: QuadMesh = QuadMesh.new()
	quad.size = size_cells * cell
	var blend: String = Hd2dSceneDesc.text(
		layer,
		"blend",
		Hd2dSceneDesc.text(entry, "blend", Hd2dSceneDesc.text(asset, "blend", "mix"))
	)
	var tint: Color = _color(layer, "tint", Color.WHITE)
	quad.material = _material(source, blend, tint, true, loop)
	emitter.mesh = quad
	return emitter


## 不动的粒子：钉在发射点，转角固定（度，公告板粒子顺时针为正）。
func _still(emitter: CPUParticles3D, angle: float) -> void:
	emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINT
	emitter.initial_velocity_min = 0.0
	emitter.initial_velocity_max = 0.0
	emitter.gravity = Vector3.ZERO
	emitter.angle_min = angle
	emitter.angle_max = angle
	emitter.explosiveness = 1.0


## 公告板材质（同图、同混合、同色、同播放方式共用一份）。顶点色（颜色表）按 sRGB 解释，
## 与美术合成时“贴图 × 调制色”的结果一致；particles 为假时是普通公告板（柔光）。
func _material(
	source: String, blend: String, tint: Color, particles: bool, loop: bool
) -> StandardMaterial3D:
	var cached: String = "%s|%s|%s|%s|%s" % [source, blend, str(tint), particles, loop]
	if _materials.has(cached):
		return _materials[cached]
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_texture = _textures.get(source)
	material.albedo_color = tint
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = particles
	material.vertex_color_is_srgb = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.billboard_keep_scale = true
	if blend == "add":
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if particles:
		material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		var asset: Dictionary = spec(source)
		material.particles_anim_h_frames = maxi(1, int(Hd2dSceneDesc.number(asset, "hframes", 1.0)))
		material.particles_anim_v_frames = maxi(1, int(Hd2dSceneDesc.number(asset, "vframes", 1.0)))
		material.particles_anim_loop = loop
	else:
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_materials[cached] = material
	return material


## 烟柱颜色表：淡入后按幂次淡出，亮度按幂次变亮（调制色 = 亮度 ÷ 贴图平均亮度），乘色偏。
func _smoke_ramp(entry: Dictionary) -> Gradient:
	var asset: Dictionary = spec(Hd2dSceneDesc.text(entry, "texture", "smoke_roll"))
	var gain: float = 1.0 / maxf(0.05, Hd2dSceneDesc.number(asset, "mean_brightness", 0.5))
	var fade: float = clampf(Hd2dSceneDesc.number(entry, "fade_in", 0.08), 0.001, 0.5)
	var opacity: float = Hd2dSceneDesc.number(entry, "opacity", 0.78)
	var power: float = Hd2dSceneDesc.number(entry, "opacity_power", 1.4)
	var light: Vector2 = _pair(entry, "brightness", Vector2(0.2, 0.66))
	var light_power: float = Hd2dSceneDesc.number(entry, "brightness_power", 0.8)
	var tint: Color = _color(entry, "tint", Color.WHITE)
	var peak: float = opacity * pow(1.0 - fade, power)
	var offsets: Array[float] = [0.0, fade]
	for age: float in SAMPLES:
		if age > fade + 0.01:
			offsets.append(age)
	var colors: Array[Color] = []
	for age: float in offsets:
		var alpha: float = peak * age / fade if age < fade else opacity * pow(1.0 - age, power)
		var shade: float = (light.x + (light.y - light.x) * pow(age, light_power)) * gain
		colors.append(Color(tint.r * shade, tint.g * shade, tint.b * shade, alpha))
	return _ramp(offsets, colors)


## 炮烟颜色表：fade_seconds 淡入、之后按幂次淡出；前 warm_seconds 色偏从 warm 渐变到白（亮度见 _shade）。
func _cannon_ramp(entry: Dictionary, life: float) -> Gradient:
	var fade: float = clampf(Hd2dSceneDesc.number(entry, "fade_seconds", 0.05) / life, 0.001, 0.5)
	var warm_end: float = clampf(
		Hd2dSceneDesc.number(entry, "warm_seconds", 0.35) / life, fade, 1.0
	)
	var opacity: float = Hd2dSceneDesc.number(entry, "opacity", 0.85)
	var power: float = Hd2dSceneDesc.number(entry, "opacity_power", 1.2)
	var warm: Color = _color(entry, "warm", Color(1.12, 1.02, 0.92))
	var offsets: Array[float] = [0.0, fade, warm_end]
	for age: float in SAMPLES:
		if age > warm_end + 0.01:
			offsets.append(age)
	var colors: Array[Color] = []
	for age: float in offsets:
		var alpha: float = (
			opacity * pow(1.0 - fade, power) * age / fade
			if age < fade
			else opacity * pow(1.0 - age, power)
		)
		var tint: Color = warm.lerp(Color.WHITE, clampf(age / warm_end, 0.0, 1.0))
		colors.append(Color(tint.r, tint.g, tint.b, alpha))
	return _ramp(offsets, colors)


## 炮烟每个粒子的亮度：在 brightness 里随机（初始颜色表，调制色 = 亮度 ÷ 贴图平均亮度）。
func _shade(entry: Dictionary) -> Gradient:
	var asset: Dictionary = spec(Hd2dSceneDesc.text(entry, "texture", "smoke_roll"))
	var gain: float = 1.0 / maxf(0.05, Hd2dSceneDesc.number(asset, "mean_brightness", 0.5))
	var light: Vector2 = _pair(entry, "brightness", Vector2(0.78, 0.88)) * gain
	return _ramp(
		[0.0, 1.0], [Color(light.x, light.x, light.x, 1.0), Color(light.y, light.y, light.y, 1.0)]
	)


## 火星颜色表：colors 首尾两色渐变，不透明度 (1 − 年龄)^power。
func _ember_ramp(entry: Dictionary, power: float) -> Gradient:
	var rows: Array = _rows(entry.get("colors", []), 3)
	var start: Color = Color(1.0, 0.75, 0.35)
	var end: Color = Color(1.0, 0.35, 0.05)
	if rows.size() >= 2:
		var first: Array = rows[0]
		var last: Array = rows[rows.size() - 1]
		start = _row_color(first)
		end = _row_color(last)
	var offsets: Array[float] = []
	var colors: Array[Color] = []
	for age: float in SAMPLES:
		var color: Color = start.lerp(end, age)
		color.a = pow(1.0 - age, power)
		offsets.append(age)
		colors.append(color)
	return _ramp(offsets, colors)


## 一次性火光颜色表：固定颜色，不透明度 peak × (1 − 年龄)^power（超过 1 按 1）。
func _fade_ramp(color: Color, peak: float, power: float) -> Gradient:
	var offsets: Array[float] = []
	var colors: Array[Color] = []
	for age: float in SAMPLES:
		offsets.append(age)
		colors.append(Color(color.r, color.g, color.b, minf(1.0, peak * pow(1.0 - age, power))))
	return _ramp(offsets, colors)


## 粒子数按画质档（amount 为三档数组；只写一个数时各档相同）。
func _amount(entry: Dictionary) -> int:
	var counts: Array = _numbers(entry.get("amount", []))
	if counts.is_empty():
		return maxi(1, int(Hd2dSceneDesc.number(entry, "amount", 1.0)))
	var value: float = counts[mini(tier, counts.size() - 1)]
	return maxi(1, int(value))


## 火舌各层（清单 layers；没写时一层，按序列帧项的混合方式）。
func _layers(entry: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var raw: Variant = entry.get("layers", [])
	if raw is Array:
		var items: Array = raw
		for item: Variant in items:
			if item is Dictionary:
				var layer: Dictionary = item
				result.append(layer)
	if result.is_empty():
		result.append({})
	return result


## 下风方向（世界，水平单位向量；无风时为零）。
func _downwind() -> Vector3:
	if wind.length() < 0.001:
		return Vector3.ZERO
	var unit: Vector2 = wind.normalized()
	return Vector3(unit.x, 0.0, unit.y)


## 用“初速 v + 匀加速 a”拟合“寿命内走 distance、曲线为年龄的 power 次方”：起止与年龄 0.5 处对齐。返回 (v, a)。
static func _fit(distance: float, power: float, life: float) -> Vector2:
	var half: float = pow(0.5, power)
	var linear: float = 4.0 * half - 1.0
	var quadratic: float = 2.0 - 4.0 * half
	return Vector2(linear * distance / life, 2.0 * quadratic * distance / (life * life))


## 两个数字（清单 [a, b]）。
static func _pair(entry: Dictionary, field: String, fallback: Vector2) -> Vector2:
	var values: Array = _numbers(entry.get(field, []))
	if values.size() < 2:
		return fallback
	var first: float = values[0]
	var second: float = values[1]
	return Vector2(first, second)


## 颜色（清单 [r, g, b] 或 [r, g, b, a]，可大于 1）。
static func _color(entry: Dictionary, field: String, fallback: Color) -> Color:
	var values: Array = _numbers(entry.get(field, []))
	if values.size() < 3:
		return fallback
	return _row_color(values)


static func _row_color(values: Array) -> Color:
	var red: float = values[0]
	var green: float = values[1]
	var blue: float = values[2]
	var alpha: float = values[3] if values.size() >= 4 else 1.0
	return Color(red, green, blue, alpha)


## 数字数组（非数字的项丢弃）。
static func _numbers(raw: Variant) -> Array:
	var result: Array = []
	if raw is Array:
		var items: Array = raw
		for item: Variant in items:
			if item is int or item is float:
				var value: float = item
				result.append(value)
	return result


## 每行至少 width 个数字的二维数组。
static func _rows(raw: Variant, width: int) -> Array:
	var result: Array = []
	if raw is Array:
		var items: Array = raw
		for item: Variant in items:
			var row: Array = _numbers(item)
			if row.size() >= width:
				result.append(row)
	return result


## start → end、按年龄的 power 次方变化的缩放曲线。
static func _power_curve(start: float, end: float, power: float) -> Curve:
	var points: Array[Vector2] = []
	for age: float in SAMPLES:
		points.append(Vector2(age, start + (end - start) * pow(age, power)))
	return _curve(points)


## 折线近似的曲线：各点切线取相邻两点的斜率，避免零切线在点间起伏。
static func _curve(points: Array[Vector2]) -> Curve:
	var curve: Curve = Curve.new()
	curve.min_value = 0.0
	curve.max_value = 2.0
	for index: int in points.size():
		var before: Vector2 = points[maxi(0, index - 1)]
		var after: Vector2 = points[mini(points.size() - 1, index + 1)]
		var slope: float = (after.y - before.y) / maxf(after.x - before.x, 0.0001)
		curve.add_point(points[index], slope, slope)
	return curve


static func _ramp(offsets: Array[float], colors: Array[Color]) -> Gradient:
	var gradient: Gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array(offsets)
	gradient.colors = PackedColorArray(colors)
	return gradient
