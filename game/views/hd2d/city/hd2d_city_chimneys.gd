# hd2d-city.md 第 4 节、docs/art/chimney-models.md：城市烟囱低模（主导 2026-10-20，替代公告板烟囱）。
# 烟囱是建筑几何的一部分：身为长方体，下端插进屋顶盒体，上面按文化区拼帽（压顶板、短墩、瓦帽、帽筒、
# 小圆穹、口沿），都用引擎的基本几何体。贴图走与墙相同的世界坐标平铺材质（hd2d:city:{r}:mat:chimney、
# chimney_cap）；缺材质时用本区墙材质加深，墙材质也缺时用墙类别色加深。与房子一样受光、投影、遮挡半透明。
# 摆放规则写在 city_props.json 的 chimneys 段，只读几何的公有查询，不抽随机。
class_name Hd2dCityChimneys
extends RefCounted

## 缺材质时墙材质（或墙类别色）乘的深色系数。
const FALLBACK_TINT: Color = Color(0.62, 0.58, 0.55)
## 烟道口的颜色（深色薄板）。
const FLUE_COLOR: Color = Color(0.1, 0.09, 0.08)
## 与旧的屋顶散布规则相同的散列错开量，保持烟囱位置不变。
const SALT: int = 100

var geometry: Hd2dCityGeometry
var spec: Dictionary
var _width: float
var _rise: float
var _sink: float
var _flue: float
## 材质名（body、cap、flue）→ 合批（Hd2dMeshBatch）。
var _tools: Dictionary = {}


func _init(source: Hd2dCityGeometry, rules: Dictionary) -> void:
	geometry = source
	spec = rules
	var body: Dictionary = Hd2dSceneDesc.section(spec, "body")
	_width = Hd2dSceneDesc.number(body, "width", 0.6)
	_rise = Hd2dSceneDesc.number(body, "rise", 0.8)
	_sink = Hd2dSceneDesc.number(body, "sink", 0.3)
	_flue = Hd2dSceneDesc.number(body, "flue", 0.36)


## 本区的帽形（city_props.json chimneys.regions）：先按港的样式键（Hd2dCityHouseStyle.style_of），没登记再按文化区；
## 登记为 none 或都没登记的不放烟囱（新大陆早期据点、原住民村落是茅草屋，不出烟囱）。
func cap_style() -> String:
	var regions: Dictionary = Hd2dSceneDesc.section(spec, "regions")
	var style: StringName = Hd2dCityHouseStyle.style_of(
		geometry.prop_rules, geometry.map.map_id, geometry.region
	)
	var key: String = String(style) if regions.has(String(style)) else String(geometry.region)
	var cap: String = Hd2dSceneDesc.text(regions, key, "")
	return "" if cap == "none" else cap


## 放烟囱的格（左上到右下扫描）：规则类别的屋顶格，南邻是同高盒体（不在檐口那一行），不在地图外沿一圈，没有图块道具；
## 按格坐标散列取 1/every，与已放烟囱的切比雪夫距离不小于 spacing。
func cells() -> Array[Vector2i]:
	var placed: Array[Vector2i] = []
	if cap_style().is_empty():
		return placed
	var categories: Array = spec.get("categories", [])
	var every: int = maxi(1, int(Hd2dSceneDesc.number(spec, "every", 1)))
	var spacing: int = int(Hd2dSceneDesc.number(spec, "spacing", 1))
	var map: CityMapDef = geometry.map
	for y: int in range(1, map.height - 1):
		for x: int in range(1, map.width - 1):
			var cell: Vector2i = Vector2i(x, y)
			if not categories.has(geometry.category(cell)) or not _roof_inner(cell):
				continue
			# 有图块道具的格（钟楼十字等）不放烟囱，免得两者叠在一起；教堂、宫殿的屋顶也不放。
			if not geometry.tile_prop(cell).is_empty() or geometry.houses.landmark(cell):
				continue
			var mix: int = Hd2dCityGeometry.cell_hash(cell + Vector2i(101 * SALT, 37 * SALT))
			if posmod(mix, every) != 0 or _crowded(placed, cell, spacing):
				continue
			placed.append(cell)
	return placed


