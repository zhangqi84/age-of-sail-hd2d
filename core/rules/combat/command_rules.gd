# #73 / MOD10:MAP:PLAYER_COMMAND；中文命令根10AB1与八分派DS8DF4。
class_name CommandRules
extends RefCounted

const ACTIONS: Array[StringName] = [
	&"move", &"attack", &"information", &"signal", &"orders", &"wait", &"item", &"retreat"
]
const MENU_OFFSETS: Array[int] = [0x7b9, 0x7c0, 0x7c7, 0x7ce, 0x7d5, 0x7dc, 0x7e3, 0x7ea]


static func options(
	battle: BattleState, unit: BattleUnit, viewport: Rect2i, has_items: bool
) -> Array[MenuOption]:
	var enabled: Array[bool] = [true, false, true, false, false, true, has_items, false]
	for enemy: BattleUnit in AiScores.opponents(battle, unit.side):
		if (
			enemy.can_act()
			and (
				CombatGeometry.can_shoot(unit, enemy.position)
				or CombatGeometry.distance(unit.position, enemy.position) == 1
			)
		):
			enabled[1] = true
	for friend: BattleUnit in battle.sides[unit.side].units.slice(1):
		if friend.can_act():
			enabled[3] = true
			enabled[4] = enabled[4] or viewport.has_point(friend.position)
	enabled[7] = (
		CombatGeometry.edge(unit.position)
		and (battle.map.tiles[AiScores.index(unit.position)] & 0x80) == 0
	)
	var result: Array[MenuOption] = []
	for index: int in 8:
		result.append(
			MenuOption.make(
				index,
				TextRef.of(StringName("dos-zh:MENU.DAT:byte:%08X" % MENU_OFFSETS[index])),
				enabled[index]
			)
		)
	if not enabled[7]:
		result[7].hint = retreat_hint(battle.map, unit.position)
	return result


## 只看地形，给出六边形直线距离，不承诺有等长航线。
static func retreat_hint(map: BattleMap, here: Vector2i) -> Array[TextRef]:
	var nearest: int = BattleMap.WIDTH + BattleMap.HEIGHT
	var direction: TextRef
	var closed: TextRef
	# 罗盘从正北起顺时针每 45° 一格，复用航海仪表的方向译名。
	for side: int in [0, 2, 4, 6]:
		var label: TextRef = TextRef.ui("sea.gauge.dir_%d" % side)
		var horizontal: bool = side in [0, 4]
		var open: bool = false
		for i: int in BattleMap.WIDTH if horizontal else BattleMap.HEIGHT:
			var cell: Vector2i = Vector2i(i, 0 if side == 0 else BattleMap.HEIGHT - 1)
			if not horizontal:
				cell = Vector2i(0 if side == 6 else BattleMap.WIDTH - 1, i)
			if map.tiles[AiScores.index(cell)] & 0x80:
				continue
			open = true
			var distance: int = CombatGeometry.distance(here, cell)
			if distance < nearest:
				nearest = distance
				direction = label
		if not open:
			closed = label if closed == null else TextRef.ui("harbor.ship_list", [closed, label])
	var reason: TextRef = TextRef.ui("battle.retreat.need_edge")
	if direction == null:
		return [reason, TextRef.ui("battle.retreat.closed")]
	var key: String = "battle.retreat.nearest"
	var args: Array = [direction, nearest]
	if closed != null:
		key += "_closed"
		args.append(closed)
	return [reason, TextRef.ui(key, args)]


static func signal_toggle(head: BattleUnit, index: int) -> void:
	if index in [0, 1, 2]:
		head.orders ^= [8, 4, 1][index]


static func propagate_signal(side: BattleSide) -> void:
	if side.units.is_empty():
		return
	var head: BattleUnit = side.units[0]
	for unit: BattleUnit in side.units.slice(1):
		unit.orders = (unit.orders & 0xf0) | (head.orders & 0x0d) | ((head.orders & 1) << 1)


static func order_toggle(unit: BattleUnit, index: int) -> void:
	match index:
		0:
			unit.orders ^= 2
			unit.orders = (unit.orders & ~1) | ((unit.orders >> 1) & 1)
		1:
			unit.orders ^= 0x10
		2:
			unit.orders ^= 0x80
			if (unit.orders & 0x80) == 0:
				unit.target_uid = -1


static func leave(battle: BattleState, unit: BattleUnit) -> void:
	clear_target(battle, unit.id())
	unit.orders |= 0x40
	battle.map.tiles[AiScores.index(unit.position)] &= 0x1f


static func clear_target(battle: BattleState, uid: int) -> void:
	var victim_side: int = -1
	for side: BattleSide in battle.sides:
		for unit: BattleUnit in side.units:
			if unit.id() == uid:
				victim_side = side.index
	for side: BattleSide in battle.sides:
		# MOD10:INHERITED:SINKING 4124B0：只扫对侧两队，且旧80必须置位。
		if victim_side < 0 or side.index % 2 == victim_side % 2:
			continue
		for unit: BattleUnit in side.units:
			if (unit.orders & 0x80) != 0 and unit.target_uid == uid:
				unit.orders &= ~0x80
				unit.target_uid = -1
