# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：DEC-MOVE-CONTINUOUS（用户 2026-10-29 选 A：海上照原版，松手后船继续沿航向航行，下锚才停）。
# 主导 2026-10-29：按方向键当帧转向、点海面当帧起航、下锚当帧停住；每次输入最多让规则提前 1 个 tick。
# 流程用最小替身，节奏同 VoyageFlow：request_input → 命令（move 改航向并起锚、stop 切换锚位）→ 一 tick 推进
# （下锚时不动）→ voyage.moved。规则推进照 MoveRules 的格内分数进位（开阔海面）。
# 不依赖实时帧间隔（服务器满载时一帧可能超过一 tick）：动画速度调到很慢，一步补间远长于任何真实帧，
# 补间进度与船头转向都用固定时长手动推进。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")
const SPEED: int = 20
## 动画速度：一步补间约 20 秒，几十帧真实时间走不完一步。
const SLOW_ANIMATION: float = 0.01

var view: Hd2dSeaView
var fleet: Fleet
var voyage: VoyageControl
var ticks: int = 0
var commands: Array[StringName] = []
var _running: bool = true


func before_each() -> void:
	_running = true
	ticks = 0
	commands.clear()
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	fleet = session.ctx.state.player_fleet()
	fleet.world_x = 14
	fleet.world_y = 13
	fleet.fraction_x = 30
	fleet.fraction_y = 30
	fleet.heading = 0
	voyage = session.ctx.state.voyage
	voyage.anchored = false
	var world: WorldService = session.ctx.services.world
	world.sea_origin = Vector2i(3, 2)
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	view = stage.get_node("View")
	view.configure(session, null, SLOW_ANIMATION)
	view.enter(session.ctx.state)
	_flow()


func after_each() -> void:
	_running = false
	view.leave()
	await get_tree().process_frame


func _event(data: Dictionary) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = &"voyage.moved"
	message.data = data
	return message


static func _advance(target: Fleet, delta: Vector2i) -> void:
	var fraction: Vector2i = Vector2i(target.fraction_x, target.fraction_y) + delta
	var cell: Vector2i = Vector2i(target.world_x, target.world_y)
	for axis: int in 2:
		if fraction[axis] >= 60:
			cell[axis] += 1
			fraction[axis] -= 60
		elif fraction[axis] < 0:
			cell[axis] -= 1
			fraction[axis] += 60
	target.world_x = cell.x
	target.world_y = cell.y
	target.fraction_x = fraction.x
	target.fraction_y = fraction.y


func _flow() -> void:
	while _running:
		var command: SeaCommand = await view.request_input()
		if not _running:
			return
		if not command.cancelled:
			commands.append(command.action)
			if command.action == &"move":
				ControlRules.manual(voyage, fleet, command.value)
			elif command.action == &"stop":
				ControlRules.toggle_anchor(voyage)
			elif command.action != &"destination":
				continue
		if not voyage.anchored:
			_advance(fleet, MoveRules.VECTORS[fleet.heading] * SPEED)
		ticks += 1
		view.on_event(_event({"heading": fleet.heading, "moved": true}))


func _frames(count: int) -> void:
	for frame: int in count:
		await get_tree().process_frame


## 等到正在播一步补间，再手动推进到一半（不靠帧间隔与墙钟）。
func _mid_step() -> void:
	for frame: int in 600:
		if view._tween != null and view._tween.is_running():
			break
		await get_tree().process_frame
	assert_true(view._tween != null and view._tween.is_running(), "正在播一步补间")
	view._tween.custom_step(view.step_duration() * 0.5)
	assert_true(view._tween.is_running(), "推进到一半仍在补间中")


func _key(keycode: Key, pressed: bool) -> void:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = keycode
	key.physical_keycode = keycode
	key.pressed = pressed
	view.controls._unhandled_input(key)


func _direction_key(direction: int) -> Key:
	GameInputActions.ensure()
	for event: InputEvent in InputMap.action_get_events(GameInputActions.DIRECTIONS[direction]):
		if event is InputEventKey:
			var key: InputEventKey = event
			return key.keycode if key.keycode != KEY_NONE else key.physical_keycode
	return KEY_NONE


func test_turn_mid_step_takes_effect_this_frame_without_jump() -> void:
	await _mid_step()
	var before: Vector3 = view.player.position
	var tick_before: int = ticks
	_key(_direction_key(2), true)
	assert_eq(ticks, tick_before + 1, "按下当帧规则就走了新的一 tick（只多走 1 个）")
	assert_eq(fleet.heading, 2, "当帧改成正东")
	assert_eq(view._heading, 2)
	assert_almost_eq(view.player.position.distance_to(before), 0.0, 1e-4, "画面不跳")
	await _frames(1)
	assert_eq(ticks, tick_before + 1, "下一帧没有再多走")
	view.player._process(Hd2dSeaShip.TURN_SECONDS * 0.5)
	assert_gt(absf(view.player.facing().angle_to(Vector2(0, -1))), 0.01, "船头已开始转向")
	_key(_direction_key(2), false)


func test_holding_same_heading_does_not_cut() -> void:
	await _mid_step()
	var tick_before: int = ticks
	_key(_direction_key(0), true)
	assert_eq(ticks, tick_before, "按住当前航向不截断补间，照原版每 tick 取一次")
	_key(_direction_key(0), false)


func test_each_press_advances_at_most_one_tick() -> void:
	var frames: int = 0
	var presses: int = 0
	var start: int = ticks
	var base: float = view.step_duration()
	var elapsed: float = 0.0
	for round: int in 12:
		await _frames(7)
		frames += 7
		var tick_before: int = ticks
		var direction: int = [2, 6][round % 2]
		_key(_direction_key(direction), true)
		_key(_direction_key(direction), false)
		presses += 1
		assert_lte(ticks - tick_before, 1, "一次按键当帧最多多走 1 个 tick")
	elapsed = frames * get_process_delta_time()
	assert_lte(ticks - start, ceili(elapsed / base) + presses + 1, "总 tick 数不超过按时走的加上按键次数")


func test_click_press_starts_this_frame() -> void:
	await _mid_step()
	var point: Vector2 = view.cell_screen_position(Vector2i(fleet.world_x + 4, fleet.world_y))
	var down: InputEventMouseButton = InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = point
	var count: int = commands.size()
	view.controls._unhandled_input(down)
	await _frames(1)
	assert_true(commands.slice(count).has(&"destination"), "按下鼠标（不等松开）一帧内交出 destination")


func test_anchor_mid_step_stops_this_frame_and_stays() -> void:
	await _mid_step()
	_key(KEY_S, true)
	_key(KEY_S, false)
	await _frames(1)
	assert_true(voyage.anchored, "下锚")
	var stopped: Vector3 = view.player.position
	await _frames(90)
	assert_almost_eq(view.player.position.distance_to(stopped), 0.0, 1e-4, "停在下锚处，之后的 tick 不再滑动")
	var tick_before: int = ticks
	_key(_direction_key(4), true)
	assert_eq(ticks, tick_before + 1, "下锚中按方向当帧起锚走")
	assert_false(voyage.anchored)
	assert_almost_eq(view.player.position.distance_to(stopped), 0.0, 1e-4, "从停住处接着走，不跳")
	view._tween.custom_step(view.step_duration() * 0.5)
	assert_gt(view.player.position.z, stopped.z + 1e-3, "向南起航")
	_key(_direction_key(4), false)
