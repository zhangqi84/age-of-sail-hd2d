# MOD05 go-ashore + MOD08 landing：选点取消无写入/业务随机；时钟由航行父层推进。
# 八邻点来自已发布文本合同，原表字节仍待独立补证；不扩大为任意全图点选。
class_name SeaLandingFlow
extends RefCounted

const OFFSETS: Array[Vector2i] = [
	Vector2i(0, -1),
	Vector2i(1, -1),
	Vector2i(2, 0),
	Vector2i(2, 1),
	Vector2i(1, 2),
	Vector2i(0, 2),
	Vector2i(-1, 1),
	Vector2i(-1, 0)
]


static func run(ctx: FlowContext, voyage: VoyageService) -> FlowResult:
	if not ctx.services.world is WorldService or ctx.data.world_map() == null:
		Diagnostics.error(&"voyage.landing_world_missing")
		return FlowResult.make()
	var world: WorldService = ctx.services.world
	var calendar: CalendarService = ctx.services.calendar
	if ctx.state.voyage.landing_kind != 0:
		if voyage.landing_water < 0:
			# NAV-20：水域已随存档持久化、旧档迁移按登陆类型补齐；仍缺时只诊断不猜。
			voyage.warn_once(&"voyage.saved_landing_water_pending")
			return FlowResult.make()
		return await LandingFlow.new(ctx, world, voyage.landing_site, voyage.landing_water).run(
			false
		)
	var origin: Vector2i = world.sea_origin
	if origin.x < 0:
		origin = SeaViewRules.initialize(voyage.get_player_position())
	var points: Array[Vector2i] = []
	var pick: MapPickSpec = MapPickSpec.new()
	pick.id = &"voyage.landing"
	for offset: Vector2i in OFFSETS:
		var position: Vector2i = voyage.get_player_position() + offset
		if not Rect2i(origin, Vector2i(24, 24)).has_point(position):
			continue
		pick.options.append(
			MenuOption.make(
				points.size(), TextRef.ui("voyage.landing.point", [position.x, position.y])
			)
		)
		points.append(position)
	var point: Vector2i
	var tile: int
	while true:
		SeaLandingCue.points(ctx, _landable(ctx, points))
		var answer: Choice = await ctx.ui.pick_on_map(pick)
		SeaLandingCue.points(ctx, [])
		if not calendar.owns(ctx):
			return calendar.replaced()
		if answer.cancelled or answer.value < 0 or answer.value >= points.size():
			return FlowResult.make()
		point = points[answer.value]
		tile = ctx.data.world_map().tile(point)
		if tile >= 0x74 and tile <= 0x7b:
			await voyage.port_call(ctx, true)
			return FlowResult.make() if calendar.owns(ctx) else calendar.replaced()
		if ArrivalRules.land_tile(tile):
			break
		if tile >= 0x80:
			return FlowResult.make()
		# 现代化（A2 海上定稿帧 15）：点到海面说“从那无法登陆。”后留在选格里重选，不退出登陆指令；
		# 原版说完回到航海菜单。不推进时钟、不取随机，与重新选“登陆”等价。
		await ctx.ui.show_text(TextRef.ui("world.message", [441]))
		if not calendar.owns(ctx):
			return calendar.replaced()
	var sites: Dictionary[int, Vector2i] = {}
	for site: DiscoveryState in ctx.state.discoveries:
		var definition: DiscoveryDef = ctx.data.discovery(site.id)
		if definition != null:
			sites[site.id] = Vector2i(definition.world_x, definition.world_y)
	var identifier: int = ArrivalRules.landing_site_at(point, sites)
	var water: int = 0 if tile == 0x59 else 1
	var result: FlowResult = await LandingFlow.new(ctx, world, identifier, water).run()
	if (
		calendar.owns(ctx)
		and result.kind == FlowResult.Kind.OK
		and ctx.state.voyage.landing_kind != 0
	):
		voyage.landing_site = identifier
		voyage.landing_water = water
		ctx.events.emit(&"voyage.landed", {"site_id": identifier})
	return result


## 能登陆的邻点（陆地，或走靠港的港口格）：只给界面画锚标用，选点后的判定仍在上面。
static func _landable(ctx: FlowContext, points: Array[Vector2i]) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for point: Vector2i in points:
		var tile: int = ctx.data.world_map().tile(point)
		if (tile >= 0x74 and tile <= 0x7b) or ArrivalRules.land_tile(tile):
			cells.append(point)
	return cells
