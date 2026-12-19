# 需求：REQ-M11-APP   验收：ACC-M11-APP、ACC-M13-AUDIO
extends GutTest


func test_settings_framework_defaults_and_roundtrip() -> void:
	var path: String = "res://core/persist/app_settings.gd"
	assert_true(ResourceLoader.exists(path), "应用偏好框架尚未实现")
	if not ResourceLoader.exists(path):
		return
	var script: GDScript = load(path)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var settings: RefCounted = script.new(backend)
	var initial: Dictionary = settings.call("load_settings")
	check_field(initial, "locale", "zh_hans")
	assert_false(initial.has("zh_hant_original_glyphs"), "原版点阵字形开关已去掉")
	check_field(initial, "quality_tier", null)
	check_field(initial, "view_mode", null)
	assert_false(initial.has("text_delay"))
	initial["locale"] = "zh_hant"
	initial["quality_tier"] = "high"
	initial["future_option"] = {"value": 7.0}
	initial["view_mode"] = {"unapproved": true}
	var saved: int = settings.call("save_settings", initial)
	assert_eq(saved, OK)
	var loaded: Dictionary = settings.call("load_settings")
	assert_eq(loaded, initial)
	assert_eq(SaveStore.new(backend).list().size(), 0)


func test_settings_bad_main_uses_backup_and_unknown_version_defaults() -> void:
	var path: String = "res://core/persist/app_settings.gd"
	if not ResourceLoader.exists(path):
		return
	var script: GDScript = load(path)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var settings: RefCounted = script.new(backend)
	var expected: Dictionary = settings.call("load_settings")
	expected["locale"] = "zh_hant"
	settings.call("save_settings", expected)
	settings.call("save_settings", expected)
	backend.files["settings"] = "{broken".to_utf8_buffer()
	var loaded: Dictionary = settings.call("load_settings")
	assert_eq(loaded, expected)
	backend.files.erase("settings.bak")
	backend.files["settings"] = (
		'{"settings_version":99,"locale":"zh_hant","future":42}'.to_utf8_buffer()
	)
	loaded = settings.call("load_settings")
	check_field(loaded, "locale", "zh_hans")
	check_field(loaded, "future", 42.0)
	check_field(loaded, "settings_version", AppSettings.SETTINGS_VERSION)


func test_version_one_retains_preferences_and_adds_speed_defaults() -> void:
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["settings"] = (
		'{"settings_version":1,"locale":"zh_hant","quality_tier":"low"}'.to_utf8_buffer()
	)
	var settings: AppSettings = AppSettings.new(backend)
	var loaded: Dictionary = settings.load_settings()
	check_field(loaded, "settings_version", AppSettings.SETTINGS_VERSION)
	check_field(loaded, "locale", "zh_hant")
	check_field(loaded, "quality_tier", "low")
	check_field(loaded, "text_speed", 1)
	check_field(loaded, "anim_speed", 1)
	loaded.text_speed = 0
	loaded.anim_speed = 4
	assert_eq(settings.save_settings(loaded), OK)
	assert_eq(settings.load_settings(), loaded)


func test_settings_invalid_fields_warn_once_and_keep_unknown() -> void:
	var path: String = "res://core/persist/app_settings.gd"
	if not ResourceLoader.exists(path):
		return
	var script: GDScript = load(path)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var settings: RefCounted = script.new(backend)
	backend.files["settings"] = (
		(
			'{"settings_version":1,"locale":4,"zh_hant_original_glyphs":"yes",'
			+ '"quality_tier":"ultra","future":0}'
		)
		. to_utf8_buffer()
	)
	Diagnostics.clear()
	var loaded: Dictionary = settings.call("load_settings")
	var warnings: int = Diagnostics.history().size()
	settings.call("load_settings")
	assert_gt(warnings, 0)
	assert_eq(Diagnostics.history().size(), warnings)
	check_field(loaded, "locale", "zh_hans")
	assert_false(loaded.has("zh_hant_original_glyphs"), "v10 迁移去掉旧开关字段")
	check_field(loaded, "quality_tier", null)
	assert_true(loaded.has("future"))


