# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主导 2026-11-20（用户指第乌码头门“像被压褶了”）：外部模型户按占地长宽各自贴满时正面变形。
# houses.even_fit 开着时正面宽高同比、进深只在容差内跟占地走。2026-11-22 起只在印度区开（regions），
# 门洞补件放开门洞下限（variant_door_min）；补件未入库时有补件登记的户回退现状摆法。
extends GutTest

const INDIA: Array[int] = [81, 82, 83, 85, 92]


func _geometry(id: int, even: bool, region: StringName = &"india") -> Hd2dCityGeometry:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%03d.json" % id)
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	var map: CityMapDef = CityMapDef.from_dict(row)
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, ArtResolver.new(), region
	)
	var rules: Dictionary = reader.city_props().duplicate(true)
	var houses: Dictionary = rules["houses"]
	var rule: Dictionary = houses["even_fit"]
	rule["enabled"] = even
	geometry.prop_rules = rules
	return geometry


## 每个模型户第一个网格节点的最终缩放（节点不在场景树里，沿父节点累乘），按户左上角格为键。
func _scales(root: Node3D, geometry: Hd2dCityGeometry) -> Dictionary:
	var result: Dictionary = {}
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if not Hd2dCityHouseModels.has(house):
			continue
		var nodes: Array[Node] = root.find_children(
			"HouseModel_%d_%d*" % [house.x0, house.z0], "MeshInstance3D", true, false
		)
		if nodes.is_empty():
			continue
		var mesh: MeshInstance3D = nodes[0]
		var chain: Transform3D = mesh.transform
		var up: Node = mesh.get_parent()
		while up is Node3D:
			var parent: Node3D = up
			chain = parent.transform * chain
			up = up.get_parent()
		result[Vector2i(house.x0, house.z0)] = [house, chain]
	return result


func test_even_fit_off_restores_footprint() -> void:
	var geometry: Hd2dCityGeometry = _geometry(81, false)
	if geometry == null:
		return
	assert_true(Hd2dCityHouseEven.rule(geometry).is_empty(), "关掉时规则为空")
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	var skewed: int = 0
	for item: Array in _scales(root, geometry).values():
		var chain: Transform3D = item[1]
		var scale: Vector3 = chain.basis.get_scale()
		if absf(scale.y / scale.x - 1.0) > 0.1:
			skewed += 1
	assert_gt(skewed, 0, "关着时照旧按占地贴满（第乌有正面变形的户）")


## 主导 2026-11-22：main 配置里只在印度与东南亚开（东南亚在补给港占地底板、锚牌修好后由用户批准），其他区不开。
func test_even_fit_only_in_listed_regions() -> void:
	var config: Dictionary = Hd2dSceneDesc.new().city_props()
	var even: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(config, "houses"), "even_fit"
	)
	assert_true(Hd2dSceneDesc.flag(even, "enabled", false), "main 配置开着")
	var regions: Array = even.get("regions", [])
	assert_eq(
		regions, ["india", "southeast_asia", "japan:98", "japan:99"], "整区只列印度与东南亚，日本只开堺、长崎两张图"
	)
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	for region: StringName in [&"india", &"southeast_asia", &"africa", &"islamic"]:
		var geometry: Hd2dCityGeometry = _geometry(81, true, region)
		if geometry == null:
			return
		geometry.prop_rules = reader.city_props()
		var on: bool = not Hd2dCityHouseEven.rule(geometry).is_empty()
		assert_eq(on, region in [&"india", &"southeast_asia"], "%s 区开关" % region)


