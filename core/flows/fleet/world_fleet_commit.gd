# #86批准6209175240：中文1D7CE人物再生、1DB5D链接、1D438补船；K09只写回。
class_name WorldFleetCommit
extends RefCounted

const PERSON_FIELDS: Array[String] = [
	"first_name_text_id",
	"last_name_text_id",
	"custom_name",
	"portrait_selector",
	"leadership",
	"seamanship",
	"knowledge",
	"intuition",
	"courage",
	"swordplay",
	"charm",
	"luck",
	"nav_level",
	"battle_level",
	"nav_exp",
	"battle_exp",
	"age",
	"loyalty",
	"fleet_link",
	"raw_fleet_index",
	"fleet_uid",
	"port_id",
	"post",
	"affinity_group",
	"rival_gift_eligible",
	"alternate_speech",
	"pub_visible",
	"pursuit_roll_variant",
	"treat_bonus",
	"guard_roll_variant",
	"skills",
	"nation_id",
	"national_command_modifier",
	"fleet_interaction_eligible",
	"stationary_unemployed",
	"wage_arrears"
]
const SHIP_FIELDS: Array[String] = [
	"crew",
	"durability",
	"max_durability",
	"rudder",
	"sails",
	"cannons",
	"cannon_type",
	"activity",
	"equipment_condition_8",
	"equipment_condition_64",
	"equipment_condition_128"
]


## values使用Person.to_dict的序列化枚举；整次patch校验后才写，不回滚其他业务步骤。
static func person(state: GameState, identifier: int, values: Dictionary) -> bool:
	var row: Person = state.person(identifier)
	if row == null or not fields_valid(values, PERSON_FIELDS):
		return reject()
	var merged: Dictionary = row.to_dict()
	merged.merge(values.duplicate(true), true)
	var checked: Person = Person.from_dict(merged)
	if checked == null or not person_references(state, checked):
		return reject()
	for key: String in values:
		row.set(key, checked.get(key))
	return true


static func person_references(state: GameState, row: Person) -> bool:
	if row.fleet_link == Person.FleetLink.FLEET and state.fleet(row.fleet_uid) == null:
		return false
	if row.port_id != -1:
		for location: PortLocation in state.port_locations:
			if location.id == row.port_id:
				return true
		return false
	return true


static func descriptor(
	state: GameState, fleet_uid: int, descriptor_uid: int, values: Dictionary
) -> bool:
	var fleet: Fleet = state.fleet(fleet_uid)
	if fleet == null or not fields_valid(values, SHIP_FIELDS):
		return reject()
	for row: FleetShip in fleet.ships:
		if row.uid != descriptor_uid:
			continue
		var merged: Dictionary = row.to_dict()
		merged.merge(values.duplicate(true), true)
		var checked: FleetShip = FleetShip.from_dict(merged)
		if checked == null:
			return reject()
		for key: String in values:
			row.set(key, checked.get(key))
		return true
	return reject()


static func admiral(state: GameState, fleet_uid: int, person_id: int) -> bool:
	var fleet: Fleet = state.fleet(fleet_uid)
	if fleet == null or (person_id != -1 and state.person(person_id) == null):
		return reject()
	fleet.admiral_id = person_id
	return true


static func fields_valid(values: Dictionary, allowed: Array[String]) -> bool:
	if values.is_empty():
		return false
	for key: Variant in values:
		if not allowed.has(key):
			return false
	return true


static func reject() -> bool:
	Diagnostics.warn(&"fleet.world_patch_rejected")
	return false
