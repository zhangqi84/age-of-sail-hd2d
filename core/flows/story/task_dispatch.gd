# CH387B5/38908：定域选择+执行；王宫21个人先，不能套通用建筑公共先。
class_name TaskDispatch
extends RefCounted

## 商会委托的接受、交差入口（town_activity_6）。
const GUILD_SELECTOR: int = 6


static func run(
	ctx: FlowContext, service: StoryService, port: int, selector: int, scope: String
) -> FlowResult:
	var state: GameState = ctx.state
	var services: Services = ctx.services
	var mark: Dictionary = watch(state, scope)
	var phase: int = state.story.public_phase if scope == "public" else state.story.personal_phase
	var trigger: Dictionary = {
		"kind": "town_context",
		"params": {"port": {"kind": "port", "_id": port}, "activity": "town_activity_%d" % selector}
	}
	var result: FlowResult = FlowResult.make()
	StoryVars.new(state.story, scope).enter()
	result.data["matched"] = false
	if service.scripts.is_empty():
		service._warn_once(&"story.catalog_unwired")
	for descriptor: Dictionary in service.scripts:
		if (
			descriptor["pack"] != "original"
			or not StoryHookFlow._hero_matches(ctx, descriptor, scope)
		):
			continue
		var script: Dictionary = descriptor["script"]
		var entries: Array = script["entries"]
		var entry: Dictionary = EntrySelector.select(
			entries, scope, phase & 255, phase >> 8, trigger, state.settings.enabled_option_6
		)
		if not entry.is_empty():
			service._seed(ctx, scope)
			service.runner.current_port = port
			# RC-231：商会委托是店员对白，不是剧情演出；留在设施画面和对白框里。
			service.runner.in_facility = (
				selector == GUILD_SELECTOR
				and scope == "public"
				and ctx.services.economy.active_facility() != null
			)
			result = await service.runner.run(ctx, script, entry)
			service.runner.in_facility = false
			result.data["matched"] = true
			if ctx.state != state or ctx.services != services:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		break
	report(ctx, mark, port)
	return result


## B1 委托卡片：交差前记下公共委托种类、投影（完成后任务变量会清掉）与现金。只看公共委托；其余返回空。
static func watch(state: GameState, scope: String) -> Dictionary:
	if scope != "public":
		return {}
	return {
		"before": state.story.public_phase & 255,
		"snapshot": TaskRules.current(state),
		"money": state.player.money,
	}


## 公共委托由非 0 变 0 时发 story.task_completed；报酬按这次前后的现金差算（拒绝、放弃、逾期为 0，卡片不出）。
## 商会交差（TaskDispatch.run）与进建筑领奖（RC-197：商品输送在起点交易所交差走建筑钩子）共用。
static func report(ctx: FlowContext, mark: Dictionary, port: int) -> void:
	var before: int = mark.get("before", 0)
	if before == 0 or ctx.state.story.public_phase & 255 != 0:
		return
	var money: int = mark.get("money", 0)
	var reward: int = maxi(0, IntOps.s32(ctx.state.player.money) - IntOps.s32(money))
	var snapshot: Dictionary = mark.get("snapshot", {})
	ctx.events.emit(
		&"story.task_completed",
		{"task": before, "port": port, "snapshot": snapshot, "reward": reward}
	)