## 门洞补件按 variant_door_min，原件仍按 door_min（主导 2026-11-22）。
func test_variant_door_floor_relaxed() -> void:
	var original: String = "hd2d:city:x:model:house"
	var variant: String = original + "_door"
	var narrow: String = original + "_s_door"
	var found: Dictionary = {
		"doors": {original: [1.0, 0.5], variant: [1.0, 0.5], narrow: [1.0, 0.5]},
		"replace": {original: variant},
		"narrow": {original: {"model": narrow, "max_width": 4}},
		"door_min": [1.8, 1.0],
		"variant_door_min": [0.0, 0.0]
	}
	assert_true(Hd2dCityHouseEven.is_variant(found, variant), "replace 的变体是补件")
	assert_true(Hd2dCityHouseEven.is_variant(found, narrow), "narrow 的窄件是补件")
	assert_false(Hd2dCityHouseEven.is_variant(found, original), "原件不是补件")
	assert_almost_eq(
		Hd2dCityHouseEven.door_scale(found, {}, original), 2.0, 0.001, "原件按 1.8×1.0 下限"
	)
	assert_almost_eq(Hd2dCityHouseEven.door_scale(found, {}, variant), 0.0, 0.001, "补件不设下限")
	assert_almost_eq(Hd2dCityHouseEven.door_scale(found, {}, narrow), 0.0, 0.001, "窄件不设下限")
	found.erase("variant_door_min")
	assert_almost_eq(Hd2dCityHouseEven.door_scale(found, {}, variant), 2.0, 0.001, "没写时补件同原件")


## 补件缺图口径（main 在 12 月初入库前）：有 replace／narrow 登记的户不换件，原件门洞不达标就回退现状摆法。
func test_missing_door_art_falls_back() -> void:
	for id: int in INDIA:
		var geometry: Hd2dCityGeometry = _geometry(id, true)
		if geometry == null:
			return
		var houses_rule: Dictionary = geometry.prop_rules["houses"]
		var rule: Dictionary = houses_rule["even_fit"]
		var replace: Dictionary = rule["replace"]
		for key: Variant in replace.keys():
			replace[key] = "hd2d:city:india:model:no_such_door"
		var narrow: Dictionary = rule["narrow"]
		for key: Variant in narrow.keys():
			var spec: Dictionary = narrow[key]
			spec["model"] = "hd2d:city:india:model:no_such_s_door"
		var root: Node3D = geometry.build()
		add_child_autofree(root)
		assert_eq(geometry.houses.door_swaps.size(), 0, "港 %d 缺图时不换件" % id)
		var doors: Dictionary = rule["doors"]
		var scales: Dictionary = _scales(root, geometry)
		for key: Variant in scales.keys():
			var item: Array = scales[key]
			var house: Hd2dCityHouses.House = item[0]
			var entry: Dictionary = house.get_meta(Hd2dCityHouseModels.META)
			var model: String = Hd2dCityHouseModels.pick(house, entry)
			if not replace.has(model) or geometry.houses.door_short.has(key):
				continue
			var chain: Transform3D = item[1]
			var door: Array = doors.get(model, [0.0, 0.0])
			var high: float = door[0]
			assert_gt(high * chain.basis.get_scale().y, 1.79, "港 %d 户 %s 原件等比时门洞仍达标" % [id, key])


func test_even_fit_keeps_front_and_depth_ratio() -> void:
	for id: int in INDIA:
		var geometry: Hd2dCityGeometry = _geometry(id, true)
		if geometry == null:
			return
		var root: Node3D = geometry.build()
		add_child_autofree(root)
		var plain: Hd2dCityGeometry = _geometry(id, false)
		var plain_root: Node3D = plain.build()
		add_child_autofree(plain_root)
		var before: Dictionary = _scales(plain_root, plain)
		var scales: Dictionary = _scales(root, geometry)
		assert_gt(scales.size(), 0, "港 %d 有模型户" % id)
		for key: Variant in scales.keys():
			var item: Array = scales[key]
			var house: Hd2dCityHouses.House = item[0]
			var chain: Transform3D = item[1]
			var entry: Dictionary = house.get_meta(Hd2dCityHouseModels.META)
			if Hd2dSceneDesc.text(entry, "fit", "footprint") != "footprint":
				continue
			if geometry.houses.door_short.has(key):
				continue
			var scale: Vector3 = chain.basis.get_scale()
			var label: String = "港 %d 户 %d,%d" % [id, house.x0, house.z0]
			assert_almost_eq(scale.y / scale.x, 1.0, 0.02, label + " 正面宽高同比")
			assert_lt(scale.z / scale.x, 1.11, label + " 进深不超出容差")
			# 门高到了上限（2.6 米）时整栋缩回，可以低于沿街宽比例的 0.8。
			var doors: Dictionary = Hd2dCityHouseEven.rule(geometry)["doors"]
			var door: Array = doors.get(Hd2dCityHouseModels.pick(house, entry), [0.0, 0.0])
			var door_high: float = door[0]
			if before.has(key) and door_high * scale.y < 2.59:
				var old_item: Array = before[key]
				var old_chain: Transform3D = old_item[1]
				var across: float = old_chain.basis.get_scale().x
				assert_gt(scale.x, across * 0.8 - 0.01, label + " 等比缩小不低于沿街宽比例的 0.8")


