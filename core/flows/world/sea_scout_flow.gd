# TIME-7/FLEET-4：中文MENU28第0项“侦察”250AE，见sea-scout-negotiate.md。
# 选格→舰队情报窗→（海盗序号段）主随机roll(90)识破判定→回到选格；不推进时间。
class_name SeaScoutFlow
extends RefCounted

const TEXT: Dictionary = {
	&"none": "dos-zh:MESSAGE.DAT:byte:00001E04",
	&"pirate": "dos-zh:MESSAGE.DAT:byte:000056E5",
}
## 中文MAIN 47C7A“那是{0}港”、47C8B名·姓、47C93国名+舰队类别、47C99速度、47CAB航向、47CBB船型。
const PORT: int = 0x47c7a
const TITLE: int = 0x47c8b
const KIND_LINE: int = 0x47c93
const SPEED: int = 0x47c99
const HEADING: int = 0x47cab
const SHIP: int = 0x47cbb
## 250B7..250D0：383A载入MENU.DAT表27h（舰队类别）与28h（八方位）。
const KINDS: Array[int] = [0x5ac, 0x5b1, 0x5b8]
const HEADINGS: Array[int] = [0x5c1, 0x5c4, 0x5c9, 0x5cc, 0x5d1, 0x5d4, 0x5d9, 0x5dc]
## 2526B：舰队船位最多10格。
const SHIP_SLOTS: int = 10


static func text(key: StringName, args: Array = []) -> TextRef:
	var identifier: String = TEXT[key]
	return TextRef.of(StringName(identifier), args)


static func run(ctx: FlowContext) -> FlowResult:
	var owner: GameState = ctx.state
	while ctx.state == owner:
		var fleet: Fleet = await pick(ctx)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if fleet == null:
			return FlowResult.make()
		# A2 海上 10：情报期间界面画遭遇卡（只影响表现）。
		SeaEncounterCue.show(ctx, fleet, &"row")
		await ctx.ui.choose(panel(ctx, fleet))
		SeaEncounterCue.hide(ctx)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		await _detect(ctx, fleet)
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


## 250AE 起的一轮：情报窗→识破判定（run 的循环体；点船快捷环直接从这里进）。
static func inspect(ctx: FlowContext, fleet: Fleet) -> void:
	var owner: GameState = ctx.state
	SeaEncounterCue.show(ctx, fleet, &"row")
	await ctx.ui.choose(panel(ctx, fleet))
	SeaEncounterCue.hide(ctx)
	if ctx.state == owner:
		await _detect(ctx, fleet)


## 24F9C：选格；取消返回null。港口、空格与名单取消都印完后重新选格（原返回80h）。
static func pick(ctx: FlowContext) -> Fleet:
	var owner: GameState = ctx.state
	var origin: Vector2i = _origin(ctx)
	while ctx.state == owner:
		var spec: MapPickSpec = MapPickSpec.new()
		spec.id = &"voyage.scout"
		for value: int in SeaScoutRules.WINDOW * SeaScoutRules.WINDOW:
			var point: Vector2i = SeaScoutRules.cell(origin, value)
			spec.options.append(
				MenuOption.make(value, TextRef.ui("voyage.scout.point", [point.x, point.y]))
			)
		# A2 海上 09：选格期间界面画出能点的范围（只影响表现）。
		SeaEncounterCue.scout_window(ctx, origin, SeaScoutRules.WINDOW)
		var answer: Choice = await ctx.ui.pick_on_map(spec)
		SeaEncounterCue.scout_window(ctx, origin, 0)
		if ctx.state != owner or answer.cancelled or answer.value < 0:
			return null
		var point: Vector2i = SeaScoutRules.cell(origin, answer.value)
		# RC-118（RCW-0209，DEC-MODERNIZE）：点中了画出来的船就直接查那一艘——停港船和港口同格，
		# 原来先报港名；同格多支舰队也不必再从名单里挑。
		var clicked: int = MapPickSpec.fleet_uid(answer)
		for fleet: Fleet in SeaScoutRules.fleets_at(owner, point, true):
			if fleet.uid == clicked:
				return fleet
		var port: PortLocation = SeaScoutRules.known_port_at(owner, ctx.data, point)
		if port != null:
			await ctx.ui.show_text(InformationText.main(PORT, [_port_name(port)]))
			continue
		# RC-118（用户 2026-11-08 定）：点到自己旗舰所在格时明说“那是我们自己的船”，不报“连个船影都看不见”。
		var hero: Fleet = owner.player_fleet()
		if hero != null and NpcRules.position(hero) == point:
			await ctx.ui.show_text(TextRef.ui("voyage.scout.own"))
			continue
		# RC-118（DEC-MODERNIZE）：停港舰队也能侦察；港口格仍先报港名（上面已处理）。
		var fleets: Array[Fleet] = SeaScoutRules.fleets_at(owner, point, true)
		if fleets.is_empty():
			await ctx.ui.show_text(text(&"none"))
			continue
		if fleets.size() == 1:
			return fleets[0]
		var options: Array[MenuOption] = []
		var portraits: Dictionary[int, int] = {}
		for index: int in fleets.size():
			var admiral: Person = owner.person(fleets[index].admiral_id)
			options.append(MenuOption.make(index, InformationText.person_name(admiral)))
			portraits[index] = admiral.id
		var targets: MenuSpec = MenuSpec.make(&"voyage.scout.fleet", options)
		targets.context["portrait_ids"] = portraits
		var choice: Choice = await ctx.ui.choose(targets)
		if ctx.state != owner:
			return null
		if not choice.cancelled and choice.value >= 0 and choice.value < fleets.size():
			return fleets[choice.value]
	return null


