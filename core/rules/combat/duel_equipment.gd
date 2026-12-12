# #82 中文17690..17812：原常量是original item键，扩展物品按category/rating参与扫描。
class_name DuelEquipment
extends RefCounted
const WEAPONS: Array[int] = [15, 7, 13, 12, 14, 11]
const ARMORS: Array[int] = [17, 18, 19, 19]


static func build(state: GameState, data: GameData, person: Person, player: bool) -> DuelFighter:
	var fighter: DuelFighter = DuelFighter.new()
	fighter.person_id = person.id
	fighter.swordplay = person.swordplay
	fighter.battle_level = person.battle_level
	if player:
		for id: int in state.party.item_ids:
			var item: ItemState = _item(state, id)
			if item == null or not item.equipped:
				continue
			if not _apply(fighter, data.item(id), item):
				return null
			fighter.item_keys.append(data.key_of(&"items", id))
	else:
		var index: int = mini(person.battle_level, 24) >> 3
		if index == 3:
			index = person.nav_level % 3 + 3
		for original: int in [WEAPONS[index], ARMORS[mini(person.nav_level, 24) >> 3]]:
			var id: int = data.id_of(StringName("original:item:%d" % original))
			if not _apply(fighter, data.item(id), _item(state, id)):
				return null
			fighter.item_keys.append(data.key_of(&"items", id))
	return fighter


static func _apply(fighter: DuelFighter, definition: ItemDef, item: ItemState) -> bool:
	if definition == null or item == null:
		Diagnostics.warn(&"duel.equipment_missing")
		return false
	if definition.category < 4:
		fighter.family = definition.category
		fighter.weapon = item.rating_or_discovery
	elif definition.category == 6:
		fighter.armor = IntOps.u16(fighter.armor + item.rating_or_discovery)
	return true


static func _item(state: GameState, id: int) -> ItemState:
	for item: ItemState in state.items:
		if item.id == id:
			return item
	return null
