# #250 中文38486→372BA→38CAF；仅已核D1舰队重设，不创建舰船、不取随机。
class_name StoryFleetOrder
extends RefCounted


## 空返回表示已完成；未知上下文在任何写入之前返回诊断码。
## dispatch_slot为原DS:C2EA调度游标（-1未知），只在40h门未置时由38A4E读取。
static func apply(
	state: GameState, data: GameData, fleet: Fleet, dispatch_slot: int = -1
) -> StringName:
	if fleet.objective == 4 and NpcMissionRules.rank(state) == 0:
		# 中文38CED比较、38CF2→38D07先返回；只有非零才经38D04到38C00的40h门。
		return &""
	if not fleet.status_condition_6:
		# 中文38B4E..38B73（港口目标，D1传AX=FFh）/38C00..38C1F（人物目标）：40h未置时按
		# C2EA游标所在编组判定；成立则改为回母港并等5天，不重置航路。
		var blocked: int = dispatch_blocked(state, dispatch_slot)
		if blocked < 0:
			return &"story.fleet_order_dispatch_context_pending"
		if blocked == 1:
			fleet.objective = 0
			fleet.objective_argument = fleet.home_port_id
			fleet.port_wait_days = 5
			return &""
	var port: PortDef = null
	var target: Fleet = null
	var home: bool = false
	if fleet.objective in [0, 1, 2, 3, 9]:
		port = data.port(fleet.objective_argument)
	else:
		if fleet.objective == 4:
			target = state.player_fleet()
		else:
			# 38CF0只取人物+2C；普通NPC helper另有资格门，不能复用。
			var person: Person = state.person(IntOps.u8(fleet.objective_argument))
			if person != null and person.fleet_link == Person.FleetLink.FLEET:
				target = state.fleet(person.fleet_uid)
		if target == null:
			return &"story.fleet_order_target_missing"
		if not target.status_condition_0:
			home = true
			port = data.port(fleet.home_port_id)
	if (target == null or home) and port == null:
		return &"story.fleet_order_port_missing"
	var current: Vector2i = NpcRules.position(fleet)
	if fleet.status_condition_4:
		var player: Fleet = state.player_fleet()
		if player == null:
			return &"story.fleet_order_player_missing"
		var area: Rect2i = NpcRules.window(NpcRules.position(player))
		if NpcRules.inside(current, area):
			var map: WorldMapDef = data.world_map()
			if map == null:
				return &"story.fleet_order_map_missing"
			var found: bool = false
			for offset: Vector2i in NpcLocalRoute.PORT_OFFSETS:
				var candidate: Vector2i = current + offset
				candidate = Vector2i(IntOps.s16(candidate.x), IntOps.s16(candidate.y))
				if NpcRules.inside(candidate, area) and MoveRules.passable(map, candidate):
					current = candidate
					found = true
					break
			if not found:
				# 中文38B62/38C0E回退；不重置航路和当前标志。
				if home:
					# mode0在38B45/38B48已预写target+4/+6，非current+0/+2。
					fleet.target_x = port.world_x
					fleet.target_y = port.world_y
				fleet.objective = 0
				fleet.objective_argument = fleet.home_port_id
				fleet.port_wait_days = 5
				return &""
	# 所有依赖先验证；以下只写中文38B21/38BE9已核字段。
	fleet.world_x = current.x
	fleet.world_y = current.y
	if port != null:
		fleet.target_x = port.world_x
		fleet.target_y = port.world_y
		fleet.objective_argument = port.id
		if home:
			fleet.objective = 0
	else:
		fleet.target_x = target.world_x
		fleet.target_y = target.world_y
		fleet.objective_argument = IntOps.u8(target.admiral_id)
	reset_route(fleet)
	return &""


## 中文38A4E：取C2EA%10，余1..4数同组1..4号中未置10h的舰队，>=2返回1；余0/5/6数5..6号、
## 余7..9数7..9号，>=1返回1。不看活动位、不豁免海盗、包括游标自身。游标未知或超出原版
## 70个舰队槽（扫描正常结束为70，原版按组7越界读75..76）时返回-1，不猜别名内容。
static func dispatch_blocked(state: GameState, dispatch_slot: int) -> int:
	if not BattleFleetRoles.original(dispatch_slot):
		return -1
	var bounds: Vector2i = BattleFleetRoles.class_range(dispatch_slot)
	var base: int = dispatch_slot - BattleFleetRoles.position(dispatch_slot)
	var count: int = 0
	for slot: int in range(base + bounds.x, base + bounds.y + 1):
		var other: Fleet = null
		for candidate: Fleet in state.fleets:
			if candidate.slot == slot:
				other = candidate
				break
		if other == null:
			return -1
		if not other.status_condition_4:
			count += 1
	return 1 if count >= (2 if bounds.x == 1 else 1) else 0


## 原0Ch=4000h；普通set_destination还置0200h，不能复用。
static func reset_route(fleet: Fleet) -> void:
	fleet.route_slot = 0
	fleet.route_filled.fill(false)
	fleet.route_reserved_a = false
	fleet.route_view_preserved = false
	fleet.reset_step = false
	fleet.route_reserved_b = false
	fleet.route_reaches_destination = false
	fleet.route_reserved_c = false
	fleet.exact_target = false
	fleet.rebuild_route = true
	fleet.waypoint_active = false
	fleet.status_condition_4 = false
	fleet.status_condition_5 = false
