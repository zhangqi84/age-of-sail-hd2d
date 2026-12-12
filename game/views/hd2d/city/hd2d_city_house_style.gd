# 民居墙体样式（主导转用户 2026-10-27，北欧按史料修正，见 local/ref-north-europe/README.md）：
# 16 世纪北欧不是黑白半木构，而是褐、银灰木框配赭黄或粉白石灰墙，混入红砖户（一部分做阶梯山墙），
# 木山墙的户夹几栋涂深色。分户规则的 wall_mix 段按权重给每户挑墙材质与墙色；没有这一段时照旧
# （wall_materials 加 accent_every）。阶梯山墙只做山墙朝街的户，正面墙顶按台阶取平，台阶高出屋面。
class_name Hd2dCityHouseStyle
extends RefCounted

## 阶梯山墙每级的目标宽度（米）与级数范围（单侧）。
const STEP_WIDTH: float = 0.6
const MIN_STEPS: int = 2
const MAX_STEPS: int = 5
## 每级台阶顶高出该处屋面的高度（米），让台阶从屋顶上露出来。
const STEP_RISE: float = 0.25

## 解析器实例号 → hd2d 美术索引 assets 表（_assets 缓存）。
static var _indexes: Dictionary = {}
static var _index_lock: Mutex = Mutex.new()


## 港的样式键（city_props.json 的 styles，港号 → 样式）：同一文化区里按港分几套样式（伊斯兰区按用户
## 2026-10-27 选的 B：伊斯坦布尔、特拉布宗是 ottoman 瓦顶，其余港是平顶）。分户规则与树种表按样式键取，
## 美术仍按文化区取；没登记的港用文化区本身。补给港 30 港共用地图 100，值写成“文化区 → 样式”表，按本港文化区取
## （hd2d-city.md 9.39），表里没有的文化区同样用文化区本身。
static func style_of(rules: Dictionary, map_id: int, region: StringName) -> StringName:
	var styles: Dictionary = Hd2dSceneDesc.section(rules, "styles")
	var by_region: Dictionary = Hd2dSceneDesc.section(styles, str(map_id))
	if not by_region.is_empty():
		return StringName(Hd2dSceneDesc.text(by_region, String(region), String(region)))
	return StringName(Hd2dSceneDesc.text(styles, str(map_id), String(region)))


## 本区的分户规则：houses 段的 regions.{样式} 逐项覆盖通用值（字典项再逐键覆盖一层，如 window、openings），
## 再按 regions.{样式}.map_rules.{地图号} 覆盖一层（补给港地图 100 原版占地只有 3 格宽，北欧、南欧压成一层，
## hd2d-city.md 9.39）；都没有时原样返回。各区的屋顶坡度、户宽、层数、户色与门窗贴花尺寸不同（9.11.5、9.16）。
##
## 中国 A 推广（主导 2026-11-20）：models 可写 use 引用本区 model_sets 里的一套（四港共用一份规则），本段的其余键
## 逐键覆盖那一套；写了 requires（美术键列表）时，传入 art 且有任一键不在 hd2d 美术索引里，整段 models 当作没写
## （不分户、不换模型），画面与没配时逐像素相同，美术件入库后自动生效。art 为空时不查 requires（只读配置的调用方）。
static func house_rules(
	rules: Dictionary, style: StringName, map_id: int, art: ArtResolver = null
) -> Dictionary:
	var overrides: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(rules, "regions"), String(style)
	)
	if overrides.is_empty():
		return rules
	var merged: Dictionary = _overlay(rules.duplicate(true), overrides)
	var per_map: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(overrides, "map_rules"), str(map_id)
	)
	merged = _overlay(merged, per_map)
	_use_model_set(merged, overrides)
	if art != null and not available(art, Hd2dSceneDesc.section(merged, "models")):
		merged.erase("models")
	# 换外部房屋模型的图（models.enabled，Hd2dCityHouseModels）要按户分出占地：本区对这张图写了不分户
	# （中日补给港 maps 为空表）时改为全分；关着时照旧不分户。
	var models: Dictionary = Hd2dSceneDesc.section(merged, "models")
	var maps: Variant = merged.get("maps")
	if Hd2dSceneDesc.flag(models, "enabled", false) and maps is Dictionary:
		var table: Dictionary = maps
		table[str(map_id)] = "all"
	return merged


