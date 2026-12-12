# PS-3：正式版本从1开始；迁移注册在实例上，测试注入不污染后续读档。
class_name SaveMigrations
extends RefCounted
var _steps: Dictionary[int, Callable] = {}


func _init() -> void:
	_steps[1] = _version_two
	_steps[2] = _version_three
	_steps[3] = _version_four
	_steps[4] = _version_five
	_steps[5] = _version_six


static func _version_two(document: Dictionary) -> Dictionary:
	document["save_version"] = 2
	document["game_time_seconds"] = 0
	return document


## #308 / R6:DOS-CH:LANDING:SITE：旧现代档不反推邻点；无字段保留kind旧行为。
static func _version_three(document: Dictionary) -> Dictionary:
	document["save_version"] = 3
	var state_value: Variant = document.get("state", {})
	if not state_value is Dictionary:
		return {}
	var state: Dictionary = state_value
	var voyage_value: Variant = state.get("voyage", {})
	if not voyage_value is Dictionary:
		return {}
	var voyage: Dictionary = voyage_value
	state["voyage"] = voyage
	if not voyage.has("current_landing_site_id"):
		voyage["current_landing_site_id"] = -1
		if voyage.get("landing_kind", 0) != 0:
			Diagnostics.warn(&"voyage.saved_landing_site_legacy")
	return document


## #321 中文1BB90/1BE4C：旧档无航海日志区，按原版新游戏初值（768字节全FF）补空列表；
## 已有字段不覆盖，重复迁移结果相同。
static func _version_four(document: Dictionary) -> Dictionary:
	document["save_version"] = 4
	var state_value: Variant = document.get("state", {})
	if not state_value is Dictionary:
		return {}
	var state: Dictionary = state_value
	if not state.has("voyage_log"):
		state["voyage_log"] = []
	return document


## 库存槽残留健康度：旧档没有这张表。迁移只升版本；SaveStore 读档时按当前数据包开局表
## （原版模板，全为 100）补齐，已有字段不覆盖，重复迁移结果相同。
static func _version_five(document: Dictionary) -> Dictionary:
	document["save_version"] = 5
	return document


## NAV-20 / R6:DOS-CH:LANDING:WATER：旧档登陆中（kind≠0）缺水域时按kind补：沙漠2为0，
## 普通1与村落3为1（中文3A21D默认置1、只有选中59h沙漠才置0）。kind为0不补。
static func _version_six(document: Dictionary) -> Dictionary:
	document["save_version"] = 6
	var state_value: Variant = document.get("state", {})
	if not state_value is Dictionary:
		return {}
	var state: Dictionary = state_value
	var voyage_value: Variant = state.get("voyage", {})
	if not voyage_value is Dictionary:
		return {}
	var voyage: Dictionary = voyage_value
	# 存档经JSON往返，整数会读成float；两种都按整数比较。
	var raw: Variant = voyage.get("landing_kind", 0)
	var kind: int = 0
	if raw is int:
		kind = raw
	elif raw is float:
		var number: float = raw
		kind = roundi(number)
	if not voyage.has("current_landing_water") and kind != 0:
		voyage["current_landing_water"] = 0 if kind == 2 else 1
		Diagnostics.warn(&"voyage.saved_landing_water_legacy", {"landing_kind": kind})
	return document


func register(from_version: int, migration: Callable) -> bool:
	if (
		from_version < 0
		or from_version >= SaveData.SAVE_VERSION
		or _steps.has(from_version)
		or not migration.is_valid()
	):
		return false
	_steps[from_version] = migration
	return true


func migrate(document: Dictionary, from_version: int) -> Dictionary:
	var result: Dictionary = document.duplicate(true)
	if from_version < 0 or from_version > SaveData.SAVE_VERSION:
		return {}
	for version: int in range(from_version, SaveData.SAVE_VERSION):
		if not _steps.has(version):
			return {}
		var migrated: Variant = _steps[version].call(result.duplicate(true))
		if not migrated is Dictionary:
			return {}
		result = migrated
		if result.get("save_version") != version + 1:
			return {}
	return result
