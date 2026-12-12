# WD5：MOD08 sea-event-queue EN36B36..36BB0 / presentation EN369A3。
# 清坐标→处理器写入→成功才两条提示→补队列；无目标也补队列且跳过瞭望。
class_name SeaEventFlow
extends RefCounted

## HD2D-33：海上事件插图 ID sea_event:{key}（docs/art/discoveries.md 3.1）；原版无图，现代新增已获批准。
const PICTURE_KEYS: Array[String] = [
	"sirens",
	"kraken",
	"vanishing_ship",
	"manta_ray",
	"st_elmo_fire",
	"phoenix",
	"tornado",
	"dragon",
	"whales",
	"ghost_ship"
]


static func run(ctx: FlowContext, world: WorldService) -> FlowResult:
	var result: FlowResult = FlowResult.make()
	if ctx.state.world.current_port_id != -1:
		return result
	var fleet: Fleet = ctx.state.player_fleet()
	if fleet == null:
		return result
	var slot: int = SeaEventRules.matching_slot(
		ctx.state.world, Vector2i(fleet.world_x, fleet.world_y)
	)
	if slot < 0:
		return result
	var queue: Array[Vector3i] = ctx.data.sea_event_queue()
	if queue.is_empty() or ctx.services.fleet == null:
		world.warn_once(&"world.sea_events_unwired")
		return result
	var kind: int = ctx.state.world.event_types[slot]
	SeaEventRules.clear_position(ctx.state.world, slot)
	var applied: int = apply(ctx, kind)
	if applied < 0:
		world.warn_once(&"world.sea_event_invalid")
		# 处理器失败只诊断，已清除的位置仍必须补队列并占用本轮事件。
	if applied > 0:
		# 中文3609F：前置成功后一次播放（资产已包含两声），先于结果文字。
		AudioCues.sfx(ctx, 6)
		# 两声资产在结果文案前完成：145+97+145 IRQ。
		var services: Services = ctx.services
		var clock: Calendar = ctx.state.calendar
		var calendar: CalendarService = ctx.services.calendar
		await AudioCues.wait(ctx, 387)
		if not world.owns(ctx, services, clock, calendar):
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		ctx.events.emit(
			&"world.sea_event",
			{"kind": kind, "sound": 0x30, "count": 2, "picture_id": picture_id(kind)}
		)
		for part: int in 2:
			var shown: FlowResult = await world.show(
				ctx, "world.sea_event", [510 + 2 * kind + part]
			)
			if shown.kind != FlowResult.Kind.OK:
				return shown
		# 中文36171：只有前置成立并播放过怪异事件，结束才清音；不恢复暴风雨。
		# 前置失败/非法类型未加载0C44，不能打断原来正在播放的效果音。
		AudioCues.sfx_clear(ctx)
	SeaEventRules.refill(ctx.state.world, slot, queue)
	result.data["event_consumed"] = true
	return result


static func picture_id(kind: int) -> StringName:
	if kind < 0 or kind >= PICTURE_KEYS.size():
		return &""
	return StringName("sea_event:" + PICTURE_KEYS[kind])


static func apply(ctx: FlowContext, kind: int) -> int:
	var handlers: Array[Callable] = [
		sirens,
		kraken,
		vanishing_ship,
		manta_ray,
		st_elmo_fire,
		phoenix,
		tornado,
		dragon,
		whales,
		ghost_ship
	]
	if kind < 0 or kind >= handlers.size():
		return -1
	return handlers[kind].call(ctx)


static func sirens(ctx: FlowContext) -> int:
	for desc: FleetShip in SupplyRules.active(ctx.state):
		if not ctx.services.fleet.set_casualty_crew(
			desc.ship_uid, SeaEventRules.crew_after(desc.crew, 25)
		):
			return -1
	return 1


static func kraken(ctx: FlowContext) -> int:
	var people: Array[int] = [ctx.state.player.hero_id]
	people.append_array(ctx.state.party.person_ids)
	for identifier: int in people:
		var person: Person = ctx.state.person(identifier)
		if person != null:
			if not ctx.services.fleet.apply_world_person(
				identifier, {"courage": person.courage - mini(10, person.courage)}
			):
				return -1
	return 1


static func vanishing_ship(ctx: FlowContext) -> int:
	var ship: FleetShip = SeaEventRules.last_nonhero(ctx.state)
	if ship == null:
		return 0
	return 1 if ctx.services.fleet.deactivate_event_ship(ship.ship_uid) else -1


static func manta_ray(_ctx: FlowContext) -> int:
	return 1  # TYPE3原处理器没有状态写入，但成功展示两段。


static func st_elmo_fire(ctx: FlowContext) -> int:
	for desc: FleetShip in SupplyRules.active(ctx.state):
		var inventory: ShipInventory = ShipRules.inventory(ctx.state, desc.ship_uid)
		if inventory == null:
			return -1
		var value: int = IntOps.u8(
			inventory.crew_health + mini(10, IntOps.u16(100 - inventory.crew_health))
		)
		if not ctx.services.fleet.apply_world_inventory(desc.ship_uid, {"crew_health": value}):
			return -1
	return 1


static func phoenix(ctx: FlowContext) -> int:
	var ship: FleetShip = SeaEventRules.last_nonhero(ctx.state)
	if ship == null:
		return 0
	return (
		1
		if ctx.services.fleet.apply_ship_condition(
			ship.ship_uid, {"sails": IntOps.div_trunc(ship.sails, 2)}
		)
		else -1
	)


static func tornado(ctx: FlowContext) -> int:
	for desc: FleetShip in SupplyRules.active(ctx.state):
		if not ctx.services.fleet.clear_event_goods(desc.ship_uid):
			return -1
	ctx.services.fleet.refresh_weather_loads()
	return 1


static func dragon(ctx: FlowContext) -> int:
	for desc: FleetShip in SupplyRules.active(ctx.state):
		var inventory: ShipInventory = ShipRules.inventory(ctx.state, desc.ship_uid)
		if inventory == null:
			return -1
		if not ctx.services.fleet.apply_world_inventory(
			desc.ship_uid, {"crew_health": inventory.crew_health - mini(10, inventory.crew_health)}
		):
			return -1
	return 1


static func whales(ctx: FlowContext) -> int:
	var ship: FleetShip = SeaEventRules.last_nonhero(ctx.state)
	if ship == null:
		return 0
	if not ctx.services.fleet.apply_ship_condition(
		ship.ship_uid, {"durability": IntOps.div_trunc(ship.durability, 2)}
	):
		return -1
	WorldWeatherFlow.refresh_strength(ctx)
	return 1


static func ghost_ship(ctx: FlowContext) -> int:
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	if hero == null:
		return -1
	return (
		1
		if ctx.services.fleet.apply_world_person(hero.id, {"luck": hero.luck - mini(30, hero.luck)})
		else -1
	)
