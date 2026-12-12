# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:reserve-ship-slots
class_name FleetShip
extends RefCounted

## 现代身份/派生；写入者 K09
var slot: int = 0
## 现代身份/派生；写入者 K09
var uid: int = 0
## 现代身份/派生；写入者 K09
var ship_link: String = ""
## reserve-ship-slots:00；写入者 K09
var crew: int = 0
## reserve-ship-slots:02；写入者 K09
var durability: int = 0
## reserve-ship-slots:03；写入者 K09
var max_durability: int = 0
## reserve-ship-slots:04；写入者 K09
var rudder: int = 0
## reserve-ship-slots:05；写入者 K09
var sails: int = 0
## reserve-ship-slots:06；写入者 K09
var cannons: int = 0
## reserve-ship-slots:07；写入者 K09
var raw_ship_index: int = 0
## reserve-ship-slots:07；写入者 K09
var ship_uid: int = 0
## reserve-ship-slots:08；写入者 K09
var cannon_type: int = 0
## reserve-ship-slots:08；写入者 K09
var activity: int = 0
## reserve-ship-slots:08；写入者 K09
var equipment_condition_8: bool = false
## reserve-ship-slots:08；写入者 K09
var equipment_condition_64: bool = false
## reserve-ship-slots:08；写入者 K09
var equipment_condition_128: bool = false


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["slot"] = slot
	result["uid"] = uid
	result["ship_link"] = ship_link
	result["crew"] = crew
	result["durability"] = durability
	result["max_durability"] = max_durability
	result["rudder"] = rudder
	result["sails"] = sails
	result["cannons"] = cannons
	result["raw_ship_index"] = raw_ship_index
	result["ship_uid"] = ship_uid
	result["cannon_type"] = cannon_type
	result["activity"] = activity
	result["equipment_condition_8"] = equipment_condition_8
	result["equipment_condition_64"] = equipment_condition_64
	result["equipment_condition_128"] = equipment_condition_128
	return result


static func from_dict(data: Dictionary) -> FleetShip:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["FleetShip"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: FleetShip = FleetShip.new()
	result.slot = data["slot"]
	result.uid = data["uid"]
	result.ship_link = data["ship_link"]
	result.crew = data["crew"]
	result.durability = data["durability"]
	result.max_durability = data["max_durability"]
	result.rudder = data["rudder"]
	result.sails = data["sails"]
	result.cannons = data["cannons"]
	result.raw_ship_index = data["raw_ship_index"]
	result.ship_uid = data["ship_uid"]
	result.cannon_type = data["cannon_type"]
	result.activity = data["activity"]
	result.equipment_condition_8 = data["equipment_condition_8"]
	result.equipment_condition_64 = data["equipment_condition_64"]
	result.equipment_condition_128 = data["equipment_condition_128"]
	return result
