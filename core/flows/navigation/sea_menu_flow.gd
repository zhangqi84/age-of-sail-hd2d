# MOD05:DOS-CH:RULE:sea-menu，MAIN2612E..261EC：中文版6项，非英文8项。
# 29/46由锚位选择；前四项返回父航行，物品/设置0重绘；菜单本身不INC。
class_name SeaMenuFlow
extends RefCounted

const ACTIONS: Array[StringName] = [
	&"auto", &"anchor", &"port_call", &"landing", &"items", &"options"
]


static func options(ctx: FlowContext) -> Array[MenuOption]:
	var result: Array[MenuOption] = []
	for index: int in ACTIONS.size():
		var enabled: bool = true
		if index <= 2 and ctx.state.voyage.landing_kind != 0:
			enabled = false
		if index <= 3 and ctx.state.world.current_port_id != -1:
			enabled = false
		if index == 4:
			enabled = ctx.state.party.item_ids.any(func(id: int) -> bool: return id != -1)
		result.append(
			MenuOption.make(
				index,
				TextRef.ui(
					"voyage.menu.%d.%s" % [46 if ctx.state.voyage.anchored else 29, ACTIONS[index]]
				),
				enabled
			)
		)
	return result


static func run(
	ctx: FlowContext, voyage: VoyageService, handlers: Dictionary[StringName, Callable] = {}
) -> FlowResult:
	var calendar: CalendarService = ctx.services.calendar
	while calendar.owns(ctx) and calendar.can_continue():
		var entries: Array[MenuOption] = options(ctx)
		var menu: MenuSpec = MenuSpec.make(
			&"sea.46" if ctx.state.voyage.anchored else &"sea.29", entries
		)
		var choice: Choice = await ctx.ui.choose(menu)
		if not calendar.owns(ctx) or not calendar.can_continue():
			return calendar.replaced()
		if choice.cancelled or choice.value < 0 or choice.value >= ACTIONS.size():
			return FlowResult.make()
		if not entries[choice.value].enabled:
			continue
		var action: StringName = ACTIONS[choice.value]
		if action == &"anchor":
			if voyage != null:
				voyage.auto_landing_cell = Vector2i(-1, -1)
			ControlRules.toggle_anchor(ctx.state.voyage)
			return FlowResult.make()
		if action in [&"port_call", &"landing"]:
			var result: FlowResult = FlowResult.make()
			result.data["action"] = action
			return result
		var child: FlowResult = FlowResult.make()
		if handlers.has(action):
			child = await handlers[action].call(ctx)
			if not calendar.owns(ctx):
				return calendar.replaced()
			if child.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
				return child
		elif action == &"options" and ctx.services.application_session != null:
			child = await ctx.services.run_sea_options()
			if child.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
				return child
		elif action == &"items" and ctx.services.world is WorldService:
			child = await (ctx.services.world as WorldService).run_items(ctx)
			if child.kind != FlowResult.Kind.OK:
				return child
		elif action == &"auto":
			child = await AutoPilotFlow.auto_port(ctx, voyage)
			if child.data.get("return_menu") == menu.id:
				continue
		else:
			# TODO(needs-research): 设置父服务未装配；空接缝零随机无写入。
			voyage.warn_once(StringName("voyage.%s_unwired" % action))
		if action == &"auto" or (action == &"options" and child.value != 0):
			return child
	return calendar.replaced()
