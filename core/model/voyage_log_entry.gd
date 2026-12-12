# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:voyage-log
class_name VoyageLogEntry
extends RefCounted

## 0x00 (12×年偏移+月)×31+日，233FF按WORD回绕；写入者 K10
var date_code: int = 0
## 0x02 0入港 1出航 2海战 9发现港口 12购买；其他kind显示时只印日期；写入者 K10
var kind: int = 0
## 0x04 kind0/1天数、2对手舰队槽、9港口、12商品；写入者 K10
var subject: int = 0
## 0x06 kind0/1港口、2结果(0胜/1/2)、12单价高WORD；其余写0；写入者 K10
var detail: int = 0
## 0x08 kind12单价低WORD；其余写0；写入者 K10
var price_low: int = 0
## 0x0A kind12购入量；其余写0；写入者 K10
var quantity: int = 0


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["date_code"] = date_code
	result["kind"] = kind
	result["subject"] = subject
	result["detail"] = detail
	result["price_low"] = price_low
	result["quantity"] = quantity
	return result


static func from_dict(data: Dictionary) -> VoyageLogEntry:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["VoyageLogEntry"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: VoyageLogEntry = VoyageLogEntry.new()
	result.date_code = data["date_code"]
	result.kind = data["kind"]
	result.subject = data["subject"]
	result.detail = data["detail"]
	result.price_low = data["price_low"]
	result.quantity = data["quantity"]
	return result
