class_name CityService
extends RefCounted
var _walk: CityWalkState
var _warned: Dictionary[StringName, bool] = {}
var _side_menus: Dictionary[int, Callable] = {}
var _side_menu_guards: Dictionary[int, Callable] = {}
## DEC-CITY-SAVE：读城内档后待放回的站位（SaveData.city）；完整进港流程跑完后才套用，用后清空。
var _pending_resume: Dictionary = {}


func get_walk_state() -> CityWalkState:
	return _walk


## #124 输入辅助只查询两脚通行；CH B16A/B947，人物提示仍由逐步流程裁定。
func is_walkable(cell: Vector2i) -> bool:
	return _walk != null and not CityMapRules.is_blocked(_walk.map, cell)


## #122 CH 1E95A：色表时刻不是B35D人物白天门；C2D6绑定缺失时保持0并申报。
func get_palette_selection(clock: int, invert: bool = false) -> Vector2i:
	return ScenePaletteRules.select(clock, false, 0, invert)


## #189 侧栏0..3（输入行8..11）由父层注入 func(ctx) -> FlowResult；空Callable撤销。
## #291 中文原绑定由生产组合根/港口父层装配，本服务仍不自带业务菜单。
## 可选guard为同步func() -> bool，false表示入口未开放；重绑省略即清除旧守卫。
func set_side_menu(index: int, handler: Callable, guard: Callable = Callable()) -> void:
	if index < 0 or index >= CityWalkFlow.SIDE_MENU_COUNT:
		Diagnostics.error(&"city.side_menu_index", {"index": index})
		return
	if handler.is_valid():
		_side_menus[index] = handler
		if guard.is_valid():
			_side_menu_guards[index] = guard
		else:
			_side_menu_guards.erase(index)
	else:
		_side_menus.erase(index)
		_side_menu_guards.erase(index)


## K13新到港/读档时显式重置；设施返回保留漫步位置。
func reset() -> void:
	_walk = null
	_pending_resume = {}


## DEC-CITY-SAVE：当前漫步站位，供城内存档写入 SaveData.city；不在该港漫步时返回空表。
func capture_resume(port_id: int) -> Dictionary:
	if _walk == null or _walk.port_id != port_id or port_id < 0:
		return {}
	return {
		"port_id": port_id,
		"camera_x": _walk.camera.x,
		"camera_y": _walk.camera.y,
		"relative_x": _walk.relative.x,
		"relative_y": _walk.relative.y,
		"fraction_x": _walk.fraction.x,
		"fraction_y": _walk.fraction.y,
		"direction": _walk.direction
	}


## DEC-CITY-SAVE：读档采用后由应用层设置；在 reset() 之后调用。
func set_pending_resume(mark: Dictionary) -> void:
	_pending_resume = mark.duplicate(true)


## MOD05 RETURN:BUILDING/CLOSED：K13检查营业资格后调用；开放时先抽R3+2，再下移一格。
func begin_visit(ctx: FlowContext, is_open: bool) -> ActionCost:
	if _walk == null:
		Diagnostics.error(&"city.visit_without_walk")
		return null
	var ticks: int = CalendarRules.cost_of(ActionCost.Kind.CITY_BUILDING, ctx.rng.main, 0, is_open)
	if is_open:
		_walk.relative.y += 1
	return ActionCost.make(ActionCost.Kind.CITY_BUILDING, ticks, &"city.building")


