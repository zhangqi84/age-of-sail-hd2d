# #143 中文25DC3/25E85/25E98，MAIN SHA5854c3fc…；6226925915批准原版/入口。
class_name InfoMenuFlow
extends RefCounted

const OFFSETS: Array[int] = [0x37c, 0x387, 0x390, 0x399, 0x3a2, 0x3ab, 0x3b6, 0x3c1, 0x3c8, 0x3d1]
## B1（11-02，现代化）：原版十项之后加一项“当前委托”，原版各项编号不变；
## RC-399（用户 11-26 定 B）扩成“当前目标”：先出剧情目标小卡，有委托再出委托卡。
const CURRENT_TASK: int = 10
## 港内（10-21 产品决定开放）：第 7 项海图禁用；第 9 项海港地图（原版 231AF，docs/research/harbor-map.md）
## 按 11-03 用户定的现代化方案显示整张城市地图与玩家位置，只读，不推进时间。
const PORT_CHART: int = 7
const HARBOR_MAP: int = 9


static func run(ctx: FlowContext) -> FlowResult:
	if ctx.services.fleet == null:
		return FlowResult.make()
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var clock: Calendar = owner.calendar
	var warned: Dictionary[int, bool] = {}
	var last: int = -1  # A2 城市 07：子画面（海港地图等）关闭后焦点回到原行
	while _owns(ctx, owner, services, clock):
		var entries: Array[MenuOption] = []
		var at_sea: bool = owner.world.current_port_id == -1
		var disabled: int = InformationAdviceProjection.menu_disabled(owner, ctx.data, at_sea)
		if not at_sea:
			disabled |= 1 << PORT_CHART
		for index: int in OFFSETS.size():
			# A2（DEC-MODERNIZE）：港内永远灰的“航海图”不列出；其余选项值即原编号。
			if not at_sea and index == PORT_CHART:
				continue
			var option: MenuOption = MenuOption.make(index, InformationText.menu(OFFSETS[index]))
			option.enabled = (disabled & (1 << index)) == 0
			entries.append(option)
		entries.append(MenuOption.make(CURRENT_TASK, TextRef.ui("info.current_task")))
		var menu: MenuSpec = MenuSpec.make(&"fleet.information", entries)
		menu.title = InformationText.menu(OFFSETS[0])
		menu.initial_focus = last
		var answer: Choice = await ctx.ui.choose(menu)
		if not _owns(ctx, owner, services, clock):
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if answer.cancelled:
			return FlowResult.make()
		var selected: int = answer.value
		last = selected
		if selected == CURRENT_TASK:
			await _current_goal(ctx)
			continue
		if selected < 0 or selected >= OFFSETS.size() or (disabled & (1 << selected)) != 0:
			continue
		if selected in [5, 6]:
			var goods_result: FlowResult = (
				await _goods(ctx) if selected == 5 else await _discoveries(ctx)
			)
			if not _owns(ctx, owner, services, clock):
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			if goods_result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
				return goods_result
			continue
		if selected == 8:
			var log_result: FlowResult = await VoyageLogFlow.run(
				ctx, InformationText.menu(OFFSETS[8])
			)
			if not _owns(ctx, owner, services, clock):
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			if log_result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
				return log_result
			continue
		if selected == 7:
			var chart_result: FlowResult = await SeaChartFlow.run(
				ctx, InformationText.menu(OFFSETS[7])
			)
			if not _owns(ctx, owner, services, clock):
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			if chart_result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
				return chart_result
			continue
		if selected == HARBOR_MAP:
			await harbor_map(ctx)
			if not _owns(ctx, owner, services, clock):
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			continue
		var result: FlowResult = await _child(ctx, selected, warned)
		if not _owns(ctx, owner, services, clock):
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if result.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
			return result
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


