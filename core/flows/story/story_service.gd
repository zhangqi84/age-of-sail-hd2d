# K11 ST-2/3：首匹配分派、公共拦截、扩展后置；任务/周期/战斗钩子另批。
class_name StoryService
extends RefCounted
var scripts: Array[Dictionary] = []
var runner: EventRunner = EventRunner.new()
## C4：剧情与设施对白的说话人、站位、名牌统一解析（说话人表由 StoryCatalog 从 events/stage.json 装入）。
var stage: StageResolver = StageResolver.new()
var _warned: Dictionary[StringName, bool] = {}
var _state: GameState
## TIME-3：读档采用后待补做一次当日海上剧情检查（非存档状态）。
var _rerun_after_load: bool = false


func _init() -> void:
	runner.stage = stage


func bind_state(state: GameState) -> void:
	_state = state
	if runner.last_ending_state != state:
		runner.last_ending_state = null
		runner.last_ending_node = ""


func get_route_progress() -> RouteProgress:
	return RouteRules.project(
		_state, runner.last_ending_node if runner.last_ending_state == _state else ""
	)


func list_tasks(port_id: int) -> Array[TaskOffer]:
	return TaskRules.offers(_state, port_id)


func run_task_accept(ctx: FlowContext, port_id: int) -> FlowResult:
	return await TaskEntryFlow.accept(ctx, self, port_id)


func run_task_report(ctx: FlowContext, port_id: int) -> FlowResult:
	return await TaskDispatch.run(ctx, self, port_id, 6, "public")


func run_palace_tasks(ctx: FlowContext, port_id: int) -> FlowResult:
	return await TaskEntryFlow.palace(ctx, self, port_id)


## #236 中文2B048..2B071：请客回答之后的王宫邀请段，通过门才对白并置B17。
func run_pub_invitation(ctx: FlowContext) -> FlowResult:
	return await RoyalInvitationFlow.pub(ctx)


## #236 中文2DB31..2DBB2：普通港码头入口的王宫邀请检测（另比港口国籍）。
func run_harbor_invitation(ctx: FlowContext, port_id: int) -> FlowResult:
	return await RoyalInvitationFlow.harbor(ctx, port_id)


## #75 / 中文战前同族绑定，MOD10:EFFECTIVE:R05：先个人A1再公共A1。
func run_pre_battle_hooks(ctx: FlowContext, battle: BattleSetup) -> FlowResult:
	var opponent_uid: int = battle.defender_fleet_uid
	if opponent_uid == ctx.state.player_fleet().uid:
		opponent_uid = battle.attacker_fleet_uid
	var opponent: Fleet = ctx.state.fleet(opponent_uid)
	if opponent == null:
		Diagnostics.warn(&"story.battle_opponent_missing")
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	for scope: String in ["personal", "public"]:
		StoryVars.new(ctx.state.story, scope).write("v60", opponent.admiral_id)
	return await StoryHookFlow.run(ctx, self, "battle_before", ["personal", "public"])


## #75 / 16040清算后公共A2→个人A2；使用各bank当时V60，不重新播写对手。
func run_post_battle_hooks(ctx: FlowContext, _outcome: BattleOutcome) -> FlowResult:
	return await StoryHookFlow.run(ctx, self, "battle_after", ["public", "personal"])


## #75 / EN2052F：仅海上日函数入口A0，不是午夜/月/年的业务步骤。
func run_periodic_hooks(ctx: FlowContext) -> FlowResult:
	if ctx.state.world.current_port_id >= 0:
		return FlowResult.make()
	return await StoryHookFlow.run(ctx, self, "sea_day", ["personal"])


## #75 / 中文204BA：海上日入口而非午夜表。标记用已有可存档runtime_slots，旧档默认未见。
## 不占用原64个变量；三项日期独立存储，避免年份打包的WORD回绕。
static func adopt_current_day(state: GameState) -> void:
	var bank: StoryVars = StoryVars.new(state.story, "system:sea_day_entry")
	bank.write("seen", 1)
	bank.write("year", state.calendar.year_offset)
	bank.write("month", state.calendar.month)
	bank.write("day", state.calendar.day)


## TIME-3 / 中文1B43A..1B47C：读档成功后外层从1B445重进月、日循环，204C0在海上时以A0
## 重做当日海上剧情检查，没有同日去重。只在采用时位于海上才请求；不入档，只补一次。
func request_load_rerun(state: GameState) -> void:
	_rerun_after_load = state.world.current_port_id < 0


func run_sea_day_entry(ctx: FlowContext, advancing_day: bool = false) -> FlowResult:
	var bank: StoryVars = StoryVars.new(ctx.state.story, "system:sea_day_entry")
	var clock: Calendar = ctx.state.calendar
	var reload: bool = _rerun_after_load
	_rerun_after_load = false
	if (
		not reload
		and bank.read("seen") == 1
		and bank.read("year") == clock.year_offset
		and bank.read("month") == clock.month
		and bank.read("day") == clock.day
	):
		return FlowResult.make()
	adopt_current_day(ctx.state)  # 提交后再await；取消/读档不回滚、不能重入重复A0。
	if (
		ctx.state.world.current_port_id >= 0
		or (not reload and not advancing_day and clock.tick != 0)
	):
		return FlowResult.make()  # 午间离港只采用当日，不补跑A0；读档重进日循环例外。
	var result: FlowResult = await run_periodic_hooks(ctx)
	result.data["sea_day_hook_ran"] = true
	return result


## MOD10 中文15B84..15DDF：流放/褫夺只重置公共章、节与16..18旗标。
func reset_battle_diplomacy_story(ctx: FlowContext) -> void:
	ctx.state.story.public_phase = 0
	var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
	for index: int in range(16, 19):
		bank.set_flag("flag_%d" % index, false)


