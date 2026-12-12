# K13：中文20430建筑局部cost结算、2059A F0与20448休息门。
class_name PortFlow
extends RefCounted


static func run(session: GameSession) -> FlowResult:
	CitySideMenuFlow.bind(session)
	var ctx: FlowContext = session.ctx
	var owner: GameState = ctx.state
	var port_id: int = owner.world.current_port_id
	# APP-3 / 中文DE53在DF94调港口选择器205B6：开局（1C42C）、接受入港（2128C）、读档回港都经此入口。
	port_music(ctx)
	await SaveEntryFlow.autosave(session)
	if ctx.state != owner:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	while ctx.state == owner:
		# TIME-1：中文204FC..2050E港内同样在每次建筑行动前过环境门（天气/风流）。
		var environment: FlowResult = await ctx.services.calendar.prepare_action(ctx, false)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if environment.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
			return environment
		var walk: CityExit = await ctx.services.city.run_walk(ctx, port_id)
		if walk.kind == CityExit.Kind.INTERRUPTED:
			return walk.flow_result
		if walk.kind != CityExit.Kind.BUILDING:
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		var result: FlowResult = await visit(ctx, port_id, walk.building_id)
		if result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
			return result
		if result.data.get("resume_voyage", false):
			# 中文2CC1B..2CC51子命令已depart，不能再消耗食水。
			session.from_port = -1
			result.data["phase"] = "sea"
			return result
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


static func visit(ctx: FlowContext, port_id: int, building: int) -> FlowResult:
	var owner: GameState = ctx.state
	var opened: bool = is_open(building, owner.calendar.tick)
	var cost: ActionCost = ctx.services.city.begin_visit(ctx, opened)
	if cost == null:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var result: FlowResult = FlowResult.make()
	if opened:
		# 中文20986..20998：建筑1/5在剧情分派前请求13h/12h。
		if building in [1, 5]:
			ctx.events.emit(&"audio.music", {"track": 0x13 if building == 1 else 0x12})
		var shown: int = ctx.ui.presented
		result = await ctx.services.story.run_building_hooks(ctx, port_id, building)
		if ctx.state != owner or result.kind == FlowResult.Kind.LOAD_REQUESTED:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		# RC-357（DEC-MODERNIZE，主导 11-23 定甲）：剧情把设施拦下（原版 f8，如恩斯特 4.4 的长安码头）
		# 又一句话都没说时，原版人回门外、没有任何提示；补一张通用短讯。进门耗时照原版照扣。
		if (
			result.kind == FlowResult.Kind.OK
			and building != 4
			and not result.data.get("normal_return", true)
			and ctx.ui.presented == shown
		):
			ctx.events.emit(&"story.building_blocked", {"port_id": port_id, "building": building})
		# 中文209DE/209E4依据原生返回，V63只用于公共→个人短路；
		# 旅馆209E8是默认设施例外，不再错误增加私有V63门。
		if (
			result.kind == FlowResult.Kind.OK
			and (building == 4 or result.data.get("normal_return", true))
		):
			result = await default_facility(ctx, port_id, building)
	else:
		await ctx.ui.show_text(TextRef.ui("city.closed"))
	if ctx.state != owner or result.kind == FlowResult.Kind.LOAD_REQUESTED:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	# 原R3+2在begin_visit已抽取且不退；就寝把消费点推进到日末，
	# 不能先跨日再读rest，否则日结会清掉该标志。
	if owner.daily.action_condition_128:
		cost = ActionCost.make(ActionCost.Kind.CITY_REST, 0, &"city.rest")
	elif result.data.has("rest_ticks"):
		# RC-266：休息到指定时刻，本次进门的耗时换成到目标时刻的 tick 数，照常逐边界推进。
		var ticks: int = result.data["rest_ticks"]
		cost = ActionCost.make(ActionCost.Kind.CUSTOM, ticks, &"city.rest_until")
	if result.data.get("resume_voyage", false):
		var leave: CityExit = await ctx.services.city.leave_port(ctx, cost)
		if leave.kind != CityExit.Kind.TO_SEA:
			return leave.flow_result
		return result
	if result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
		return result
	# 中文20AA4..20AAC：普通建筑返回且仍在港才恢复港口选择器205B6。
	if opened:
		port_music(ctx)
	var advanced: FlowResult = await ctx.services.calendar.run_advance(ctx, cost)
	return advanced if advanced.kind != FlowResult.Kind.OK else result


