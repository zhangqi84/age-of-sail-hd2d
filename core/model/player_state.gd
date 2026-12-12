# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:money-player-identity
class_name PlayerState
extends RefCounted

## money-player-identity:00；写入者 K08
var money: int = 0
## money-player-identity:04；写入者 K08
var bank_hundreds: int = 0
## money-player-identity:06；写入者 K08
var bank_remainder: int = 0
## money-player-identity:07；写入者 K13
var hero_id: int = 0
## 现代身份/派生；写入者 K13
var custom_name: String = ""


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["money"] = money
	result["bank_hundreds"] = bank_hundreds
	result["bank_remainder"] = bank_remainder
	result["hero_id"] = hero_id
	result["custom_name"] = custom_name
	return result


static func from_dict(data: Dictionary) -> PlayerState:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["PlayerState"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: PlayerState = PlayerState.new()
	result.money = data["money"]
	result.bank_hundreds = data["bank_hundreds"]
	result.bank_remainder = data["bank_remainder"]
	result.hero_id = data["hero_id"]
	result.custom_name = data["custom_name"]
	return result
