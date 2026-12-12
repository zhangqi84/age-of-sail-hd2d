# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主线二打磨第一档“单挑舞台补全”（用户 2026-10-26 选定）：栏杆后补程序远景（海面、渐变天空），可选的对面
# 船舷有图（#656）时立在远处海面上，没有图时不画也不记占位；甲板向镜头多铺，画面下沿不露底色；镜头拉近到 8 米，人物约占画高 35%。
extends GutTest


func _deck() -> Hd2dDuelDeck:
	var desc: Dictionary = Hd2dSceneDesc.new().scene(&"duel")
	return Hd2dDuelDeck.new(Hd2dSceneDesc.section(desc, "deck"))


func test_backdrop_sea_and_sky_sit_behind_the_bulwark() -> void:
	var deck: Hd2dDuelDeck = _deck()
	var root: Node3D = deck.build(ArtResolver.new())
	add_child_autofree(root)
	var sea: MeshInstance3D = root.get_node("Sea")
	var sky: MeshInstance3D = root.get_node("Sky")
	assert_lt(sea.position.z, -deck.depth / 2.0, "海面在船舷墙后")
	assert_lt(sea.position.y, 0.0, "海面低于甲板")
	assert_lt(sky.position.z, sea.position.z, "天空在海面更远处")


func test_far_ship_stands_behind_the_bulwark_when_its_art_exists() -> void:
	var deck: Hd2dDuelDeck = _deck()
	var root: Node3D = deck.build(ArtResolver.new())
	add_child_autofree(root)
	var ship: Sprite3D = root.get_node_or_null("FarShip")
	assert_not_null(ship, "有 hd2d:duel:stage:far_ship 图时画对面船舷")
	if ship != null:
		assert_lt(ship.position.z, -deck.depth / 2.0, "对面船舷在船舷墙后")


func test_far_ship_is_skipped_without_art() -> void:
	var deck: Hd2dDuelDeck = _deck()
	var root: Node3D = deck.build(ArtResolver.new("res://data", "res://tests/missing_art"))
	add_child_autofree(root)
	assert_null(root.get_node_or_null("FarShip"), "对面船舷没有图时不画")


func test_deck_floor_extends_toward_camera() -> void:
	var deck: Hd2dDuelDeck = _deck()
	assert_gt(deck.front, 0.0)
	var root: Node3D = deck.build(ArtResolver.new())
	add_child_autofree(root)
	var floor: MeshInstance3D = root.get_node("Deck")
	var plane: PlaneMesh = floor.mesh
	assert_almost_eq(plane.size.y, deck.depth + deck.front, 0.001)
	assert_almost_eq(floor.position.z + plane.size.y / 2.0, deck.depth / 2.0 + deck.front, 0.001)


func test_camera_frames_fighter_at_about_a_third_of_screen_height() -> void:
	var camera: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.new().scene(&"duel"), "camera")
	var distance: float = Hd2dSceneDesc.number(camera, "distance", 9.0)
	var fov: float = Hd2dSceneDesc.number(camera, "fov_degrees", 30.0)
	var visible_height: float = 2.0 * distance * tan(deg_to_rad(fov / 2.0))
	assert_almost_eq(1.5 / visible_height, 0.35, 0.03, "身高 1.5 米约占画高 35%")
	# 镜头下沿落在甲板以内（焦点高 0.8 米、俯角 pitch、半视角 fov/2）。
	var pitch: float = deg_to_rad(Hd2dSceneDesc.number(camera, "pitch_degrees", 12.0))
	var height: float = 0.8 + distance * sin(pitch)
	var reach: float = height / tan(pitch + deg_to_rad(fov / 2.0))
	var bottom_z: float = distance * cos(pitch) - reach
	var deck: Hd2dDuelDeck = _deck()
	assert_lt(bottom_z, deck.depth / 2.0 + deck.front, "画面下沿落在甲板上")
