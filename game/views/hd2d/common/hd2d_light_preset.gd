# hd2d-city.md §4.7：core 的 palette selection → 光照预设键 → 方向光、环境光、雾色与 LUT。
# 视图只按 get_palette_selection() 的结果选预设，不自己按钟点判断；参数在 content/hd2d/light_presets.json。
class_name Hd2dLightPreset
extends RefCounted

const FILE: String = "light_presets.json"
## ScenePaletteRules 色表号 → 预设键；反相（invert）用途待研究，暂按昼处理。
const TABLE_KEYS: Dictionary = {
	ScenePaletteRules.NIGHT: &"night",
	ScenePaletteRules.MORNING: &"morning",
	ScenePaletteRules.DAY: &"day",
	ScenePaletteRules.EVENING: &"evening",
	ScenePaletteRules.FOG: &"fog",
}
const STORM: StringName = &"storm"
var key: StringName = &"day"
var sun_color: Color = Color("fff1d6")
var sun_energy: float = 1.4
var sun_pitch_degrees: float = -52.0
var sun_yaw_degrees: float = -35.0
var ambient_color: Color = Color("b6cada")
var ambient_energy: float = 0.6
var background_color: Color = Color("718fa2")
var fog_color: Color = Color("a8bccb")
var glow_threshold: float = 1.2
## 色调映射曝光（海上各天气的明暗由它定）；缺项为 1。
var exposure: float = 1.0
## 阳光是否投影（海上暴风、雾天关掉）；缺项为投影，最终还要看档位。
var shadows: bool = true
## 城市人物不受光那一份原色的调色（hd2d-character-walk.md E7）；缺项为白色。
var sprite_tint: Color = Color.WHITE
## 两套预设混合时（mix）的 LUT：lut_from 到 lut_to 按 lut_weight（0–1）混合；lut_to 为空时只用 lut_id()。
var lut_from: StringName = &""
var lut_to: StringName = &""
var lut_weight: float = 0.0


## storm 由海上视图按天气单独请求（规则仍选色表 0）；城市只走色表。
static func key_for(selection: Vector2i, storm: bool = false) -> StringName:
	if storm:
		return STORM
	return TABLE_KEYS.get(selection.x, &"day")


static func from_desc(presets: Dictionary, preset_key: StringName) -> Hd2dLightPreset:
	var result: Hd2dLightPreset = Hd2dLightPreset.new()
	result.key = preset_key
	var table: Dictionary = Hd2dSceneDesc.section(presets, "presets")
	var values: Dictionary = Hd2dSceneDesc.section(table, String(preset_key))
	if values.is_empty():
		values = Hd2dSceneDesc.section(table, "day")
	result.sun_color = Hd2dSceneDesc.color(values, "sun_color", result.sun_color)
	result.sun_energy = Hd2dSceneDesc.number(values, "sun_energy", result.sun_energy)
	result.sun_pitch_degrees = Hd2dSceneDesc.number(values, "sun_pitch", result.sun_pitch_degrees)
	result.sun_yaw_degrees = Hd2dSceneDesc.number(values, "sun_yaw", result.sun_yaw_degrees)
	result.ambient_color = Hd2dSceneDesc.color(values, "ambient_color", result.ambient_color)
	result.ambient_energy = Hd2dSceneDesc.number(values, "ambient_energy", result.ambient_energy)
	result.background_color = Hd2dSceneDesc.color(
		values, "background_color", result.background_color
	)
	result.fog_color = Hd2dSceneDesc.color(values, "fog_color", result.fog_color)
	result.glow_threshold = Hd2dSceneDesc.number(values, "glow_threshold", result.glow_threshold)
	result.exposure = Hd2dSceneDesc.number(values, "exposure", result.exposure)
	result.shadows = Hd2dSceneDesc.flag(values, "shadows", result.shadows)
	result.sprite_tint = Hd2dSceneDesc.color(values, "sprite_tint", result.sprite_tint)
	return result


