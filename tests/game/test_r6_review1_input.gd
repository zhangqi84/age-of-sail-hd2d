# 需求：DEC-REBIND / PR306评审6257358255   验收：ACC-M13-INPUT、ACC-X-DEVICE
extends GutTest

var _snapshot: Dictionary = {}


func before_each() -> void:
	GameInputActions.register()
	for action: StringName in InputMap.get_actions():
		_snapshot[action] = InputMap.action_get_events(action)


func after_each() -> void:
	GameInputBindings._layout_mapper = Callable()
	for action: StringName in _snapshot:
		InputMap.action_erase_events(action)
		for event: InputEvent in _snapshot[action]:
			InputMap.action_add_event(action, event)
	UiScale.configure(1.0, 100)
	await wait_process_frames(2)


## ACC-M13-INPUT-C04
func test_direction_shared_key_rebind_keeps_number_and_keypad_defaults() -> void:
	var key: InputEventKey = _key(KEY_W)
	var result: Dictionary = GameInputBindings.rebind({}, &"app_up", "keyboard", key)
	var accepted: bool = result.ok
	assert_true(accepted)
	GameInputBindings.apply(result.keymaps)
	assert_true(key.is_action_pressed(&"app_up"))
	assert_eq(TravelInput.direction_for(key, true), 0)
	assert_eq(TravelInput.direction_for(_key(KEY_8), true), 0, "原版8方向键仍可用")
	assert_eq(TravelInput.direction_for(_key(KEY_KP_8), true), 0, "原版小键盘8仍可用")


## ACC-M13-INPUT-C04
func test_default_keyboard_bindings_are_not_rejected_as_new_conflicts() -> void:
	GameInputBindings.reset()
	var defaults: Dictionary = {}
	for action: StringName in GameInputBindings.actions():
		defaults[action] = InputMap.action_get_events(action)
	for action: StringName in defaults:
		for event: InputEvent in defaults[action]:
			if not event is InputEventKey:
				continue
			var result: Dictionary = GameInputBindings.rebind({}, action, "keyboard", event)
			var accepted: bool = result.ok
			assert_true(accepted, "默认键不能被拒绝：%s/%s" % [action, event.as_text()])
	var plain: InputEventKey = _key(KEY_EQUAL)
	var shifted: InputEventKey = _key(KEY_EQUAL)
	shifted.shift_pressed = true
	assert_false(GameInputBindings._same(plain, shifted), "修饰键属于绑定身份")


## 用户 2026-11-24：单独的 Shift／Ctrl／Alt 只给“跑步（按住）”，其他动作照旧不许；自己的修饰标记不算组合键。
func test_bare_modifier_only_for_run_action() -> void:
	for code: Key in [KEY_SHIFT, KEY_CTRL, KEY_ALT] as Array[Key]:
		var key: InputEventKey = _key(code)
		key.shift_pressed = code == KEY_SHIFT
		key.ctrl_pressed = code == KEY_CTRL
		key.alt_pressed = code == KEY_ALT
		var saved: Dictionary = GameInputBindings._encode(key, "keyboard", &"app_run")
		var stored: int = saved.get("code", 0)
		assert_eq(stored, int(code))
		for flag: String in ["shift", "ctrl", "alt", "meta"]:
			var marked: bool = saved.get(flag, true)
			assert_false(marked, "%s 不带自己的标记" % flag)
		assert_true(GameInputBindings._encode(key, "keyboard", &"app_stop").is_empty(), "其他动作不许")
	assert_true(
		GameInputBindings._encode(_key(KEY_META), "keyboard", &"app_run").is_empty(), "Meta 不放行"
	)
	var result: Dictionary = GameInputBindings.rebind({}, &"app_stop", "keyboard", _key(KEY_SHIFT))
	assert_eq(str(result.error), "unsupported")


func _key(code: Key) -> InputEventKey:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = code
	key.pressed = true
	return key


## ACC-X-DEVICE
func test_new_capture_prefers_physical_identity_and_detects_same_position_after_layout_change(
) -> void:
	var event: InputEventKey = _key(KEY_A)
	event.physical_keycode = KEY_Q
	var result: Dictionary = GameInputBindings.rebind({}, &"app_confirm", "keyboard", event)
	var accepted: bool = result.ok
	assert_true(accepted)
	var maps: Dictionary = result.keymaps
	var slots: Dictionary = maps["app_confirm"]
	var binding: Dictionary = slots["keyboard"]
	var physical: bool = binding.physical
	var code: int = binding.code
	assert_true(physical, "实际采集事件带物理码时按位置保存")
	assert_eq(code, KEY_Q)
	# 同一位置在另一布局报告另一个逻辑字母，仍然冲突。
	event.keycode = KEY_Q
	var conflict: Dictionary = GameInputBindings.rebind(maps, &"app_cancel", "keyboard", event)
	var rejected: bool = conflict.ok == false
	assert_true(rejected)


