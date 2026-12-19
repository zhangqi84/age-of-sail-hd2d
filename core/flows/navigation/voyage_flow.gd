# MOD04:R03 / sailing-core 41A240：input→局部NPC/战斗→G=0才移动/INC→追赶→G。
# 不伪造手动邻港自动靠港；显式PortCall完成接缝由complete_port_call供后续NV4调用。
class_name VoyageFlow
extends RefCounted


static func run(ctx: FlowContext, voyage: VoyageService) -> VoyageEnd:
	var calendar: CalendarService = ctx.services.calendar
	var prepared: bool = false
	while calendar.can_continue() and calendar.owns(ctx):
		if not prepared:
			var environment: FlowResult = await calendar.prepare_action(ctx)
			if environment.kind != FlowResult.Kind.OK:
				return VoyageEnd.interrupted(environment)
			prepared = true
		if not calendar.owns(ctx) or not calendar.can_continue():
			return VoyageEnd.interrupted(calendar.replaced())
		var command: SeaCommand = await ctx.ui.sea_input()
		if not calendar.owns(ctx) or not calendar.can_continue():
			return VoyageEnd.interrupted(calendar.replaced())
		var action: StringName = &""
		var landing_site_value: int = 0
		if not command.cancelled:
			match command.action:
				&"move":
					if not ControlRules.manual(
						ctx.state.voyage, ctx.state.player_fleet(), command.value
					):
						continue
					voyage.auto_landing_cell = Vector2i(-1, -1)
				&"menu":
					var menu_result: FlowResult = await SeaMenuFlow.run(ctx, voyage)
					if menu_result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
						return VoyageEnd.interrupted(menu_result)
					action = menu_result.data.get("action", &"")
				&"info":
					# #143 中文MENU26：独立侧边查询；关闭后仍等待同一航海步输入，不INC。
					var info_result: FlowResult = await InfoMenuFlow.run(ctx)
					if info_result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
						return VoyageEnd.interrupted(info_result)
					continue
				&"chart":
					# A2 海上 01：舰队栏“海图”快捷钮直接开航海图（同情报第 8 项），关闭后仍等同一步输入，不INC。
					# 一格都没测绘过时情报里的“航海图”是灰的，这里同样不开（界面上钮也置灰）。
					var mask: int = InformationAdviceProjection.menu_disabled(
						ctx.state, ctx.data, true
					)
					if mask & (1 << InfoMenuFlow.PORT_CHART) != 0:
						continue
					var chart_result: FlowResult = await SeaChartFlow.run(
						ctx, InformationText.menu(InfoMenuFlow.OFFSETS[7])
					)
					if chart_result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
						return VoyageEnd.interrupted(chart_result)
					continue
				&"organization", &"fleet", &"command":
					# #326 海上侧栏MENU27/28 与 DEC-FLEET-MENU-SPLIT 独立“舰队”；同MENU26，关闭后仍等同一航海步输入，不INC。
					var side_result: FlowResult
					if command.action == &"organization":
						side_result = await OrganizationMenuFlow.run(ctx, &"sea.menu27")
					elif command.action == &"fleet":
						side_result = await FleetMenuFlow.run(ctx, &"sea.fleet")
					else:
						side_result = await CommandMenuFlow.run(ctx, &"sea.menu28")
					if side_result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
						return VoyageEnd.interrupted(side_result)
					continue
				&"fleet_command":
					# A2 海上 08：点船快捷环（目标已选，跳过名单）；同指令菜单，结束后仍等同一步输入，不INC。
					var quick: FlowResult = await SeaQuickFlow.run(ctx, command.value)
					if quick.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
						return VoyageEnd.interrupted(quick)
					continue
				&"port_call", &"landing":
					action = command.action
					if command.action == &"port_call":
						voyage.auto_landing_cell = Vector2i(-1, -1)
					else:
						landing_site_value = command.value
				&"return_title":
					# 主导 10-27：齿轮菜单“返回标题画面”（已确认），与选项菜单的返回标题同一出口 88h。
					return VoyageEnd.interrupted(
						FlowResult.make(FlowResult.Kind.RETURN_TO_TITLE, 0x88)
					)
				&"destination":
					var chosen: FlowResult = await AutoPilotFlow.destination(ctx, voyage)
					if chosen.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
						return VoyageEnd.interrupted(chosen)
					if chosen.data.get("seam_handoff", false):
						# 跨段选点交接：中止旧自动航行与村落意图，本拍不跑旧自动步，直接回 sea_input 取首个跨段步。
						voyage.auto_landing_cell = Vector2i(-1, -1)
						ctx.state.voyage.anchored = false
						ControlRules.toggle_anchor(ctx.state.voyage)
						continue
				&"stop":
					# controls/contracts.json锚位；保留航向，手动改向按合同解除锚位。
					voyage.auto_landing_cell = Vector2i(-1, -1)
					ControlRules.toggle_anchor(ctx.state.voyage)
				_:
					# TravelInput只产生上列动作；其他值是调用方错误，不推进时钟。
					Diagnostics.error(&"voyage.sea_command_unknown", {"action": command.action})
					continue
		# RC-429：根层“出航”钮、方向键、点海面让船离开登陆待机时一并清掉待机（集中在这一处）。
		var control: VoyageControl = ctx.state.voyage
		if control.landing_kind != 0 and (not control.anchored or control.auto_navigation):
			voyage.leave_landing_wait()
		var was_landed: bool = control.landing_kind != 0
		var local_result: FlowResult = await run_local_npcs(ctx, voyage)
		if local_result.kind != FlowResult.Kind.OK:
			return VoyageEnd.interrupted(local_result)
		if action == &"port_call":
			await voyage.port_call(ctx, true)
		elif action == &"landing":
			var landing: FlowResult = (
				await SeaLandingFlow.run_site(ctx, voyage, landing_site_value - 1)
				if landing_site_value > 0
				else await SeaLandingFlow.run(ctx, voyage)
			)
			if landing.kind != FlowResult.Kind.OK:
				return VoyageEnd.interrupted(landing)
		elif ctx.state.voyage.auto_navigation:
			var automatic: FlowResult = await voyage.run_auto_step(ctx)
			if automatic.kind != FlowResult.Kind.OK:
				return VoyageEnd.interrupted(automatic)
		else:
			var manual: bool = not command.cancelled and command.action == &"move"
			voyage.move(command.course if manual else Vector2i.ZERO)
		if not calendar.owns(ctx) or not calendar.can_continue():
			return VoyageEnd.interrupted(calendar.replaced())
		prepared = false
		var result: FlowResult = await finish_step(ctx, voyage)
		if result.kind != FlowResult.Kind.OK:
			return VoyageEnd.interrupted(result)
		if (action == &"landing" or not was_landed) and ctx.state.voyage.landing_kind != 0:
			var landed: VoyageEnd = VoyageEnd.new()
			landed.kind = VoyageEnd.Kind.LANDED
			landed.site_id = voyage.landing_site
			return landed
		if not voyage.is_at_sea():
			# RC-429：进港（含待机时点“靠港”红锚）也离开登陆待机，出港后不再挂着远处村落的待机。
			voyage.auto_landing_cell = Vector2i(-1, -1)
			voyage.leave_landing_wait()
			var ending: VoyageEnd = VoyageEnd.new()
			ending.kind = VoyageEnd.Kind.ARRIVED
			ending.port_id = ctx.state.world.current_port_id
			return ending
	return VoyageEnd.interrupted(FlowResult.make(FlowResult.Kind.CANCELLED))