## 本地光照修正（补给港中日，主导 2026-11-13：效果图是暖色斜阳、阴影深、饱和，实拍平光偏白）：
## light_presets.json 的 local.maps.{地图号}.{文化区}；没有时为空表。各时辰预设照常选、LUT 照常套，修正只按比例调。
static func local_tweak(presets: Dictionary, map_id: int, region: StringName) -> Dictionary:
	var maps: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.section(presets, "local"), "maps")
	return Hd2dSceneDesc.section(Hd2dSceneDesc.section(maps, str(map_id)), String(region))


## 按本地修正调过的副本：sun_tint、ambient_tint 乘色，sun_energy_scale、ambient_energy_scale、exposure_scale 乘强度；
## 空修正原样返回。整体对比、饱和、雾浓在舞台上调（Hd2dStage.apply_local）。
func tweaked(tweak: Dictionary) -> Hd2dLightPreset:
	if tweak.is_empty():
		return self
	var result: Hd2dLightPreset = mix(self, self, 0.0)
	result.key = key
	result.sun_color = sun_color * Hd2dSceneDesc.color(tweak, "sun_tint", Color.WHITE)
	result.sun_energy = sun_energy * Hd2dSceneDesc.number(tweak, "sun_energy_scale", 1.0)
	result.ambient_color = ambient_color * Hd2dSceneDesc.color(tweak, "ambient_tint", Color.WHITE)
	result.ambient_energy = (
		ambient_energy * Hd2dSceneDesc.number(tweak, "ambient_energy_scale", 1.0)
	)
	result.exposure = exposure * Hd2dSceneDesc.number(tweak, "exposure_scale", 1.0)
	return result


## LUT 的稳定美术 ID（hd2d-city.md §4.7）；素材未到时由舞台跳过。
func lut_id() -> StringName:
	return StringName("hd2d:light:%s" % key)


## 比重大的那张 LUT（混合预设取占多的一边；没混合就是 lut_id()）。
func lut_main() -> StringName:
	if lut_to == &"":
		return lut_id()
	return lut_from if lut_weight < 0.5 else lut_to


## 两套预设按 weight（0 为 a，1 为 b）线性混合：颜色、强度、太阳角度逐项插值，LUT 记下两边与比重由舞台混合；
## 阴影开关与键取比重大的一边。海上昼夜连续渐变用（Hd2dSeaDaylight）。
static func mix(a: Hd2dLightPreset, b: Hd2dLightPreset, weight: float) -> Hd2dLightPreset:
	var t: float = clampf(weight, 0.0, 1.0)
	var near: Hd2dLightPreset = a if t < 0.5 else b
	var result: Hd2dLightPreset = Hd2dLightPreset.new()
	result.key = near.key
	result.shadows = near.shadows
	result.sun_color = a.sun_color.lerp(b.sun_color, t)
	result.sun_energy = lerpf(a.sun_energy, b.sun_energy, t)
	result.sun_pitch_degrees = lerpf(a.sun_pitch_degrees, b.sun_pitch_degrees, t)
	result.sun_yaw_degrees = lerpf(a.sun_yaw_degrees, b.sun_yaw_degrees, t)
	result.ambient_color = a.ambient_color.lerp(b.ambient_color, t)
	result.ambient_energy = lerpf(a.ambient_energy, b.ambient_energy, t)
	result.background_color = a.background_color.lerp(b.background_color, t)
	result.fog_color = a.fog_color.lerp(b.fog_color, t)
	result.glow_threshold = lerpf(a.glow_threshold, b.glow_threshold, t)
	result.exposure = lerpf(a.exposure, b.exposure, t)
	result.sprite_tint = a.sprite_tint.lerp(b.sprite_tint, t)
	result.lut_from = a.lut_main()
	result.lut_to = b.lut_main()
	result.lut_weight = t
	return result