## ACC-M13-INPUT-C04
func test_old_v5_logical_preferences_keep_their_identity_after_json_restore() -> void:
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var document: Dictionary = AppSettings.defaults()
	document.keymaps = {
		"app_confirm":
		{
			"keyboard":
			{
				"kind": "key",
				"code": KEY_W,
				"physical": false,
				"shift": false,
				"ctrl": false,
				"alt": false,
				"meta": false
			}
		}
	}
	backend.files["settings"] = JSON.stringify(document).to_utf8_buffer()
	var restored: Dictionary = AppSettings.new(backend).load_settings()
	var applied: Dictionary = GameInputBindings.apply(restored.keymaps)
	var slots: Dictionary = applied["app_confirm"]
	var binding: Dictionary = slots["keyboard"]
	var physical: bool = binding.physical
	assert_false(physical, "旧v5不能被重标成物理键")
	assert_true(_key(KEY_W).is_action_pressed(&"app_confirm"))


## ACC-X-DEVICE
func test_both_locales_resolve_readable_keyboard_and_gamepad_names() -> void:
	GameInputBindings.reset()
	var text: TextService = TextService.load_from("res://content/text")
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		text.set_locale(locale)
		var confirm: String = GameInputBindings.binding_text(&"app_confirm", "keyboard", text)
		var direction: String = GameInputBindings.binding_text(&"app_dir_0", "keyboard", text)
		var pad: String = GameInputBindings.binding_text(&"app_confirm", "gamepad", text)
		assert_false(confirm.contains("ui:"), "不得把缺失文本key当显示名")
		# RC-331（线 3 繁体通读，主导 2026-12-06 派单）：繁体 Enter 键名由“換行”（另起一行之意）改为“Enter 鍵”。
		if locale == &"zh_Hans":
			assert_true(confirm.contains("回车"))
		else:
			assert_true(confirm.contains("Enter 鍵") and not confirm.contains("換行"))
		assert_true(
			direction.contains("小键盘 8") if locale == &"zh_Hans" else direction.contains("小鍵盤 8")
		)
		assert_true(direction.contains("8"))
		assert_true(direction.contains("↑"))
		assert_true(pad.contains("A "))
		assert_true(pad.contains("下方"))
		assert_false(pad.contains("Joypad"))


## ACC-M13-INPUT-C04
func test_each_modifier_is_part_of_identity_and_retained_shortcuts_still_conflict() -> void:
	var plain: InputEventKey = _key(KEY_W)
	for modifier: String in ["shift_pressed", "ctrl_pressed", "alt_pressed", "meta_pressed"]:
		var modified: InputEventKey = _key(KEY_W)
		modified.set(modifier, true)
		assert_false(GameInputBindings._same(plain, modified), modifier)
		var duplicate_key: InputEventKey = modified.duplicate() as InputEventKey
		assert_true(GameInputBindings._same(modified, duplicate_key), modifier)
	var first: Dictionary = GameInputBindings.rebind({}, &"app_up", "keyboard", plain)
	var duplicate: Dictionary = GameInputBindings.rebind(
		first.keymaps, &"app_confirm", "keyboard", _key(KEY_KP_8)
	)
	var rejected: bool = duplicate.ok == false
	assert_true(rejected, "保留的原版快捷键也参与冲突检查")


## ACC-X-DEVICE
func test_headless_without_layout_service_uses_identity_without_calling_unsupported_api() -> void:
	GameInputBindings._layout_mapper = func(_code: int) -> int:
		fail_test("无布局服务时不得调用映射器")
		return KEY_A
	assert_eq(GameInputBindings._physical_to_logical(KEY_Q, false), KEY_Q)
	GameInputBindings._layout_mapper = Callable()
	if DisplayServer.get_name() == "headless":
		var physical: InputEventKey = InputEventKey.new()
		physical.physical_keycode = KEY_Q
		assert_true(GameInputBindings._same(physical, _key(KEY_Q)))
		assert_false(GameInputBindings._same(physical, _key(KEY_A)))


## ACC-X-DEVICE
func test_mixed_identity_uses_injected_layout_mapping_and_preserves_modifiers() -> void:
	# 隔离模拟Q位置输出A；这是映射算法回归，不冒充真实AZERTY设备验收。
	GameInputBindings._layout_mapper = func(code: int) -> int:
		if code >= KEY_SPECIAL:
			fail_test("导航和小键盘枚举不得送布局转换")
		return KEY_A if code == KEY_Q else code
	for code: int in [KEY_PAGEUP, KEY_PAGEDOWN, KEY_KP_9, KEY_KP_3]:
		assert_eq(GameInputBindings._physical_to_logical(code, true), code)
	var keypad: InputEventKey = InputEventKey.new()
	keypad.physical_keycode = KEY_KP_9
	assert_false(GameInputBindings._same(keypad, _key(KEY_PAGEUP)))
	assert_true(GameInputBindings._same(keypad, _key(KEY_KP_9)))
	keypad.physical_keycode = KEY_KP_3
	assert_false(GameInputBindings._same(keypad, _key(KEY_PAGEDOWN)))
	assert_true(GameInputBindings._same(keypad, _key(KEY_KP_3)))
	var physical: InputEventKey = InputEventKey.new()
	physical.physical_keycode = KEY_Q
	assert_eq(GameInputBindings._physical_to_logical(KEY_Q, true), KEY_A)
	assert_true(GameInputBindings._same(physical, _key(KEY_A)))
	assert_false(GameInputBindings._same(physical, _key(KEY_Q)))
	var modified: InputEventKey = _key(KEY_A)
	modified.ctrl_pressed = true
	assert_false(GameInputBindings._same(physical, modified))
	physical.ctrl_pressed = true
	assert_true(GameInputBindings._same(physical, modified))
