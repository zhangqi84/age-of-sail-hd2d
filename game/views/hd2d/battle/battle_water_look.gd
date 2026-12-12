# 海战海面观感参数（battle.json water）：调色、暴风压暗与高光闪点。BattleTerrain 建海面材质时套用；海上视图不读。
class_name BattleWaterLook
extends RefCounted

const LUMA: Vector3 = Vector3(0.2126, 0.7152, 0.0722)

## 海面调色：按线性 RGB 乘到区块的海水色上，把海压成效果图的深青蓝（用户 2026-10-23 选定偏青方案 B）。
var grade: Vector3 = Vector3.ONE
## 暴风时海面的额外压暗与碎浪（0–1）；光照预设已经压暗一层，海面再全量压就成墨黑。
var storm: float = 1.0
## 高光闪点（打磨第 8 项）：spark 为出现概率倍数，spark_focus 为向逆光处收拢的指数；1、1 与海上相同。
var spark: float = 1.0
var spark_focus: float = 1.0
## RC-419：绘制岸图海战的浅水带。离岸距离对称扭曲幅度与沿岸波长（格），浅水带宽度与潟湖色饱和度倍数，
## 外缘淡出宽度（格）与整体强度。
var shore_warp: float = 0.35
var shore_wave: float = 2.5
var lagoon_width: float = 1.0
var lagoon_sat: float = 0.8
var shore_soft: float = 1.0
var shore_band: float = 0.6
## 近岸浪线强度倍数（岸图自己有浪花）与岸图靠海边缘的扭动幅度（格）。
var shore_lines: float = 0.15
var edge_warp: float = 0.15
## RC-424：贴岸碎浪的小扰动幅度（格）、成簇留空的沿岸尺度（格）与碎浪带宽度范围（格）。
var surf_jitter: float = 0.04
var surf_gap: float = 1.4
var surf_width: Vector2 = Vector2(0.03, 0.14)
## RC-419 第二轮：碎浪与浅水带保留白天色相的程度（0 照旧随光色偏，1 完全保留）；只换色相不提亮，见 hue_comp。
var hue_keep: float = 1.0
## 浅水带强度跟 sprite_tint 亮度一起压的比例（1 照旧）；光照本身已压暗浅水，全量再压黄昏只剩一线青。
var shore_dim_mix: float = 0.4
## 碎浪明度跟岸图走的程度（0 跟海面光照，1 与同一时刻岸图白沫同亮，见 surf_gain）。
var surf_lum_follow: float = 1.0


static func from_desc(desc: Dictionary) -> BattleWaterLook:
	var look: BattleWaterLook = BattleWaterLook.new()
	look.grade = Vector3(
		Hd2dSceneDesc.number(desc, "grade_r", 1.0),
		Hd2dSceneDesc.number(desc, "grade_g", 1.0),
		Hd2dSceneDesc.number(desc, "grade_b", 1.0)
	)
	look.storm = clampf(Hd2dSceneDesc.number(desc, "storm", 1.0), 0.0, 1.0)
	look.spark = maxf(0.0, Hd2dSceneDesc.number(desc, "spark", 1.0))
	look.spark_focus = maxf(0.0, Hd2dSceneDesc.number(desc, "spark_focus", 1.0))
	look.shore_warp = maxf(0.0, Hd2dSceneDesc.number(desc, "shore_warp", look.shore_warp))
	look.shore_wave = maxf(0.5, Hd2dSceneDesc.number(desc, "shore_wave", look.shore_wave))
	look.lagoon_width = maxf(0.0, Hd2dSceneDesc.number(desc, "lagoon_width", look.lagoon_width))
	look.lagoon_sat = maxf(0.0, Hd2dSceneDesc.number(desc, "lagoon_sat", look.lagoon_sat))
	look.shore_soft = maxf(0.0, Hd2dSceneDesc.number(desc, "shore_soft", look.shore_soft))
	look.shore_band = clampf(Hd2dSceneDesc.number(desc, "shore_band", look.shore_band), 0.0, 1.0)
	look.shore_lines = clampf(Hd2dSceneDesc.number(desc, "shore_lines", look.shore_lines), 0.0, 1.0)
	look.edge_warp = clampf(Hd2dSceneDesc.number(desc, "edge_warp", look.edge_warp), 0.0, 0.15)
	look.hue_keep = clampf(Hd2dSceneDesc.number(desc, "hue_keep", look.hue_keep), 0.0, 1.0)
	look.surf_lum_follow = clampf(
		Hd2dSceneDesc.number(desc, "surf_lum_follow", look.surf_lum_follow), 0.0, 1.0
	)
	look.shore_dim_mix = clampf(
		Hd2dSceneDesc.number(desc, "shore_dim_mix", look.shore_dim_mix), 0.0, 1.0
	)
	return look


