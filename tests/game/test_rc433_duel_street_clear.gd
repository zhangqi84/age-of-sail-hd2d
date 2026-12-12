# 需求：REQ-M13-PRESENT   验收：无（RC-433：若昂卡塔赫纳剧情单挑，镜头落进街景，双方剑士被门、木箱、甘蔗挡住）
# 原因：侧视取景只保证两只脚格可走，两人站在 ±1.2～±2.3 米时落在左右外侧的房屋、城墙里；
# 镜头前铺平的假街面与站位一段照样撒道具。剧情单挑（E8）共 5 处，有 2 处港口不固定，所以逐港核全部城市地图。
# 修复后：站位一段与镜头前各行不摆道具；从单挑镜头实测原站位被挡时才就近换到两人那一段整段可走的一行，
# 找不到时把那一段铺成街面；原站位不挡就不动。这里逐港搭取景，用 Hd2dDuelSight 核两人三档距离 0 遮挡。
extends GutTest


func _data() -> GameData:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not DirAccess.dir_exists_absolute(directory):
		pending("真实内容须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	return GameData.load_from(directory)


func test_every_port_story_duel_has_clear_sight_to_both_fighters() -> void:
	var data: GameData = _data()
	if data == null:
		return
	var art: ArtResolver = ArtResolver.new(OS.get_environment("NEWKOUKAI2_DATA"))
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var sight: Hd2dDuelSight = Hd2dDuelSight.new(
		Hd2dSceneDesc.section(reader.scene(&"duel"), "camera")
	)
	var built: int = 0
	var moved: Array[int] = []
	var flattened: Array[int] = []
	for port_id: int in 130:
		var state: GameState = GameState.new_game(data, 0)
		state.world.current_port_id = port_id
		var root: Node3D = Hd2dCitySideFraming.build(data, state, reader, art)
		if root == null:
			continue
		built += 1
		assert_eq(sight.occluders(root), {}, "港 %d：镜头与两人之间没有遮挡（节点→命中点）" % port_id)
		var spot: Vector2i = root.get_meta(&"fight_cell")
		var was_moved: bool = root.get_meta(&"fight_moved")
		var was_flattened: bool = root.get_meta(&"fight_flattened")
		if was_moved:
			moved.append(port_id)
		else:
			var entry: Vector2i = Hd2dCitySideFraming.fight_cell(data.city_map(port_id))
			assert_eq(spot, entry, "港 %d 没换站位就是进港站位" % port_id)
		if was_flattened:
			flattened.append(port_id)
		root.free()
	assert_eq(built, 130, "130 港都搭出了侧视取景")
	gut.p("RC-433 换了站位的港：%s" % [moved])
	gut.p("RC-433 就近找不到、走铺平兜底的港：%s" % [flattened])


## 原站位不挡的港不动：伦敦（奥托剧情单挑）、里斯本（若昂第 1 章）。
func test_clear_entry_ports_keep_their_spot() -> void:
	var data: GameData = _data()
	if data == null:
		return
	var art: ArtResolver = ArtResolver.new(OS.get_environment("NEWKOUKAI2_DATA"))
	for port_id: int in [0, 29]:
		var state: GameState = GameState.new_game(data, 0)
		state.world.current_port_id = port_id
		var root: Node3D = Hd2dCitySideFraming.build(data, state, Hd2dSceneDesc.new(), art)
		var was_moved: bool = root.get_meta(&"fight_moved")
		assert_false(was_moved, "港 %d 不换站位" % port_id)
		root.free()


func test_quiet_cells_cover_fight_span_and_front_rows() -> void:
	var part: CityMapDef = CityMapDef.new()
	part.width = 10
	part.height = 8
	var cells: Dictionary = Hd2dCitySideFraming.quiet_cells(part, Vector2i(4, 5))
	for x: int in range(2, 8):
		assert_true(cells.has(Vector2i(x, 5)), "站位一段 (%d,5)" % x)
	assert_false(cells.has(Vector2i(1, 5)), "站位一段以外照常摆")
	assert_false(cells.has(Vector2i(4, 4)), "单挑那一行以北照常摆")
	assert_true(cells.has(Vector2i(0, 7)), "镜头前各行整行不摆")
