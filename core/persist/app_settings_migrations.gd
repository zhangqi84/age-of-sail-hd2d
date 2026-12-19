# #98：独立实例的偏好迁移入口，不共享游戏存档迁移注册。
class_name AppSettingsMigrations
extends RefCounted
var _steps: Dictionary[int, Callable] = {}


func _init() -> void:
	_steps[1] = _version_two
	_steps[2] = _version_three
	_steps[3] = _version_four
	_steps[4] = _version_five
	_steps[5] = _version_six
	_steps[6] = _version_seven
	_steps[7] = _version_eight
	_steps[8] = _version_nine
	_steps[9] = _version_ten
	_steps[10] = _version_eleven
	_steps[11] = _version_twelve
	_steps[12] = _version_thirteen


static func _version_two(document: Dictionary) -> Dictionary:
	document["settings_version"] = 2
	document["text_speed"] = 1
	document["anim_speed"] = 1
	return document


func register(from_version: int, migration: Callable) -> bool:
	if from_version < 0 or from_version >= AppSettings.SETTINGS_VERSION:
		return false
	if _steps.has(from_version) or not migration.is_valid():
		return false
	_steps[from_version] = migration
	return true


func migrate(document: Dictionary, from_version: int) -> Dictionary:
	var result: Dictionary = document.duplicate(true)
	if from_version < 0 or from_version > AppSettings.SETTINGS_VERSION:
		return {}
	for version: int in range(from_version, AppSettings.SETTINGS_VERSION):
		if not _steps.has(version):
			return {}
		var migrated: Variant = _steps[version].call(result.duplicate(true))
		if not migrated is Dictionary:
			return {}
		result = migrated
		if result.get("settings_version") != version + 1:
			return {}
	return result


static func _version_three(document: Dictionary) -> Dictionary:
	document["settings_version"] = 3
	document["ui_scale_percent"] = 100
	return document


static func _version_four(document: Dictionary) -> Dictionary:
	document["settings_version"] = 4
	document["volume"] = {"music": 80, "sfx": 80}
	document["window"] = {"mode": "windowed", "size": null}
	return document


static func _version_five(document: Dictionary) -> Dictionary:
	document["settings_version"] = 5
	document["original_sfx"] = true
	return document


static func _version_six(document: Dictionary) -> Dictionary:
	document["settings_version"] = 6
	document["storm_shake"] = false
	return document


## hero-intro-cards.md §3.4：老用户升级后也看一次主角介绍卡。
static func _version_seven(document: Dictionary) -> Dictionary:
	document["settings_version"] = 7
	document["hero_intro_seen"] = false
	return document


## 新手引导分镜-甲板读招.md §2：老用户升级后第一场甲板读招单挑前也看一次引导。
static func _version_eight(document: Dictionary) -> Dictionary:
	document["settings_version"] = 8
	document["duel_tutorial_seen"] = false
	return document


static func _version_nine(document: Dictionary) -> Dictionary:
	document["settings_version"] = 9
	document["endings_seen"] = []
	return document


## DEC-NO-ORIGINAL-GLYPHS（用户 2026-11-18 定）：繁体“原版点阵字形”选项不做，去掉旧的预留开关字段。
static func _version_ten(document: Dictionary) -> Dictionary:
	document["settings_version"] = 10
	document.erase("zh_hant_original_glyphs")
	return document


## 用户 2026-11-24：城市里右键改为跑步、操作提示条不再常驻；老用户升级后也说明一次。
static func _version_eleven(document: Dictionary) -> Dictionary:
	document["settings_version"] = 11
	document["city_guide_seen"] = false
	document["city_default_run"] = false
	return document


## 用户 2026-12-15 反馈第 2 批（1-A）：港内默认开启跑步（按住 Shift／RT 慢走）；旧配置升级同步开启。
static func _version_twelve(document: Dictionary) -> Dictionary:
	document["settings_version"] = 12
	document["city_default_run"] = true
	return document


## #1904：旧配置与新装都沿用经典八向，只在玩家主动切换后启用渐进转舵。
static func _version_thirteen(document: Dictionary) -> Dictionary:
	document["settings_version"] = 13
	document["sea_steering"] = false
	return document
