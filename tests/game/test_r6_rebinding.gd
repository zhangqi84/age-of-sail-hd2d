# 需求：DEC-REBIND / #298   验收：ACC-M13-INPUT、ACC-X-DEVICE
extends GutTest

var _snapshot: Dictionary = {}
var _window_size: Vector2i


func before_each() -> void:
	_window_size = get_tree().root.size
	GameInputActions.register()
	for action: StringName in InputMap.get_actions():
		_snapshot[action] = InputMap.action_get_events(action)


func after_each() -> void:
	get_tree().root.size = _window_size
	for action: StringName in _snapshot:
		InputMap.action_erase_events(action)
		for event: InputEvent in _snapshot[action]:
			InputMap.action_add_event(action, event)


func test_rebind_changes_native_travel_keyboard_and_survives_registration() -> void:
	var path: String = "res://game/input/game_input_bindings.gd"
	assert_true(ResourceLoader.exists(path))
	if not ResourceLoader.exists(path):
		return
	var service: GDScript = load(path)
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_W
	key.pressed = true
	var result: Dictionary = service.call("rebind", {}, &"app_up", "keyboard", key)
	var accepted: bool = result.get("ok", false)
	assert_true(accepted)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var preferences: Dictionary = AppSettings.defaults()
	preferences.keymaps = result.keymaps
	assert_eq(AppSettings.new(backend).save_settings(preferences), OK)
	service.call("reset")
	assert_eq(TravelInput.direction_for(key, false), -1)
	# 重建偏好拥有者并从序列化后端恢复，覆盖启动时apply的接缝。
	var restored: Dictionary = AppSettings.new(backend).load_settings()
	service.call("apply", restored.keymaps)
	GameInputActions.register()
	assert_eq(TravelInput.direction_for(key, false), 0)
	assert_eq(TravelInput.direction_for(key, true), 0)
	var old: InputEventKey = InputEventKey.new()
	old.keycode = KEY_UP
	old.pressed = true
	assert_eq(TravelInput.direction_for(old, false), -1)


func test_conflicts_rejected_system_key_reserved_and_defaults_restored() -> void:
	var path: String = "res://game/input/game_input_bindings.gd"
	assert_true(ResourceLoader.exists(path))
	if not ResourceLoader.exists(path):
		return
	var service: GDScript = load(path)
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_SPACE
	var rejected: Dictionary = service.call("rebind", {}, &"app_cancel", "keyboard", key)
	var was_rejected: bool = rejected.get("ok", false) == false
	assert_true(was_rejected)
	key.keycode = KEY_F11
	rejected = service.call("rebind", {}, &"app_cancel", "keyboard", key)
	was_rejected = rejected.get("ok", false) == false
	assert_true(was_rejected)
	var pad: InputEventJoypadButton = InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_RIGHT_STICK
	pad.pressed = true
	var result: Dictionary = service.call("rebind", {}, &"app_confirm", "gamepad", pad)
	var accepted: bool = result.get("ok", false)
	assert_true(accepted)
	service.call("apply", result.keymaps)
	assert_true(pad.is_action_pressed(&"app_confirm"))
	service.call("reset")
	assert_false(pad.is_action_pressed(&"app_confirm"))


func test_touch_rebinding_page_is_available() -> void:
	assert_true(ResourceLoader.exists("res://game/ui/hd_binding_page.gd"), "按键页必须可经偏好面板触屏打开与退出")


## ACC-M13-INPUT-C04
func test_rebound_native_events_reach_city_sea_and_combat_handlers() -> void:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_W
	var rebound: Dictionary = GameInputBindings.rebind({}, &"app_up", "keyboard", key)
	GameInputBindings.apply(rebound.keymaps)
	for at_sea: bool in [false, true]:
		var controls: TravelInput = TravelInput.new()
		controls.sea = at_sea
		add_child_autofree(controls)
		watch_signals(controls)
		controls.waiting = true
		await _inject_key(KEY_W)
		assert_signal_emitted_with_parameters(controls, "answered", [&"move", 0])
		controls.paused = true
	var overlay: CombatOverlay = CombatOverlay.new()
	add_child_autofree(overlay)
	watch_signals(overlay)
	overlay.waiting = true
	overlay.map_navigation = true
	await _inject_key(KEY_W)
	assert_signal_emitted_with_parameters(overlay, "selected", [&"grid", 0x1e])


## ACC-M13-INPUT-C04
func test_rebound_menu_confirm_blocks_old_native_ui_accept() -> void:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_W
	var rebound: Dictionary = GameInputBindings.rebind({}, &"app_confirm", "keyboard", key)
	GameInputBindings.apply(rebound.keymaps)
	var host: GameUi = GameUi.new()
	host.text_service = TextService.load_from("res://content/text")
	add_child_autofree(host)
	watch_signals(host)
	var menu: MenuSpec = MenuSpec.make(&"test", [MenuOption.make(7, TextRef.ui("common.confirm"))])
	host.choose(menu)
	await wait_process_frames(4)
	host._buttons[0].grab_focus()
	await _inject_key(KEY_ENTER)
	assert_signal_emit_count(host, "answered", 0, "旧ui_accept不再绕过改键")
	await _inject_key(KEY_W)
	assert_signal_emit_count(host, "answered", 1)


## ACC-X-DEVICE
func test_rebound_pad_button_reaches_combat_native_input() -> void:
	var pad: InputEventJoypadButton = InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_RIGHT_STICK
	var rebound: Dictionary = GameInputBindings.rebind({}, &"app_cancel", "gamepad", pad)
	GameInputBindings.apply(rebound.keymaps)
	var overlay: CombatOverlay = CombatOverlay.new()
	add_child_autofree(overlay)
	watch_signals(overlay)
	overlay.waiting = true
	for pressed: bool in [true, false]:
		pad.pressed = pressed
		Input.parse_input_event(pad)
		await wait_process_frames(2)
	assert_signal_emitted_with_parameters(overlay, "selected", [&"cancel", 0])


func _inject_key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await wait_process_frames(2)


## ACC-M13-INPUT-C04
func test_modified_key_is_distinct_from_an_existing_plain_binding() -> void:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_W
	var first: Dictionary = GameInputBindings.rebind({}, &"app_confirm", "keyboard", key)
	GameInputBindings.apply(first.keymaps)
	key.shift_pressed = true
	var overlap: Dictionary = GameInputBindings.rebind(
		first.keymaps, &"app_cancel", "keyboard", key
	)
	var accepted: bool = overlap.ok
	assert_true(accepted, "修饰键与主键共同定义绑定身份")
	GameInputBindings.apply(overlap.keymaps)
	key.pressed = true
	assert_true(GameInputActions.pressed(key, &"app_cancel"))
	assert_false(GameInputActions.pressed(key, &"app_confirm"))
	key.shift_pressed = false
	assert_true(GameInputActions.pressed(key, &"app_confirm"))
	assert_false(GameInputActions.pressed(key, &"app_cancel"))


## ACC-M13-INPUT-C04
func test_corrupt_modifier_only_preference_falls_back_instead_of_trapping_confirm() -> void:
	var binding: Dictionary = {
		"kind": "key",
		"code": KEY_SHIFT,
		"physical": false,
		"shift": false,
		"ctrl": false,
		"alt": false,
		"meta": false
	}
	Diagnostics.clear()
	var applied: Dictionary = GameInputBindings.apply({"app_confirm": {"keyboard": binding}})
	assert_true(applied.is_empty())
	var diagnosed: bool = false
	for entry: Dictionary in Diagnostics.history():
		if entry.code == &"input.keymaps_invalid":
			diagnosed = true
	assert_true(diagnosed)
