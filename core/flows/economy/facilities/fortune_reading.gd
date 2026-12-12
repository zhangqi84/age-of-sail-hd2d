# A3 占卜签文卡（只读）：四种占卜交费后要念的句号与数值，与各 Fortune*Flow 同一算式；不扣费、不取随机。
# 原版没有卡片，句子照旧由流程念；界面要做签文卡时按 kind 取这里的字段。
class_name FortuneReading
extends RefCounted


## 人生运：302 + 运气/25。
static func life(hero: Person) -> Dictionary:
	return {"kind": &"life", "message": 302 + IntOps.div_trunc(hero.luck, 25)}


## 事业运：545 航海经验差、546 战斗经验差；名声差 547（fame_gap 为差值）或已达 754，
## fame_message 为 -1 表示不念名声句（海盗国籍、没有名声缓存、爵位越表）。
static func career(state: GameState, hero: Person) -> Dictionary:
	var result: Dictionary = {
		"kind": &"career",
		"nav_gap": FacilityRules.experience_gap(hero.nav_level, hero.nav_exp),
		"battle_gap": FacilityRules.experience_gap(hero.battle_level, hero.battle_exp),
		"fame_message": -1,
		"fame_gap": 0
	}
	if hero.nation_id == 6:
		return result
	var fame: HeroFame = BattleWorldCommit.fame(state)
	if fame == null:
		return result
	var threshold: int = FacilityRules.rank_threshold(fame.rank)
	if threshold < 0:
		return result
	var value: int = maxi(fame.trade, maxi(fame.piracy, fame.adventure))
	if threshold > value:
		result["fame_message"] = 547
		result["fame_gap"] = IntOps.u16(threshold - value)
	else:
		result["fame_message"] = 754
	return result


## 爱情运：本港第一个可约的女侍。好感 ≥80 念 326 带名字，≥50 念 327，否则 328；没有人念 329（npc_id 为 -1）。
static func love(state: GameState, port_id: int) -> Dictionary:
	for npc: PubNpc in state.pub_npcs:
		if npc.port_id != port_id or not npc.eligible or npc.excluded:
			continue
		var message: int = 328
		if npc.favor >= 80:
			message = 326
		elif npc.favor >= 50:
			message = 327
		return {
			"kind": &"love",
			"npc_id": npc.id,
			"name": TextRef.of(StringName(npc.name_text_id)),
			"message": message
		}
	return {"kind": &"love", "npc_id": -1, "message": 329}


## 朋友运：78 + 运气/25，再念 793 + 忠诚/25。
static func mates(person: Person) -> Dictionary:
	return {
		"kind": &"mates",
		"person_id": person.id,
		"luck_message": 78 + IntOps.div_trunc(person.luck, 25),
		"loyalty_message": 793 + IntOps.div_trunc(person.loyalty, 25)
	}
