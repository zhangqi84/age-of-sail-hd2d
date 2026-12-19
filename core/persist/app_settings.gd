# #98 PS-4：应用偏好与GameState/SaveStore隔离；只经SaveBackend存取。
class_name AppSettings
extends RefCounted

const SETTINGS_VERSION: int = 13
const DIRECTORY: String = "user://settings"
const NAME: String = "settings"
const RESERVED: Array[String] = ["view_mode", "scale"]
var _backend: SaveBackend
var _migrations: AppSettingsMigrations
var _warned: Dictionary[StringName, bool] = {}


func _init(backend: SaveBackend, migrations: AppSettingsMigrations = null) -> void:
	_backend = backend
	_migrations = migrations if migrations != null else AppSettingsMigrations.new()


static func defaults() -> Dictionary:
	# DEC-TEXT/DEC-ART-MODERN；quality未设置由K15 device_tier决定。
	# low/medium/high是偏好标签；device_tier的int编码尚未入合同，由K15显式映射，不能强转。
	var result: Dictionary = {
		"settings_version": SETTINGS_VERSION,
		"locale": "zh_hans",
		"original_sfx": true,
		"quality_tier": null,
		# DEC-HD2D-DETAILS 第 5 条：暴风镜头摇晃默认关闭，可在设置里开启。
		"storm_shake": false,
		# hero-intro-cards.md §3.4：这台机器看过主角介绍卡没有；不进存档，恢复默认后会再看一次。
		"hero_intro_seen": false,
		# 单挑新手引导（新手引导分镜-甲板读招.md §2）：这台机器看过或跳过了没有；看过就不再自动出现。
		"duel_tutorial_seen": false,
		# 城市操作说明（用户 2026-11-24）：这台机器看过没有；看过就不再自动出现。
		"city_guide_seen": false,
		# 默认跑步（用户 2026-12-15 反馈第 2 批 1-A）：开＝键盘、十字键默认跑、按住走；关＝反过来。
		"city_default_run": true,
		"sea_steering": false,
		# A4 结局演出：这台机器完整看过的结局（EndingFlow.ending_key）；看过的结局跳过确认才给“跳过全部”。
		"endings_seen": [],
		"text_speed": 1,
		"anim_speed": 1,
		"ui_scale_percent": 100,
		"volume": {"music": 80, "sfx": 80},
		"window": {"mode": "windowed", "size": null},
		"keymaps": {}
	}
	# TODO(needs-research): 产品未定项只保留空槽，不施加默认策略。
	for key: String in RESERVED:
		result[key] = null
	return result


func load_settings() -> Dictionary:
	var bytes: PackedByteArray = _backend.read(NAME)
	var parsed: Variant = _parse(bytes)
	if not parsed is Dictionary:
		var backup: Variant = _parse(_backend.read(NAME + ".bak"))
		if backup is Dictionary:
			_warn_once(&"settings.backup_restored")
			parsed = backup
		else:
			if not bytes.is_empty():
				_warn_once(&"settings.corrupt")
			return defaults()
	var document: Dictionary = parsed
	return _normalize(document)


func save_settings(document: Dictionary) -> Error:
	var error: Error = _backend.write_atomic(
		NAME, JSON.stringify(_normalize(document)).to_utf8_buffer()
	)
	if error != OK:
		_warn_once(&"settings.write_failed")
	return error


func _normalize(document: Dictionary) -> Dictionary:
	var baseline: Dictionary = defaults()
	var result: Dictionary = document.duplicate(true)
	var version: Variant = document.get("settings_version")
	var valid_version: bool = RecordValidation.check(
		version, {"type": "integer", "minimum": 0, "maximum": SETTINGS_VERSION}, {}
	)
	if valid_version:
		var number: int = version
		result = _migrations.migrate(result, number)
		valid_version = not result.is_empty()
	if not valid_version:
		_warn_once(&"settings.version")
		result = document.duplicate(true)
		for key: String in baseline:
			result[key] = baseline[key]
	for key: String in baseline:
		if not result.has(key):
			_warn_once(&"settings.missing_field")
			result[key] = baseline[key]
	for key: String in result:
		if not baseline.has(key):
			_warn_once(&"settings.unknown_field")
	# CONTENT-3：语言码只校验格式（小写字母与下划线）；有没有对应语言包由 TextService 在运行时判断。
	var locale_pattern: RegEx = RegEx.create_from_string("^[a-z]{2,3}(_[a-z0-9]+)?$")
	var locale_value: Variant = result["locale"]
	if not locale_value is String or locale_pattern.search(str(locale_value)) == null:
		result["locale"] = "zh_hans"
		_warn_once(&"settings.invalid_field")
	if not result["original_sfx"] is bool:
		result["original_sfx"] = true
		_warn_once(&"settings.invalid_field")
	if not result["storm_shake"] is bool:
		result["storm_shake"] = false
		_warn_once(&"settings.invalid_field")
	for flag: String in [
		"hero_intro_seen", "duel_tutorial_seen", "city_guide_seen", "sea_steering"
	]:
		if not result[flag] is bool:
			result[flag] = false
			_warn_once(&"settings.invalid_field")
	if not result["city_default_run"] is bool:
		result["city_default_run"] = true
		_warn_once(&"settings.invalid_field")
	result["endings_seen"] = _seen_list(result["endings_seen"])
	if result["quality_tier"] not in [null, "low", "medium", "high"]:
		result["quality_tier"] = null
		_warn_once(&"settings.invalid_field")
	# #138：文字与动画0均表示立即；动画等待不影响规则随机。
	for key: String in ["text_speed", "anim_speed"]:
		var allowed: Array[int] = [1, 2, 4]
		allowed.append(0)
		# JSON整数解析为float；先经整数域检查，排除bool/小数/字符串再查枚举。
		var valid_integer: bool = RecordValidation.check(result[key], {"type": "integer"}, {})
		var index: int = -1
		if valid_integer:
			var number: int = result[key]
			index = allowed.find(number)
		if index < 0:
			result[key] = 1
			_warn_once(&"settings.invalid_field")
		else:
			result[key] = allowed[index]
	var scale_value: Variant = result["ui_scale_percent"]
	var normalized: int = 0
	if RecordValidation.check(scale_value, {"type": "integer"}, {}):
		normalized = scale_value
	if normalized not in [80, 90, 100, 125, 150]:
		normalized = 100
		_warn_once(&"settings.invalid_field")
	result["ui_scale_percent"] = normalized
	result["volume"] = _volume(result["volume"])
	result["window"] = _window(result["window"])
	var source_keymaps: Variant = result.get("keymaps")
	var normalized_keymaps: Dictionary = normalize_keymaps(source_keymaps)
	if source_keymaps != null and not source_keymaps is Dictionary:
		_warn_once(&"settings.keymaps_invalid")
	elif source_keymaps is Dictionary:
		var source_maps: Dictionary = source_keymaps
		if normalized_keymaps.is_empty() and not source_maps.is_empty():
			_warn_once(&"settings.keymaps_invalid")
	result["keymaps"] = normalized_keymaps
	result["settings_version"] = SETTINGS_VERSION
	return result


