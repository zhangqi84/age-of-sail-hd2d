# MOD08:DOS-EN:NPC:RULE:near-far/npc-speed，EN1FF3A..200D0；不复用玩家负重航速。
class_name NpcRules
extends RefCounted


## MOD05逻辑视窗：3x3个24格块，origin是模拟上下文而非24格画面原点。
static func window(player: Vector2i) -> Rect2i:
	var region: int = IntOps.div_trunc(player.x, 720)
	var bx: int = clampi(IntOps.div_trunc(IntOps.s16(player.x), 24) % 30 - 1, 0, 27)
	var by: int = clampi(IntOps.div_trunc(IntOps.s16(player.y), 24) % 45 - 1, 0, 42)
	return Rect2i(region * 720 + bx * 24, by * 24, 72, 72)


static func inside(pos: Vector2i, area: Rect2i) -> bool:
	return (
		IntOps.u16(IntOps.s16(pos.x) - area.position.x) < 72
		and IntOps.u16(IntOps.s16(pos.y) - area.position.y) < 72
	)


static func position(fleet: Fleet) -> Vector2i:
	return Vector2i(fleet.world_x, fleet.world_y)


static func ship_speed(ship: SailingShip, wind: int, difference: int) -> int:
	var strength: int = wind if ship.wind_floor_disabled else maxi(wind, 3)
	var product: int = IntOps.s16(ship.coefficient * ship.power * strength)
	var first: int = IntOps.u8(IntOps.div_trunc(product, 150))
	var leveled: int = mini(
		30, IntOps.u16(first + IntOps.div_trunc(IntOps.s16(ship.nav_level * first), 10))
	)
	var value: int = mini(
		40, IntOps.u16(IntOps.div_trunc(IntOps.s16(ship.seamanship * leveled), 75))
	)
	if difference in [3, 4, 5]:
		value = IntOps.u8(IntOps.div_trunc(IntOps.s16(ship.tacking * value), 100))
	return value


static func speed(
	ships: Array[SailingShip],
	wind: int,
	wind_direction: int,
	heading: int,
	current_direction: int,
	current_speed: int
) -> int:
	if ships.is_empty():
		return 0
	var value: int = 200
	var has_oars: bool = false
	for ship: SailingShip in ships:
		has_oars = has_oars or not ship.wind_floor_disabled
		value = mini(value, ship_speed(ship, wind, absi(wind_direction - heading)))
	value = maxi(2, value)
	var angle: int = absi(current_direction - heading)
	if angle in [0, 1, 7]:
		value += mini(40 - value, current_speed)
	elif angle in [3, 4, 5]:
		value -= mini(value - 1, current_speed)
	return 0 if wind == 0 and not has_oars else value


## MOD05 heading：有符号误差累加，0200在首次步进清除。
static func heading(fleet: Fleet, target: Vector2i) -> int:
	var delta: Vector2i = target - position(fleet)
	if delta == Vector2i.ZERO:
		return 8
	var major: int = maxi(absi(delta.x), absi(delta.y))
	var minor: int = mini(absi(delta.x), absi(delta.y))
	if fleet.reset_step:
		fleet.step_error = -IntOps.div_trunc(absi(delta.x), 2)  # EN heading：Y长轴仍用X，不改为Bresenham标准种子。
		fleet.reset_step = false
	fleet.step_error = IntOps.s16(fleet.step_error + minor)
	var move_minor: bool = fleet.step_error >= 0
	if move_minor:
		fleet.step_error = IntOps.s16(fleet.step_error - major)
	var direction: Vector2i = Vector2i.ZERO
	if absi(delta.x) >= absi(delta.y):
		direction.x = signi(delta.x)
		direction.y = signi(delta.y) if move_minor else 0
	else:
		direction.y = signi(delta.y)
		direction.x = signi(delta.x) if move_minor else 0
	return MoveRules.VECTORS.find(direction)


static func target_fleet(state: GameState, sailor_id: int) -> Fleet:
	var sailor: Person = state.person(sailor_id)
	if (
		sailor == null
		or not sailor.fleet_interaction_eligible
		or sailor.fleet_link != Person.FleetLink.FLEET
	):
		return null
	return state.fleet(sailor.fleet_uid)


static func encounter_target(state: GameState, fleet: Fleet, far: bool, data: GameData) -> Fleet:
	var target: Fleet
	if fleet.objective == 4:
		if not far:
			target = state.player_fleet()
			# #75 / MOD08 near-contact EN1FE1B：模式4仅比较玩家坐标。
			# 后续模式5/6/7的状态门不属于本分支，不能共用eligible_target。
			if target == null or position(fleet) != position(target):
				return null
			fleet.objective = 5
			return target
		for candidate: Fleet in ordered(state):
			# 原版0..59候选域，保留原OR条件放行全部位置的bug。
			if (
				not BattleFleetRoles.national(candidate.slot)
				or candidate.strength >= fleet.strength
			):
				continue
			if eligible_target(candidate) and same_block(fleet, candidate):
				fleet.objective = 5  # far-contact 1FD97：只写mode，不改argument。
				return candidate
	elif fleet.objective in [5, 6, 7]:
		target = target_fleet(state, fleet.objective_argument)
		if target != null and not target.status_condition_0:
			# near-contact 1FE5C..1FE70 / far-contact：目标失活调用home。
			NpcMissionRules.home(state, data, fleet)
			return null
	if target == null or not eligible_target(target):
		return null
	if not (same_block(fleet, target) if far else position(fleet) == position(target)):
		return null
	return target


static func eligible_target(fleet: Fleet) -> bool:
	return (
		fleet.status_condition_0 and not fleet.status_condition_4 and not fleet.status_condition_6
	)


static func same_block(a: Fleet, b: Fleet) -> bool:
	return (
		Vector2i(IntOps.div_trunc(a.world_x, 24), IntOps.div_trunc(a.world_y, 24))
		== Vector2i(IntOps.div_trunc(b.world_x, 24), IntOps.div_trunc(b.world_y, 24))
	)


static func ordered(state: GameState) -> Array[Fleet]:
	var fleets: Array[Fleet] = state.fleets.duplicate()
	fleets.sort_custom(func(a: Fleet, b: Fleet) -> bool: return a.slot < b.slot)
	return fleets