func run_walk(ctx: FlowContext, port_id: int) -> CityExit:
	# 中文2059A..205B5：外层月/日/tick三BYTE有效门；年不参与。
	if (
		ctx.state.calendar.month >= 240
		or ctx.state.calendar.day >= 240
		or ctx.state.calendar.tick >= 240
	):
		_warn_once(&"city.invalid_entry_date")
		return CityExit.interrupted(FlowResult.make(FlowResult.Kind.CANCELLED))
	if _walk == null or _walk.port_id != port_id:
		var map: CityMapDef = ctx.data.city_map(port_id) if ctx.data != null else null
		if map == null:
			return CityExit.interrupted(FlowResult.make(FlowResult.Kind.CANCELLED))
		_walk = CityWalkRules.enter(map, port_id)
		if _walk == null:
			return CityExit.interrupted(FlowResult.make(FlowResult.Kind.CANCELLED))
		# 普通town setup刷新补给港继承引用，不能等第一次购买才刷新。
		if ctx.services.economy != null:
			ctx.services.economy.begin_harbor_supply(port_id)
		ctx.events.emit(&"city.entered", {"port_id": port_id})
		CityActorFlow.initialize(ctx, _walk)
		if ctx.services.story == null:
			_warn_once(&"city.story_hooks_unwired")
		else:
			var result: FlowResult = await ctx.services.story.run_port_entry_hooks(ctx, port_id)
			if result == null:
				return CityExit.interrupted(FlowResult.make(FlowResult.Kind.CANCELLED))
			if result.kind != FlowResult.Kind.OK:
				return CityExit.interrupted(result)
	if not _pending_resume.is_empty():
		if _apply_resume(port_id):
			ctx.events.emit(&"city.resumed", {"port_id": port_id})
	var flow: CityWalkFlow = CityWalkFlow.new()
	flow.side_menus = _side_menus.duplicate()
	flow.side_menu_guards = _side_menu_guards.duplicate()
	return await flow.run(ctx, _walk)


## R04：由港口设施父层传入已解析的成本，先消费再交付TO_SEA；输入层不能自行离港。
func leave_port(ctx: FlowContext, parent_cost: ActionCost) -> CityExit:
	if parent_cost == null or parent_cost.ticks < 0:
		return CityExit.interrupted(FlowResult.make(FlowResult.Kind.CANCELLED))
	if ctx.services.calendar == null:
		_warn_once(&"city.calendar_unwired")
	else:
		var result: FlowResult = await ctx.services.calendar.call("run_advance", ctx, parent_cost)
		if result == null or result.kind != FlowResult.Kind.OK:
			return CityExit.interrupted(
				result if result != null else FlowResult.make(FlowResult.Kind.CANCELLED)
			)
	reset()
	var exit: CityExit = CityExit.new()
	exit.kind = CityExit.Kind.TO_SEA
	return exit


## DEC-CITY-SAVE：进港初始化、补给港刷新与进港剧情钩子都已照常跑完，最后放回存档时的站位与朝向。
## 路人不存，保持进港初态。港口不符、越界或站位不可通行（内容包改了地图）时留在入口并申报。
func _apply_resume(port_id: int) -> bool:
	var mark: Dictionary = _pending_resume
	_pending_resume = {}
	var saved_port: int = mark.get("port_id", -1)
	var camera_x: int = mark.get("camera_x", -1)
	var camera_y: int = mark.get("camera_y", -1)
	var relative_x: int = mark.get("relative_x", -1)
	var relative_y: int = mark.get("relative_y", -1)
	var fraction_x: int = mark.get("fraction_x", 30)
	var fraction_y: int = mark.get("fraction_y", 30)
	var direction: int = mark.get("direction", _walk.direction)
	var camera: Vector2i = Vector2i(camera_x, camera_y)
	var relative: Vector2i = Vector2i(relative_x, relative_y)
	var cell: Vector2i = camera + relative
	if (
		saved_port != port_id
		or camera.x < 0
		or camera.y < 0
		or relative.x < 0
		or relative.y < 0
		or CityMapRules.is_blocked(_walk.map, cell)
	):
		Diagnostics.warn(&"city.resume_rejected", {"port_id": port_id, "saved_port": saved_port})
		return false
	_walk.camera = camera
	_walk.relative = relative
	_walk.fraction = Vector2i(fraction_x, fraction_y)
	_walk.direction = direction
	CityActorRules.clear_hero_overlap(_walk.map, _walk.actors, _walk.position())
	return true


func _warn_once(key: StringName) -> void:
	if not _warned.has(key):
		_warned[key] = true
		Diagnostics.warn(key)
