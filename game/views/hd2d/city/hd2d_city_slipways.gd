# hd2d-city.md 9.13：造船厂船台的木滑道。原版船是在岸上沙地造的，船台簇（tile_props 的 footprint 摆法，
# 如组 0 图块 140–161）下面是地面，前方几格才是水。这里在每个船台簇下铺一条向水边倾斜的木滑道：
# 北端高出地面 rise 米，沿同一列往南直到第一个水格再伸进一格，尽头低到地面下 sink 米，只在尽头入水；
# 滑道面上沿长向两条导轨（ways）。往南 reach 格内没有水时滑道止于簇南沿。
# 摆法写在 city_props.json tile_props 的 ramp 段，没有 ramp 段的图块道具不铺滑道。
class_name Hd2dCitySlipways
extends RefCounted

## 滑道板厚以下再埋进地面的米数（侧面一直画到这里，倾斜后也不露底）。
const BURY: float = 0.1
## 导轨高（米）。
const RAIL_HEIGHT: float = 0.1

var rise: float = 0.35
var sink: float = 0.35
var margin: float = 0.3
var rail: float = 0.18
## 滑道两端的 z（米，北、南）与水边（第一个水格北沿）的 z；往南没有水时 shore 等于 z1。
var z0: float = 0.0
var z1: float = 0.0
var shore: float = 0.0
var x0: float = 0.0
var x1: float = 0.0


## 船台上的格：船体类图块已整片换成图块道具（盒体高度为 0）；港内水面不算这些格（Hd2dCityHarbor）。
## 滑道木材贴图：本区木材偏色时 spec 的 ramp_region 借别区的木材，滑道仍是原木色（补给港）。
## 材质有贴图时不乘颜色，只能换贴图。
static func timber(geometry: Hd2dCityGeometry, spec: Dictionary) -> Texture2D:
	var region: String = Hd2dSceneDesc.text(spec, "ramp_region", String(geometry.region))
	return Hd2dCityArt.texture(geometry, StringName("hd2d:city:%s:mat:timber" % region))


static func covers(geometry: Hd2dCityGeometry, cell: Vector2i) -> bool:
	return (
		geometry.category(cell) == "hull"
		and not geometry.tile_prop(cell).is_empty()
		and geometry.height(cell) == 0.0
	)


## 船台簇 entry（{key, low, high}）的滑道；摆法没有 ramp 段时返回 null。
static func plan(
	geometry: Hd2dCityGeometry, entry: Dictionary, spec: Dictionary
) -> Hd2dCitySlipways:
	var ramp: Dictionary = Hd2dSceneDesc.section(spec, "ramp")
	if ramp.is_empty():
		return null
	var low: Vector2i = entry["low"]
	var high: Vector2i = entry["high"]
	var result: Hd2dCitySlipways = Hd2dCitySlipways.new()
	result.rise = Hd2dSceneDesc.number(ramp, "rise", result.rise)
	result.sink = Hd2dSceneDesc.number(ramp, "sink", result.sink)
	result.margin = Hd2dSceneDesc.number(ramp, "margin", result.margin)
	result.rail = Hd2dSceneDesc.number(ramp, "rail", result.rail)
	var size: float = geometry.cell_size
	result.x0 = low.x * size - result.margin
	result.x1 = (high.x + 1) * size + result.margin
	result.z0 = low.y * size
	var end: int = high.y + 1
	var column: int = (low.x + high.x) / 2
	var reach: int = int(Hd2dSceneDesc.number(ramp, "reach", 8))
	for y: int in range(high.y + 1, mini(high.y + 1 + reach, geometry.map.height)):
		var cell: Vector2i = Vector2i(column, y)
		if (
			geometry.category(cell) in Hd2dCityHarbor.WATER_CATEGORIES
			and not covers(geometry, cell)
		):
			end = y + 1
			break
	result.z1 = end * size
	result.shore = result.z1 - size
	if end == high.y + 1:
		result.sink = 0.0
		result.shore = result.z1
	return result


## 滑道面在 z 处的高度（米）：北端到水边由 rise 降到地面，水边到尽头再降到 -sink。
func top_at(z: float) -> float:
	if z <= shore:
		return lerpf(rise, 0.0, clampf((z - z0) / maxf(shore - z0, 0.001), 0.0, 1.0))
	return lerpf(0.0, -sink, clampf((z - shore) / maxf(z1 - shore, 0.001), 0.0, 1.0))


## 滑道节点（material 由城市几何给，木材材质）。
func node(material: Material) -> MeshInstance3D:
	var result: MeshInstance3D = MeshInstance3D.new()
	result.name = "Slipway_%d_%d" % [roundi(x0), roundi(z0)]
	result.mesh = mesh()
	result.material_override = material
	return result


## 滑道网格：板（顶面、两侧、北端）加两条导轨。
func mesh() -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_prism(tool, x0, x1, 0.0)
	var inset: float = (x1 - x0) * 0.25
	for left: float in [x0 + inset - rail * 0.5, x1 - inset - rail * 0.5]:
		_prism(tool, left, left + rail, RAIL_HEIGHT)
	tool.generate_normals()
	return tool.commit()


## 一条沿 z 倾斜的长条，分北端到水边、水边到尽头两段：顶面跟滑道面平行、高出 lift 米，
## 侧面与北端一直画到滑道底（埋进地面 BURY）。
func _prism(tool: SurfaceTool, left: float, right: float, lift: float) -> void:
	var bottom: float = -sink - BURY
	var stops: Array[float] = [z0, z1]
	if shore < z1:
		stops.insert(1, shore)
	for index: int in stops.size() - 1:
		var za: float = stops[index]
		var zb: float = stops[index + 1]
		var a: float = top_at(za) + lift
		var b: float = top_at(zb) + lift
		_quad(
			tool,
			Vector3(left, a, za),
			Vector3(right, a, za),
			Vector3(right, b, zb),
			Vector3(left, b, zb)
		)
		_quad(
			tool,
			Vector3(left, bottom, za),
			Vector3(left, a, za),
			Vector3(left, b, zb),
			Vector3(left, bottom, zb)
		)
		_quad(
			tool,
			Vector3(right, a, za),
			Vector3(right, bottom, za),
			Vector3(right, bottom, zb),
			Vector3(right, b, zb)
		)
	var top: float = top_at(z0) + lift
	_quad(
		tool,
		Vector3(left, bottom, z0),
		Vector3(right, bottom, z0),
		Vector3(right, top, z0),
		Vector3(left, top, z0)
	)


## 四边形：p0–p3 从外面看为顺时针（Godot 的正面）。
static func _quad(tool: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	for point: Vector3 in [p0, p1, p2, p0, p2, p3]:
		tool.add_vertex(point)