## 搭出全部烟囱：按材质（body、cap、flue）各合成一个网格；没有烟囱时返回空节点。
func build() -> Node3D:
	var holder: Node3D = Node3D.new()
	holder.name = "Chimneys"
	var found: Array[Vector2i] = cells()
	if found.is_empty():
		return holder
	var used: Dictionary = {}
	for cell: Vector2i in found:
		# 分户建筑（第 9 节）的坡屋顶上，烟囱吸附到所在户的屋脊、贴近一端山墙（9.13.4），同一处只立一根；
		# 有分户的城里不归户的格不放（剩下的是矮台沿）；没分户的城照旧立在格心的盒顶上。
		var center: Vector3 = geometry.houses.chimney_spot(cell)
		if is_nan(center.x) and not geometry.houses.houses.is_empty():
			continue
		if is_nan(center.x):
			center = Hd2dPicker.square_center(cell, geometry.cell_size, geometry.height(cell))
		elif used.has(center) or Hd2dCityHouseModels.covers_point(geometry.houses, center):
			continue
		used[center] = true
		_add_chimney(center)
	var materials: Dictionary = _materials()
	var ghosts: Dictionary = {}
	for part: String in ["body", "cap", "flue"]:
		if not _tools.has(part):
			continue
		var batch: Hd2dMeshBatch = _tools[part]
		var node: MeshInstance3D = MeshInstance3D.new()
		node.name = "Chimneys_%s" % part
		node.mesh = batch.commit()
		node.material_override = materials[part]
		holder.add_child(node)
		# RC-284：挡人时与房子一起透明混合（不再一团网点浮在半空）。
		var opaque: ShaderMaterial = materials[part]
		var ghost: ShaderMaterial = Hd2dCityGhost.attach(node, opaque, ghosts)
		if ghost != null:
			geometry.fade_materials.append(ghost)
	return holder


## 一座烟囱：底面中心 top 是屋顶面格心。尺寸见 docs/art/chimney-models.md。
func _add_chimney(top: Vector3) -> void:
	var w: float = _width
	_box("body", top, Vector3(w, _rise + _sink, w), -_sink)
	var y: float = _rise
	match cap_style():
		"hip":
			_box("cap", top, Vector3(0.76, 0.06, 0.76), y)
			_box("flue", top, Vector3(_flue, 0.005, _flue), y + 0.06)
			_piers(top, y + 0.06)
			var pyramid: CylinderMesh = _cone(0.84 / sqrt(2.0), 0.0, 0.24, 4)
			_put("cap", pyramid, top, y + 0.22, Basis(Vector3.UP, PI / 4.0))
		"gable":
			_box("flue", top, Vector3(_flue, 0.005, _flue), y)
			_piers(top, y)
			var ridge: PrismMesh = PrismMesh.new()
			ridge.size = Vector3(0.84, 0.26, 0.9)
			_put("cap", ridge, top, y + 0.16, Basis(Vector3.UP, PI / 2.0))
		"pots":
			_box("body", top, Vector3(0.68, 0.06, 0.68), y)
			_box("body", top, Vector3(0.74, 0.06, 0.74), y + 0.06)
			_box("flue", top, Vector3(_flue, 0.005, _flue), y + 0.12)
			for side: float in [-0.14, 0.14]:
				_put("cap", _cone(0.09, 0.09, 0.3, 8), top + Vector3(side, 0, 0), y + 0.12)
		"dome":
			_box("cap", top, Vector3(0.66, 0.06, 0.66), y)
			var dome: SphereMesh = SphereMesh.new()
			dome.radius = 0.28
			dome.height = 0.28  # 半球时 height 是半球本身的高
			dome.is_hemisphere = true
			dome.radial_segments = 12
			dome.rings = 4
			_put("cap", dome, top, y + 0.06)
			_box("cap", top, Vector3(0.02, 0.1, 0.02), y + 0.34)
		"lip":
			_box("cap", top, Vector3(0.62, 0.08, 0.62), y)
			_box("flue", top, Vector3(_flue, 0.005, _flue), y + 0.08)
		_:
			_box("flue", top, Vector3(_flue, 0.005, _flue), y)