## 套到海面材质上（调色在取区块调色板时另做，见 BattleTerrain.graded）。
func apply(material: ShaderMaterial) -> void:
	material.set_shader_parameter("spark_gain", spark)
	material.set_shader_parameter("spark_focus", spark_focus)


## RC-419：只在绘制岸图的海战里套（BattleTerrain 判断）。cell 为一格的世界单位，海面着色器的离岸距离按世界单位算。
func apply_shore(material: ShaderMaterial, cell: float) -> void:
	material.set_shader_parameter("shore_warp", shore_warp * cell)
	material.set_shader_parameter("shore_warp_freq", 1.0 / (shore_wave * cell))
	material.set_shader_parameter("lagoon_width", lagoon_width)
	material.set_shader_parameter("lagoon_sat", lagoon_sat)
	material.set_shader_parameter("shore_soft", shore_soft * cell)
	material.set_shader_parameter("shore_band", shore_band)
	material.set_shader_parameter("shore_lines", shore_lines)
	# RC-424：碎浪跟岸图边缘同一份扭动（edge_warp 格），再叠 surf_jitter 格小扰动；沿岸约 surf_gap 格一簇一空。
	material.set_shader_parameter("surf_warp", edge_warp * cell)
	material.set_shader_parameter("surf_jitter", surf_jitter * cell)
	material.set_shader_parameter("surf_gate_freq", 1.0 / (surf_gap * cell))
	material.set_shader_parameter("surf_width", surf_width * cell)


## RC-419：岸图靠海边缘随同一噪声扭动（BattleCoastPaint.set_edge_warp），截断直边不再是一条直线。
func apply_edge(paint: BattleCoastPaint, cell: float) -> void:
	paint.set_edge_warp(edge_warp, 1.0 / (shore_wave * cell))


## RC-419 第二轮：碎浪、浅水反照率的按通道倍数。水平海面受的光 = 太阳色 × 强度 × sin(仰角) + 环境色 × 强度（线性）；
## 倍数 = 白天光色 / 当前光色，两者各按亮度归一，所以只把色相拉回白天、亮度照旧随光照降（黄昏、夜里仍是压暗的白与青）。
## 白天预设恰为 1；keep 为保留程度。
static func hue_comp(preset: Hd2dLightPreset, day: Hd2dLightPreset, keep: float) -> Vector3:
	if keep <= 0.0 or preset.key == day.key:
		return Vector3.ONE
	var ratio: Vector3 = hue_of(day) / hue_of(preset)
	var result: Vector3 = Vector3.ONE.lerp(ratio, keep)
	return result.clamp(Vector3.ONE * 0.5, Vector3.ONE * 1.6)


## 碎浪明度倍数：岸图是不受光的整张画，明度按 sprite_tint 走；海面受光明度按 hue_of 的亮度（相对白天）走。
## 倍数 = sprite_tint 亮度（线性）/ 海面受光亮度比，follow 为跟岸图的程度；白天恰为 1。
static func surf_gain(preset: Hd2dLightPreset, day: Hd2dLightPreset, follow: float) -> float:
	if follow <= 0.0 or preset.key == day.key:
		return 1.0
	var sea: float = lit_luma(preset) / maxf(lit_luma(day), 0.0001)
	var tint: Color = preset.sprite_tint.srgb_to_linear()
	var paint: float = Vector3(tint.r, tint.g, tint.b).dot(LUMA)
	var day_tint: Color = day.sprite_tint.srgb_to_linear()
	paint /= maxf(Vector3(day_tint.r, day_tint.g, day_tint.b).dot(LUMA), 0.0001)
	return clampf(lerpf(1.0, paint / maxf(sea, 0.0001), follow), 0.25, 3.0)


static func hue_of(preset: Hd2dLightPreset) -> Vector3:
	var luma: float = lit_luma(preset)
	if luma <= 0.0001:
		return Vector3.ONE
	return lit(preset).max(Vector3.ONE * 0.0001) / luma


## 水平海面受的光（线性）：太阳色 × 强度 × sin(仰角) + 环境色 × 强度。
static func lit(preset: Hd2dLightPreset) -> Vector3:
	var sun: Color = preset.sun_color.srgb_to_linear()
	var ambient: Color = preset.ambient_color.srgb_to_linear()
	var rise: float = maxf(sin(deg_to_rad(-preset.sun_pitch_degrees)), 0.0) * preset.sun_energy
	return (
		Vector3(sun.r, sun.g, sun.b) * rise
		+ Vector3(ambient.r, ambient.g, ambient.b) * preset.ambient_energy
	)


static func lit_luma(preset: Hd2dLightPreset) -> float:
	return lit(preset).dot(LUMA)
