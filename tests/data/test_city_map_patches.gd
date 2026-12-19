# 需求：REQ-M05-CITY   验收：ACC-M05-CITY
# 出处：产品差异 DEC-SUPPLY-HARBOR-SWAP（2026-11-13 用户定）：补给港地图 100 的港口（船锚，建筑 3）与左边民居对调，
# 码头楼紧挨船台。原版导入数据不改，CityMapPatches 在 GameData.city_map 取副本时按 content/maps/city_patches.json 改；
# 门位、进港落点、港务所守卫、门位合法性、通行都跟着换。
extends GutTest

const SUPPLY_MAP: int = 100
const OLD_DOOR: Vector2i = Vector2i(62, 54)
const NEW_DOOR: Vector2i = Vector2i(44, 54)
const AMSTERDAM_MAP: int = 33
const AMSTERDAM_RESIDENCE_DOOR: Vector2i = Vector2i(63, 43)


func after_each() -> void:
	CityMapPatches.override(null)


func _raw(map_id: int) -> CityMapDef:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%03d.json" % map_id)
	if directory.is_empty() or not FileAccess.file_exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	return CityMapDef.from_dict(row)


func _tile(map: CityMapDef, cell: Vector2i) -> int:
	return map.tiles[cell.y * map.width + cell.x]


func test_supply_harbor_swapped_next_to_slipway() -> void:
	var map: CityMapDef = _raw(SUPPLY_MAP)
	if map == null:
		return
	var original: CityMapDef = _raw(SUPPLY_MAP)
	assert_eq(CityMapRules.door_at(map, OLD_DOOR), 3, "原版港口门在 (62,54)")
	assert_eq(CityMapPatches.apply(map), 1, "补给港地图套了一条补丁")
	assert_eq(CityMapRules.door_at(map, NEW_DOOR), 3, "港口门移到 (44,54)")
	assert_eq(CityMapRules.door_at(map, OLD_DOOR), -1, "原门位不再是门")
	# 港口块整块平移 -18 列，民居块 +17 列；船台不动。
	for y: int in range(51, 57):
		for x: int in range(56, 65):
			assert_eq(_tile(map, Vector2i(x - 18, y)), _tile(original, Vector2i(x, y)), "港口块")
		for x: int in range(40, 47):
			assert_eq(_tile(map, Vector2i(x + 17, y)), _tile(original, Vector2i(x, y)), "民居块")
		assert_eq(_tile(map, Vector2i(56, y)), 4, "原港口左列清成地面")
		assert_eq(_tile(map, Vector2i(64, y)), 4, "原港口右列清成地面")
		for x: int in range(34, 38):
			assert_eq(_tile(map, Vector2i(x, y)), _tile(original, Vector2i(x, y)), "船台与路不动")
	# 门位合法（与画门贴花、挂牌同一判断）；进港落点在新门下；港务所守卫站得住。
	assert_true(Hd2dCitySigns.is_valid_door(map, NEW_DOOR, 3), "新门位合法")
	var walk: CityWalkState = CityWalkRules.enter(map, SUPPLY_MAP)
	assert_not_null(walk)
	assert_eq(walk.position(), NEW_DOOR + Vector2i.DOWN, "进港落在港口门下一格")
	assert_false(CityMapRules.is_blocked(map, walk.position()), "落点可走")
	var guards: Array[CityActor] = CityActorRules.initial_actors(map, true)
	for slot: int in range(4, 7):
		var at: Vector2i = guards[slot].position
		assert_false(CityMapRules.is_blocked(map, at), "守卫 %d 站位 %s 可走" % [slot, at])
	# 船台与码头楼之间留一列路：x37 从北到南都走得通。
	for y: int in range(50, 57):
		assert_false(CityMapRules.is_blocked(map, Vector2i(37, y)), "船台旁路 (37,%d)" % y)


## 别的地图不套；原版数据与补丁记的门位不符时整条不套。
func test_patch_only_matching_map() -> void:
	var untreated: CityMapDef = _raw(9)
	if untreated == null:
		return
	# 各常规港都有街区补丁，用不存在的底图编号检查不匹配时完全不动原图。
	untreated.map_id = -1
	var before: Array[int] = untreated.tiles.duplicate()
	assert_eq(CityMapPatches.apply(untreated), 0, "未登记的地图不套")
	assert_eq(untreated.tiles, before)
	var supply: CityMapDef = _raw(SUPPLY_MAP)
	for entry: Dictionary in supply.doors:
		if entry["building_id"] == 3:
			entry["x"] = 10
	assert_eq(CityMapPatches.apply(supply), 0, "门位对不上不套")
	assert_eq(CityMapRules.door_at(supply, Vector2i(10, 54)), 3)


## 所有补给港（港 100–129 共用地图 100）经 GameData.city_map 取到的都是对调后的图。
func test_game_data_applies_patch_to_all_supply_ports() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("真实数据须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return
	var data: GameData = GameData.load_from(directory)
	if data == null:
		pending("数据目录读不出")
		return
	var supply: int = 0
	for port_id: int in range(0, 130):
		var definition: PortDef = data.port(port_id)
		if definition == null or definition.map_id != SUPPLY_MAP:
			continue
		supply += 1
		var map: CityMapDef = data.city_map(port_id)
		assert_eq(CityMapRules.door_at(map, NEW_DOOR), 3, "港 %d 港口门已对调" % port_id)
	assert_eq(supply, 30, "补给港 30 个")


## DEC-AMSTERDAM-RESIDENCE-CLEAR（用户 2026-12-13）：阿姆斯特丹府邸（7 号门，(63,43)）正南遮挡民居整块清成平地。
func test_amsterdam_residence_front_building_cleared() -> void:
	var map: CityMapDef = _raw(AMSTERDAM_MAP)
	if map == null:
		return
	assert_eq(CityMapRules.door_at(map, AMSTERDAM_RESIDENCE_DOOR), 7, "原版府邸门在 (63,43)")
	assert_eq(CityMapPatches.apply(map), 3, "阿姆斯特丹保留府邸净空、开辟商街并重排街区")
	assert_eq(CityMapRules.door_at(map, AMSTERDAM_RESIDENCE_DOOR), 7, "府邸门位不变")
	assert_true(Hd2dCitySigns.is_valid_door(map, AMSTERDAM_RESIDENCE_DOOR, 7), "府邸门位合法")
	for y: int in range(49, 57):
		for x: int in range(61, 73):
			assert_eq(_tile(map, Vector2i(x, y)), 5, "遮挡建筑 (%d,%d) 清成砖地" % [x, y])
	for y: int in range(49, 56):
		for x: int in range(61, 72):
			assert_false(CityMapRules.is_blocked(map, Vector2i(x, y)), "平地 (%d,%d) 可通行" % [x, y])
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var data: GameData = GameData.load_from(directory)
	assert_not_null(data)
	var loaded: CityMapDef = data.city_map(AMSTERDAM_MAP)
	assert_eq(_tile(loaded, Vector2i(65, 52)), 5, "GameData.city_map 自动套用阿姆斯特丹补丁")
