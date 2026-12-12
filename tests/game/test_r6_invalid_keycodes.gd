# 需求：DEC-REBIND / #298   验收：ACC-M13-INPUT、ACC-X-DEVICE
# 坏偏好不得以不存在的键身份替换确认；保存读回仍走生产JSON整数规范化。
extends GutTest

var _snapshot: Dictionary = {}


func before_each() -> void:
	GameInputActions.register()
	for action: StringName in InputMap.get_actions():
		_snapshot[action] = InputMap.action_get_events(action)


func after_each() -> void:
	for action: StringName in _snapshot:
		InputMap.action_erase_events(action)
		for event: InputEvent in _snapshot[action]:
			InputMap.action_add_event(action, event)


## ACC-M13-INPUT-C04
func test_unknown_logical_key_in_json_restores_default_confirm_and_warns() -> void:
	_check_invalid(false)


## ACC-M13-INPUT-C04
func test_unknown_physical_key_in_json_restores_default_confirm_and_warns() -> void:
	_check_invalid(true)


func _check_invalid(physical: bool) -> void:
	# 独立审查的复现输入：含修饰位与未知code，原实现可写入InputMap却永远收不到真实按键。
	var invalid_code: int = 536870911
	Diagnostics.clear()
	var applied: Dictionary = _restore(invalid_code, physical)
	assert_true(applied.is_empty(), "未知键身份必须使整组偏好回退")
	var warned: bool = false
	for entry: Dictionary in Diagnostics.history():
		if entry.code == &"input.keymaps_invalid":
			warned = true
	assert_true(warned)
	var enter: InputEventKey = InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	assert_true(enter.is_action_pressed(&"app_confirm"), "默认确认仍可达")
	var invalid: InputEventKey = InputEventKey.new()
	if physical:
		invalid.physical_keycode = invalid_code
	else:
		invalid.keycode = invalid_code
	var captured: Dictionary = GameInputBindings.rebind({}, &"app_confirm", "keyboard", invalid)
	var rejected: bool = captured.ok == false
	assert_true(rejected, "采集与偏好读回使用相同键身份校验")


## ACC-X-DEVICE
func test_common_and_international_named_keys_survive_json_number_normalization() -> void:
	for code: int in [
		KEY_A,
		KEY_BRACKETLEFT,
		KEY_KP_ENTER,
		KEY_F13,
		KEY_YEN,
		KEY_SECTION,
		KEY_GLOBE,
		KEY_JIS_EISU,
		KEY_JIS_KANA
	]:
		for physical: bool in [false, true]:
			var applied: Dictionary = _restore(code, physical)
			assert_false(applied.is_empty(), "合法键身份不能按英文小表裁掉：%d" % code)
			var event: InputEventKey = InputEventKey.new()
			if physical:
				event.physical_keycode = code
			else:
				event.keycode = code
			event.pressed = true
			assert_true(event.is_action_pressed(&"app_confirm"))


func _restore(code: int, physical: bool) -> Dictionary:
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var preferences: Dictionary = AppSettings.defaults()
	preferences.keymaps = {
		"app_confirm":
		{
			"keyboard":
			{
				"kind": "key",
				"code": code,
				"physical": physical,
				"shift": false,
				"ctrl": false,
				"alt": false,
				"meta": false
			}
		}
	}
	backend.files["settings"] = JSON.stringify(preferences).to_utf8_buffer()
	var loaded: Dictionary = AppSettings.new(backend).load_settings()
	return GameInputBindings.apply(loaded.keymaps)


## ACC-M13-INPUT-C04
func test_reserved_special_gap_and_invalid_unicode_are_rejected_without_formatting_them() -> void:
	for code: int in [KEY_MENU - 1, 0x110000, KEY_UNKNOWN]:
		for physical: bool in [false, true]:
			var applied: Dictionary = _restore(code, physical)
			assert_true(applied.is_empty(), "保留孔洞/非法Unicode不是可达按键：%d" % code)