## 东西两侧各一根短墩（身材质），中间留出烟口。
func _piers(top: Vector3, bottom: float) -> void:
	for side: float in [-0.24, 0.24]:
		_box("body", top + Vector3(side, 0, 0), Vector3(0.12, 0.16, 0.6), bottom)


func _box(part: String, top: Vector3, size: Vector3, bottom: float) -> void:
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	_put(part, box, top, bottom)


func _cone(upper: float, lower: float, tall: float, sides: int) -> CylinderMesh:
	var cone: CylinderMesh = CylinderMesh.new()
	cone.top_radius = upper
	cone.bottom_radius = lower
	cone.height = tall
	cone.radial_segments = sides
	cone.rings = 1
	return cone


## 把基本几何体放到 top 正上方：转向后的包围盒底面在 top.y + bottom、水平中心在 top。
func _put(
	part: String, mesh: PrimitiveMesh, top: Vector3, bottom: float, basis: Basis = Basis()
) -> void:
	# 按实际顶点取包围盒：半球（is_hemisphere）的 get_aabb() 仍是整球。
	var box: AABB = Hd2dMeshBatch.bounds_of(mesh)
	var center: Vector3 = box.get_center()
	var target: Vector3 = Vector3(top.x, top.y + bottom + box.size.y * 0.5, top.z)
	var place: Transform3D = Transform3D(basis, target - basis * center)
	if not _tools.has(part):
		_tools[part] = Hd2dMeshBatch.new()
	var batch: Hd2dMeshBatch = _tools[part]
	batch.append(mesh, place)


## 三种材质：身、帽用本区平铺材质（缺图时本区墙材质加深），烟道口用深色；都随主角半透明。
func _materials() -> Dictionary:
	var wall_row: Dictionary = Hd2dSceneDesc.section(geometry.category_rows, "wall")
	var wall: String = Hd2dSceneDesc.text(wall_row, "material", "")
	var fallback: Texture2D = geometry.art_texture("mat", wall)
	var found: Dictionary = {}
	for part: String in ["body", "cap"]:
		var key: String = "chimney" if part == "body" else "chimney_cap"
		var texture: Texture2D = geometry.art_texture("mat", key)
		var tint: Color = Color.WHITE
		if texture == null:
			texture = fallback
			tint = FALLBACK_TINT
		if texture == null:
			tint = geometry.colors.get("wall", Hd2dCityGeometry.FALLBACK_BOX) * FALLBACK_TINT
		found[part] = _material(tint, texture)
	found["flue"] = _material(FLUE_COLOR, null)
	return found


func _material(tint: Color, texture: Texture2D) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = Hd2dCityGeometry.FADE_SHADER
	material.set_shader_parameter(&"albedo", tint)
	material.set_shader_parameter(&"use_texture", texture != null)
	if texture != null:
		material.set_shader_parameter(&"albedo_texture", texture)
		material.set_shader_parameter(
			&"tile_meters", Hd2dCityGeometry.TILE_METERS * geometry.cell_size
		)
	# 烟囱细高，挡住主角时圆心处全部淡掉（9.13.13）。
	material.set_shader_parameter(&"fade_max", 1.0)
	geometry.fade_materials.append(material)
	return material


## 屋顶内部的格：本格与南邻都是同高的盒体（不在檐口那一行；烟囱不超过一格宽，东西不越过山墙）。
func _roof_inner(cell: Vector2i) -> bool:
	var south: Vector2i = cell + Vector2i(0, 1)
	return (
		geometry.is_solid(cell)
		and geometry.is_solid(south)
		and is_equal_approx(geometry.height(south), geometry.height(cell))
	)


static func _crowded(placed: Array[Vector2i], cell: Vector2i, spacing: int) -> bool:
	for other: Vector2i in placed:
		if absi(other.x - cell.x) < spacing and absi(other.y - cell.y) < spacing:
			return true
	return false
