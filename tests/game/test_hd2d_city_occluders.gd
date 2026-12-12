# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-073（阿姆斯特丹夜间王宫南侧横街）：主角被屋顶挡住时，挡在前面的整栋房子一起半透明，
# 不再只在主角周围开一个小圆洞（Hd2dCityOccluders → 遮挡半透明着色器 fade_box_*）。
extends GutTest


func _house(x0: float, x1: float, z0: float, z1: float, eave: float) -> Hd2dCityHouses.House:
	var house: Hd2dCityHouses.House = Hd2dCityHouses.House.new()
	house.wx0 = x0
	house.wx1 = x1
	house.wz0 = z0
	house.wz1 = z1
	house.eave = eave
	house.slope = 1.0
	house.ridge_x = true
	return house


func test_house_between_camera_and_hero_fades_whole() -> void:
	var hero: Vector3 = Vector3(10.5, 0.0, 20.5)
	# 镜头在主角南边上方（44° 俯角、约 27 米）。
	var eye: Vector3 = hero + Vector3(0.0, 19.0, 19.5)
	var south: Hd2dCityHouses.House = _house(8.0, 14.0, 22.0, 28.0, 6.0)
	var north: Hd2dCityHouses.House = _house(8.0, 14.0, 12.0, 19.0, 6.0)
	var aside: Hd2dCityHouses.House = _house(30.0, 36.0, 22.0, 28.0, 6.0)
	var houses: Array[Hd2dCityHouses.House] = [south, north, aside]
	var targets: Array[Vector3] = [hero + Vector3(0, 0.75, 0), hero + Vector3(0, 1.6, 0)]
	var boxes: Array[AABB] = Hd2dCityOccluders.boxes(houses, eye, targets, hero)
	assert_eq(boxes.size(), 1, "只有南边挡视线的那栋")
	assert_eq(boxes[0], Hd2dCityOccluders.bounds(south), "整栋的包围盒")
	assert_true(boxes[0].has_point(Vector3(13.5, 8.5, 22.5)), "盒子盖到屋脊")


func test_own_house_not_faded() -> void:
	# 主角站在门位凹口里（脚在户的占地内），这户不算挡人。
	var hero: Vector3 = Vector3(10.5, 0.0, 27.5)
	var eye: Vector3 = hero + Vector3(0.0, 19.0, 19.5)
	var own: Hd2dCityHouses.House = _house(8.0, 14.0, 22.0, 28.0, 6.0)
	var houses: Array[Hd2dCityHouses.House] = [own]
	var targets: Array[Vector3] = [hero + Vector3(0, 0.75, 0)]
	assert_eq(Hd2dCityOccluders.boxes(houses, eye, targets, hero).size(), 0, "自己站的那户不淡出")


## RC-163（伦敦旅馆门口）：主角贴门站在墙南边那一格，脚落进包围盒南面的外扩（门楼、檐线），
## 要进的那栋在主角北面、挡不到主角，不掀顶；南边挡视线的房子照常掀。
func test_house_north_of_hero_at_door_not_cut() -> void:
	var entrance: Hd2dCityHouses.House = _house(8.0, 14.0, 22.0, 28.0, 6.0)
	var hero: Vector3 = Vector3(10.5, 0.0, 28.5)
	assert_true(Hd2dCityOccluders.bounds(entrance).has_point(hero), "主角脚下在包围盒的南面外扩里")
	var eye: Vector3 = hero + Vector3(0.0, 19.0, 19.5)
	var south: Hd2dCityHouses.House = _house(8.0, 14.0, 30.0, 36.0, 6.0)
	var houses: Array[Hd2dCityHouses.House] = [entrance, south]
	var targets: Array[Vector3] = [hero + Vector3(0, 0.75, 0), hero + Vector3(0, 1.6, 0)]
	var cuts: Dictionary[AABB, float] = Hd2dCityOccluders.cut_boxes(houses, eye, targets, hero)
	assert_false(cuts.has(Hd2dCityOccluders.bounds(entrance)), "要进的那栋不掀")
	assert_true(cuts.has(Hd2dCityOccluders.bounds(south)), "南边挡视线的照常掀")


## 新大陆试点（哈瓦那港务所）：门在两户之间的凹口里，门那段墙是并进两侧户的留存条；主角站在凹口门前时，
## 合并后的外包盒罩住主角，两侧的户不该因此掀顶；视线真穿过留存条时照常掀。
func test_notch_strip_merge_does_not_cut_flanks() -> void:
	var west: Hd2dCityHouses.House = _house(47.0, 49.0, 72.0, 78.0, 7.0)
	var east: Hd2dCityHouses.House = _house(51.0, 53.0, 72.0, 78.0, 7.0)
	var houses: Array[Hd2dCityHouses.House] = [west, east]
	var attached: Dictionary = {
		west: AABB(Vector3(49.0, 0.0, 72.0), Vector3(1.0, 4.0, 4.0)),
		east: AABB(Vector3(50.0, 0.0, 72.0), Vector3(1.0, 4.0, 4.0)),
	}
	var hero: Vector3 = Vector3(50.0, 0.0, 76.5)
	var eye: Vector3 = hero + Vector3(0.0, 19.0, 19.5)
	var targets: Array[Vector3] = [hero + Vector3(0, 0.75, 0), hero + Vector3(0, 1.6, 0)]
	var cuts: Dictionary[AABB, float] = Hd2dCityOccluders.cut_boxes(
		houses, eye, targets, hero, 0.0, attached, 1.0
	)
	assert_true(cuts.is_empty(), "凹口门前两侧的户不掀")
	var behind: Vector3 = Vector3(49.5, 0.0, 71.0)
	var seen: Dictionary[AABB, float] = Hd2dCityOccluders.cut_boxes(
		houses,
		behind + Vector3(0.0, 19.0, 19.5),
		[behind + Vector3(0, 1.0, 0)],
		behind,
		0.0,
		attached,
		1.0
	)
	assert_eq(seen.size(), 1, "站到凹口北边、视线穿过留存条时照常掀")


