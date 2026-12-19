# #291：中文20B3D与25F6C/26038/2612E，用户裁定6253067449。
# 按原四行接线；第 0 项情报接 InfoMenuFlow（10-21 产品决定港内开放情报）。DEC-CITY-SAVE（RC-133，用户 2026-10-30）起港内漫步可手动存读档。
# 菜单本身不推进时间或抽随机。
class_name CitySideMenuFlow
extends RefCounted

const OPTIONS_TEXT: Array[int] = [0x446, 0x44d, 0x454, 0x45b, 0x462, 0x469]
const FUNCTIONS_TEXT: Array[int] = [0x2ad, 0x2b6, 0x2bf, 0x2c8]


## 每次adopt重建CityService后，组合根/港口父层重新装配；不捕获会话，避免引用环。
static func bind(session: GameSession) -> void:
	if session.ctx == null:
		return
	for index: int in CityWalkFlow.SIDE_MENU_COUNT:
		session.ctx.services.city.set_side_menu(index, run.bind(index))


static func run(ctx: FlowContext, index: int) -> FlowResult:
	match index:
		0:
			return await InfoMenuFlow.run(ctx)
		1:
			return await _organization(ctx)
		2:
			return await _commands(ctx)
		3:
			return await _options(ctx)
		4:
			# A2：HD 根层“随身物”直达（同“行动”第 5 项）。
			var world: WorldService = ctx.services.world
			return await world.run_items(ctx)
		5:
			# A2：HD 根层“系统”直达（同“行动”第 6 项“功能”）。
			return await _functions(ctx)
		6:
			# A2 城市 07：点目标条直达情报第 9 项海港地图（只读，不推进时间）。
			await InfoMenuFlow.harbor_map(ctx)
			return FlowResult.make()
		7:
			# UX-027：目标条和情报共用当前目标卡。
			await InfoMenuFlow.current_goal(ctx)
			return FlowResult.make()
		8:
			# DEC-FLEET-MENU-SPLIT（用户 12-15 拍板 Q4-A）：独立“舰队”指令树。
			return await FleetMenuFlow.run(ctx, &"city.sidebar.fleet")
	return FlowResult.make(FlowResult.Kind.CANCELLED)


static func _menu(key: StringName, offsets: Array[int], enabled: Array[bool]) -> MenuSpec:
	var result: MenuSpec = MenuSpec.make(key)
	for index: int in offsets.size():
		result.options.append(
			MenuOption.make(index, InformationText.menu(offsets[index]), enabled[index])
		)
	return result


static func _organization(ctx: FlowContext) -> FlowResult:
	return await OrganizationMenuFlow.run(ctx, &"city.sidebar.menu27")


## 与人数比例子流程共用终态协议；私有调用接缝便于隔离父循环验证。
static func _run_ratios(ctx: FlowContext, fleet: FleetService, runner: Callable) -> FlowResult:
	return await OrganizationMenuFlow.run_ratios(ctx, fleet, runner)


static func _commands(ctx: FlowContext) -> FlowResult:
	return await CommandMenuFlow.run(ctx, &"city.sidebar.menu28")


static func _options(ctx: FlowContext) -> FlowResult:
	var owner: GameState = ctx.state
	var enabled: Array[bool] = [false, false, false, false, true, true]
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while ctx.state == owner:
		var answer: Choice = await cursor.choose(
			ctx, _menu(&"city.sidebar.options", OPTIONS_TEXT, enabled)
		)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if answer.cancelled or answer.value == 255:
			return FlowResult.make()
		if answer.value < 0 or answer.value >= enabled.size() or not enabled[answer.value]:
			continue
		var result: FlowResult
		if answer.value == 4:
			var world: WorldService = ctx.services.world
			result = await world.run_items(ctx)
		else:
			result = await _functions(ctx)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
			return result
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


static func _functions(ctx: FlowContext) -> FlowResult:
	var session: GameSession = _session(ctx)
	if session == null:
		return await _run_functions(ctx, null)
	# 与海上 SeaOptionsFlow 同一保存点开关；只在本菜单内开放。
	session.manual_save_open = true
	var result: FlowResult = await _run_functions(ctx, session)
	session.manual_save_open = false
	return result


static func _session(ctx: FlowContext) -> GameSession:
	var ref: WeakRef = ctx.services.application_session
	if ref == null:
		return null
	var session: Object = ref.get_ref()
	return session as GameSession


static func _run_functions(ctx: FlowContext, session: GameSession) -> FlowResult:
	var owner: GameState = ctx.state
	# DEC-CITY-SAVE 取代 6253067449 的港内禁存读；缺应用会话（隔离测试）时仍灰显。
	var saving: bool = session != null
	var enabled: Array[bool] = [true, saving, saving, true]
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while ctx.state == owner:
		var answer: Choice = await cursor.choose(
			ctx, _menu(&"city.sidebar.functions", FUNCTIONS_TEXT, enabled)
		)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if answer.cancelled or answer.value == 255:
			return FlowResult.make()
		if answer.value == 0:
			var result: FlowResult = await OptionsFlow.run(ctx)
			if result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
				return result
		elif answer.value in [1, 2] and saving:
			# 中文26836：存档忽略普通返回，仍回功能菜单；读档成功则交回 GameFlow 按恢复点重进。
			var saved: FlowResult = await SaveEntryFlow.run(session, answer.value == 2)
			if ctx.state != owner or saved.kind == FlowResult.Kind.LOAD_REQUESTED:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		elif answer.value == 3:
			var confirmed: Choice = await ctx.ui.confirm(TextRef.ui("title.return_confirm"))
			if ctx.state != owner:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			if not confirmed.cancelled and confirmed.value == 1:
				return FlowResult.make(FlowResult.Kind.RETURN_TO_TITLE, 0x88)
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
