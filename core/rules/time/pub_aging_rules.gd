# MOD-04:EFFECTIVE:R05 / EN 1B252：BYTE递增；扩展记录沿用同一规则。
class_name PubAgingRules
extends RefCounted


static func yearly(pub_npcs: Array[PubNpc]) -> void:
	for npc: PubNpc in pub_npcs:
		npc.age = IntOps.u8(npc.age + 1)
