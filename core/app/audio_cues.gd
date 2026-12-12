# DEC-SFX：中文0EA04的CA4 bit08门；0EA88清除始终执行。
class_name AudioCues
extends RefCounted


static func sfx(ctx: FlowContext, id: int) -> void:
	sfx_for_state(ctx.state, ctx.events, id)


static func sfx_for_state(state: GameState, events: EventBus, id: int) -> void:
	if state.settings.enabled_option_3:
		events.emit(&"audio.sfx", {"id": id})


static func sfx_clear(ctx: FlowContext) -> void:
	ctx.events.emit(&"audio.sfx_clear")


static func resume_storm(ctx: FlowContext) -> void:
	if ctx.state.voyage.anomaly == 1:
		sfx(ctx, 4)


# 动画/音效等待由表现层提供；核心无SceneTree、时钟与平台依赖。
static func wait(ctx: FlowContext, irq: int) -> void:
	if ctx.sfx_wait.is_valid():
		await ctx.sfx_wait.call(irq)


# 中文20E14：仅供入港结算逐人升级调用，不能挂在共享add_experience上。
# 一个角色即便跨多级也只响一次；升级生产者仍由原入港合同负责。
static func port_level_up(ctx: FlowContext) -> void:
	sfx(ctx, 5)
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var clock: Calendar = ctx.state.calendar
	await wait(ctx, 97)
	if ctx.state == owner and ctx.services == services and owner.calendar == clock:
		sfx_clear(ctx)


static func combat_phase(ctx: FlowContext, cue: StringName, data: Dictionary) -> void:
	if ctx.combat_presentation.is_valid():
		await ctx.combat_presentation.call(cue, data)
