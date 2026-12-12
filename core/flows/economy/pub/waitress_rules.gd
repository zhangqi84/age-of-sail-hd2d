# R6:DOS-CH:WAITRESS：中文2C7D2/2BB41/2BC64/2C424，共用K08写域。
class_name PubWaitressRules
extends RefCounted

## 中文DS:AEEE：上次进酒馆算出的女侍（-1 即空指针）。不进存档，读档也不重置，随进程存在。
static var previous_id: int = -1


## 中文2C7D2：表顺序首个当前港、08置且40清；不硬编人物数量。
static func first(state: GameState, port_id: int) -> PubNpc:
	for npc: PubNpc in state.pub_npcs:
		if npc.port_id == port_id and npc.eligible and not npc.excluded:
			return npc
	return null


## 中文2C7D2..2C81E（CITY-10）：进酒馆时决定本次女侍并改写AEEE。主角+31 bit10置位时
## 看旧AEEE的+12 bit01：旧指针为空时读到DS:12（运行库版权串的“e”，0x65）bit01为1，照常放行。
static func at_entry(state: GameState, port_id: int, hero: Person) -> PubNpc:
	var result: PubNpc = first(state, port_id)
	if result != null and hero != null and hero.national_command_modifier:
		var old: PubNpc = find(state, previous_id)
		if old != null and old.role & 1 == 0:
			result = null
	previous_id = result.id if result != null else -1
	return result


static func find(state: GameState, identifier: int) -> PubNpc:
	for npc: PubNpc in state.pub_npcs:
		if npc.id == identifier:
			return npc
	return null


## 中文2BC64：偏好0配类别10，1配11，3任意双倍；先截效果到10。
static func gift_bonus(preference: int, category: int, appeal: int) -> int:
	var doubled: bool = (
		preference == 3
		or (preference == 0 and category == 10)
		or (preference == 1 and category == 11)
	)
	return mini(appeal, 10) * (2 if doubled else 1)


## 中文2BB41：偏好>=2先清共享CB0 bit40，再写好感与token。
static func story(state: GameState, npc: PubNpc, difficulty: int) -> void:
	var bonus: int = IntOps.div_trunc(difficulty, 10) + 1
	if npc.level >= 2:
		bonus *= 2
		state.daily.action_condition_64 = false
	if not state.daily.action_condition_64:
		npc.favor = mini(100, npc.favor + bonus)
		state.daily.action_condition_64 = true


## 中文2C424：严格小于旧favor后才增长，无故事token门。
static func chat(npc: PubNpc, roll: int) -> int:
	if roll >= npc.favor:
		return 403
	npc.favor = mini(100, npc.favor + (npc.level & 0xfe) + 2)
	return 405 + npc.level