## 等比缩小的户不越出占地左右：模型包围盒的世界 x 范围落在户的墙线以内。
func test_even_fit_stays_inside_lot() -> void:
	for id: int in INDIA:
		var geometry: Hd2dCityGeometry = _geometry(id, true)
		if geometry == null:
			return
		var root: Node3D = geometry.build()
		add_child_autofree(root)
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			if not Hd2dCityHouseModels.has(house):
				continue
			var box: AABB = AABB()
			var first: bool = true
			for node: Node in root.find_children(
				"HouseModel_%d_%d*" % [house.x0, house.z0], "MeshInstance3D", true, false
			):
				var mesh: MeshInstance3D = node
				var chain: Transform3D = mesh.transform
				var up: Node = mesh.get_parent()
				while up is Node3D:
					var parent: Node3D = up
					chain = parent.transform * chain
					up = up.get_parent()
				var part: AABB = chain * mesh.get_aabb()
				box = part if first else box.merge(part)
				first = false
			if first:
				continue
			var label: String = "港 %d 户 %d,%d" % [id, house.x0, house.z0]
			assert_gt(box.position.x, house.wx0 - 0.05, label + " 西边不越出")
			assert_lt(box.end.x, house.wx1 + 0.05, label + " 东边不越出")


## 等比摆放后模型盖不住的占地格只铺院子地面（不按户内压暗、不摆装饰）：柯钦 4 格宽平顶屋那类深户北边多出的一截。
func test_uncovered_lot_becomes_yard() -> void:
	var geometry: Hd2dCityGeometry = _geometry(82, true)
	if geometry == null:
		return
	add_child_autofree(geometry.build())
	var plain: Hd2dCityGeometry = _geometry(82, false)
	if plain == null:
		return
	add_child_autofree(plain.build())
	assert_gt(geometry.houses.bare_yards.size(), 0, "开着时有只铺地面的空出占地")
	assert_eq(geometry.houses.yards.size(), plain.houses.yards.size(), "院子格（摆装饰、栽树的）不变")
	assert_eq(plain.houses.bare_yards.size(), 0, "关着时没有")