func test_at_most_four_nearest() -> void:
	var hero: Vector3 = Vector3(10.5, 0.0, 10.5)
	var eye: Vector3 = hero + Vector3(0.0, 40.0, 40.0)
	var houses: Array[Hd2dCityHouses.House] = []
	for row: int in 6:
		houses.append(_house(8.0, 14.0, 12.0 + row * 6.0, 17.0 + row * 6.0, 30.0))
	var targets: Array[Vector3] = [hero + Vector3(0, 1.0, 0)]
	var boxes: Array[AABB] = Hd2dCityOccluders.boxes(houses, eye, targets, hero)
	assert_eq(boxes.size(), Hd2dCityOccluders.MAX_BOXES, "最多四栋")
	assert_eq(boxes[0], Hd2dCityOccluders.bounds(houses[0]), "离主角最近的在前")


## RC-045 复看：树只在视线穿过时整棵半透明；主角身后、身旁的柏树不透。
func test_tree_fades_only_when_in_sight_line() -> void:
	var hero: Vector3 = Vector3(10.5, 0.0, 20.5)
	var eye: Vector3 = hero + Vector3(0.0, 19.0, 19.5)
	var spots: Array = []
	for at: Vector2 in [Vector2(10.5, 19.5), Vector2(11.5, 20.5), Vector2(10.5, 22.5)]:
		var box: AABB = AABB(Vector3(at.x - 0.4, 0.0, at.y - 0.4), Vector3(0.8, 6.0, 0.8))
		spots.append([Vector2i(at), at, 0.4, "cypress", box])
	var targets: Array[Vector3] = [hero + Vector3(0, 0.75, 0), hero + Vector3(0, 1.6, 0)]
	var boxes: Array[AABB] = Hd2dCityOccluders.trees(spots, eye, targets)
	assert_eq(boxes.size(), 1, "只有南边挡视线的那棵")
	var front: AABB = spots[2][4]
	assert_eq(boxes[0], front.grow(Hd2dCityOccluders.MARGIN), "整棵树的包围盒")


## 主导 2026-11-18（印度果阿进城图）：主角以南 7.5 米的椰子树不挡人，但树冠横在脚前的路上；
## 加上脚前地面目标点（front_ground）后整棵半透明。
func test_tree_over_ground_in_front_fades() -> void:
	var hero: Vector3 = Vector3(10.5, 0.0, 20.5)
	var eye: Vector3 = hero + Vector3(0.0, 19.0, 19.5)
	var box: AABB = AABB(Vector3(9.3, 0.0, 26.8), Vector3(2.4, 6.0, 2.4))
	var spots: Array = [[Vector2i(10, 28), Vector2(10.5, 28.0), 1.2, "coconut_tall", box]]
	var targets: Array[Vector3] = [hero + Vector3(0, 0.75, 0), hero + Vector3(0, 1.6, 0)]
	assert_eq(Hd2dCityOccluders.trees(spots, eye, targets).size(), 0, "只看主角时不挡")
	var front: Array[Vector3] = Hd2dCityOccluders.front_ground(
		hero, [1.5, 3.0, 4.5] as Array[float]
	)
	assert_eq(front.size(), 3)
	assert_almost_eq(front[2].z, hero.z + 4.5, 0.001, "往南（+z）")
	targets.append_array(front)
	assert_eq(Hd2dCityOccluders.trees(spots, eye, targets).size(), 1, "挡住脚前路面的树也淡出")


## RC-073 复看：主角被挡时透出剪影；剪影材质挂在人物材质的 next_pass，换帧时贴图跟着换。
func test_hero_xray_pass() -> void:
	var hero: Hd2dCharacter = Hd2dCharacter.new()
	add_child_autofree(hero)
	hero.dress({})
	hero.set_xray(true)
	var xray: ShaderMaterial = hero.sprite_material.next_pass as ShaderMaterial
	assert_not_null(xray, "剪影挂在 next_pass")
	assert_eq(xray.shader, Hd2dCharacter.XRAY_SHADER)
	var image: Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	var frame: ImageTexture = ImageTexture.create_from_image(image)
	hero.show_texture(frame)
	var shown: Texture2D = xray.get_shader_parameter("sprite_texture")
	assert_eq(shown, frame, "剪影跟着换帧")
	hero.set_xray(false)
	assert_null(hero.sprite_material.next_pass, "可关闭")


