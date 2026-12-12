# hd2d-city.md 第 4 节、docs/art/grave-cross-models.md：图块道具低模（用户 2026-10-20 定“十字也改 3D”，替代公告板）。
# 墓地十字、钟楼十字按 city_props.json 的 tile_models 用引擎的基本几何体拼（长方体、球），立在 tile_props 摆法
# 给出的位置：ground 立在格心地面上，box_top 立在该格盒体顶上。材质与墙一样按世界坐标平铺；与房子一样受光、
# 投影、遮挡半透明。只读几何的公有查询，不抽随机。
class_name Hd2dCityTileModels
extends RefCounted

## 本区没有登记部件表或材质时回退的区。
const FALLBACK_REGION: String = "south_europe"
## 缺材质时部件 color 乘的系数（1 为原色）。
const FALLBACK_TINT: Color = Color.WHITE

## 所属几何。几何把本对象缓存在 tile_models 里，这里只存弱引用，否则两者互相持有，
## 引用计数降不到零，每建一次城市几何就漏一整套材质与贴图（GUT 退出时报 RID 泄漏）。
var geometry: Hd2dCityGeometry:
	get:
		var source: Hd2dCityGeometry = _geometry.get_ref()
		return source
var spec: Dictionary
## build 后：立了低模的格 → 道具键。
var placed: Dictionary = {}
## 材质 id → 合批（Hd2dMeshBatch）。
var _tools: Dictionary = {}
## 材质 id → 缺图时的颜色。
var _colors: Dictionary = {}
var _geometry: WeakRef


func _init(source: Hd2dCityGeometry, rules: Dictionary) -> void:
	_geometry = weakref(source)
	spec = rules


## key 的本区部件表：先取本区，值是字符串时表示沿用那个区的表；本区没登记时回退南欧；仍没有时为空。
func parts(key: String) -> Array:
	var regions: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.section(spec, key), "regions")
	var found: Variant = regions.get(String(geometry.region), regions.get(FALLBACK_REGION, []))
	if found is String:
		found = regions.get(found, [])
	if found is Array:
		return found
	return []


## key 有低模：摆法是 ground 或 box_top，且本区（或回退区）登记了部件。
func has_model(key: String) -> bool:
	if key.is_empty():
		return false
	var mount: String = Hd2dSceneDesc.text(geometry.tile_prop_spec(key), "mount", "")
	return (mount == "ground" or mount == "box_top") and not parts(key).is_empty()


## 搭出全部低模：按材质各合成一个网格（TileModels_<材质名>）；没有低模时返回空节点。
func build() -> Node3D:
	var holder: Node3D = Node3D.new()
	holder.name = "TileModels"
	var map: CityMapDef = geometry.map
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			var key: String = geometry.tile_prop(cell)
			if not has_model(key):
				continue
			var mount: String = Hd2dSceneDesc.text(geometry.tile_prop_spec(key), "mount", "")
			var lift: float = geometry.height(cell) if mount == "box_top" else 0.0
			var top: Vector3 = Hd2dPicker.square_center(cell, geometry.cell_size, lift)
			# 归分户建筑的格（hd2d-city.md 9.12.1）：教堂钟楼的铁十字移到钟楼尖顶，其余不立。
			if geometry.houses.covers(cell):
				top = geometry.houses.prop_anchor(cell)
				if is_nan(top.y):
					continue
			placed[cell] = key
			for part: Variant in parts(key):
				if part is Dictionary:
					var entry: Dictionary = part
					_add_part(entry, top)
	for id: String in _tools:
		var batch: Hd2dMeshBatch = _tools[id]
		var node: MeshInstance3D = MeshInstance3D.new()
		node.name = "TileModels_%s" % id.get_slice(":", id.get_slice_count(":") - 1)
		node.mesh = batch.commit()
		node.material_override = _material(id)
		holder.add_child(node)
	return holder


## 一个部件：shape 为 box（w 东西宽、d 南北深、h 高）或 sphere（直径 w）；bottom 是下沿离地（或离盒顶）高度，
## x、z 是相对格心的水平偏移（+z 朝南、朝镜头）。
func _add_part(part: Dictionary, top: Vector3) -> void:
	var w: float = Hd2dSceneDesc.number(part, "w", 0.1)
	var mesh: PrimitiveMesh
	if Hd2dSceneDesc.text(part, "shape", "box") == "sphere":
		var ball: SphereMesh = SphereMesh.new()
		ball.radius = w * 0.5
		ball.height = w
		ball.radial_segments = 8
		ball.rings = 4
		mesh = ball
	else:
		var box: BoxMesh = BoxMesh.new()
		box.size = Vector3(
			w, Hd2dSceneDesc.number(part, "h", 0.1), Hd2dSceneDesc.number(part, "d", 0.1)
		)
		mesh = box
	var id: String = _material_id(Hd2dSceneDesc.text(part, "material", ""))
	if not _colors.has(id):
		_colors[id] = Hd2dSceneDesc.color(part, "color", Color("8a8178"))
	var box_of: AABB = Hd2dMeshBatch.bounds_of(mesh)
	var bottom: float = Hd2dSceneDesc.number(part, "bottom", 0.0)
	var target: Vector3 = (
		top
		+ Vector3(
			Hd2dSceneDesc.number(part, "x", 0.0),
			bottom + box_of.size.y * 0.5,
			Hd2dSceneDesc.number(part, "z", 0.0)
		)
	)
	if not _tools.has(id):
		_tools[id] = Hd2dMeshBatch.new()
	var batch: Hd2dMeshBatch = _tools[id]
	batch.append(mesh, Transform3D(Basis(), target - box_of.get_center()))


## 材质名 → 美术 id：带冒号的是完整 id（如 hd2d:city:mat:sign_iron），否则是本区平铺材质 hd2d:city:{r}:mat:{名}。
func _material_id(name: String) -> String:
	if name.contains(":"):
		return name
	return "hd2d:city:%s:mat:%s" % [geometry.region, name]


## 平铺材质：先取 id；本区材质缺图时回退南欧同名材质；都缺时用部件 color。
func _material(id: String) -> ShaderMaterial:
	var texture: Texture2D = _texture(id)
	var prefix: String = "hd2d:city:%s:" % geometry.region
	if texture == null and id.begins_with(prefix):
		texture = _texture(id.replace(prefix, "hd2d:city:%s:" % FALLBACK_REGION))
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = Hd2dCityGeometry.FADE_SHADER
	var tint: Color = Color.WHITE if texture != null else _colors[id] * FALLBACK_TINT
	material.set_shader_parameter(&"albedo", tint)
	material.set_shader_parameter(&"use_texture", texture != null)
	if texture != null:
		material.set_shader_parameter(&"albedo_texture", texture)
		material.set_shader_parameter(
			&"tile_meters", Hd2dCityGeometry.TILE_METERS * geometry.cell_size
		)
	geometry.fade_materials.append(material)
	return material


func _texture(id: String) -> Texture2D:
	return Hd2dCityArt.texture(geometry, StringName(id))
