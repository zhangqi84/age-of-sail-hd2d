# RC-121 / NAV-9：MENU26 第 7 项“航海图”（中文 22CCE..22F75，docs/research/sea-chart-window.md）。
# 全图选格（网格选择器 1B014，每次轮询耗 R100，按菜单轮询计）→ 2×2 任一格测绘过就看细图（183F9 只等键，
# 不取随机）→ 回到全图，光标停在刚看的单元；全空的 2×2 静默回到选择器，光标退回上一次看过的单元。
# 取消回 MENU26。只读：不写测绘、不改舰队，不推进时间。
class_name SeaChartFlow
extends RefCounted


static func run(ctx: FlowContext, title: TextRef) -> FlowResult:
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var fleet: Fleet = owner.player_fleet()
	if fleet == null:
		return FlowResult.make()
	var cell: Vector2i = SeaChartRules.start_cell(Vector2i(fleet.world_x, fleet.world_y))
	while ctx.state == owner and ctx.services == services:
		var answer: Choice = await ctx.ui.choose(spec(ctx, title, cell, false))
		if ctx.state != owner or ctx.services != services:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if answer.cancelled:
			return FlowResult.make()
		var picked: Vector2i = SeaChartRules.cell_of(answer.value)
		# 22DAB：四格都没测绘时不提示、不出声，回选择器（[BP-C] 不变）。
		if not SeaChartRules.viewable(owner.world, picked):
			continue
		cell = picked
		await ctx.ui.choose(spec(ctx, title, cell, true))
		if ctx.state != owner or ctx.services != services:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


static func spec(ctx: FlowContext, title: TextRef, cell: Vector2i, detail: bool) -> SeaChartSpec:
	var state: GameState = ctx.state
	var result: SeaChartSpec = SeaChartSpec.new()
	result.id = SeaChartSpec.DETAIL if detail else SeaChartSpec.SELECT
	result.title = title
	result.cell = cell
	result.detail = detail
	var fleet: Fleet = state.player_fleet()
	result.fleet_position = Vector2i(fleet.world_x, fleet.world_y)
	result.charted = state.world.charted_cells.duplicate()
	if detail:
		result.quadrants = SeaChartRules.quadrants(state.world, cell)
	result.ports = known_ports(ctx)
	for location: PortLocation in known_locations(ctx):
		result.port_names.append(TextRef.of(StringName(location.name_text_id)))
		result.port_custom.append(location.custom_name)
	result.map = ctx.data.world_map()
	return result


## 已知港口（PortLocation.known）的世界坐标，按港口编号升序。
static func known_ports(ctx: FlowContext) -> Array[Vector2i]:
	var rows: Array[Vector2i] = []
	for location: PortLocation in known_locations(ctx):
		var definition: PortDef = ctx.data.port(location.id)
		rows.append(Vector2i(definition.world_x, definition.world_y))
	return rows


## 已知且有港口定义的港口，按港口编号升序（known_ports 与港名同一顺序）。
static func known_locations(ctx: FlowContext) -> Array[PortLocation]:
	var result: Array[PortLocation] = []
	var locations: Array[PortLocation] = ctx.state.port_locations.duplicate()
	locations.sort_custom(func(a: PortLocation, b: PortLocation) -> bool: return a.id < b.id)
	for location: PortLocation in locations:
		if location.known and ctx.data.has_id(&"ports", location.id):
			if ctx.data.port(location.id) != null:
				result.append(location)
	return result
