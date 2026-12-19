# hd2d-city.md 第 4.3 节、docs/art/prop-models.md：城市道具的摆放（从 hd2d_city_geometry.gd 拆出）。
# 规则见 content/hd2d/city_props.json。有低模的键（Hd2dCityPropModels）在 Props 下只留一个同名定位节点
# Prop_{key}_{x}_{y}，网格按分块与材质合批进 models（PropModels）；还没有低模的键照旧立公告板。
# 只读几何的公有查询，不抽随机。
class_name Hd2dCityProps
extends RefCounted

## 树干周围这么多格（米按格宽折算）以内不放道具：八邻都算，斜邻约 1.41 格（RC-045 复看：
## 里斯本码头沿的木桶摆在柏树正南一格，从游玩镜头看压在树干上）。
const TRUNK_CLEAR: float = 1.5

var geometry: Hd2dCityGeometry
## 道具低模的合批网格（PropModels）；build() 之后才有内容。
var models: Node3D = Node3D.new()
var _maker: Hd2dCityPropModels
## 稳定 ID → 道具贴图（解析不到为 null）。
var _textures: Dictionary = {}


func _init(source: Hd2dCityGeometry) -> void:
	geometry = source
	models.name = "PropModels"
	_maker = Hd2dCityPropModels.new(source)


## 道具（hd2d-city.md 第 4.3 节）：规则见 content/hd2d/city_props.json。只放在人物不会站上的格：
## 地面类格（规则不含水），或不高于 max_box_height 的矮盒体顶上；植被格不放。
## 按格坐标散列取 1/every 的格并挑键，与已放道具的切比雪夫距离小于 spacing 时跳过。
func build() -> Node3D:
	var holder: Node3D = Node3D.new()
	holder.name = "Props"
	# 新街区在烘焙时已经逐件排过，不能再叠一次旧的随机摊位和木桶。
	if Hd2dSceneDesc.flag(geometry.houses.spec, "planned_props", false):
		return holder
	var rules: Dictionary = {}
	var raw_rules: Variant = geometry.prop_rules.get("rules", [])
	if raw_rules is Array:
		var list: Array = raw_rules
		for raw: Variant in list:
			if raw is Dictionary:
				var rule: Dictionary = raw
				rules[Hd2dSceneDesc.text(rule, "category", "")] = rule
	var spacing: int = int(Hd2dSceneDesc.number(geometry.prop_rules, "spacing", 2))
	var low: float = (
		Hd2dSceneDesc.number(geometry.prop_rules, "max_box_height", 0.5) * geometry.cell_size
	)
	var placed: Array[Vector2i] = Hd2dCityHouseModels.dress(self, holder)
	placed.append_array(_local_props(holder, low))
	for y: int in geometry.map.height:
		for x: int in geometry.map.width:
			var cell: Vector2i = Vector2i(x, y)
			var rule: Dictionary = rules.get(geometry.category(cell), {})
			if rule.is_empty() or not _prop_free(cell, low):
				continue
			var every: int = maxi(1, int(Hd2dSceneDesc.number(rule, "every", 1)))
			var mix: int = Hd2dCityGeometry.cell_hash(cell)
			if posmod(mix, every) != 0 or _crowded(placed, cell, spacing):
				continue
			var keys: Array = rule.get("props", [])
			var key: String = str(keys[posmod(mix / every, keys.size())])
			if texture(key) == null:
				continue
			placed.append(cell)
			_place(holder, key, cell)
	_maker.commit(models)
	return holder


## 能放道具的格：人物不会站上、不是植被、不高于 low 米的矮盒体或地面，也不是映射表图块道具格，也不是王宫占格
## （RC-457：王宫区的河面、花园、堤道两侧由王宫段自己搭，不散放陶罐木桶）。
func _prop_free(cell: Vector2i, low: float) -> bool:
	return (
		not geometry.stands_on(cell)
		and not geometry.prop_quiet.has(cell)
		and not geometry.is_flora(cell)
		and not _under_tree(cell)
		and geometry.height(cell) <= low
		and geometry.tile_prop(cell).is_empty()
		and not geometry.houses.castle.has(cell)
		and not geometry.houses.castle_quiet.has(cell)
	)


## 地域道具（city_props.json 的 local_props）：本区每件地域道具按 regions 分到一种摆法（placements），
## street 放在路边、靠着建筑的地面，plaza 放在周围没有盒体的开阔地面（条件见 _placement_fits）；
## 按类别、格坐标散列 1/every 取格，与已放道具的距离不小于 spacing。先于通用道具摆放，返回已放的格。
func _local_props(holder: Node3D, low: float) -> Array[Vector2i]:
	var placed: Array[Vector2i] = []
	var local: Dictionary = Hd2dSceneDesc.section(geometry.prop_rules, "local_props")
	var assigned: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(local, "regions"), String(geometry.region)
	)
	var placements: Dictionary = Hd2dSceneDesc.section(local, "placements")
	var spacing: int = int(Hd2dSceneDesc.number(local, "spacing", 4))
	var kinds: Array = placements.keys()
	kinds.sort()
	var keys_by_kind: Dictionary = {}
	for kind: Variant in kinds:
		var keys: Array[String] = []
		for key: Variant in assigned:
			if str(assigned[key]) == str(kind) and texture(str(key)) != null:
				keys.append(str(key))
		keys.sort()
		keys_by_kind[kind] = keys
	for y: int in geometry.map.height:
		for x: int in geometry.map.width:
			var cell: Vector2i = Vector2i(x, y)
			if not _prop_free(cell, low):
				continue
			# 石台保留原街边摊位，按台面高度摆放。
			var surface: String = geometry.art_key(cell, "local_surface")
			if surface.is_empty():
				surface = geometry.category(cell)
			for index: int in kinds.size():
				var kind: String = str(kinds[index])
				var keys: Array[String] = keys_by_kind[kind]
				var spec: Dictionary = Hd2dSceneDesc.section(placements, kind)
				var categories: Array = spec.get("categories", [])
				if keys.is_empty() or not categories.has(surface):
					continue
				var every: int = maxi(1, int(Hd2dSceneDesc.number(spec, "every", 1)))
				var mix: int = Hd2dCityGeometry.cell_hash(
					cell + Vector2i(53 * (index + 1), 29 * (index + 1))
				)
				if posmod(mix, every) != 0 or _crowded(placed, cell, spacing):
					continue
				if not _placement_fits(cell, spec):
					continue
				var key: String = keys[posmod(mix / every, keys.size())]
				placed.append(cell)
				_place(holder, key, cell)
				break
	return placed