## models.use 引用 model_sets.{名}：取那一套的副本，再用本段写的键覆盖（enabled、requires 等），use 本身去掉。
static func _use_model_set(merged: Dictionary, overrides: Dictionary) -> void:
	var models: Dictionary = Hd2dSceneDesc.section(merged, "models")
	var name: String = Hd2dSceneDesc.text(models, "use", "")
	if name.is_empty():
		return
	var sets: Dictionary = Hd2dSceneDesc.section(overrides, "model_sets")
	var picked: Dictionary = Hd2dSceneDesc.section(sets, name).duplicate(true)
	for key: Variant in models:
		if str(key) != "use":
			picked[key] = models[key]
	merged["models"] = picked


## hd2d 美术索引的 assets 表，按解析器缓存（地面键每格都要查，不能每次读整份索引）；后台搭城线程只读。
static func _assets(art: ArtResolver) -> Dictionary:
	var key: int = art.get_instance_id()
	_index_lock.lock()
	if not _indexes.has(key):
		var index: Dictionary = ArtResolver._object(art.art_directory.path_join("hd2d/index.json"))
		_indexes[key] = index.get("assets", {})
	var found: Dictionary = _indexes[key]
	_index_lock.unlock()
	return found


## 段里 requires 列出的美术键（hd2d 套）是否全在索引里；没写 requires 时为真。
static func available(art: ArtResolver, section: Dictionary) -> bool:
	var raw: Variant = section.get("requires", [])
	if not raw is Array:
		return true
	var listed: Array = raw
	if listed.is_empty():
		return true
	if art == null:
		return false
	var assets: Dictionary = _assets(art)
	for key: Variant in listed:
		if not assets.has(str(key)):
			return false
	return true


static func _overlay(merged: Dictionary, overrides: Dictionary) -> Dictionary:
	for key: Variant in overrides:
		var value: Variant = overrides[key]
		var base: Variant = merged.get(key)
		if value is Dictionary and base is Dictionary:
			var nested: Dictionary = base
			var extra: Dictionary = value
			nested.merge(extra, true)
		else:
			merged[key] = value
	return merged


## 按 spec 的 wall_mix 给 created（一块或一簇里的各户）里的民居挑墙材质、墙色与阶梯山墙；解析不到贴图的材质项跳过。
## 各户（含教堂）的门贴花先按 door_remap、church_door 换（_door_looks）。
## 项里写了 roof 时屋面跟着墙走（新大陆：石墙配瓦、泥墙木墙配茅草）。mix_per_cluster 为真时按 created 的第一户
## 只挑一次，一簇相连的户墙面、屋面一致（用户 2026-11-03：别一户一换，按街区过渡）。
static func dress(created: Array, spec: Dictionary, geometry: Hd2dCityGeometry) -> void:
	var raw: Variant = spec.get("wall_mix", [])
	var entries: Array[Dictionary] = []
	var total: int = 0
	if raw is Array:
		var list: Array = raw
		for item: Variant in list:
			if not item is Dictionary:
				continue
			var entry: Dictionary = item
			var key: String = Hd2dSceneDesc.text(entry, "key", "")
			var weight: int = int(Hd2dSceneDesc.number(entry, "weight", 0))
			if weight <= 0 or geometry.art_texture("mat", key) == null:
				continue
			entries.append(entry)
			total += weight
	if total <= 0:
		return
	var per_cluster: bool = Hd2dSceneDesc.flag(spec, "mix_per_cluster", false)
	for item: Variant in created:
		var house: Hd2dCityHouses.House = item
		_door_looks(house, spec, geometry)
		if house.kind != &"house":
			continue
		# skip_doors 的材质（深色木板）不给开设施门的户：挂牌的主要建筑不压成深色。
		var with_door: bool = not house.notches.is_empty()
		var usable: Array[Dictionary] = []
		var usable_total: int = 0
		for entry: Dictionary in entries:
			if with_door and Hd2dSceneDesc.flag(entry, "skip_doors", false):
				continue
			usable.append(entry)
			usable_total += int(Hd2dSceneDesc.number(entry, "weight", 0))
		if usable_total <= 0:
			continue
		var head: Variant = created[0] if per_cluster else house
		var first: Hd2dCityHouses.House = head
		var pick: int = posmod(Hd2dCityHouses._salted(first, 11), usable_total)
		for entry: Dictionary in usable:
			pick -= int(Hd2dSceneDesc.number(entry, "weight", 0))
			if pick >= 0:
				continue
			house.wall_key = Hd2dSceneDesc.text(entry, "key", house.wall_key)
			var roof: String = Hd2dSceneDesc.text(entry, "roof", "")
			if not roof.is_empty() and geometry.art_texture("mat", roof) != null:
				house.roof_key = roof
			var tints: Array[Color] = _tints(entry)
			if not tints.is_empty():
				house.wall_tint = tints[posmod(Hd2dCityHouses._salted(house, 12), tints.size())]
			var every: int = int(Hd2dSceneDesc.number(entry, "stepped_every", 0))
			house.stepped = (
				not house.ridge_x
				and every > 0
				and posmod(Hd2dCityHouses._salted(house, 13), every) == 0
			)
			break


