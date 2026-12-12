# K13 AP-3：中文266CF设置循环；26632饱和步进，CA5不在五项中。
# DEC-OPTIONS-HIDDEN（产品差异，2026-10-24）：“表示效果”（第 0 行）与“滑鼠灵敏度”（第 2 行）不进界面，
# 存档里的原值照旧保存与恢复。鼠标速度交给系统设置。
# RC-260（用户 11-09 选方案 B）：不再列原版“调低/调高”成对的菜单。城内、海上、标题三处“环境设定”都打开
# 现代设置面板的“游戏”页，背景音乐开关在“声音”页；面板经 apply 改存档里这三项，数值范围与含义不变。
class_name OptionsFlow
extends RefCounted

## 面板能改的存档字段：音乐开关（CA4 第 1 行）、镜头跟船（scroll_range 0–10）、自动航行快慢（sea_delay 0–10）。
const FIELDS: Array[String] = ["enabled_option_2", "scroll_range", "sea_delay"]
const GAUGE_MAX: int = 10


static func run(ctx: FlowContext) -> FlowResult:
	var owner: GameState = ctx.state
	await ctx.ui.open_settings()
	if ctx.state != owner:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	return FlowResult.make()


## RC-260：设置面板改存档里的一项。数值夹到原版 0–10（26632 饱和步进）；音乐开关照原版守卫与副作用。
static func apply(ctx: FlowContext, field: String, value: Variant) -> void:
	var settings: SessionSettings = ctx.state.settings
	match field:
		"enabled_option_2":
			var on: bool = false
			if value is bool:
				on = value
			_set_music(ctx, on)
		"scroll_range", "sea_delay":
			var number: int = 0
			if value is int:
				number = value
			settings.set(field, clampi(number, 0, GAUGE_MAX))
		_:
			Diagnostics.warn(&"options.unknown_field", {"field": field})


static func _set_music(ctx: FlowContext, on: bool) -> void:
	var settings: SessionSettings = ctx.state.settings
	if settings.enabled_option_2 == on:
		return
	# 中文265DC/265E3在XOR前守卫；缺查询时保留原设置。
	if not ctx.music_can_toggle.is_valid():
		Diagnostics.warn(&"audio.toggle_query_missing")
		return
	var can_toggle: bool = ctx.music_can_toggle.call()
	if not can_toggle:
		return
	settings.enabled_option_2 = on
	ctx.events.emit(&"audio.option_changed", {"music": on})
	# 中文265C5：关音乐同时清效果音；重新打开只续播现存暴风雨。
	if on:
		AudioCues.resume_storm(ctx)
	else:
		AudioCues.sfx_clear(ctx)


## APP-11 中文26582：三行刻度按原值换算成 0–100 再交给 1000:92F7 画条。
## 第 2 行 100*CA8/4，第 3 行 100*CA9/10（IDIV 截断），第 4 行 10*CA6；92F7 再夹到 0–100。
static func gauge(settings: SessionSettings, row: int) -> int:
	var percent: int = 0
	match row:
		2:
			@warning_ignore("integer_division")
			percent = 100 * settings.mouse_speed / 4
		3:
			@warning_ignore("integer_division")
			percent = 100 * settings.scroll_range / 10
		4:
			percent = 10 * settings.sea_delay
	return clampi(percent, 0, 100)