## 门洞下限（主导 2026-11-20 柯钦平顶屋门比人矮）：等比摆放的原件户门高不低于 1.8 米、门宽不低于 1.0 米，门高不超过 2.6 米；
## 门洞补件不设下限（主导 2026-11-22，用户看图后通过）；
## 不跨房型换件（主导 2026-11-21 终版）：换上的只能是同名 _door 变体；不达标或过高的户回退原件、按占地贴满；
## 等比后的高不超过现状摆法的 height_max 倍。
func test_even_fit_door_floor() -> void:
	var swapped: int = 0
	var short: int = 0
	for id: int in INDIA:
		var geometry: Hd2dCityGeometry = _geometry(id, true)
		if geometry == null:
			return
		var root: Node3D = geometry.build()
		add_child_autofree(root)
		var plain: Hd2dCityGeometry = _geometry(id, false)
		var plain_root: Node3D = plain.build()
		add_child_autofree(plain_root)
		var before: Dictionary = _scales(plain_root, plain)
		var rule: Dictionary = Hd2dCityHouseEven.rule(geometry)
		var doors: Dictionary = rule["doors"]
		var most: float = rule["height_max"]
		var scales: Dictionary = _scales(root, geometry)
		for key: Variant in scales.keys():
			var item: Array = scales[key]
			var house: Hd2dCityHouses.House = item[0]
			var chain: Transform3D = item[1]
			var entry: Dictionary = house.get_meta(Hd2dCityHouseModels.META)
			var model: String = Hd2dCityHouseModels.pick(house, entry)
			var label: String = "港 %d 户 %d,%d %s" % [id, house.x0, house.z0, model]
			if Hd2dSceneDesc.text(entry, "fit", "footprint") != "footprint":
				continue
			if geometry.houses.door_short.has(key):
				short += 1
				var tried: Array = geometry.houses.door_short[key]
				assert_eq(model, str(tried[0]), label + " 回退用原件")
				continue
			if geometry.houses.door_swaps.has(key):
				swapped += 1
				var pair: Array = geometry.houses.door_swaps[key]
				var narrow: Dictionary = Hd2dSceneDesc.section(
					Hd2dSceneDesc.section(rule, "narrow"), str(pair[0])
				)
				var allowed: Array = [str(pair[0]) + "_door", narrow.get("model", "")]
				assert_has(allowed, model, label + " 只换同名大门洞变体或同房型窄件")
			var scale: Vector3 = chain.basis.get_scale()
			if before.has(key):
				var old_item: Array = before[key]
				var old_chain: Transform3D = old_item[1]
				var old_y: float = old_chain.basis.get_scale().y
				# 换了变体时两边模型高不同，只核同一件的户
				if not geometry.houses.door_swaps.has(key):
					assert_lt(scale.y, old_y * most + 0.001, label + " 高不超过现状的上限倍数")
			if not doors.has(model):
				continue
			var door: Array = doors[model]
			var high: float = door[0]
			var wide: float = door[1]
			assert_lt(high * scale.y, 2.61, label + " 门高不超过 2.6 米")
			if Hd2dCityHouseEven.is_variant(rule, model):
				continue
			assert_gt(high * scale.y, 1.79, label + " 原件门高不低于人物身高")
			assert_gt(wide * scale.x, 0.99, label + " 原件门宽不低于 1.0 米")
	gut.p("印度五港换同名变体 %d 户，回退 %d 户" % [swapped, short])


## 门洞补件（美术 f9ff8caea）：replace 登记的大门洞变体有图时换上，缺图（LFS 未入库）时照旧用原件，未登记的不动。
func test_replace_uses_door_variant_only_when_present() -> void:
	var art: ArtResolver = ArtResolver.new()
	var flat: String = "hd2d:city:india:model:house_flat"
	var tile: String = "hd2d:city:india:model:house_tile"
	var entry: Dictionary = {}
	if Hd2dCityHouseModels.model_box(art, tile, entry).size == Vector3.ZERO:
		pending("印度民居模型缺图，跳过")
		return
	var rule: Dictionary = {"replace": {flat: tile, tile: "hd2d:city:india:model:no_such_door"}}
	assert_eq(Hd2dCityHouseEven.replaced(rule, art, flat, entry), tile, "变体有图：换上")
	assert_eq(Hd2dCityHouseEven.replaced(rule, art, tile, entry), tile, "变体缺图：照旧用原件")
	var other: String = "hd2d:city:india:model:house_veranda"
	assert_eq(Hd2dCityHouseEven.replaced(rule, art, other, entry), other, "未登记：不动")
	var config: Dictionary = Hd2dSceneDesc.new().city_props()
	var even: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(config, "houses"), "even_fit"
	)
	var replace: Dictionary = Hd2dSceneDesc.section(even, "replace")
	var doors: Dictionary = Hd2dSceneDesc.section(even, "doors")
	for key: Variant in replace.keys():
		assert_true(str(replace[key]).ends_with("_door"), "%s 的变体带 _door 后缀" % key)
		assert_true(doors.has(replace[key]), "%s 的变体登记了门洞尺寸" % key)