## 250E1..25276：标题名·姓；国名+舰队类别；速度（节）；航向；活动船的船型。
static func panel(ctx: FlowContext, fleet: Fleet) -> InfoPanelSpec:
	var state: GameState = ctx.state
	var person: Person = state.person(fleet.admiral_id)
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = &"voyage.scout.panel"
	spec.title = InformationText.main(TITLE, [InformationText.person_first(person), _last(person)])
	var docked: bool = SeaQuickFlow.docked(fleet, ctx.data.world_map())
	if docked:
		spec.title = TextRef.ui("sea.quick.moored", [spec.title])
	spec.fields.append(InformationText.row(&"kind", kind_line(ctx.data, person)))
	var speed: int = 0
	if ctx.services.world is WorldService:
		speed = NpcFlow.speed(ctx.services.world as WorldService, fleet)
	spec.fields.append(
		InformationText.row(&"speed", InformationText.main(SPEED, [SeaScoutRules.knots(speed)]))
	)
	spec.fields.append(
		InformationText.row(
			&"heading",
			InformationText.main(
				HEADING, [InformationText.menu(HEADINGS[(fleet.heading & 0xff) % HEADINGS.size()])]
			)
		)
	)
	# UX-047：距离和时段分列，避免夜间掩盖超距，也不把停泊船标为可开战。
	var hero: Fleet = state.player_fleet()
	if hero != null:
		var near: bool = SeaAttackRules.in_range(hero, fleet)
		var key: String = "sea.attack.in_range" if near else "sea.attack.out_of_range"
		spec.fields.append(InformationText.row(&"range", TextRef.ui(key, [SeaAttackRules.RADIUS])))
	if docked:
		spec.fields.append(InformationText.row(&"docked", TextRef.ui("sea.quick.docked")))
	if not SeaAttackRules.daytime(state.calendar):
		spec.fields.append(InformationText.row(&"night", TextRef.ui("sea.attack.night")))
	for index: int in mini(fleet.ships.size(), SHIP_SLOTS):
		var desc: FleetShip = fleet.ships[index]
		if desc.activity != 1:
			continue
		var ship: Ship = state.ship(desc.ship_uid)
		if ship == null:
			continue
		var definition: ShipTypeDef = ctx.data.ship_type(ship.type_id)
		if definition == null:
			continue
		spec.fields.append(
			InformationText.row(
				&"ship",
				InformationText.main(SHIP, [TextRef.of(StringName(definition.name_text_id))])
			)
		)
	return spec


static func kind_line(data: GameData, person: Person) -> TextRef:
	return InformationText.main(KIND_LINE, kind_args(data, person))


## 2517E/252F9：DS08DE国名表 + MENU表27h舰队类别。
static func kind_args(data: GameData, person: Person) -> Array:
	return [
		CombatText.nation(SeaScoutRules.shown_nation(data, person)),
		InformationText.menu(KINDS[SeaScoutRules.fleet_kind(person)]),
	]


## 2527B..25309：只对海盗序号段判定；名册最高知识>主随机roll(90)时识破。
static func _detect(ctx: FlowContext, fleet: Fleet) -> void:
	var person: Person = ctx.state.person(fleet.admiral_id)
	if person == null or not SeaScoutRules.pirate_band(person):
		return
	var best: int = SeaScoutRules.best_knowledge(ctx.state)
	if ctx.rng.main.roll(SeaScoutRules.DETECT_ROLL, &"voyage.scout.pirate") >= best:
		return
	# 契约 29（portrait-callsites.md 252E7）：参谋（副官优先）识破海盗 2FEh，2530E 关窗。
	DialogPortrait.show_advisor(ctx)
	await ctx.ui.show_text(text(&"pirate", kind_args(ctx.data, person)))
	DialogPortrait.close(ctx)


static func _origin(ctx: FlowContext) -> Vector2i:
	if ctx.services.world is WorldService:
		var world: WorldService = ctx.services.world
		if world.sea_origin.x >= 0:
			return world.sea_origin
	var hero: Fleet = ctx.state.player_fleet()
	return SeaViewRules.initialize(NpcRules.position(hero)) if hero != null else Vector2i.ZERO


static func _last(person: Person) -> Variant:
	return (
		person.custom_last_name
		if not person.custom_last_name.is_empty()
		else TextRef.of(StringName(person.last_name_text_id))
	)


static func _port_name(port: PortLocation) -> Variant:
	return (
		port.custom_name
		if not port.custom_name.is_empty()
		else TextRef.of(StringName(port.name_text_id))
	)