## RC-073 遗留（RC2 塞维利亚、伦敦：屋顶只淡一半时主角像站在屋顶上）：挡人的房子带出檐口高度，
## 着色器把檐口以上整片隐去；渐变里没给掀顶高度的盒子不掀顶。
func test_blocking_house_cuts_above_eave() -> void:
	var hero: Vector3 = Vector3(10.5, 0.0, 20.5)
	var eye: Vector3 = hero + Vector3(0.0, 19.0, 19.5)
	var south: Hd2dCityHouses.House = _house(8.0, 14.0, 22.0, 28.0, 6.0)
	var houses: Array[Hd2dCityHouses.House] = [south]
	var targets: Array[Vector3] = [hero + Vector3(0, 0.75, 0), hero + Vector3(0, 1.6, 0)]
	var cuts: Dictionary[AABB, float] = Hd2dCityOccluders.cut_boxes(houses, eye, targets, hero)
	var box: AABB = Hd2dCityOccluders.bounds(south)
	assert_eq(cuts.keys(), [box], "同 boxes")
	assert_eq(cuts[box], 6.0, "掀顶高度是檐口")
	var ramp: Hd2dCityFadeRamp = Hd2dCityFadeRamp.new()
	var hit: Array[AABB] = [box]
	ramp.want(hit, cuts)
	assert_eq(ramp.cuts(ramp.boxes()), PackedFloat32Array([6.0]))
	var tree: Hd2dCityFadeRamp = Hd2dCityFadeRamp.new()
	tree.want(hit)
	assert_eq(tree.cuts(tree.boxes()), PackedFloat32Array([Hd2dCityOccluders.NO_CUT]), "树不掀顶")
	# RC-073 RC3 伦敦：给了剖开高度时取它与檐口的低者，挡人那户只留墙脚。
	var low: Dictionary[AABB, float] = Hd2dCityOccluders.cut_boxes(
		houses, eye, targets, hero, 0.0, {}, 1.0
	)
	assert_eq(low[box], 1.0, "剖开到 1 米")
	var high: Dictionary[AABB, float] = Hd2dCityOccluders.cut_boxes(
		houses, eye, targets, hero, 0.0, {}, 9.0
	)
	assert_eq(high[box], 6.0, "剖开高度高于檐口时仍按檐口")


## 掀顶复看（主导 2026-10-28，塞维利亚 (58,27) 白竖条）：教堂钟楼立在北墙正中，一半伸出占地；
## 给了钟楼边长时包围盒把伸出的半截包进去，淡出、掀顶都跟着整户。
func test_tower_outside_footprint_is_inside_box() -> void:
	var church: Hd2dCityHouses.House = _house(56.0, 66.0, 38.0, 46.0, 7.0)
	church.tower = Vector2(58.5, 38.0)
	var plain: AABB = Hd2dCityOccluders.bounds(church)
	var with_tower: AABB = Hd2dCityOccluders.bounds(church, 3.0)
	var tip: Vector3 = Vector3(60.0, 10.0, 36.6)
	assert_false(plain.has_point(tip), "不给边长时伸出的半截在盒外（原来的白竖条）")
	assert_true(with_tower.has_point(tip), "伸出北墙的半截钟楼在盒里")
	assert_true(with_tower.encloses(plain))


## 掀顶复看（主导 2026-10-28，伦敦 (23,20) 选 B）：紧贴挡人那户的留存盒体并进那户的盒子，跟着一起淡出、掀顶；
## 没紧贴的户不受影响。
func test_attached_leftover_joins_house_box() -> void:
	var hero: Vector3 = Vector3(10.5, 0.0, 20.5)
	var eye: Vector3 = hero + Vector3(0.0, 19.0, 19.5)
	var south: Hd2dCityHouses.House = _house(8.0, 14.0, 23.0, 28.0, 7.0)
	var far: Hd2dCityHouses.House = _house(30.0, 36.0, 23.0, 28.0, 7.0)
	var houses: Array[Hd2dCityHouses.House] = [south, far]
	var strip: AABB = AABB(Vector3(8.0, 0.0, 22.0), Vector3(6.0, 4.0, 1.0))
	var targets: Array[Vector3] = [hero + Vector3(0, 0.75, 0), hero + Vector3(0, 1.6, 0)]
	var plain: Dictionary[AABB, float] = Hd2dCityOccluders.cut_boxes(houses, eye, targets, hero)
	var joined: Dictionary[AABB, float] = Hd2dCityOccluders.cut_boxes(
		houses, eye, targets, hero, 0.0, {south: strip}
	)
	assert_eq(plain.size(), 1)
	assert_eq(joined.size(), 1, "只有挡人的那户")
	var box: AABB = joined.keys()[0]
	assert_true(box.encloses(strip), "紧贴的留存盒体并进那户的盒子")
	var house_box: AABB = plain.keys()[0]
	assert_true(box.encloses(house_box))
	assert_eq(joined[box], 7.0, "掀顶高度仍是那户的檐口")
