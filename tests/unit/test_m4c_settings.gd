# 需求：REQ-M11-APP   验收：ACC-M11-APP、ACC-M13-AUDIO
extends GutTest


func test_v2_migration_keeps_values_and_adds_ui_scale() -> void:
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["settings"] = (
		JSON
		. stringify({"settings_version": 2, "locale": "zh_hant", "text_speed": 4, "anim_speed": 2})
		. to_utf8_buffer()
	)
	var values: Dictionary = AppSettings.new(backend).load_settings()
	check(values.get("ui_scale_percent", -1) == 100)
	check(values["settings_version"] == AppSettings.SETTINGS_VERSION)
	var volume: Dictionary = values["volume"]
	var window: Dictionary = values["window"]
	assert_eq(volume, {"music": 80, "sfx": 80})
	assert_eq(window, {"mode": "windowed", "size": null})
	check(values["locale"] == "zh_hant")
	check(values["anim_speed"] == 2)


func test_ui_scale_invalid_values_and_immediate_animation() -> void:
	var store: AppSettings = AppSettings.new(MemorySaveBackend.new())
	for value: Variant in [0, 99, 1.25, true, "150"]:
		var values: Dictionary = AppSettings.defaults()
		values["ui_scale_percent"] = value
		store.save_settings(values)
		check(store.load_settings().get("ui_scale_percent", -1) == 100)
	var values: Dictionary = AppSettings.defaults()
	values["anim_speed"] = 0
	values["ui_scale_percent"] = 150
	store.save_settings(values)
	check(store.load_settings()["anim_speed"] == 0)
	check(store.load_settings()["ui_scale_percent"] == 150)


func check(value: Variant) -> void:
	var result: bool = value
	assert_true(result)
