# 需求：DEC-REBIND / #298   验收：ACC-M13-INPUT、ACC-X-DEVICE
extends GutTest


func test_corrupt_keymaps_fall_back_with_diagnostic() -> void:
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var document: Dictionary = AppSettings.defaults()
	document.keymaps = ["broken"]
	backend.files["settings"] = JSON.stringify(document).to_utf8_buffer()
	Diagnostics.clear()
	var loaded: Dictionary = AppSettings.new(backend).load_settings()
	var fell_back: bool = loaded.keymaps is Dictionary
	if fell_back:
		fell_back = loaded.keymaps == {}
	assert_true(fell_back)
	var found: bool = false
	for entry: Dictionary in Diagnostics.history():
		if str(entry.get("code")) == "settings.keymaps_invalid":
			found = true
	assert_true(found)


func test_binding_service_exists() -> void:
	assert_true(
		ResourceLoader.exists("res://game/input/game_input_bindings.gd"),
		"DEC-REBIND要求真实InputMap改键服务"
	)


func test_roundtrip_preserves_keymaps_outside_save_slots() -> void:
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var values: Dictionary = AppSettings.defaults()
	values.keymaps = {
		"app_confirm":
		{
			"keyboard":
			{
				"kind": "key",
				"code": 87,
				"physical": false,
				"shift": false,
				"ctrl": false,
				"alt": false,
				"meta": false
			}
		}
	}
	assert_eq(AppSettings.new(backend).save_settings(values), OK)
	var equal: bool = AppSettings.new(backend).load_settings().keymaps == values.keymaps
	assert_true(equal)
	assert_eq(SaveStore.new(backend).list().size(), 0)
