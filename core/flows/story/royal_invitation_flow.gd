# K11 王宫邀请公共标志B17的原生置位（#236）。中文MAIN SHA5854c3fc：
# 请客2B048..2B071：D5E=0且(D62&3)≠0且(D62&4)=0 → 2AF56对白 → OR D62,2；不抽随机。
# 码头2DB31..2DBB2：同一门再比港口元数据+15低3位与主角+31低4位，相同才对白并OR 2。
# 对白409“聽說……”→410+(主角+31&0Fh)君主名→416“好像正在找你”逐条追加到同一页，
# 再经490B等待一次。B17在等待之后写入，取消等待不影响写入，读档则不写。
class_name RoyalInvitationFlow
extends RefCounted

const MESSAGE_HEARD: int = 409
const MESSAGE_RULER_BASE: int = 410
const MESSAGE_LOOKING: int = 416


## 请客的邀请段。未通过门（含进行中任务的2AE01分支）返回invited=false，由调用方处理。
static func pub(ctx: FlowContext) -> FlowResult:
	if not TaskRules.invitation_armable(ctx.state):
		return _not_invited()
	return await _announce(ctx)


## 普通港码头入口的邀请段（补给港另走处理器，不经此门）。
static func harbor(ctx: FlowContext, port: int) -> FlowResult:
	if not TaskRules.invitation_armable(ctx.state):
		return _not_invited()
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	var location: PortLocation = NationDomain.location(ctx.state, port)
	if hero == null or location == null:
		return _not_invited()
	# 中文2DB66..2DB7E：(港口+15 AND 7) XOR 主角+31，再TEST 0Fh。
	if (((location.nation_id & 7) ^ hero.nation_id) & 15) != 0:
		return _not_invited()
	return await _announce(ctx)


static func _announce(ctx: FlowContext) -> FlowResult:
	var owner: GameState = ctx.state
	var hero: Person = owner.person(owner.player.hero_id)
	if hero == null:
		return _not_invited()
	var services: Services = ctx.services
	var clock: Calendar = owner.calendar
	var calendar: CalendarService = services.calendar
	for code: int in [MESSAGE_HEARD, MESSAGE_RULER_BASE + (hero.nation_id & 15), MESSAGE_LOOKING]:
		await ctx.ui.append_text(TaskUi.text(code))
		if (
			ctx.state != owner
			or ctx.services != services
			or owner.calendar != clock
			or services.calendar != calendar
		):
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	await ctx.ui.wait_continue()
	if (
		ctx.state != owner
		or ctx.services != services
		or owner.calendar != clock
		or services.calendar != calendar
	):
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	StoryVars.new(owner.story, "public").set_flag("flag_17", true)
	var result: FlowResult = FlowResult.make()
	result.data["invited"] = true
	return result


static func _not_invited() -> FlowResult:
	var result: FlowResult = FlowResult.make()
	result.data["invited"] = false
	return result
