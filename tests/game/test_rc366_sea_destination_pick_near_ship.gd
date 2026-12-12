# 验收：无（RC-366，线 6 11-23 派单，RCW-0215：船停在塞维利亚西侧河口外，点旁边两三格的水面只亮黄框、船不动、时间不走）
# 原因：任意点航行的选格开着时（菜单“出航”，或自动航行到了非港口目标后按原版重开选点），点击按船体投影框命中，
# 旗舰的框左右各半个船长、上到帆顶，旗舰旁的水面被认成旗舰本身；选到旗舰所在格就“到达”、又重开选点，循环无提示。
# 修复：任意点航行的选格按水面取格（和直接点海面同一套）；侦察等选格仍按船体命中（RC-118）。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")


func _view() -> Hd2dSeaView:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var player: Fleet = session.ctx.state.player_fleet()
	player.world_x = 14
	player.world_y = 12
	var world: WorldService = session.ctx.services.world
	world.sea_origin = Vector2i(3, 2)
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, null, 1000.0)
	view.enter(session.ctx.state)
	return view


## 选框 23×23 全部作选项（同 AutoPilotFlow.destination：值 = 行 × 24 + 列）。
func _spec(view: Hd2dSeaView, id: StringName) -> MapPickSpec:
	var spec: MapPickSpec = MapPickSpec.new()
	spec.id = id
	for y: int in Hd2dSeaView.PICK_SPAN:
		for x: int in Hd2dSeaView.PICK_SPAN:
			var cell: Vector2i = view.origin + Vector2i(x, y)
			spec.options.append(
				MenuOption.make(
					y * 24 + x, TextRef.ui("voyage.destination.point", [cell.x, cell.y])
				)
			)
	return spec


## 旗舰旁、屏幕点落在旗舰船体投影框里的一格水面（不是旗舰自己的格）。
func _cell_on_flagship_hull(view: Hd2dSeaView) -> Vector2i:
	var hero: Fleet = view.session.ctx.state.player_fleet()
	for distance: int in range(1, 4):
		for offset: Vector2i in [
			Vector2i(distance, 0), Vector2i(-distance, 0), Vector2i(0, -distance)
		]:
			var cell: Vector2i = view._position + offset
			var hit: Fleet = Hd2dSeaFleetPick.fleet_at(view, view.cell_screen_position(cell))
			if hit == hero and view.pick_cell(view.cell_screen_position(cell)) == cell:
				return cell
	return Vector2i(-1, -1)


func _release(view: Hd2dSeaView, point: Vector2) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = false
	event.position = point
	view._unhandled_input(event)


func test_destination_pick_takes_water_cell_beside_flagship() -> void:
	var view: Hd2dSeaView = _view()
	view.idle_steps = false
	await get_tree().process_frame
	var cell: Vector2i = _cell_on_flagship_hull(view)
	assert_true(cell.x >= 0, "旗舰旁有一格水面的屏幕点落在旗舰船体框里（夹具前提）")
	if cell.x < 0:
		view.leave()
		return
	var spec: MapPickSpec = _spec(view, &"voyage.destination")
	var result: Array[Choice] = []
	var pick: Callable = func() -> void: result.append(await view.pick_on_map(spec))
	pick.call()
	await get_tree().process_frame
	_release(view, view.cell_screen_position(cell))
	await get_tree().process_frame
	assert_eq(result.size(), 1, "松开即作答")
	var expected: int = (cell.y - view.origin.y) * 24 + (cell.x - view.origin.x)
	assert_eq(result[0].value, expected, "选中点的水面格，不是旗舰所在格")
	# 按下时（TravelInput.target_selected）作答也一样。
	result.clear()
	pick.call()
	await get_tree().process_frame
	view._target(view.cell_screen_position(cell))
	await get_tree().process_frame
	assert_eq(result.size(), 1, "按下即作答")
	assert_eq(result[0].value, expected, "按下也选水面格")
	view.leave()


## 侦察等其他选格仍按船体命中（RC-118）：同一点选到旗舰所在格。
func test_other_picks_still_hit_flagship_hull() -> void:
	var view: Hd2dSeaView = _view()
	view.idle_steps = false
	await get_tree().process_frame
	var cell: Vector2i = _cell_on_flagship_hull(view)
	if cell.x < 0:
		pending("夹具前提不满足，见上一条")
		view.leave()
		return
	var spec: MapPickSpec = _spec(view, &"voyage.landing")
	var result: Array[Choice] = []
	var pick: Callable = func() -> void: result.append(await view.pick_on_map(spec))
	pick.call()
	await get_tree().process_frame
	_release(view, view.cell_screen_position(cell))
	await get_tree().process_frame
	assert_eq(result.size(), 1)
	var own: int = (view._position.y - view.origin.y) * 24 + (view._position.x - view.origin.x)
	assert_eq(result[0].value, own, "船体命中取旗舰所在格")
	view.leave()
