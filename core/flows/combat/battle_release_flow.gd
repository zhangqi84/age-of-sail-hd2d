# #74：低忠诚包装13D3F与通用释放AFEB是两条不同路径；实体保留。
class_name BattleReleaseFlow
extends RefCounted


static func low_loyalty(session: BattleSession, before_battle: bool = false) -> void:
	var player: Fleet = session.state.player_fleet()
	if player == null or session.services.fleet == null:
		return
	var rows: Array[FleetShip] = player.ships.duplicate()
	rows.sort_custom(func(a: FleetShip, b: FleetShip) -> bool: return a.slot < b.slot)
	for row: FleetShip in rows:
		var cargo: ShipInventory = ShipRules.inventory(session.state, row.ship_uid)
		if row.activity != 1 or cargo == null:
			continue
		var person: Person = session.state.person(cargo.captain_id)
		if person == null or person.id == session.state.player.hero_id or person.loyalty >= 40:
			continue
		# 真正战前只遍历旗舰之后的僚船，不凭物理slot0猜旗舰身份。
		if before_battle:
			var head: bool = false
			for side: BattleSide in session.battle.sides:
				if side.is_player and not side.units.is_empty():
					head = side.units[0].ship_uid == row.ship_uid
			if head:
				continue
		var text: int = 791
		if before_battle:
			text = 787 + (1 if person.treat_bonus else 0) + (2 if person.guard_roll_variant else 0)
		# 契约 29（portrait-callsites.md 15AE9）：战后 317h“看不见…的舰”由参谋（副官优先）说，15B02 关窗；
		# 战前 787..790 原版不画头像。
		var advisor: bool = not before_battle
		if advisor:
			DialogPortrait.show_advisor(session.ctx)
		var shown: bool = await session.message(
			CombatText.message(text, [TextRef.of(StringName(person.last_name_text_id))])
		)
		if advisor:
			DialogPortrait.close(session.ctx)
		if not shown:
			return
		for slot: int in session.state.party.person_ids.size():
			if session.state.party.person_ids[slot] == person.id:
				session.services.fleet.set_weather_roster(slot, -1)
		if not session.services.fleet.release_battle_ship(row.ship_uid):
			return
		var port_slot: int = session.ctx.rng.main.roll(54, &"combat.leave.port") + 3
		var port: int = session.ctx.data.id_of(StringName("original:port:%d" % port_slot))
		if port < 0:
			session.warn_once(&"combat.leave_port_missing")
			return
		session.services.fleet.commit_battle_person(
			person.id,
			{
				"post": Person.Post.UNEMPLOYED,
				"fleet_link": Person.FleetLink.NONE,
				"fleet_uid": -1,
				"raw_fleet_index": 255,
				"port_id": port
			}
		)
		for side: BattleSide in session.battle.sides:
			if not side.is_player:
				continue
			for unit: BattleUnit in side.units.duplicate():
				if unit.ship_uid == row.ship_uid:
					session.battle.map.tiles[AiScores.index(unit.position)] &= 0x1f
					CommandRules.clear_target(session.battle, unit.id())
					side.units.erase(unit)
