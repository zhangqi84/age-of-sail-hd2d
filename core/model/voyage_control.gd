# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:prefix
class_name VoyageControl
extends RefCounted

## prefix:0D；写入者 K07
var wind_speed: int = 0
## prefix:0D；写入者 K07
var wind_direction: int = 0
## prefix:0D；写入者 K07
var wind_region: int = 0
## prefix:0E；写入者 K07
var current_speed: int = 0
## prefix:0E；写入者 K07
var current_direction: int = 0
## prefix:0E；写入者 K07
var current_weather_region: int = 0
## prefix:0F；写入者 K07
var anomaly: int = 0
## prefix:0F；写入者 K07
var rats: bool = false
## prefix:0F；写入者 K07
var scurvy: bool = false
## prefix:0F；写入者 K07
var announcement_pending: bool = false
## prefix:0F；写入者 K07
var announced: bool = false
## prefix:361；写入者 K07
var landing_kind: int = 0
## prefix:361；写入者 K07
var anchored: bool = false
## prefix:361；写入者 K07
var auto_navigation: bool = false
## prefix:402；写入者 K07
var balm_days: int = 0
## R6:DOS-CH:LANDING:SITE 中文DS8246的现代持久地点；写入者 K07
var current_landing_site_id: int = -1
## R6:DOS-CH:LANDING:WATER 中文DSB8DE的现代持久水域（1有水、0沙漠）；写入者 K07
var current_landing_water: int = -1


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["wind_speed"] = wind_speed
	result["wind_direction"] = wind_direction
	result["wind_region"] = wind_region
	result["current_speed"] = current_speed
	result["current_direction"] = current_direction
	result["current_weather_region"] = current_weather_region
	result["anomaly"] = anomaly
	result["rats"] = rats
	result["scurvy"] = scurvy
	result["announcement_pending"] = announcement_pending
	result["announced"] = announced
	result["landing_kind"] = landing_kind
	result["anchored"] = anchored
	result["auto_navigation"] = auto_navigation
	result["balm_days"] = balm_days
	if current_landing_site_id != -1:
		result["current_landing_site_id"] = current_landing_site_id
	if current_landing_water != -1:
		result["current_landing_water"] = current_landing_water
	return result


static func from_dict(data: Dictionary) -> VoyageControl:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["VoyageControl"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: VoyageControl = VoyageControl.new()
	result.wind_speed = data["wind_speed"]
	result.wind_direction = data["wind_direction"]
	result.wind_region = data["wind_region"]
	result.current_speed = data["current_speed"]
	result.current_direction = data["current_direction"]
	result.current_weather_region = data["current_weather_region"]
	result.anomaly = data["anomaly"]
	result.rats = data["rats"]
	result.scurvy = data["scurvy"]
	result.announcement_pending = data["announcement_pending"]
	result.announced = data["announced"]
	result.landing_kind = data["landing_kind"]
	result.anchored = data["anchored"]
	result.auto_navigation = data["auto_navigation"]
	result.balm_days = data["balm_days"]
	result.current_landing_site_id = data.get("current_landing_site_id", -1)
	result.current_landing_water = data.get("current_landing_water", -1)
	return result
