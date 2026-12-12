# 需求：REQ-M13-AUDIO、REQ-M13-INPUT   验收：ACC-M13-AUDIO、ACC-M13-INPUT、ACC-X-AUDIO-GATE
extends GutTest


func test_modern_player_has_four_owned_sounds_and_uses_sfx_bus() -> void:
	var player: UiSfxPlayer = UiSfxPlayer.new()
	add_child_autofree(player)
	var played: Array[StringName] = []
	player.played.connect(func(kind: StringName) -> void: played.append(kind))
	for kind: StringName in [&"cursor", &"confirm", &"cancel", &"reject"]:
		player.play(kind)
	assert_eq(played, [&"cursor", &"confirm", &"cancel", &"reject"])
	for voice: AudioStreamPlayer in player._voices:
		assert_eq(voice.bus, &"Sfx")
	MusicPlayer.set_volumes(1.0, 1.0, 0.0)
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Sfx")))
	player.stop()
	for voice: AudioStreamPlayer in player._voices:
		assert_false(voice.playing)
	MusicPlayer.set_volumes(1.0, 1.0, 1.0)


func test_real_rejected_cancel_then_confirmation_emit_once() -> void:
	var original_size: Vector2i = get_window().size
	get_window().size = Vector2i(1280, 720)
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	var sounds: Array[StringName] = []
	host.ui_sound.connect(func(kind: StringName) -> void: sounds.append(kind))
	var menu: MenuSpec = MenuSpec.make(&"sfx.test")
	menu.cancellable = false
	menu.options.append(MenuOption.make(7, TextRef.ui("common.confirm")))
	host.choose(menu)
	# #265整行确认只接受可见控件；先等待容器完成布局，再测试原有声音次数。
	for _frame: int in 3:
		await get_tree().process_frame
	assert_true(
		host._scroll.get_global_rect().encloses(host._buttons[0].get_global_rect()),
		(
			"输入夹具 viewport=%s scroll=%s button=%s scale=%s"
			% [
				get_viewport().get_visible_rect(),
				host._scroll.get_global_rect(),
				host._buttons[0].get_global_rect(),
				UiScale.factor
			]
		)
	)
	sounds.clear()
	var rejected: InputEventKey = InputEventKey.new()
	rejected.physical_keycode = KEY_ESCAPE
	rejected.pressed = true
	Input.parse_input_event(rejected)
	await get_tree().process_frame
	assert_true(host.active)
	assert_eq(sounds, [&"reject"])
	var release: InputEventKey = InputEventKey.new()
	release.physical_keycode = KEY_ESCAPE
	Input.parse_input_event(release)
	var accept: InputEventJoypadButton = InputEventJoypadButton.new()
	accept.button_index = JOY_BUTTON_A
	accept.pressed = true
	Input.parse_input_event(accept)
	await get_tree().process_frame
	assert_false(host.active)
	assert_eq(sounds, [&"reject", &"confirm"])
	accept.pressed = false
	Input.parse_input_event(accept)
	await get_tree().process_frame
	get_window().size = original_size
	await get_tree().process_frame