## 门贴花按样式换（新大陆，hd2d-city.md 9.30）：door_remap 把门贴花键换成别的键（早期据点、原住民村落的设施门
## 不用石砌拱门，改木板门）；教堂的门换成 church_door（晚期哥特尖拱门）。本区缺图的键不换。
static func _door_looks(
	house: Hd2dCityHouses.House, spec: Dictionary, geometry: Hd2dCityGeometry
) -> void:
	var remap: Dictionary = Hd2dSceneDesc.section(spec, "door_remap")
	var church: String = Hd2dSceneDesc.text(spec, "church_door", "")
	for column: Variant in house.door_keys.keys():
		var key: String = str(house.door_keys[column])
		var swap: String = church if house.kind == &"church" else str(remap.get(key, ""))
		if not swap.is_empty() and geometry.art_texture("decal", swap) != null:
			house.door_keys[column] = swap


static func _tints(entry: Dictionary) -> Array[Color]:
	var found: Array[Color] = []
	var raw: Variant = entry.get("tints", [])
	if raw is Array:
		var list: Array = raw
		for value: Variant in list:
			found.append(Color(str(value)))
	return found


## 阶梯山墙正面墙（长 length 米，从西墙角量起）的分段点：每级台阶的两端。
static func step_stops(length: float) -> Array[float]:
	var stops: Array[float] = []
	var count: int = _steps(length)
	var width: float = length * 0.5 / count
	for index: int in range(1, count):
		stops.append(index * width)
		stops.append(length - index * width)
	return stops


## 阶梯山墙正面墙在离西墙角 u 米处（一段的中点）的墙顶高：该级台阶外沿处的屋面再高 STEP_RISE。
static func step_top(house: Hd2dCityHouses.House, length: float, u: float) -> float:
	var count: int = _steps(length)
	var width: float = length * 0.5 / count
	var inward: float = minf(u, length - u)
	var level: int = mini(floori(inward / width), count - 1)
	return house.eave + house.slope * (level + 1) * width + STEP_RISE


static func _steps(length: float) -> int:
	return clampi(roundi(length * 0.5 / STEP_WIDTH), MIN_STEPS, MAX_STEPS)


## 每户墙面纹理的起点错开（米，按户散列），相邻两户的墙不像同一张贴纸。
static func wall_shift(house: Hd2dCityHouses.House) -> float:
	return float(posmod(house.mix >> 7, 97)) / 97.0 * Hd2dCityGeometry.TILE_METERS


## 墙材质盒子每个面的 UV（米）：竖直面 u 沿水平边、v 向下为高；水平面 u、v 取 x、z；都从盒子的角起算。
static func face_coords(
	corners: PackedVector3Array, normal: Vector3, origin: Vector3
) -> PackedVector2Array:
	var coords: PackedVector2Array = []
	var across: Vector3 = Vector3.UP.cross(normal).normalized()
	for corner: Vector3 in corners:
		var local: Vector3 = corner - origin
		if absf(normal.y) > 0.5:
			coords.append(Vector2(local.x, local.z))
		else:
			coords.append(Vector2(local.dot(across), -local.y))
	return coords
