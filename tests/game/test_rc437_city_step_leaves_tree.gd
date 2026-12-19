# 需求：REQ-M13-PRESENT   验收：无（RC-437 回归：城市视图交步的同一帧被换舞台移出场景树后，本帧余下的逐帧处理不再执行）
# 出处：RC-437（RCW-0250，P0）。若昂 5.7 走进里斯本公爵府触发结局：连续移动在 _process 里交步，城市流程当帧
# 走完并切到结局阶段，组合根 switch_stage 把城市舞台移出场景树；回到 _process 后继续取视口（已为空），
# 调试版报脚本错误，发布版（不做空对象检查）直接访问冲突，进程退出码 0xC0000005。
extends GutTest

const HD2D_PORT: PackedScene = preload("res://game/scenes/hd2d/port.tscn")
const FRAME: float = 1.0 / 60.0


class ZoomProbe:
	extends Hd2dCityCameraZoom
	var frames: int = 0

	func advance(_delta: float, _view: Hd2dCityView) -> bool:
		frames += 1
		return false


var _was_default_run: bool = true


func before_each() -> void:
	Hd2dCityView.continuous_default = true
	_was_default_run = TravelInput.default_run
	TravelInput.default_run = true


func after_each() -> void:
	Hd2dCityView.continuous_default = false
	TravelInput.default_run = _was_default_run


func test_process_stops_after_step_handover_removed_view_from_tree() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var walk: CityWalkState = CityWalkState.new()
	walk.map = CityMapDef.new()
	walk.map.width = 48
	walk.map.height = 48
	walk.map.tiles.resize(48 * 48)
	walk.map.tiles.fill(0)
	walk.map.collision_meta = [0, 4, 8, 12]
	walk.port_id = 0
	walk.camera = Vector2i(4, 3)
	walk.relative = Vector2i(10, 10)
	session.ctx.services.city._walk = walk
	var stage: Node3D = HD2D_PORT.instantiate()
	add_child(stage)
	var view: Hd2dCityView = stage.get_node("View")
	view.configure(session, ArtResolver.new("user://missing-hd2d"), 1.0)
	view.enter(0, walk)
	assert_true(view.continuous_walk)
	var probe: Array[CityCommand] = []
	var wait: Callable = func() -> void: probe.append(await view.request_input())
	wait.call()
	await get_tree().process_frame
	# 与组合根 switch_stage 相同：交步的回调里离场并把舞台移出场景树。
	var zoom: ZoomProbe = ZoomProbe.new()
	view.zoom = zoom
	var seen: Array[int] = []
	view.controls.answered.connect(
		func(_action: StringName, _value: int) -> void:
			seen.append(zoom.frames)
			view.leave()
			remove_child(stage)
	)
	var event: InputEventKey = InputEventKey.new()
	event.keycode = KEY_RIGHT
	event.physical_keycode = KEY_RIGHT
	event.pressed = true
	view.controls._unhandled_input(event)
	var frames: int = 0
	while seen.is_empty() and frames < 60:
		view._process(FRAME)
		frames += 1
	assert_eq(seen.size(), 1, "越过格界交了一步")
	assert_false(view.is_inside_tree(), "交步回调里视图已被移出场景树")
	assert_eq(zoom.frames, seen[0], "移出场景树后本帧余下的处理不再执行")
	stage.free()
