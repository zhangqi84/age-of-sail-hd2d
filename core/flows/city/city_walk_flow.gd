# MOD-05 R01–R04：输入为方向命令，设施业务及出港授权由K13父层负责。
# #189 侧栏：menu-table.json#MOD05:DOS-EN:MENU:0..3（输入行8..11）共同返回合同。
# 侧栏 wrapper 20BA4..20BD8 不取子菜单返回值作城市成本或方向；20C97 港号 FF、20CA2 F0 先退出。
# RCW-0265（DEC-MODERNIZE）：原版 DOS 侧栏返回后还会沿保留方向 DI 自动走一步，导致城内停步开关子菜单后角色自行位移；
# 现代交互下侧栏正常返回停在原地继续等输入，不再自动走步或误触门。
# #291 中文20B3D/47992：行8..11对应MENU26/27/28/选项，应用父层注入；
# 港内MENU26继续关闭，菜单缺失时仍诊断不打开。
class_name CityWalkFlow
extends RefCounted

## 出处：menu-table.json 4 行，输入行 8..11（0..3）；A2（DEC-MODERNIZE，用户 11-11 批准）追加 4“随身物”、5“系统”
## 两个直达入口，规则与原四行不变；A2 城市 07 再加 6“海港地图”（点目标条直达情报第 9 项），对账② 加 7“当前委托”，
## DEC-FLEET-MENU-SPLIT（用户 12-15 拍板 Q4-A）加 8“舰队”独立指令树。
const SIDE_MENU_COUNT: int = 9
const INVALID_DATE_BYTE: int = 240  # 中文2059A..205B5：月/日/tick任一BYTE≥F0

## 侧栏序号0..3（输入行8..11）→ func(ctx: FlowContext) -> FlowResult。
var side_menus: Dictionary[int, Callable] = {}
## 父层可选同步func() -> bool；拒绝入口不属于子菜单正常返回。
var side_menu_guards: Dictionary[int, Callable] = {}
var _warned: Dictionary[int, bool] = {}


func run(ctx: FlowContext, state: CityWalkState) -> CityExit:
	# 用户 11-24：自由走动前的操作说明（只出一次，由组合根绑定）。
	if ctx.city_guide.is_valid():
		var entered: GameState = ctx.state
		await ctx.city_guide.call()
		if ctx.state != entered:
			return CityExit.interrupted(FlowResult.make(FlowResult.Kind.LOAD_REQUESTED))
	return await _walk_loop(ctx, state)


func _walk_loop(ctx: FlowContext, state: CityWalkState) -> CityExit:
	var owner: GameState = ctx.state
	while true:
		if not state.daylight and CityActorRules.daylight(ctx.state.calendar.tick):
			_sync_daylight(ctx, state)
		var command: CityCommand = await ctx.ui.city_input()
		if ctx.state != owner:
			return CityExit.interrupted(FlowResult.make(FlowResult.Kind.LOAD_REQUESTED))
		if command.action == &"unavailable":
			Diagnostics.warn(&"city.input_unavailable")
			return CityExit.interrupted(FlowResult.make(FlowResult.Kind.CANCELLED))
		if command.cancelled:
			# #273：中文版取消键尚无明确合同；按工作包裁定忽略，继续等待方向。
			# owner 检查仍在前，读档/平台退出必须先展开旧输入链。
			continue
		if command.action == &"side_menu":
			if not _side_menu_ready(command.value):
				continue
			var returned: CityExit = await _run_side_menu(ctx, owner, command.value)
			if returned != null:
				return returned
			# RCW-0265（DEC-MODERNIZE）：关闭城内侧栏子菜单后留在原地，不再沿上次行走方向自动走步。
			continue
		if command.action == &"move":
			var exit: CityExit = await _step(ctx, owner, state, command.value)
			if exit != null:
				return exit
			continue
		if command.action == &"idle":
			_idle(ctx, state)
			continue
		if command.action == &"return_title":
			# 主导 10-27：齿轮菜单“返回标题画面”（玩家已在确认窗答“是”），与功能菜单第 4 项同一出口 88h。
			return CityExit.interrupted(FlowResult.make(FlowResult.Kind.RETURN_TO_TITLE, 0x88))
		Diagnostics.warn(&"city.command_unsupported", {"action": command.action})
	return CityExit.interrupted(FlowResult.make(FlowResult.Kind.CANCELLED))