## 海港地图（现代化改动，DEC-MODERNIZE）：画面层收到 world.harbor_map 后打开共用地图面板，画整张城市图、
## 现行设施名与玩家位置；这里只等玩家关掉。原版 231AF 只画 2×2 区块局部图并用 MENU 58 建筑名。
## 没有城市行走状态（不在城里）时仍说“暂未开放”。只读：不写状态、不抽随机、不推进时间。
static func harbor_map(ctx: FlowContext) -> void:
	var city: CityService = ctx.services.city
	var port_id: int = ctx.state.world.current_port_id
	if city == null or city.get_walk_state() == null or port_id < 0:
		await ctx.ui.show_text(TextRef.ui("information.harbor_map_unavailable"))
		return
	ctx.events.emit(&"world.harbor_map", {"port_id": port_id})
	await ctx.ui.wait_continue()


static func _goods(ctx: FlowContext) -> FlowResult:
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var clock: Calendar = owner.calendar
	var menu: LedgerSpec = LedgerSpec.new(LedgerSpec.GOODS, [])
	var entries: Array[MenuOption] = menu.options
	for row: Dictionary in InformationAdviceProjection.goods(owner):
		var goods_id: int = row["goods_id"]
		var quantity: int = row["quantity"]
		var definition: GoodsDef = ctx.data.goods(goods_id)
		if definition != null:
			menu.goods_names[goods_id] = definition.name
			menu.quantities[goods_id] = IntOps.s16(quantity)
			entries.append(
				MenuOption.make(
					goods_id,
					InformationText.message(0x395, [definition.name, IntOps.s16(quantity)])
				)
			)
	if entries.is_empty():
		return FlowResult.make()
	menu.title = InformationText.menu(OFFSETS[5])
	while _owns(ctx, owner, services, clock):
		var answer: Choice = await ctx.ui.choose(menu)
		if not _owns(ctx, owner, services, clock):
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if (
			answer.cancelled
			or not entries.any(func(entry: MenuOption) -> bool: return entry.value == answer.value)
		):
			return FlowResult.make()
		var definition: GoodsDef = ctx.data.goods(answer.value)
		var port_id: int = InformationAdviceProjection.best_port(
			owner, ctx.data, services.economy, answer.value
		)
		var port: PortLocation = LookoutFlow.find_port(owner, port_id)
		if definition == null or port == null:
			return FlowResult.make()
		var again: bool = false
		for speaker: Dictionary in InformationAdviceProjection.speakers(owner):
			var person_id: int = speaker["person_id"]
			var message_id: int = speaker["message_id"]
			var person: Person = owner.person(person_id)
			var args: Array = [definition.name]
			if message_id != 850:
				args.append(
					(
						port.custom_name
						if not port.custom_name.is_empty()
						else TextRef.of(StringName(port.name_text_id))
					)
				)
			var spec: InfoPanelSpec = InfoPanelSpec.new()
			spec.id = &"fleet.information.advice"
			spec.title = InformationText.person_name(person)
			spec.person = person
			menu.attach(spec, answer.value)
			spec.fields.append(
				InformationText.row(&"advice", InformationText.message(message_id, args))
			)
			var page: Choice = await ctx.ui.choose(spec)
			if page.cancelled and page.return_menu == menu.id:
				again = true
				break
			if not _owns(ctx, owner, services, clock):
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if not again:
			return FlowResult.make()
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


static func _discoveries(ctx: FlowContext) -> FlowResult:
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var clock: Calendar = owner.calendar
	var world: WorldService = services.world as WorldService
	if world == null:
		return FlowResult.make()
	var last: int = -1
	while _owns(ctx, owner, services, clock):
		var entries: Array[MenuOption] = []
		for id: int in InformationAdviceProjection.discoveries(owner, ctx.data):
			entries.append(MenuOption.make(id, WorldText.discovery(ctx, id)))
		if entries.is_empty():
			return FlowResult.make()
		var menu: LedgerSpec = LedgerSpec.new(LedgerSpec.DISCOVERIES, entries)
		menu.initial_focus = last
		menu.title = InformationText.menu(OFFSETS[6])
		var answer: Choice = await ctx.ui.choose(menu)
		if not _owns(ctx, owner, services, clock):
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if answer.cancelled:
			return FlowResult.make()
		if not entries.any(func(entry: MenuOption) -> bool: return entry.value == answer.value):
			continue
		var site: DiscoveryState = world.discovery(answer.value)
		if site == null:
			continue
		# 情报查看只传地点身份；登陆事件与宝图content由登陆流程持有。
		var detail: InfoPanelSpec = WorldText.discovery_card(
			ctx, site.id, &"fleet.information.discovery"
		)
		last = site.id
		menu.attach(detail, last)
		await ctx.ui.choose(detail)
		if not _owns(ctx, owner, services, clock):
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


