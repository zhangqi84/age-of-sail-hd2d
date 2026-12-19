# 需求：REQ-M13-INPUT   验收：无（#1904，Q5 自由转舵、抢占和漂航节奏）
extends HdReleaseTest

const SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")
var view: Hd2dSeaView
var fleet: Fleet
var voyage: VoyageControl
var answers: Array[SeaCommand] = []


func _sea() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	session.ctx.state.settings.sea_delay = 5
	fleet = session.ctx.state.player_fleet()
	fleet.world_x = 14
	fleet.world_y = 13
	fleet.fraction_x = 30
	fleet.fraction_y = 30
	fleet.heading = 2
	voyage = session.ctx.state.voyage
	voyage.anchored = false
	var world: WorldService = session.ctx.services.world
	world.sea_origin = Vector2i(3, 2)
	var stage: Node3D = SEA.instantiate()
	add_child_autofree(stage)
	view = stage.get_node("View")
	# 补间由测试手动推进，避免高帧率下拿帧数当时间。
	view.configure(session, null, 0.01)
	view.enter(session.ctx.state)
	view.controls.steering.enabled = true
	answers.clear()


func after_each() -> void:
	if is_instance_valid(view):
		view.leave()
	view = null
	await super.after_each()


func _ask() -> void:
	var command: SeaCommand = await view.request_input()
	answers.append(command)
	if command.action == &"move":
		assert_true(ControlRules.manual(voyage, fleet, command.value))
	elif command.action == &"stop":
		ControlRules.toggle_anchor(voyage)


func _key(code: Key, down: bool, echo: bool = false) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.echo = echo
	get_viewport().push_input(event, true)


func _axis(axis: JoyAxis, value: float) -> void:
	var motion: InputEventJoypadMotion = InputEventJoypadMotion.new()
	motion.axis = axis
	motion.axis_value = value
	get_viewport().push_input(motion, true)


func _manual(helm: SeaSteering, heading: int, goal: int, control: VoyageControl) -> int:
	var command: SeaCommand = SeaCommand.new()
	helm.manual(command, heading, Vector2(MoveRules.VECTORS[goal]).normalized(), control)
	return command.value


func test_shortest_path_all_bearings_and_right_about_face() -> void:
	var control: VoyageControl = VoyageControl.new()
	control.anchored = false
	for start: int in 8:
		for goal: int in 8:
			var helm: SeaSteering = SeaSteering.new()
			helm.enabled = true
			var heading: int = start
			var distance: int = mini(absi(start - goal), 8 - absi(start - goal))
			for index: int in distance:
				var next: int = _manual(helm, heading, goal, control)
				assert_true(posmod(next - heading, 8) in [1, 7])
				if distance == 4:
					assert_eq(posmod(next - heading, 8), 1)
				heading = next
			assert_eq(heading, goal)
			assert_eq(_manual(helm, heading, goal, control), goal)
		var outbound: SeaSteering = SeaSteering.new()
		outbound.enabled = true
		assert_eq(_manual(outbound, 8, start, control), start)


func test_takeover_uses_current_heading_but_anchor_starts_directly() -> void:
	var helm: SeaSteering = SeaSteering.new()
	var control: VoyageControl = VoyageControl.new()
	assert_eq(_manual(helm, 2, 6, control), 6)
	helm.enabled = true
	control.anchored = true
	assert_eq(_manual(helm, 2, 6, control), 6)
	control.auto_navigation = true
	assert_eq(_manual(helm, 2, 6, control), 3)
	helm.enabled = false
	assert_eq(helm.aim, Vector2.ZERO)


func test_tap_finishes_on_drift_without_extra_ticks_and_shows_goal() -> void:
	_sea()
	_ask()
	_key(KEY_UP, true)
	_key(KEY_UP, false)
	assert_eq(fleet.heading, 1)
	assert_eq(answers.size(), 1)
	var way: Hd2dSeaWayfinding = Hd2dSeaWayfinding.of(view)
	way.sync_now()
	assert_lt(way.overlay.helm_direction.y, -0.9)
	_ask()
	await get_tree().process_frame
	assert_eq(answers.size(), 1, "上一拍没有补间，等待原有周期")
	view._idle_elapsed(view._idle_token)
	assert_eq(fleet.heading, 0)
	assert_eq(answers.size(), 2)
	assert_eq(view._pace.tick, view.step_duration() + 0.5)
	way.sync_now()
	assert_eq(way.overlay.helm_direction, Vector2.ZERO)
	_ask()
	view._idle_elapsed(view._idle_token)
	assert_true(answers[-1].cancelled, "到位后恢复空拍")


func test_keypad_hold_changes_course_without_repeated_cuts_and_stop_wins() -> void:
	_sea()
	_ask()
	_key(KEY_KP_4, true)
	assert_eq(fleet.heading, 3)
	view.play_step(Vector2i(14, 13), Vector2i(15, 14), 3)
	_ask()
	var tween: Tween = view._tween
	_key(KEY_KP_4, true, true)
	_key(KEY_KP_4, false)
	_key(KEY_UP, true)
	assert_true(tween.is_running())
	assert_eq(answers.size(), 1)
	assert_eq(view.controls.steering.aim, Vector2.UP)
	tween.custom_step(50.0)
	assert_eq(fleet.heading, 2, "改舵后从当前东南转回东")
	view.play_step(Vector2i(15, 14), Vector2i(16, 14), 2)
	_ask()
	_key(KEY_S, true)
	_key(KEY_S, false)
	await get_tree().process_frame
	assert_true(voyage.anchored)
	assert_eq(view.controls.steering.aim, Vector2.ZERO)
	_key(KEY_UP, true, true)
	assert_eq(view.controls.held, -1, "停船后旧键连发不能起锚")
	_key(KEY_UP, false)
	_ask()
	_key(KEY_KP_4, true)
	_key(KEY_KP_4, false)
	assert_false(voyage.anchored)
	assert_eq(fleet.heading, 6)