static func finish_step(ctx: FlowContext, _voyage: VoyageService) -> FlowResult:
	var calendar: CalendarService = ctx.services.calendar
	var result: FlowResult = await calendar.run_advance(
		ctx, ActionCost.make(ActionCost.Kind.SEA_STEP, 1, &"voyage.step")
	)
	if result.kind != FlowResult.Kind.OK:
		return result
	# INC/追赶后清战斗序位；已追赶的cursor不重放，下次战斗从seq0开始。
	result = await calendar.finish_battle(ctx, result)
	if result.kind == FlowResult.Kind.OK and ctx.services.world != null:
		if ctx.services.world.has_method("run_after_step"):
			result = await Callable(ctx.services.world, "run_after_step").call(ctx)
	return result


static func run_local_npcs(ctx: FlowContext, voyage: VoyageService) -> FlowResult:
	var calendar: CalendarService = ctx.services.calendar
	if ctx.services.world == null or not ctx.services.world.has_method("run_sea_step"):
		voyage.warn_once(&"voyage.world_unwired")
		return FlowResult.make()
	# 418250局部NPC在4487B0玩家移动前，战斗看到本步尚未INC的时钟。
	var result: FlowResult = await Callable(ctx.services.world, "run_sea_step").call(ctx)
	if result == null:
		Diagnostics.error(&"voyage.invalid_world_result")
		result = FlowResult.make(FlowResult.Kind.CANCELLED)
	# 终止不留可复用旧日历；LOAD不追加追赶，新状态替换也在此截断。
	if not calendar.owns(ctx):
		return calendar.replaced()
	if result.kind != FlowResult.Kind.OK:
		return await calendar.finish_battle(ctx, result)
	return result


static func complete_port_call(ctx: FlowContext, voyage: VoyageService) -> VoyageEnd:
	var calendar: CalendarService = ctx.services.calendar
	var result: FlowResult = await run_local_npcs(ctx, voyage)
	if result.kind != FlowResult.Kind.OK:
		return VoyageEnd.interrupted(result)
	var port: int = await voyage.port_call(ctx)
	if not calendar.owns(ctx) or not calendar.can_continue():
		return VoyageEnd.interrupted(calendar.replaced())
	result = await finish_step(ctx, voyage)
	if result.kind != FlowResult.Kind.OK:
		return VoyageEnd.interrupted(result)
	if port < 0 or ctx.state.world.current_port_id < 0:
		return VoyageEnd.interrupted(FlowResult.make(FlowResult.Kind.CANCELLED))
	var ending: VoyageEnd = VoyageEnd.new()
	ending.kind = VoyageEnd.Kind.ARRIVED
	ending.port_id = ctx.state.world.current_port_id
	return ending