static func _child(ctx: FlowContext, index: int, warned: Dictionary[int, bool]) -> FlowResult:
	var fleet: FleetService = ctx.services.fleet
	if index == 0:
		var info: Dictionary = fleet.get_fleet_info(ctx.state.player_fleet().uid)
		return await _show(ctx, &"fleet.information.fleet", info, index, warned)
	if index == 3:
		return await _show(ctx, &"fleet.information.lord", fleet.get_lord_info(), index, warned)
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var clock: Calendar = owner.calendar
	while _owns(ctx, owner, services, clock):
		var entries: Array[MenuOption] = []
		var people: bool = index == 2
		if people:
			for id: int in fleet.list_information_people():
				entries.append(MenuOption.make(id, InformationText.person_name(owner.person(id))))
		else:
			for desc: FleetShip in SupplyRules.active(owner):
				var ship: Ship = owner.ship(desc.ship_uid)
				if ship != null:
					entries.append(
						MenuOption.make(
							ship.uid,
							InformationText.message(
								0x374, [InformationText.listed_ship_name(owner, ship)]
							)
						)
					)
		if entries.is_empty():
			return FlowResult.make()
		var menu: MenuSpec = MenuSpec.make(
			&"fleet.information.people" if people else &"fleet.information.ships", entries
		)
		menu.title = InformationText.menu(OFFSETS[index])
		var answer: Choice = await ctx.ui.choose(menu)
		if not _owns(ctx, owner, services, clock):
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if answer.cancelled:
			return FlowResult.make()
		if not entries.any(func(entry: MenuOption) -> bool: return entry.value == answer.value):
			continue
		var info: Dictionary
		var panel_id: StringName
		if people:
			info = fleet.get_person_info(answer.value)
			panel_id = &"fleet.information.person"
		elif index == 4:
			info = fleet.get_cargo_info(answer.value)
			panel_id = &"fleet.information.cargo"
		else:
			info = fleet.get_ship_info(answer.value)
			panel_id = &"fleet.information.ship"
		var result: FlowResult = await _show(ctx, panel_id, info, index, warned)
		if result.kind != FlowResult.Kind.OK:
			return result
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


static func _show(
	ctx: FlowContext, id: StringName, info: Dictionary, index: int, warned: Dictionary[int, bool]
) -> FlowResult:
	var spec: InfoPanelSpec = ctx.services.fleet.build_information_panel(id, info)
	if spec == null:
		_warn(warned, index)
		return FlowResult.make()
	if id == &"fleet.information.cargo" or not spec.fields.is_empty():
		await ctx.ui.choose(spec)
	return FlowResult.make()


static func _warn(warned: Dictionary[int, bool], index: int) -> void:
	if not warned.has(index):
		Diagnostics.warn(&"fleet.info_window_unwired", {"index": index})
		warned[index] = true


static func _owns(ctx: FlowContext, owner: GameState, services: Services, clock: Calendar) -> bool:
	return ctx.state == owner and ctx.services == services and owner.calendar == clock


## RC-399 B（线 4 定丙）：有开局目标或剧情下一站时先出“当前目标”小卡（现有 make_notice 卡），
## 关掉后有委托再出原委托卡；只有委托时只出委托卡；都没有时照旧一句“目前没有接下委托”。
static func _current_goal(ctx: FlowContext) -> void:
	var goal: TextRef = OpeningGoal.current(ctx.state)
	if goal == null:
		goal = StoryGoal.current(ctx.state)
	var task: ConfirmCardSpec = CurrentTaskText.card(ctx)
	if goal != null:
		var card: ConfirmCardSpec = ConfirmCardSpec.make_notice(
			TextRef.ui("goal.info.title"), goal, -1, null
		)
		await ctx.ui.show_text(TextRef.ui("goal.info.story", [goal]), card)
		if task == null:
			return
	await ctx.ui.show_text(CurrentTaskText.summary(ctx), task)
