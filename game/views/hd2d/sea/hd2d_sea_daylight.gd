# 海上昼夜连续渐变（用户 2026-11-07）：规则仍按 ScenePaletteRules 每 12 tick 一段选色表，画面不再在段界瞬间换预设。
# 画面时刻 clock 是连续的 tick 数（0–72），每帧以“一 tick 时长走一 tick”的速度追上规则 tick，补间中也在走；
# 光照在相邻两段预设的中心时刻之间平滑插值：夜 0（= 72）、晨 18、昼 36、昏 54。
# 暴风雨、雾等天气强制的预设另按 WEATHER_SECONDS 秒渐入渐出，叠在昼夜光照上。港口夜灯随夜晚程度渐亮渐暗。
class_name Hd2dSeaDaylight
extends RefCounted

const TICKS_PER_DAY: float = 72.0
## 各时段预设的中心时刻（tick）；两两之间平滑插值，最后一项回到夜晚
const CENTERS: Array[float] = [0.0, 18.0, 36.0, 54.0, 72.0]
const KEYS: Array[StringName] = [&"night", &"morning", &"day", &"evening", &"night"]
## 天气强制预设渐入、渐出的时长（秒）
const WEATHER_SECONDS: float = 1.5
## 画面时刻与规则 tick 差得比这多（读档、进出港）就直接对上
const SNAP_TICKS: float = 6.0
## 时刻变化小于这么多（tick）不重算光照
const CLOCK_EPSILON: float = 0.02

## 画面时刻（tick，0–72）；负数表示还没对上过
var clock: float = -1.0
## 正在渐入或渐出的天气预设键（storm、fog）；空为没有
var weather: StringName = &""
var weather_weight: float = 0.0
## 本次更新是否直接对上（光照也要立刻到位）
var snapped: bool = false
## 光照预设表（{"presets": …}），由视图给
var presets: Dictionary = {}
var _cache: Dictionary = {}
var _shown_clock: float = -1.0
var _shown_weight: float = -1.0


## 海上天气对应的强制预设：暴风雨、雾；其余为空。
static func forced_key(sea_weather: StringName) -> StringName:
	return sea_weather if sea_weather in [&"storm", &"fog"] else &""


## 每帧：画面时刻追规则 tick，天气比重靠向目标；返回光照要不要重算。step_seconds 为 0（关动画）时直接对上。
func advance(delta: float, tick: int, step_seconds: float, forced: StringName) -> bool:
	# RC-443：逐帧日志分段 sea_daylight（日志关着时不记）
	var started: int = FrameLog.begin()
	var result: bool = _advance_body(delta, tick, step_seconds, forced)
	FrameLog.lap(&"sea_daylight", started)
	return result


func _advance_body(delta: float, tick: int, step_seconds: float, forced: StringName) -> bool:
	snapped = false
	var target: float = fposmod(float(tick), TICKS_PER_DAY)
	var gap: float = fposmod(target - clock + TICKS_PER_DAY * 0.5, TICKS_PER_DAY)
	gap -= TICKS_PER_DAY * 0.5
	if clock < 0.0 or step_seconds <= 0.0 or absf(gap) > SNAP_TICKS:
		clock = target
		snapped = true
	else:
		var reach: float = delta / step_seconds
		clock = fposmod(clock + clampf(gap, -reach, reach), TICKS_PER_DAY)
	_ease_weather(delta, forced, step_seconds <= 0.0 or snapped)
	var changed: bool = (
		snapped
		or absf(clock - _shown_clock) >= CLOCK_EPSILON
		or not is_equal_approx(weather_weight, _shown_weight)
	)
	if changed:
		_shown_clock = clock
		_shown_weight = weather_weight
	return changed


func _ease_weather(delta: float, forced: StringName, instant: bool) -> void:
	var goal: float = 1.0 if forced != &"" and forced == weather else 0.0
	if forced != &"" and weather == &"":
		weather = forced
		goal = 1.0
	if instant:
		weather_weight = goal
	else:
		weather_weight = move_toward(weather_weight, goal, delta / WEATHER_SECONDS)
	# 换了一种天气：旧的先渐出到 0，再换新的渐入
	if weather_weight <= 0.0 and weather != forced:
		weather = forced
		if instant and forced != &"":
			weather_weight = 1.0


## 当前时刻落在哪两段预设之间：[前一段键, 后一段键, 比重（已平滑）]。
func phase() -> Array:
	for index: int in CENTERS.size() - 1:
		var start: float = CENTERS[index]
		var end: float = CENTERS[index + 1]
		if clock <= end:
			var t: float = smoothstep(0.0, 1.0, (clock - start) / (end - start))
			return [KEYS[index], KEYS[index + 1], t]
	return [KEYS[0], KEYS[0], 0.0]


## 夜晚程度 0–1：夜晚中心为 1，晨、昏中心为 0；暴风雨、雾等天气盖住时按比重减弱（原来天气预设下不点灯）。
func night_amount() -> float:
	return amount(&"night")


## 取指定时段的连续权重。强制天气渐入时，地区日照和夜色都随之淡出。
func amount(key: StringName) -> float:
	var parts: Array = phase()
	var from: StringName = parts[0]
	var to: StringName = parts[1]
	var t: float = parts[2]
	var amount: float = 0.0
	if from == key:
		amount = 1.0 - t
	elif to == key:
		amount = t
	return amount * (1.0 - weather_weight)


## 混合后的光照预设：昼夜两段插值，再按比重叠上天气预设。
func preset() -> Hd2dLightPreset:
	var parts: Array = phase()
	var from: StringName = parts[0]
	var to: StringName = parts[1]
	var t: float = parts[2]
	var result: Hd2dLightPreset = Hd2dLightPreset.mix(_preset(from), _preset(to), t)
	if weather != &"" and weather_weight > 0.0:
		result = Hd2dLightPreset.mix(result, _preset(weather), weather_weight)
	return result


func _preset(key: StringName) -> Hd2dLightPreset:
	if not _cache.has(key):
		_cache[key] = Hd2dLightPreset.from_desc(presets, key)
	return _cache[key]


## 海上光照预设：lights（light_presets.json）的各键，被 scene（sea.json）lights 段的同名键整项覆盖（demo 的航行光照）。
static func merged_presets(lights: Dictionary, scene: Dictionary) -> Dictionary:
	var merged: Dictionary = Hd2dSceneDesc.section(lights, "presets").duplicate()
	var sea: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.section(scene, "lights"), "presets")
	for key: Variant in sea:
		merged[key] = sea[key]
	return {"presets": merged}


static func prepare_luts(stage: Hd2dStage) -> void:
	# 日常航行的四组昼夜色表，在海图搭建时后台预混合，暴风和雾仍按需生成。
	for i: int in KEYS.size() - 1:
		var a := StringName("hd2d:light:%s" % KEYS[i])
		var b := StringName("hd2d:light:%s" % KEYS[i + 1])
		stage.prepare_pair(a, b)
