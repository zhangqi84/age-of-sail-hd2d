# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:prefix
class_name SessionSettings
extends RefCounted

## 0x01（DS:CA5）；ESC W 计时系数，不是文字速度（MOD-13:EFFECTIVE:R04）；写入者 K13
var text_delay: int = 0
## prefix:02；写入者 K13
var sea_delay: int = 0
## prefix:04；写入者 K13
var mouse_speed: int = 0
## prefix:05；写入者 K13
var scroll_range: int = 0
## prefix:00；写入者 K13
var enabled_option_0: bool = false
## prefix:00；写入者 K13/K11（F4清位）
var enabled_option_1: bool = false
## prefix:00；写入者 K13
var enabled_option_2: bool = false
## prefix:00；写入者 K13
var enabled_option_3: bool = false
## prefix:00；写入者 K13
var enabled_option_4: bool = false
## prefix:00；写入者 K13
var enabled_option_5: bool = false
## prefix:00；写入者 K13/K11（F4清位）
var enabled_option_6: bool = false
## prefix:00；写入者 K13
var enabled_option_7: bool = false


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["text_delay"] = text_delay
	result["sea_delay"] = sea_delay
	result["mouse_speed"] = mouse_speed
	result["scroll_range"] = scroll_range
	result["enabled_option_0"] = enabled_option_0
	result["enabled_option_1"] = enabled_option_1
	result["enabled_option_2"] = enabled_option_2
	result["enabled_option_3"] = enabled_option_3
	result["enabled_option_4"] = enabled_option_4
	result["enabled_option_5"] = enabled_option_5
	result["enabled_option_6"] = enabled_option_6
	result["enabled_option_7"] = enabled_option_7
	return result


static func from_dict(data: Dictionary) -> SessionSettings:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["SessionSettings"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: SessionSettings = SessionSettings.new()
	result.text_delay = data["text_delay"]
	result.sea_delay = data["sea_delay"]
	result.mouse_speed = data["mouse_speed"]
	result.scroll_range = data["scroll_range"]
	result.enabled_option_0 = data["enabled_option_0"]
	result.enabled_option_1 = data["enabled_option_1"]
	result.enabled_option_2 = data["enabled_option_2"]
	result.enabled_option_3 = data["enabled_option_3"]
	result.enabled_option_4 = data["enabled_option_4"]
	result.enabled_option_5 = data["enabled_option_5"]
	result.enabled_option_6 = data["enabled_option_6"]
	result.enabled_option_7 = data["enabled_option_7"]
	return result
