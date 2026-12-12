# 海战战场在世界上的位置：所在世界格与最近港口的文化区（岸上城镇、海岸绘制图取材用）。只读状态。
class_name BattleSite
extends RefCounted


## 岸上房屋的文化区：离战场最近的港口所在文化区（culture_regions.json），取不到时南欧。
static func town_region(session: GameSession, desc_reader: Hd2dSceneDesc) -> StringName:
	if session == null or session.ctx == null or session.ctx.data == null:
		return &"south_europe"
	var data: GameData = session.ctx.data
	var here: Vector2i = world_cell(session)
	var best: PortDef = null
	var least: int = 0
	for identifier: int in data.ids(&"ports"):
		var port: PortDef = data.port(identifier)
		if port == null:
			continue
		var gap: int = Vector2i(port.world_x, port.world_y).distance_squared_to(here)
		if best == null or gap < least:
			best = port
			least = gap
	return desc_reader.culture_region(best.key if best != null else "")


## 战场所在世界格：玩家一方的 BattleSide.world_position（取不到时取第一个有舰队的一方）。
static func world_cell(session: GameSession) -> Vector2i:
	if session == null or session.ctx == null:
		return Vector2i.ZERO
	var battle: BattleState = (session.ctx.services.combat as CombatService).get_battle_state()
	if battle == null:
		return Vector2i.ZERO
	for side: BattleSide in battle.sides:
		if side.is_player:
			return side.world_position
	for side: BattleSide in battle.sides:
		if side.fleet_uid >= 0:
			return side.world_position
	return Vector2i.ZERO
