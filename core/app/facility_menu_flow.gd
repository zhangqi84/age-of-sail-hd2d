# K13 MOD11父层，中文MAIN SHA5854c3fc；精确绑定见本批补证。
# 普通父层只认选择器FF，不以子函数AX决定退出；港口/补给港保留完整AX。
# 中文旅馆2DFB7认selector2就寝（英文selector0，不能按旧表错配）；
# 造船厂认daily.action_condition_2；占卜费用在既有子流程先扣，不再重复扣。
# LOAD使旧owner失效必须卸栈；其他终止结果保存到本地尾部后交外层。
class_name FacilityMenuFlow
extends RefCounted

const BUILDINGS: Array[StringName] = [
	&"market",
	&"pub",
	&"shipyard",
	&"harbor",
	&"lodge",
	&"palace",
	&"guild",
	&"scholar",
	&"bank",
	&"item_shop",
	&"church",
	&"fortune"
]
const COMMANDS: Dictionary = {
	&"market": [&"buy", &"sell", &"invest", &"rate"],
	&"pub": [&"recruit_crew", &"dismiss_crew", &"treat", &"meet", &"waitress", &"gamble"],
	&"shipyard": [&"new_ship", &"used_ship", &"repair", &"sell", &"remodel", &"invest"],
	&"harbor": [&"sail", &"supply", &"moor"],
	&"lodge": [&"gossip", &"port_info", &"check_in"],
	&"palace": [&"meet_ruler", &"defect", &"gold", &"ship"],
	&"guild": [&"job", &"country_info"],
	&"bank": [&"deposit", &"withdraw", &"borrow", &"repay"],
	&"item_shop": [&"buy", &"sell"],
	&"church": [&"pray", &"donate"],
	&"fortune": [&"life", &"career", &"love", &"mates"],
	&"supply_port": [&"sail", &"supply", &"rename"],
}
## 现代新增命令（不是原版菜单项），接在原版命令之后；原版表 COMMANDS 保持研究索引的 40+3 个。
## RC-266（DEC-LODGE-REST-UNTIL）：旅馆“休息到指定时刻”。
const MODERN_COMMANDS: Dictionary = {
	&"lodge": [&"rest_until"],
}


static func run(ctx: FlowContext, facility: StringName, port_id: int) -> FlowResult:
	if not COMMANDS.has(facility):
		# 建筑7在PortFlow.default_facility已转NotableFacilityFlow；到这里是调用方错误。
		Diagnostics.error(&"app.facility_unknown", {"facility": facility})
		return FlowResult.make()
	var economy: EconomyService = ctx.services.economy
	var owner: GameState = ctx.state
	if facility == &"shipyard" and not economy.can_enter_shipyard():
		return FlowResult.make()
	if facility == &"church" and not await _church_admits(ctx, port_id):
		return (
			FlowResult.make()
			if ctx.state == owner
			else FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		)
	if facility == &"harbor":
		# EN 2E55F..2E766：普通港Harbor入口预处理先于问候与菜单。
		var departure: FlowResult = await HarborDepartureFlow.run(ctx, port_id)
		if ctx.state != owner or departure.kind == FlowResult.Kind.LOAD_REQUESTED:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	economy.begin_facility(facility, port_id)
	if facility == &"harbor" and ctx.services.story != null:
		# 中文2DB31..2DBB2：离队劝阻之后、问候与菜单之前的王宫邀请检测（#236）。
		var invitation: FlowResult = await ctx.services.story.run_harbor_invitation(ctx, port_id)
		if ctx.state != owner or invitation.kind == FlowResult.Kind.LOAD_REQUESTED:
			economy.end_facility()
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	if facility == &"pub":
		# 中文2C885：进酒馆时决定本次女侍；父层mask可被视图反复只读查询，不再重算。
		economy.begin_pub(port_id)
	var result: FlowResult = await _loop(ctx, facility, port_id)
	# 结束的是旧服务实例，即使子命令读档也不能清掉新会话的设施。
	if facility == &"pub":
		economy.end_pub()
	economy.end_facility()
	if ctx.state != owner:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	return result