func test_speeds_reject_bool_fraction_and_string_before_enum_matching() -> void:
	for value: Variant in [true, false, 0.5, "2"]:
		var backend: MemorySaveBackend = MemorySaveBackend.new()
		var settings: AppSettings = AppSettings.new(backend)
		var document: Dictionary = AppSettings.defaults()
		document.text_speed = value
		document.anim_speed = value
		assert_eq(settings.save_settings(document), OK)
		var loaded: Dictionary = settings.load_settings()
		check_field(loaded, "text_speed", 1)
		check_field(loaded, "anim_speed", 1)
		assert_eq(typeof(loaded.text_speed), TYPE_INT)
		assert_eq(typeof(loaded.anim_speed), TYPE_INT)


func check_field(document: Dictionary, key: String, expected: Variant) -> void:
	var equal: bool = document.get(key) == expected
	assert_true(equal, key)


# 验收：ACC-M13-AUDIO、ACC-M11-APP
func test_v4_migrates_all_prior_versions_and_validates_volume_window() -> void:
	for version: int in [1, 2, 3]:
		var backend: MemorySaveBackend = MemorySaveBackend.new()
		backend.files["settings"] = JSON.stringify({"settings_version": version}).to_utf8_buffer()
		var settings: AppSettings = AppSettings.new(backend)
		var loaded: Dictionary = settings.load_settings()
		check_field(loaded, "settings_version", AppSettings.SETTINGS_VERSION)
		check_field(loaded, "volume", {"music": 80, "sfx": 80})
		check_field(loaded, "window", {"mode": "windowed", "size": null})
	for invalid: Variant in [-10, 101, 15, true, "50", 50.5]:
		var settings: AppSettings = AppSettings.new(MemorySaveBackend.new())
		var document: Dictionary = AppSettings.defaults()
		document.volume = {"music": invalid, "sfx": 0}
		document.window = {"mode": "invalid", "size": [1, 1]}
		assert_eq(settings.save_settings(document), OK)
		var loaded: Dictionary = settings.load_settings()
		check_field(loaded, "volume", {"music": 80, "sfx": 0})
		check_field(loaded, "window", {"mode": "windowed", "size": null})


func test_original_sfx_v5_migration_default_and_roundtrip() -> void:
	assert_gte(AppSettings.SETTINGS_VERSION, 5)
	check_field(AppSettings.defaults(), "original_sfx", true)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["settings"] = (
		JSON.stringify({"settings_version": 4, "locale": "zh_hant"}).to_utf8_buffer()
	)
	var settings: AppSettings = AppSettings.new(backend)
	var values: Dictionary = settings.load_settings()
	check_field(values, "original_sfx", true)
	check_field(values, "locale", "zh_hant")
	values["original_sfx"] = false
	assert_eq(settings.save_settings(values), OK)
	check_field(settings.load_settings(), "original_sfx", false)
	values["original_sfx"] = "false"
	assert_eq(settings.save_settings(values), OK)
	check_field(settings.load_settings(), "original_sfx", true)


## DEC-HD2D-DETAILS 第 5 条：暴风镜头摇晃默认关闭；v5 存档迁移补默认，非布尔值回退。
func test_storm_shake_v6_migration_default_and_roundtrip() -> void:
	assert_gte(AppSettings.SETTINGS_VERSION, 6)
	check_field(AppSettings.defaults(), "storm_shake", false)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["settings"] = (
		JSON
		. stringify({"settings_version": 5, "locale": "zh_hant", "quality_tier": "low"})
		. to_utf8_buffer()
	)
	var settings: AppSettings = AppSettings.new(backend)
	var values: Dictionary = settings.load_settings()
	check_field(values, "storm_shake", false)
	check_field(values, "quality_tier", "low")
	values["storm_shake"] = true
	assert_eq(settings.save_settings(values), OK)
	check_field(settings.load_settings(), "storm_shake", true)
	values["storm_shake"] = 1
	assert_eq(settings.save_settings(values), OK)
	check_field(settings.load_settings(), "storm_shake", false)