## 地域道具摆法的位置条件：不放在地图边缘一圈（城市外沿不是街道），同一列南边两格内不是盒体（游玩镜头从南边
## 俯看，南边的房子会把道具整个挡住）；beside_walk 为真时四邻至少一格是人物会站上的格（就在路边）；wall_radius 大于 0 时
## 该距离（切比雪夫）内至少一格是盒体（靠着建筑）；open_radius 大于 0 时该距离内都不是盒体（开阔处）。
func _placement_fits(cell: Vector2i, spec: Dictionary) -> bool:
	if (
		cell.x <= 0
		or cell.y <= 0
		or cell.x >= geometry.map.width - 1
		or cell.y >= geometry.map.height - 1
	):
		return false
	for step: int in range(1, 3):
		var south: Vector2i = cell + Vector2i(0, step)
		if (
			south.y < geometry.map.height
			and geometry.is_solid(south)
			and geometry.height(south) > geometry.height(cell)
		):
			return false
	if Hd2dSceneDesc.flag(spec, "beside_walk", false):
		var beside: bool = false
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			beside = beside or geometry.stands_on(cell + step)  # 已排除边缘一圈，四邻都在图内
		if not beside:
			return false
	var near: int = int(Hd2dSceneDesc.number(spec, "wall_radius", 0))
	if near > 0 and _solid_within(cell, near) == 0:
		return false
	var open: int = int(Hd2dSceneDesc.number(spec, "open_radius", 0))
	return open <= 0 or _solid_within(cell, open) == 0


## cell 周围 radius 格内（切比雪夫距离，不含地图外）的盒体格数。
func _solid_within(cell: Vector2i, radius: int) -> int:
	var count: int = 0
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			var near: Vector2i = cell + Vector2i(dx, dy)
			var inside: bool = near.x >= 0 and near.y >= 0 and near.x < geometry.map.width
			if inside and near.y < geometry.map.height and geometry.is_solid(near):
				count += 1
	return count


## 道具贴图：local_ 开头为地域道具 hd2d:city:{r}:prop:{key}，其余为共用道具 hd2d:city:prop:{key}。
func texture(key: String) -> Texture2D:
	if geometry.art == null or key.is_empty():
		return null
	var id: StringName = (
		StringName("hd2d:city:%s:prop:%s" % [geometry.region, key])
		if key.begins_with("local_")
		else StringName("hd2d:city:prop:%s" % key)
	)
	if not _textures.has(id):
		_textures[id] = Hd2dCityArt.texture(geometry, id)
	return _textures[id]


## 一件道具：有低模时放定位节点并交给 _maker，否则立公告板。
func _place(holder: Node3D, key: String, cell: Vector2i) -> void:
	var label: String = "Prop_%s_%d_%d" % [key, cell.x, cell.y]
	var at: Vector3 = Hd2dPicker.square_center(cell, geometry.cell_size, geometry.height(cell))
	if not _maker.has(key):
		holder.add_child(geometry.upright(label, texture(key), at))
		return
	var marker: Node3D = Node3D.new()
	marker.name = label
	marker.position = at
	holder.add_child(marker)
	_maker.add(key, cell, at)


static func _crowded(placed: Array[Vector2i], cell: Vector2i, spacing: int) -> bool:
	for other: Vector2i in placed:
		if absi(other.x - cell.x) < spacing and absi(other.y - cell.y) < spacing:
			return true
	return false


## 道具低模的拼装器（树木也交给它合批，Hd2dCityTrees）。
func maker() -> Hd2dCityPropModels:
	return _maker


## 道具低模在地面上的包围矩形（build() 之后有值）。
func footprints() -> Array[Rect2]:
	return _maker.footprints


## 格心离已栽的树干不到冠幅的六成或 TRUNK_CLEAR 格：道具会和树干、低垂的树冠压在一起。
func _under_tree(cell: Vector2i) -> bool:
	var at: Vector3 = Hd2dPicker.square_center(cell, geometry.cell_size)
	var clear: float = TRUNK_CLEAR * geometry.cell_size
	for tree: Array in geometry.tree_spots:
		var flat: Vector2 = tree[1]
		var radius: float = tree[2]
		if flat.distance_to(Vector2(at.x, at.z)) < maxf(radius * 0.6, clear):
			return true
	return false
