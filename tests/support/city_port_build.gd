# 真实港口的城市几何（同 Hd2dCityView._build_geometry 的搭法与派出任务前的主线程预热），
# 供 RC-409 用例与形状清单工具（tools/hd2d/city_prewarm.gd）共用，两边口径一致。
class_name CityPortBuild
extends RefCounted


## directory 为带 maps/city 的数据目录；地图读不到时为 null。warm 为真时做派出任务前的主线程预热。
static func geometry(
	directory: String, id: int, art: ArtResolver, warm: bool = true
) -> Hd2dCityGeometry:
	var path: String = directory.path_join("maps/city/%03d.json" % id)
	if not PackFiles.exists(path):
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	if not parsed is Dictionary:
		return null
	var row: Dictionary = parsed
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var map: CityMapDef = CityMapDef.from_dict(row)
	CityMapPatches.apply(map)
	var region: StringName = reader.culture_region("original:port:%d" % id)
	var built: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, art, region
	)
	built.door_decals = Hd2dCityView.door_decals(map, Hd2dCitySigns.new(reader.city_signs(), art))
	built.prop_rules = reader.city_plan(art)
	if warm:
		Hd2dCityMooredShips.warm(art, built.prop_rules)
		Hd2dCityHouseModels.warm(art, built.prop_rules, map.map_id, region)
		Hd2dCityBuildJob.warm_shapes()
	return built