## hero-intro-cards.md §3.4：看过主角介绍卡记在偏好里；旧版 6 号设置迁移后补 false，非布尔值回退。
func test_hero_intro_seen_v7_migration_default_and_roundtrip() -> void:
	assert_gte(AppSettings.SETTINGS_VERSION, 7)
	check_field(AppSettings.defaults(), "hero_intro_seen", false)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["settings"] = (
		JSON
		. stringify({"settings_version": 6, "locale": "zh_hant", "storm_shake": true})
		. to_utf8_buffer()
	)
	var settings: AppSettings = AppSettings.new(backend)
	var values: Dictionary = settings.load_settings()
	check_field(values, "hero_intro_seen", false)
	check_field(values, "storm_shake", true)
	check_field(values, "settings_version", AppSettings.SETTINGS_VERSION)
	values["hero_intro_seen"] = true
	assert_eq(settings.save_settings(values), OK)
	check_field(settings.load_settings(), "hero_intro_seen", true)
	values["hero_intro_seen"] = "yes"
	assert_eq(settings.save_settings(values), OK)
	check_field(settings.load_settings(), "hero_intro_seen", false)


## 新手引导分镜-甲板读招.md §2：看过单挑引导记在偏好里；旧版 7 号设置迁移后补 false，非布尔值回退。
func test_duel_tutorial_seen_v8_migration_default_and_roundtrip() -> void:
	assert_gte(AppSettings.SETTINGS_VERSION, 8)
	check_field(AppSettings.defaults(), "duel_tutorial_seen", false)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["settings"] = (
		JSON
		. stringify({"settings_version": 7, "locale": "zh_hant", "hero_intro_seen": true})
		. to_utf8_buffer()
	)
	var settings: AppSettings = AppSettings.new(backend)
	var values: Dictionary = settings.load_settings()
	check_field(values, "duel_tutorial_seen", false)
	check_field(values, "hero_intro_seen", true)
	check_field(values, "settings_version", AppSettings.SETTINGS_VERSION)
	values["duel_tutorial_seen"] = true
	assert_eq(settings.save_settings(values), OK)
	check_field(settings.load_settings(), "duel_tutorial_seen", true)
	values["duel_tutorial_seen"] = 1
	assert_eq(settings.save_settings(values), OK)
	check_field(settings.load_settings(), "duel_tutorial_seen", false)


## A4 结局演出：完整看过的结局记在偏好里（跳过确认据此给“跳过全部”）；旧版 8 号设置迁移后补空表，
## 坏值清掉、重复去掉。
func test_endings_seen_v9_migration_and_normalize() -> void:
	assert_gte(AppSettings.SETTINGS_VERSION, 9)
	assert_eq(_seen(AppSettings.defaults()), [])
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["settings"] = (
		JSON
		. stringify({"settings_version": 8, "locale": "zh_hant", "duel_tutorial_seen": true})
		. to_utf8_buffer()
	)
	var settings: AppSettings = AppSettings.new(backend)
	var values: Dictionary = settings.load_settings()
	assert_eq(_seen(values), [])
	check_field(values, "duel_tutorial_seen", true)
	check_field(values, "settings_version", AppSettings.SETTINGS_VERSION)
	values["endings_seen"] = ["main_0", "retired", "main_0", 3, ""]
	assert_eq(settings.save_settings(values), OK)
	assert_eq(_seen(settings.load_settings()), ["main_0", "retired"])
	values["endings_seen"] = "main_0"
	assert_eq(settings.save_settings(values), OK)
	assert_eq(_seen(settings.load_settings()), [])


func _seen(values: Dictionary) -> Array:
	var seen: Array = values["endings_seen"]
	return seen


## CONTENT-3：语言码只校验格式，新语言包（如 en、ja）的码能保存；格式不对才退回简体。
func test_locale_accepts_any_well_formed_code() -> void:
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var settings: AppSettings = AppSettings.new(backend)
	var values: Dictionary = settings.load_settings()
	for code: String in ["en", "ja", "zh_hant", "pt_br"]:
		values["locale"] = code
		assert_eq(settings.save_settings(values), OK)
		check_field(settings.load_settings(), "locale", code)
	for bad: Variant in ["../x", "EN", "", 3]:
		values["locale"] = bad
		assert_eq(settings.save_settings(values), OK)
		check_field(settings.load_settings(), "locale", "zh_hans")