func run_building_hooks(ctx: FlowContext, port: int, building: int) -> FlowResult:
	var trigger: Dictionary = {
		"kind": "town_context",
		"params": {"port": {"kind": "port", "_id": port}, "activity": "town_activity_%d" % building}
	}
	# RC-197：在建筑里交差（如商品输送在起点交易所领奖）不经商会的 TaskDispatch，同样要发委托完成事件。
	var owner: GameState = ctx.state
	var mark: Dictionary = TaskDispatch.watch(owner, "public")
	var result: FlowResult = await run_trigger(ctx, trigger)
	if ctx.state == owner and result.kind != FlowResult.Kind.LOAD_REQUESTED:
		TaskDispatch.report(ctx, mark, port)
	return result


func run_port_entry_hooks(ctx: FlowContext, port: int) -> FlowResult:
	# TODO(needs-research): R03只核建筑实际context；新到港不能擅造某建筑selector。
	# 原版目录无port_entry入口；保留此显式钩子给已声明的扩展事件和后续K13联接。
	_warn_once(&"story.port_entry_context_unverified")
	return await run_trigger(
		ctx, {"kind": "port_entry", "params": {"port": {"kind": "port", "_id": port}}}
	)


func run_trigger(ctx: FlowContext, trigger: Dictionary) -> FlowResult:
	if scripts.is_empty():
		_warn_once(&"story.catalog_unwired")
		return FlowResult.make()
	var result: FlowResult = FlowResult.make()
	var normal_return: bool = true
	# MOD09:R03 建筑公共先于个人，公共V63非零阻断个人；主体拒绝不会选择第二条。
	for scope: String in ["public", "personal"]:
		var bank: StoryVars = StoryVars.new(ctx.state.story, scope)
		bank.enter()
		for descriptor: Dictionary in scripts:
			if descriptor["pack"] != "original":
				continue
			var hero_id: int = descriptor["hero_id"]
			if (
				(scope == "public" and hero_id != -1)
				or (scope == "personal" and hero_id != ctx.state.player.hero_id)
			):
				continue
			var phase: int = (
				ctx.state.story.public_phase
				if scope == "public"
				else ctx.state.story.personal_phase
			)
			var script: Dictionary = descriptor["script"]
			var entries: Array = script["entries"]
			var selected: Dictionary = EntrySelector.select(
				entries,
				scope,
				phase & 255,
				phase >> 8,
				trigger,
				ctx.state.settings.enabled_option_6
			)
			if not selected.is_empty():
				_seed(ctx, scope)
				runner.current_port = _port(trigger)
				result = await runner.run(ctx, script, selected)
				if result.kind != FlowResult.Kind.OK:
					return result
				normal_return = normal_return and result.data.get("normal_return", true)
			break
		var intercept: Variant = StoryVars.new(ctx.state.story, "public").read("v63")
		if not intercept is int:
			Diagnostics.warn(&"story.interception_not_numeric")
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		if scope == "public" and intercept != 0:
			break
	# 扩展后置，独立bank/phase和ext随机；不能抢原版首匹配入口。
	for descriptor: Dictionary in scripts:
		var pack: String = descriptor["pack"]
		if pack == "original":
			continue
		var hero_id: int = descriptor.get("hero_id", -1)
		if hero_id >= 0 and hero_id != ctx.state.player.hero_id:
			continue
		var script: Dictionary = descriptor["script"]
		var entries: Array = script["entries"]
		for scope: String in ["public", "personal"]:
			var bank_scope: String = pack + ":" + scope
			var bank: StoryVars = StoryVars.new(ctx.state.story, bank_scope)
			var phase: int = bank.read("__phase")
			var selected: Dictionary = EntrySelector.select(
				entries, scope, phase & 255, phase >> 8, trigger, true, false
			)
			if not selected.is_empty():
				runner.current_port = _port(trigger)
				var extension_result: FlowResult = await runner.run(
					ctx, script, selected, bank_scope
				)
				if extension_result.kind != FlowResult.Kind.OK:
					return extension_result
	result.data["normal_return"] = normal_return
	return result


## MOD09 global-v2 native/dispatch-caller-contracts bank.seed：32位回绕，公共不含tick。
func _seed(ctx: FlowContext, scope: String) -> void:
	# TODO(needs-research): Windows43F830/43F9F0播种与DOS38680/387D6未证等价，
	# hero+26/+24字段亦缺DOS绑定；暂保留历史合同公式，不能称DOS已核。
	_warn_once(&"story.dispatch_seed_dos_pending")
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	if hero == null:
		_warn_once(&"story.hero_missing")
		return
	var value: int = IntOps.s16(hero.nav_exp) + IntOps.u8(hero.nav_level)
	value = IntOps.s32(value * ctx.state.calendar.year_offset)
	value = IntOps.s32(value * ctx.state.calendar.month)
	value = IntOps.s32(value + ctx.state.calendar.day)
	if scope == "personal":
		value = IntOps.s32(value + ctx.state.calendar.tick)
	ctx.rng.story.seed_state = IntOps.u32(value << 8)


## #309 契约24：请客后公共提示只读任务门，不借任务成交路径推进任务。
func run_pub_treat_hint(ctx: FlowContext, port_id: int) -> FlowResult:
	return await PubTreatHintFlow.run(ctx, port_id)


func _port(trigger: Dictionary) -> int:
	var params: Dictionary = trigger.get("params", {})
	var port: Dictionary = params.get("port", {})
	return port.get("_id", -1)


func _warn_once(key: StringName) -> void:
	if not _warned.has(key):
		_warned[key] = true
		Diagnostics.warn(key)