func test_touch_turn_from_auto_and_new_destination_cancel_pending() -> void:
	_sea()
	voyage.auto_navigation = true
	_ask()
	view.controls.hold_direction(6, true)
	view.controls.hold_direction(6, false)
	assert_false(voyage.auto_navigation)
	assert_eq(fleet.heading, 3)
	assert_eq(view.controls.steering.aim, Vector2.LEFT)
	_ask()
	_key(KEY_5, true)
	_key(KEY_5, false)
	assert_eq(answers[-1].action, &"destination")
	assert_eq(view.controls.steering.aim, Vector2.ZERO)


func test_stick_must_return_to_center_after_anchor() -> void:
	_sea()
	_ask()
	_axis(JOY_AXIS_LEFT_X, -1.0)
	assert_eq(fleet.heading, 3)
	view.request_sidebar(&"stop")
	_ask()
	await get_tree().process_frame
	assert_true(voyage.anchored)
	_ask()
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	_axis(JOY_AXIS_LEFT_X, -0.95)
	assert_eq(answers.size(), 2)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_axis(JOY_AXIS_LEFT_Y, -1.0)
	assert_eq(fleet.heading, 0)
	assert_false(voyage.anchored)


func test_pausing_freezes_turn_and_battle_discards_it() -> void:
	_sea()
	_ask()
	_key(KEY_LEFT, true)
	_key(KEY_LEFT, false)
	_ask()
	view.set_input_paused(true)
	view._idle_elapsed(view._idle_token)
	assert_eq(answers.size(), 1)
	view.set_input_paused(false)
	view._idle_elapsed(view._idle_token)
	assert_eq(fleet.heading, 4)
	var event: GameEvent = GameEvent.new()
	event.type = &"combat.preparing"
	view.on_event(event)
	assert_eq(view.controls.steering.aim, Vector2.ZERO)


## 按原演示的松手漂航节奏逐帧走完整个掉头。检查实际补间的船头、轨迹与镜头追踪点。
func test_about_face_never_pauses_or_side_slips_between_steps() -> void:
	_sea()
	var start: Vector3 = view.player.position
	var previous: Vector3 = start
	var bow: Vector2 = view.player.facing()
	for part: int in 4:
		_ask()
		if part == 0:
			_key(KEY_LEFT, true)
			_key(KEY_LEFT, false)
		else:
			view._idle_elapsed(view._idle_token)
		assert_eq(fleet.heading, 3 + part)
		var chord: Vector2 = Vector2(answers[-1].course).normalized()
		var goal: Vector3 = previous + Vector3(chord.x, 0.0, chord.y) * 0.5
		view._pace.begin_tick(0.7, view.clock.now_usec())
		view._pace._ended_usec = -1
		view._play_points(previous, goal, fleet.heading)
		var tween: Tween = view._tween
		for frame: int in 21:
			tween.custom_step(1.0 / 30.0)
			var next: Vector2 = view.player.facing()
			assert_almost_eq(bow.angle_to(next), PI / 84.0, 0.001)
			var delta: Vector3 = view.player.position - previous
			assert_gt(Vector2(delta.x, delta.z).normalized().dot(next), 0.998)
			bow = next
			previous = view.player.position
		tween.custom_step(0.001)
		assert_lt(view.player.position.distance_to(goal), 0.0001)
	assert_almost_eq(previous.x, start.x, 0.001)
	assert_gt(previous.z, start.z + 1.0)
	assert_lt(bow.x, -0.999)


func test_stick_preserves_minor_axis_across_release() -> void:
	_sea()
	_ask()
	_axis(JOY_AXIS_LEFT_Y, 0.25)
	_axis(JOY_AXIS_LEFT_X, 1.0)
	assert_eq(answers[-1].value, 2)
	assert_gt(answers[-1].course.y, 0)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	_ask()
	view._idle_elapsed(view._idle_token)
	assert_eq(answers[-1].course, Vector2i(1024, 256))


func test_shift_click_gives_precise_bearing_without_autopilot() -> void:
	_sea()
	_ask()
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.shift_pressed = true
	event.pressed = true
	event.position = view.stage.camera().unproject_position(
		view.player.position + Vector3(4, 0, -1)
	)
	get_viewport().push_input(event, true)
	event.pressed = false
	get_viewport().push_input(event, true)
	assert_eq(answers.size(), 1)
	if answers.is_empty():
		return
	assert_eq(answers[-1].action, &"move")
	assert_false(voyage.auto_navigation)
	assert_almost_eq(view.controls.steering.facing.angle(), atan2(-1, 4), 0.001)
	_ask()
	view._idle_elapsed(view._idle_token)
	assert_eq(answers[-1].course, Vector2i(1024, -256))