## 中文205B6港口选择器：普通港按交易区查表（10+区域），补给港0Fh；不在港不请求。
static func port_music(ctx: FlowContext) -> void:
	var current_port: int = ctx.state.world.current_port_id
	# 现代不在港为-1（与VoyageService、SaveEntryFlow一致）；普通/补给港按原版序号区分（R9）。
	if current_port == -1:
		return
	var requests: Array[int] = [10, 10, 10, 11, 12, 11, 11, 11, 11, 11, 12, 13, 14, 14]
	var request: int = 15
	if NationDomain.ordinal(ctx.data, current_port) < NationDomain.REGULAR_PORTS:
		var port: PortState = ctx.state.port(current_port)
		if port != null and port.trade_region_id >= 0 and port.trade_region_id < requests.size():
			request = requests[port.trade_region_id]
		else:
			Diagnostics.warn(&"audio.port_selector_invalid")
			return
	# 原创配乐轮换（用户 2026-11-22）：表现层按港口、交易区挑候选曲；只加事件字段，不改选曲表、不取随机数。
	ctx.events.emit(&"audio.music", {"track": request, "port_id": current_port})


static func default_facility(ctx: FlowContext, port_id: int, building: int) -> FlowResult:
	if building < 0 or building >= FacilityMenuFlow.BUILDINGS.size():
		return FlowResult.make()
	var facility: StringName = FacilityMenuFlow.BUILDINGS[building]
	var owner: GameState = ctx.state
	var admitted: bool = await allowed(ctx, port_id, building)
	if ctx.state != owner:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	if not admitted:
		return FlowResult.make()
	if building == 7:
		return await NotableFacilityFlow.run(ctx, port_id)
	if building == 3 and NationDomain.ordinal(ctx.data, port_id) >= NationDomain.REGULAR_PORTS:
		facility = &"supply_port"
	return await FacilityMenuFlow.run(ctx, facility, port_id)


## 中文209FC..20A8F，个人关系而非国家间关系。关系不足时R3非0或R100不超过关系+20
## 只给警告838后照常进入；否则207C1敌对事件，事后跳过设施（#318）。
static func allowed(ctx: FlowContext, port_id: int, building: int) -> bool:
	var location: PortLocation = NationDomain.location(ctx.state, port_id)
	var fame: HeroFame = NationDomain.fame(ctx.state)
	if location == null or fame == null:
		ctx.services.economy.warn_unwired(&"app.facility_relation_missing")
		return false
	var nation: int = location.nation_id
	if building == 5:
		return await palace_allowed(ctx, nation, fame)
	if building in [7, 3, 10] or nation == NationDomain.PIRATES:
		return true
	if nation < 0 or nation >= fame.relations.size():
		ctx.services.economy.warn_unwired(&"app.facility_relation_missing")
		return false
	var relation: int = fame.relations[nation]
	if relation >= HostileEntryRules.SAFE_RELATION:
		return true
	if (
		ctx.rng.main.roll(3, &"app.city.hostile_gate") == 0
		and ctx.rng.main.roll(100, &"app.city.hostile_event") > relation + 20
	):
		await HostileEntryFlow.port_event(ctx, nation)
		return false
	await HostileEntryFlow.warn(ctx, nation)
	return true


static func palace_allowed(ctx: FlowContext, nation: int, fame: HeroFame) -> bool:
	if nation < 0 or nation >= fame.relations.size():
		ctx.services.economy.warn_unwired(&"app.palace_relation_missing")
		return false
	var relation: int = fame.relations[nation]
	# 中文2FCAA严格>80；等于80仍抽，和普通设施不同。
	if (
		relation <= HostileEntryRules.SAFE_RELATION
		and ctx.rng.main.roll(100, &"app.palace.hostile_gate") > relation
	):
		await HostileEntryFlow.palace_event(ctx, nation)
		return false
	var hero: Person = ctx.services.economy.hero()
	if hero == null:
		return false
	var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
	if fame.rank != 0 or hero.nation_id == NationDomain.PIRATES:
		return true
	if hero.nation_id == nation and (bank.flag("flag_17") or bank.flag("flag_18")):
		return true
	await ctx.ui.show_text(FacilityText.message(84))
	return false


## 中文208FC..20960，原12类的营业资格。不存在的建筑不猜开放。
static func is_open(building: int, tick: int) -> bool:
	match building:
		0, 2, 5, 6, 8:
			return tick >= 12 and tick < 60
		1:
			return tick < 12 or tick >= 24
		3, 4, 7:
			return true
		9:
			return (tick >= 6 and tick < 9) or (tick >= 24 and tick < 60)
		10:
			return tick >= 12
		11:
			return tick >= 48
	return false