static func _parse(bytes: PackedByteArray) -> Variant:
	if bytes.is_empty():
		return null
	var parser: JSON = JSON.new()
	if parser.parse(bytes.get_string_from_utf8()) != OK:
		return null
	return parser.data


func _warn_once(code: StringName) -> void:
	if not _warned.has(code):
		_warned[code] = true
		Diagnostics.warn(code)


## 已看结局：只留非空字符串、去重、保持原顺序；类型不对整个清空。
func _seen_list(value: Variant) -> Array:
	var result: Array = []
	if not value is Array:
		_warn_once(&"settings.invalid_field")
		return result
	var entries: Array = value
	for entry: Variant in entries:
		var key: String = entry if entry is String else ""
		if key.is_empty():
			_warn_once(&"settings.invalid_field")
		elif not result.has(key):
			result.append(key)
	return result


func _volume(value: Variant) -> Dictionary:
	var result: Dictionary = {"music": 80, "sfx": 80}
	var source: Dictionary = value if value is Dictionary else {}
	for key: String in result:
		var number: int = -1
		if RecordValidation.check(
			source.get(key), {"type": "integer", "minimum": 0, "maximum": 100}, {}
		):
			number = source[key]
		if number >= 0 and number % 10 == 0:
			result[key] = number
		else:
			_warn_once(&"settings.invalid_field")
	return result


func _window(value: Variant) -> Dictionary:
	var source: Dictionary = value if value is Dictionary else {}
	var result: Dictionary = {"mode": "windowed", "size": null}
	if source.get("mode") in ["windowed", "fullscreen"]:
		result["mode"] = source["mode"]
	else:
		_warn_once(&"settings.invalid_field")
	var size_value: Variant = source.get("size")
	if size_value == null:
		return result
	var size_array: Array = size_value if size_value is Array else []
	if size_array.size() == 2:
		if (
			RecordValidation.check(size_array[0], {"type": "integer", "minimum": 640}, {})
			and RecordValidation.check(size_array[1], {"type": "integer", "minimum": 400}, {})
		):
			# JSON数值读回为float；整数域校验后转换，匹配平台尺寸契约。
			var width: int = size_array[0]
			var height: int = size_array[1]
			result["size"] = [width, height]
			return result
	_warn_once(&"settings.invalid_field")
	return result


## DEC-REBIND：只校验序列化结构；动作归属与冲突由表现层动作表校验。
## 旧版本保留槽null兼容为默认；损坏整组回退，绝不部分应用。
static func normalize_keymaps(value: Variant) -> Dictionary:
	if value == null:
		return {}
	if not value is Dictionary:
		return {}
	var maps: Dictionary = value
	maps = maps.duplicate(true)
	for action: Variant in maps:
		if not action is String or not maps[action] is Dictionary:
			return {}
		var slots: Dictionary = maps[action]
		if slots.is_empty():
			return {}
		for device_kind: Variant in slots:
			if device_kind not in ["keyboard", "gamepad"] or not slots[device_kind] is Dictionary:
				return {}
			var binding: Dictionary = slots[device_kind]
			if device_kind == "gamepad":
				if binding.size() != 2 or binding.get("kind") != "button":
					return {}
				if not RecordValidation.check(
					binding.get("button"), {"type": "integer", "minimum": 0, "maximum": 127}, {}
				):
					return {}
				var button: int = binding.button
				binding["button"] = button
			else:
				if binding.size() != 7 or binding.get("kind") != "key":
					return {}
				if not RecordValidation.check(
					binding.get("code"), {"type": "integer", "minimum": 1, "maximum": 536870911}, {}
				):
					return {}
				var code: int = binding.code
				binding["code"] = code
				for flag: String in ["physical", "shift", "ctrl", "alt", "meta"]:
					if not binding.get(flag) is bool:
						return {}
	return maps.duplicate(true)