## DEC-NO-ORIGINAL-GLYPHS（用户 2026-11-18）：9 号设置里残留的原版点阵字形开关在迁移时去掉，不报未知字段。
func test_original_glyphs_field_dropped_by_v10_migration() -> void:
	assert_gte(AppSettings.SETTINGS_VERSION, 10)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["settings"] = (
		JSON
		. stringify({"settings_version": 9, "locale": "zh_hant", "zh_hant_original_glyphs": true})
		. to_utf8_buffer()
	)
	Diagnostics.clear()
	var values: Dictionary = AppSettings.new(backend).load_settings()
	assert_false(values.has("zh_hant_original_glyphs"))
	check_field(values, "locale", "zh_hant")
	check_field(values, "settings_version", AppSettings.SETTINGS_VERSION)
	for entry: Dictionary in Diagnostics.history():
		var code: StringName = entry["code"]
		assert_ne(code, &"settings.unknown_field")


## 用户 2026-11-24：老用户升级后城市操作说明也出一次；看过的记得住，坏值当没看过。
func test_city_guide_seen_v11_migration_default_and_roundtrip() -> void:
	assert_gte(AppSettings.SETTINGS_VERSION, 11)
	check_field(AppSettings.defaults(), "city_guide_seen", false)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["settings"] = (
		JSON
		. stringify({"settings_version": 10, "locale": "zh_hant", "duel_tutorial_seen": true})
		. to_utf8_buffer()
	)
	var settings: AppSettings = AppSettings.new(backend)
	var values: Dictionary = settings.load_settings()
	check_field(values, "city_guide_seen", false)
	check_field(values, "duel_tutorial_seen", true)
	check_field(values, "settings_version", AppSettings.SETTINGS_VERSION)
	values["city_guide_seen"] = true
	assert_eq(settings.save_settings(values), OK)
	check_field(settings.load_settings(), "city_guide_seen", true)
	values["city_guide_seen"] = "yes"
	assert_eq(settings.save_settings(values), OK)
	check_field(settings.load_settings(), "city_guide_seen", false)


## DEC-CITY-RUN-18X（用户 2026-12-15 反馈第 2 批选 1-A）：港内默认跑步改为默认开启；
## v11 老配置迁移一次打开默认跑步，v12 起玩家手动关闭可正常持久化，非法值回退为开。
func test_city_default_run_v12_migration_default_and_roundtrip() -> void:
	assert_eq(AppSettings.SETTINGS_VERSION, 13)
	check_field(AppSettings.defaults(), "city_default_run", true)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["settings"] = (
		JSON
		. stringify(
			{
				"settings_version": 11,
				"locale": "zh_hant",
				"city_guide_seen": true,
				"city_default_run": false
			}
		)
		. to_utf8_buffer()
	)
	var settings: AppSettings = AppSettings.new(backend)
	var values: Dictionary = settings.load_settings()
	check_field(values, "settings_version", AppSettings.SETTINGS_VERSION)
	check_field(values, "city_guide_seen", true)
	check_field(values, "city_default_run", true)
	values["city_default_run"] = false
	assert_eq(settings.save_settings(values), OK)
	check_field(settings.load_settings(), "city_default_run", false)
	values["city_default_run"] = 1
	assert_eq(settings.save_settings(values), OK)
	check_field(settings.load_settings(), "city_default_run", true)


func test_sea_steering_v13_defaults_classic_and_roundtrips() -> void:
	check_field(AppSettings.defaults(), "sea_steering", false)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var old: Dictionary = {"settings_version": 12, "city_default_run": false, "locale": "zh_hant"}
	backend.files["settings"] = JSON.stringify(old).to_utf8_buffer()
	var settings: AppSettings = AppSettings.new(backend)
	var values: Dictionary = settings.load_settings()
	check_field(values, "settings_version", AppSettings.SETTINGS_VERSION)
	check_field(values, "city_default_run", false)
	check_field(values, "locale", "zh_hant")
	check_field(values, "sea_steering", false)
	values["sea_steering"] = true
	assert_eq(settings.save_settings(values), OK)
	check_field(settings.load_settings(), "sea_steering", true)
	values["sea_steering"] = "true"
	assert_eq(settings.save_settings(values), OK)
	check_field(settings.load_settings(), "sea_steering", false)
