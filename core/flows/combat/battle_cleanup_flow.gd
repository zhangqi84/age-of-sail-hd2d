# #74 中文15DDF清算：剩弹→失船/经验；15162解散只处理负责人，不扫全部同舰队人物。
class_name BattleCleanupFlow
extends RefCounted


static func ammo(session: BattleSession) -> void:
	if session.services.fleet == null:
		session.warn_once(&"combat.fleet_unwired")
		return
	for side: BattleSide in session.battle.sides:
		if side.is_player:
			for unit: BattleUnit in side.units:
				session.services.fleet.commit_battle_inventory(
					unit.ship_uid, {"ammunition": IntOps.s16(unit.ammunition)}
				)


static func ships_and_experience(session: BattleSession, code: int, basis: int) -> void:
	var player: Fleet = session.state.player_fleet()
	if player == null or session.services.fleet == null:
		return
	var rows: Array[FleetShip] = player.ships.duplicate()
	rows.sort_custom(func(a: FleetShip, b: FleetShip) -> bool: return a.slot < b.slot)
	for row: FleetShip in rows:
		if row.slot < 0 or row.slot >= ShipRules.ACTIVE_CAPACITY:
			continue
		var inventory: ShipInventory = ShipRules.inventory(session.state, row.ship_uid)
		if inventory == null or session.state.person(inventory.captain_id) == null:
			continue
		if row.activity != 1:
			session.services.fleet.release_battle_ship(row.ship_uid)
		elif code % 2 == 0:
			var messages: Array[TextRef] = session.services.fleet.add_experience(
				inventory.captain_id, &"battle", IntOps.div_trunc(IntOps.s16(basis), 5)
			)
			for text: TextRef in messages:
				if not await session.message(text):
					return


static func recompute_and_disband(session: BattleSession, code: int) -> void:
	if not session.services.world is WorldService or session.services.fleet == null:
		session.warn_once(&"combat.cleanup_service_unwired")
		return
	var world: WorldService = session.services.world as WorldService
	for side: BattleSide in session.battle.sides:
		if side.units.is_empty():
			continue
		var fleet: Fleet = session.state.fleet(side.fleet_uid)
		if fleet == null:
			session.warn_once(&"combat.cleanup_fleet_missing")
			continue
		var strength: int = PreBattleRules.strength(fleet)
		var recomputed: Dictionary = {"strength": strength}
		if strength == 0:
			recomputed["status_condition_0"] = false
		world.commit_battle_fleet(fleet.uid, recomputed)
		if side.is_player:
			continue
		var head: BattleUnit = side.units[0]
		var captain: Person = session.state.person(side.admiral_id)
		var descriptor: FleetShip = null
		for row: FleetShip in fleet.ships:
			if row.uid == head.fleet_ship_uid:
				descriptor = row
		if (
			code != 6
			and descriptor != null
			and descriptor.activity == 1
			and captain != null
			and captain.fleet_interaction_eligible
			and head.crew != 0
			and head.durability != 0
		):
			continue
		if captain == null:
			session.warn_once(&"combat.disband_admiral_missing")
			continue
		# 原R42仅一次且仅给该负责人；解散不得替其余相关人物批量抽样。
		var slot: int = session.ctx.rng.main.roll(42, &"combat.disband.port")
		var port: int = session.ctx.data.id_of(StringName("original:port:%d" % slot))
		if port < 0:
			session.warn_once(&"combat.disband_port_missing")
			continue
		world.commit_battle_fleet(fleet.uid, {"strength": 0, "status_condition_0": false})
		var values: Dictionary = {
			"post": Person.Post.UNEMPLOYED,
			"fleet_link": Person.FleetLink.NONE,
			"fleet_uid": -1,
			"raw_fleet_index": 255,
			"port_id": port
		}
		if ((captain.portrait_selector >> 8) & 0xc0) != 0:
			values["fleet_interaction_eligible"] = false
		session.services.fleet.commit_battle_person(captain.id, values)
		session.services.fleet.commit_battle_disband(fleet.uid)
