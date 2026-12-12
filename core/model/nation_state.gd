# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:countries
class_name NationState
extends RefCounted

## 现代身份/派生；写入者 K10
var id: int = 0
## countries:00；写入者 K10
var guild_profit: int = 0
## countries:02；写入者 K10
var target_nation: int = 0
## countries:03；写入者 K10
var strategy_mode: int = 0
## countries:04；写入者 K10
var merchant_port_id: int = 0
## countries:05；写入者 K10
var gold_aid_thousands: int = 0
## countries:06；写入者 K10
var aid_accumulator: int = 0
## countries:07；写入者 K10
var aid_ship_type_id: int = 0
## countries:08；写入者 K10
var aid_ship_count: int = 0
## countries:09；写入者 K10
var aggression: int = 0
## countries:0A；写入者 K10
var capital_port_id: int = 0
## countries:0B；写入者 K10
var relations: Array[int] = []
## countries:19；写入者 K10
var event_port_ids: Array[int] = []
## countries:12；写入者 K10
var relation_modes: Array[int] = []
## countries:12；写入者 K10
var allied: Array[bool] = []
## countries:12；写入者 K10
var blockaded: Array[bool] = []
## countries:12；写入者 K10
var relation_condition_64: Array[bool] = []
## countries:12；写入者 K10
var relation_condition_128: Array[bool] = []


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["id"] = id
	result["guild_profit"] = guild_profit
	result["target_nation"] = target_nation
	result["strategy_mode"] = strategy_mode
	result["merchant_port_id"] = merchant_port_id
	result["gold_aid_thousands"] = gold_aid_thousands
	result["aid_accumulator"] = aid_accumulator
	result["aid_ship_type_id"] = aid_ship_type_id
	result["aid_ship_count"] = aid_ship_count
	result["aggression"] = aggression
	result["capital_port_id"] = capital_port_id
	result["relations"] = relations.duplicate()
	result["event_port_ids"] = event_port_ids.duplicate()
	result["relation_modes"] = relation_modes.duplicate()
	result["allied"] = allied.duplicate()
	result["blockaded"] = blockaded.duplicate()
	result["relation_condition_64"] = relation_condition_64.duplicate()
	result["relation_condition_128"] = relation_condition_128.duplicate()
	return result


static func from_dict(data: Dictionary) -> NationState:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["NationState"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: NationState = NationState.new()
	result.id = data["id"]
	result.guild_profit = data["guild_profit"]
	result.target_nation = data["target_nation"]
	result.strategy_mode = data["strategy_mode"]
	result.merchant_port_id = data["merchant_port_id"]
	result.gold_aid_thousands = data["gold_aid_thousands"]
	result.aid_accumulator = data["aid_accumulator"]
	result.aid_ship_type_id = data["aid_ship_type_id"]
	result.aid_ship_count = data["aid_ship_count"]
	result.aggression = data["aggression"]
	result.capital_port_id = data["capital_port_id"]
	var relations_values: Array = data["relations"]
	result.relations.assign(relations_values)
	var event_port_ids_values: Array = data["event_port_ids"]
	result.event_port_ids.assign(event_port_ids_values)
	var relation_modes_values: Array = data["relation_modes"]
	result.relation_modes.assign(relation_modes_values)
	var allied_values: Array = data["allied"]
	result.allied.assign(allied_values)
	var blockaded_values: Array = data["blockaded"]
	result.blockaded.assign(blockaded_values)
	var relation_condition_64_values: Array = data["relation_condition_64"]
	result.relation_condition_64.assign(relation_condition_64_values)
	var relation_condition_128_values: Array = data["relation_condition_128"]
	result.relation_condition_128.assign(relation_condition_128_values)
	return result
