# 验收：无（RC-343 / RCW-0200 侦察框压暗三角剖分错误回归）
# 出处：RC-343（RCW-0200）：海上打开侦察网格后日志每帧刷“Invalid polygon data, triangulation failed.”。
# 侦察框伸出屏幕时，框外压暗的梯形以屏幕矩形为外框会自交；改由 scout_shades 算，保证每块都剖得开。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")
const SCREEN: Rect2 = Rect2(0, 0, 1920, 1080)

var _was: bool = false


func before_each() -> void:
	_was = Hd2dSeaWayfinding.enabled
	Hd2dSeaWayfinding.enabled = true


func after_each() -> void:
	Hd2dSeaWayfinding.enabled = _was


func _quad(points: Array[Vector2]) -> PackedVector2Array:
	return PackedVector2Array(points)


func _assert_all_triangulate(
	shades: Array[PackedVector2Array], expected: int, note: String
) -> void:
	assert_eq(shades.size(), expected, note + "：块数")
	for shade: PackedVector2Array in shades:
		assert_false(Geometry2D.triangulate_polygon(shade).is_empty(), note + "：每块都剖得开")


## 旧算法（屏幕矩形作外框）在框伸出屏幕时自交；新算法同一输入四块都剖得开。
func test_frame_past_screen_edge() -> void:
	var quad: PackedVector2Array = _quad(
		[Vector2(-100, 200), Vector2(1700, 200), Vector2(2100, 900), Vector2(50, 900)]
	)
	var old: PackedVector2Array = PackedVector2Array(
		[SCREEN.position + Vector2(0, SCREEN.size.y), SCREEN.position, quad[0], quad[3]]
	)
	assert_true(Geometry2D.triangulate_polygon(old).is_empty(), "旧左侧梯形确实自交（复现条件）")
	_assert_all_triangulate(Hd2dSeaWayfindingOverlay.scout_shades(SCREEN, quad), 4, "伸出左右两边")


func test_frame_inside_and_larger_than_screen() -> void:
	var inside: PackedVector2Array = _quad(
		[Vector2(600, 300), Vector2(1300, 300), Vector2(1400, 800), Vector2(500, 800)]
	)
	_assert_all_triangulate(Hd2dSeaWayfindingOverlay.scout_shades(SCREEN, inside), 4, "框在屏内")
	var huge: PackedVector2Array = _quad(
		[Vector2(-400, -300), Vector2(2300, -300), Vector2(2900, 1600), Vector2(-1000, 1600)]
	)
	_assert_all_triangulate(Hd2dSeaWayfindingOverlay.scout_shades(SCREEN, huge), 4, "框比屏幕大")


## 逆时针给点照样四块；退化成一点时不压暗。
func test_winding_and_degenerate() -> void:
	var ccw: PackedVector2Array = _quad(
		[Vector2(500, 800), Vector2(1400, 800), Vector2(1300, 300), Vector2(600, 300)]
	)
	_assert_all_triangulate(Hd2dSeaWayfindingOverlay.scout_shades(SCREEN, ccw), 4, "逆时针")
	var dot: PackedVector2Array = _quad(
		[Vector2(10, 10), Vector2(10, 10), Vector2(10, 10), Vector2(10, 10)]
	)
	assert_eq(Hd2dSeaWayfindingOverlay.scout_shades(SCREEN, dot).size(), 0, "退化框不压暗")


## 实际海上视图：打开 7×7 侦察框，叠层算出的四块压暗都剖得开。
func test_live_scout_window_shades() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var state: GameState = session.ctx.state
	var player: Fleet = state.player_fleet()
	player.world_x = 14
	player.world_y = 12
	var world: WorldService = session.ctx.services.world
	world.lookout_radius = 8
	world.sea_origin = Vector2i(3, 2)
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, null, 1.0)
	view.idle_steps = false
	view.enter(state)
	var way: Hd2dSeaWayfinding = Hd2dSeaWayfinding.of(view)
	way.show_scout_window(Vector2i(11, 9), 7)
	way._process(0.0)
	var overlay: Hd2dSeaWayfindingOverlay = way.overlay
	assert_eq(overlay.scout.size(), 4)
	_assert_all_triangulate(
		Hd2dSeaWayfindingOverlay.scout_shades(Rect2(Vector2.ZERO, overlay.size), overlay.scout),
		4,
		"实际侦察框"
	)
	view.leave()