static func _loop(ctx: FlowContext, facility: StringName, port_id: int) -> FlowResult:
	var owner: GameState = ctx.state
	var pending: FlowResult = FlowResult.make()
	var commands: Array = COMMANDS[facility] + MODERN_COMMANDS.get(facility, [])
	# 缺口 #4 还原原版进门问候：王宫单独说完、确认后再出菜单；其余设施问候留在
	# 菜单上方，同时可选（不等按键，线 4 #946 让追加页活到下一次作答）。
	var greeting: TextRef = FacilityGreeting.of(ctx, facility, port_id)
	var greet_next: bool = greeting != null
	if greeting != null and facility == &"palace":
		greet_next = false
		await ctx.ui.show_text(greeting)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	while ctx.state == owner:
		if greet_next:
			# 原版只有港务所在补给、停泊等子命令取消回菜单时恢复问候（buildings.md）。
			ctx.ui.append_text(greeting)
			greet_next = facility in [&"harbor", &"supply_port"]
		var menu: MenuSpec = MenuSpec.make(StringName("facility." + facility))
		for index: int in commands.size():
			var command: StringName = commands[index]
			var option: MenuOption = MenuOption.make(
				index,
				TextRef.ui("facility.%s.%s" % [facility, command]),
				command_enabled(ctx, facility, command, port_id)
			)
			if not option.enabled:
				option.hint = FacilityLockReason.of(ctx, facility, command, port_id)
			if facility == &"pub" and command == &"waitress":
				# RC-173 现代化改动（DEC-MODERNIZE）：女侍每次进门收费，入口先标出价钱。
				option.note = TextRef.ui("pub.waitress_price", [PubWaitressFlow.ENTRY_FEE])
			if (
				facility == &"shipyard"
				and command == &"new_ship"
				and ShipyardDeliveryFlow.ready(ctx, port_id)
			):
				# A3 船-01（分镜 4.8）：本港订的船造好了，“造新船”行尾纸签“可领取”。
				option.note = TextRef.ui("facility.shipyard.ready")
			menu.options.append(option)
		var selected: Choice = await ctx.ui.choose(menu)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if selected.cancelled or selected.value == 255:
			await _farewell(ctx, facility, port_id)
			return pending
		if selected.value < 0 or selected.value >= commands.size():
			# 现代输入非法域不能模拟原版越表执行。
			Diagnostics.warn(&"app.facility_selector_invalid")
			continue
		var command: StringName = commands[selected.value]
		if not menu.options[selected.value].enabled:
			continue
		var result: FlowResult = await ctx.services.economy.run_facility_command(
			ctx, facility, command, port_id
		)
		if ctx.state != owner or result.kind == FlowResult.Kind.LOAD_REQUESTED:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
			pending = result
		if facility in [&"harbor", &"supply_port"] and result.value != 0:
			return result
		if facility == &"lodge" and (selected.value == 2 or result.data.has("rest_ticks")):
			return result
		if facility == &"shipyard" and ctx.services.economy.should_leave_shipyard():
			return result
		if facility == &"fortune" and result.data.get("leave_facility", false):
			return result
		if (
			facility == &"palace"
			and ctx.services.economy.hero_rank() == 9
			and owner.settings.enabled_option_1
		):
			# 中文2FE40..50：同一0F保存/终止入口，父准入条件保持。
			var terminal: FlowResult = FlowResult.make(FlowResult.Kind.GAME_OVER, 15)
			terminal.data["reason"] = "ending"
			return terminal
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


## 缺口 #11 还原原版：宗教不符在进门时就拒绝，不进菜单（buildings.md “Religious rejection
## uses the same upper-panel helper but does not enter the menu”，文案 90/802）；
## 祈祷、捐献里的同一判断保留作兜底。
static func _church_admits(ctx: FlowContext, port_id: int) -> bool:
	var definition: PortDef = ctx.data.port(port_id)
	var hero: Person = ctx.services.economy.hero()
	if definition == null or hero == null:
		return true
	var mosque: bool = definition.tileset_id == 2
	if mosque == (hero.nation_id == 2):
		return true
	await ctx.ui.show_text(FacilityText.church(802 if mosque else 90, definition.tileset_id))
	return false


static func _farewell(ctx: FlowContext, facility: StringName, port_id: int) -> void:
	if facility == &"bank":
		await ctx.ui.show_text(TextRef.ui("facility.bank.farewell"))
	elif facility == &"church":
		var definition: PortDef = ctx.data.port(port_id)
		var tileset: int = definition.tileset_id if definition != null else -1
		await ctx.ui.show_text(FacilityText.church(808 if tileset == 2 else 96, tileset))


## 中文父mask均为只读投影；不在刷新菜单时调用会抽随机的visit_shipyard。
static func command_enabled(
	ctx: FlowContext, facility: StringName, command: StringName, port_id: int
) -> bool:
	var active: bool = false
	var fleet: Fleet = ctx.state.player_fleet()
	if fleet != null:
		for ship: FleetShip in fleet.ships:
			active = active or ship.activity == 1
	if (
		not active
		and (
			(facility == &"market" and command in [&"buy", &"sell"])
			or (facility == &"pub" and command in [&"recruit_crew", &"dismiss_crew"])
			or (facility == &"harbor" and command in [&"sail", &"supply"])
		)
	):
		return false
	var capital: bool = false
	for nation: NationState in ctx.state.nations:
		if nation.id < NationDomain.KINGDOMS:
			capital = capital or nation.capital_port_id == port_id
	if facility == &"pub":
		if command == &"recruit_crew" and ctx.state.daily.action_condition_1:
			return false
		if command == &"waitress":
			return ctx.services.economy.pub_session(port_id).waitress != null
	if facility == &"shipyard" and command == &"used_ship":
		if ctx.state.used_ship_stock.is_empty():
			return false
		return ctx.state.used_ship_stock[0].ship_type_ids.any(
			func(id: int) -> bool: return id != -1
		)
	if facility == &"harbor" and command == &"moor":
		return capital
	if facility == &"lodge" and command == &"port_info":
		return not capital
	if facility == &"palace":
		var location: PortLocation = NationDomain.location(ctx.state, port_id)
		var hero: Person = ctx.services.economy.hero()
		if location == null or hero == null:
			return false
		if command in [&"gold", &"ship"]:
			return location.nation_id == hero.nation_id
		if command == &"defect":
			var vars: StoryVars = StoryVars.new(ctx.state.story, &"public")
			var chapter: int = IntOps.u8(ctx.state.story.public_phase)
			var task_value: int = vars.read(&"v6")
			return (
				location.nation_id != hero.nation_id
				and not (
					(chapter not in [0, 255] and IntOps.s16(task_value) >= 6)
					or vars.flag(&"flag_17")
					or vars.flag(&"flag_18")
				)
			)
	if facility == &"fortune":
		if command == &"mates":
			return ctx.state.party.person_ids.any(func(id: int) -> bool: return id >= 0)
		if command == &"love":
			return ctx.state.player.hero_id != ctx.data.id_of("original:person:1")
	return true
