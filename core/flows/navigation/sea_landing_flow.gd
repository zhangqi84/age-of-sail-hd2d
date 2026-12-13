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
	return await _enter_site(ctx, voyage, world, point, tile)


## 直接从旗舰邻格（OFFSETS）向指定村落原点发起登陆（点击村落自动导航到达、或点村落旁快捷“登陆”钮共用）；
## 船不在该村落邻格时不触发远程登陆。同时复核目标村落仍处于可见状态；expected_site_id >= 0 时须匹配该编号。
static func run_at(
	ctx: FlowContext, voyage: VoyageService, village_origin: Vector2i, expected_site_id: int = -1
) -> FlowResult:
	if not ctx.services.world is WorldService or ctx.data.world_map() == null:
		Diagnostics.error(&"voyage.landing_world_missing")
		return FlowResult.make()
	var world: WorldService = ctx.services.world
	var visible_id: int = ArrivalRules.visible_village_at(village_origin, ctx.state, ctx.data)
	if visible_id < 0 or (expected_site_id >= 0 and visible_id != expected_site_id):
		return FlowResult.make()
	var map: WorldMapDef = ctx.data.world_map()
	var ship: Vector2i = voyage.get_player_position()
	for offset: Vector2i in OFFSETS:
		var point: Vector2i = ship + offset
		if map.width > 0:
			point.x = posmod(point.x, map.width)
		var delta: Vector2i = point - village_origin
		if map.width > 0:
			delta.x = posmod(delta.x, map.width)
		if delta.x not in [0, 1] or delta.y not in [0, 1]:
			continue
		var tile: int = map.tile(point)
		if not ArrivalRules.land_tile(tile):
			continue
		if ctx.state.voyage.landing_kind != 0 and voyage.landing_site == visible_id:
			if voyage.landing_water < 0:
				voyage.warn_once(&"voyage.saved_landing_water_pending")
				return FlowResult.make()
			return await LandingFlow.new(ctx, world, voyage.landing_site, voyage.landing_water).run(
				false
			)
		return await _enter_site(ctx, voyage, world, point, tile)
	return FlowResult.make()


## 按发现物编号向指定村落发起直接登陆（供海面“登陆”快捷钮调用）；复核本局可见性与邻接关系。
static func run_site(ctx: FlowContext, voyage: VoyageService, site_id: int) -> FlowResult:
	if ctx.data == null or site_id < 0:
		return FlowResult.make()
	var definition: DiscoveryDef = ctx.data.discovery(site_id)
	if definition == null or definition.difficulty <= 0:
		return FlowResult.make()
	return await run_at(ctx, voyage, Vector2i(definition.world_x, definition.world_y), site_id)


static func _enter_site(
	ctx: FlowContext, voyage: VoyageService, world: WorldService, point: Vector2i, tile: int
) -> FlowResult:
	var calendar: CalendarService = ctx.services.calendar
	var had_wait: bool = ctx.state.voyage.landing_kind != 0
	var old_site: int = ctx.state.voyage.current_landing_site_id
	var old_water: int = ctx.state.voyage.current_landing_water
	var sites: Dictionary[int, Vector2i] = {}
	for site: DiscoveryState in ctx.state.discoveries:
		var definition: DiscoveryDef = ctx.data.discovery(site.id)
		if definition != null:
			sites[site.id] = Vector2i(definition.world_x, definition.world_y)
	var identifier: int = ArrivalRules.landing_site_at(point, sites)
	var water: int = 0 if tile == 0x59 else 1
	ctx.state.voyage.current_landing_water = -1
	var result: FlowResult = await LandingFlow.new(ctx, world, identifier, water).run()
	if not calendar.owns(ctx):
		return result
	var entered: bool = ctx.state.voyage.current_landing_water >= 0
	if entered:
		voyage.auto_landing_cell = Vector2i(-1, -1)
		var anchored_now: bool = ctx.state.voyage.anchored
		ctx.state.voyage.anchored = false
		ControlRules.toggle_anchor(ctx.state.voyage)
		ctx.state.voyage.anchored = anchored_now
	elif had_wait and ctx.state.voyage.landing_kind != 0:
		ctx.state.voyage.current_landing_site_id = old_site
		ctx.state.voyage.current_landing_water = old_water
	if entered and result.kind == FlowResult.Kind.OK and ctx.state.voyage.landing_kind != 0:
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
