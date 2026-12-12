# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:protagonist-fame
class_name HeroFame
extends RefCounted

## 现代身份/派生；写入者 K10
var id: int = 0
## protagonist-fame:00；写入者 K10
var trade: int = 0
## protagonist-fame:02；写入者 K10
var piracy: int = 0
## protagonist-fame:04；写入者 K10
var adventure: int = 0
## protagonist-fame:06；写入者 K10
var relations: Array[int] = []
## protagonist-fame:0D；写入者 K10
var rank: int = 0


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["id"] = id
	result["trade"] = trade
	result["piracy"] = piracy
	result["adventure"] = adventure
	result["relations"] = relations.duplicate()
	result["rank"] = rank
	return result


static func from_dict(data: Dictionary) -> HeroFame:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["HeroFame"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: HeroFame = HeroFame.new()
	result.id = data["id"]
	result.trade = data["trade"]
	result.piracy = data["piracy"]
	result.adventure = data["adventure"]
	var relations_values: Array = data["relations"]
	result.relations.assign(relations_values)
	result.rank = data["rank"]
	return result