## 越界不属于行8..11；未注入的菜单不打开、不移动（不伪造一次取消返回）。
func _side_menu_ready(index: int) -> bool:
	if index < 0 or index >= SIDE_MENU_COUNT:
		Diagnostics.warn(&"city.command_unsupported", {"action": &"side_menu", "value": index})
		return false
	if side_menus.has(index):
		if side_menu_guards.has(index):
			var guard: Callable = side_menu_guards[index]
			if not guard.is_valid() or not guard.call():
				return false
		return true
	if not _warned.has(index):
		_warned[index] = true
		Diagnostics.warn(&"city.side_menu_unwired", {"index": index})
	return false


## 返回 null 表示留原地继续等待城市输入；否则为城市循环的出口。
func _run_side_menu(ctx: FlowContext, owner: GameState, index: int) -> CityExit:
	var result: FlowResult = await side_menus[index].call(ctx)
	if ctx.state != owner:
		return CityExit.interrupted(FlowResult.make(FlowResult.Kind.LOAD_REQUESTED))
	if result != null and result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
		return CityExit.interrupted(result)
	# AL=FF：子菜单的 OK/CANCELLED 及返回值都不作城市成本，也不触发走步。
	if ctx.state.world.current_port_id == -1:
		return CityExit.interrupted(FlowResult.make(FlowResult.Kind.CANCELLED))
	var calendar: Calendar = ctx.state.calendar
	if (
		calendar.month >= INVALID_DATE_BYTE
		or calendar.day >= INVALID_DATE_BYTE
		or calendar.tick >= INVALID_DATE_BYTE
	):
		return CityExit.interrupted(FlowResult.make(FlowResult.Kind.CANCELLED))
	return null


## 中文1fea:BAC6无输入分支：画背景后BC39以AX=FFFF调用B469（1000:6269），只更新人物，不走步、不判门。
## 视图每 CityActorRules.IDLE_FRAME_MODERN_MSEC 发一次
## （原版 IDLE_FRAME_MSEC，DEC-MODERNIZE-CITY-IDLE）；脚本化用例不发，随机序列不变。
func _sync_daylight(ctx: FlowContext, state: CityWalkState) -> void:
	var was_daylight: bool = state.daylight
	state.daylight = CityActorRules.daylight(ctx.state.calendar.tick)
	if state.daylight and not was_daylight:
		state.night_actors_settled = false
		CityActorRules.clear_door_zones(state.map, state.actors, state.position())
		CityActorRules.clear_hero_overlap(state.map, state.actors, state.position())


func _idle(ctx: FlowContext, state: CityWalkState) -> void:
	_sync_daylight(ctx, state)
	CityActorRules.update(state, state.map, ctx.rng.main)
	ctx.events.emit(&"city.idle", {})


func _step(ctx: FlowContext, owner: GameState, state: CityWalkState, direction: int) -> CityExit:
	_sync_daylight(ctx, state)
	var moved: bool = CityWalkRules.step(state, direction)
	if state.prompt_selector != 0:
		# RC-072：出台词前告诉表现层说话人（只挂名牌，不改台词），出完收起。
		ctx.events.emit(&"city.prompt_speaker", {"name": CityPromptFlow.speaker(state)})
		for message: TextRef in CityPromptFlow.messages(ctx, state.port_id, state.prompt_selector):
			await ctx.ui.show_text(message)
			if ctx.state != owner:
				return CityExit.interrupted(FlowResult.make(FlowResult.Kind.LOAD_REQUESTED))
		ctx.events.emit(&"city.prompt_speaker", {"name": null})
		return null  # B959提示退出：没有B469随机、没有地形/入门判定。
	CityActorRules.update(state, state.map, ctx.rng.main)
	ctx.events.emit(
		&"city.moved",
		{
			"pos": state.position(),
			"dir": state.direction,
			"phase": state.phase,
			"frame": state.frame,
			"moved": moved
		}
	)
	var building: int = CityMapRules.door_at(state.map, state.position())
	if building == -1:
		return null
	ctx.events.emit(&"city.door", {"building_id": building})
	# 门3是港口设施，不能绕过补给/出港确认直接进入海上。
	var exit: CityExit = CityExit.new()
	exit.kind = CityExit.Kind.BUILDING
	exit.building_id = building
	return exit
