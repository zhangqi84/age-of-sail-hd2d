# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：A2 城市整屏确认稿（主导 11-12 派单）：港内打开命令列时主角让到画面左 1/4，地图边夹住时挪到极限，
# 关菜单挪回；约 0.2 秒缓动；只挪取景（Hd2dCityMenuYield、Hd2dCityView.set_menu_yield）。合成地图同 test_hd2d_city_click。
extends GutTest

const HD2D_PORT: PackedScene = preload("res://game/scenes/hd2d/port.tscn")
const SIZE: int = 96


func _view(hero: Vector2i) -> Hd2dCityView:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var walk: CityWalkState = CityWalkState.new()
	walk.map = CityMapDef.new()
	walk.map.width = SIZE
	walk.map.height = SIZE
	walk.map.tiles.resize(SIZE * SIZE)
	walk.map.tiles.fill(0)
	walk.map.collision_meta = [0, 4, 8, 12]
	walk.port_id = 0
	walk.camera = hero - Vector2i(12, 13)
	walk.relative = Vector2i(12, 13)
	session.ctx.services.city._walk = walk
	var stage: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(stage)
	var view: Hd2dCityView = stage.get_node("View")
	view.configure(session, ArtResolver.new("user://missing-hd2d"), 1000.0)
	view.idle_frames = false
	view.enter(0, walk)
	return view


func _hero_x(view: Hd2dCityView) -> float:
	var size: Vector2 = view.get_viewport().get_visible_rect().size
	return view.stage.camera().unproject_position(view.hero.position).x / size.x


## 地图中部：开菜单后 0.2 秒内主角从画面中线让到左 1/4，关菜单挪回中线；中途是缓动（不跳）。三档分辨率都对。
func test_hero_moves_to_left_quarter_and_back(
	size: Vector2i = use_parameters(
		[Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]
	)
) -> void:
	var window: Vector2i = get_tree().root.size
	get_tree().root.size = size
	var view: Hd2dCityView = _view(Vector2i(48, 48))
	view._refocus()
	assert_true(view.has_method(&"set_menu_yield"), "线 4 按方法名调用")
	var centered: float = _hero_x(view)
	assert_almost_eq(centered, 0.5, 0.05, "平时主角在中线附近")
	view.set_menu_yield(true)
	view.menu_yield.advance(Hd2dCityMenuYield.SECONDS * 0.5)
	view._refocus()
	var halfway: float = _hero_x(view)
	assert_lt(halfway, centered - 0.02, "缓动中途已往左")
	assert_gt(halfway, 0.27, "中途还没到位")
	view.menu_yield.advance(Hd2dCityMenuYield.SECONDS)
	view._refocus()
	assert_almost_eq(_hero_x(view), 0.25, 0.03, "到位：画面左 1/4")
	assert_false(view.menu_yield.advance(0.1), "到位后不再重新对焦")
	view.set_menu_yield(false)
	view.menu_yield.advance(Hd2dCityMenuYield.SECONDS)
	view._refocus()
	assert_almost_eq(_hero_x(view), centered, 0.01, "关菜单挪回")
	view.leave()
	get_tree().root.size = window


## 主角贴着地图东沿：镜头已被限位夹住，让位时挪到极限，主角不出画面。
func test_clamped_at_map_edge() -> void:
	var view: Hd2dCityView = _view(Vector2i(SIZE - 3, 48))
	var before: float = _hero_x(view)
	view.set_menu_yield(true)
	view.menu_yield.advance(1.0)
	view._refocus()
	var after: float = _hero_x(view)
	assert_lte(after, before + 0.001, "不会往反方向挪")
	assert_between(after, 0.05, 0.95, "主角仍在画面里")
	view.leave()
