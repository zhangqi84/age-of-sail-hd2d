# 公告板树的打散与立体感（补给港中日，主导转用户 2026-11-13：“树木都很像纸片，而且还有些树都重叠在一起了”）。
# 配置在 city_props.json 的 flora.spread：maps 列出生效的地图（默认只有补给港 100，普通港不受影响），
#   gap：两棵树干的最小距离，按两棵树冠半径平均值的倍数（默认 1.5）；树冠半径取贴图不透明部分宽度的一半；
#     放不下时按 shrink 列出的比例依次缩小再试（默认 [0.8]），都放不下才不栽；
#   screen_x：从镜头看两棵树横向距离小于两树冠半径之和的这个比例（默认 0.85）时，画面上的竖向范围
#     （树干到树梢按 PITCH 投影）也不许重叠，北边的高树不再竖着叠在南边那棵上；
#   每片小植被簇（不超过 flora.large_cluster_cells 格）按格散列顺序在全部植被格里挑放得下的位置（spots），
#     不只认 3 格网点，草地不会因为间距一下变空；
#   house_clear：树冠离任何户占地（米）至少这么多个树冠半径（默认 0.6），不压房子屋顶；
#   yard_clear：树冠半径内有院子格（摆道具的地方）时不栽（默认真）；
#   round：树冠球面法线的强度（0–1，着色器 canopy_round，整片同一法线时整棵树一样亮，像纸片）；
#   contact：根部接地影的不透明度（0 不画），contact_size：接地影直径占贴图宽的比例。
class_name Hd2dCityFloraSpread
extends RefCounted

## 城市镜头俯角（hd2d.md：44° 固定）。
const PITCH: float = deg_to_rad(44.0)
## 画面竖向至少留的空隙（米，负数即要求间隔）。
const SCREEN_SLACK: float = -0.3

## 贴图实例号 → 不透明部分宽、高（像素）。
static var _widths: Dictionary = {}
## 保护 _widths：后台搭城线程与主线程同步搭建可能同时量同一批贴图（同 RC-459）；取图量宽在锁外做。
static var _lock: Mutex = Mutex.new()

var active: bool = false
var gap: float = 1.5
var shrink: Array[float] = [0.8]
var screen_x: float = 0.85
var house_clear: float = 0.6
var yard_clear: bool = true
var canopy_round: float = 0.0
var contact: float = 0.0
var contact_size: float = 0.5

var _geometry: Hd2dCityGeometry
## 已栽的树：[x, z, 树冠半径, 高]（米）。
var _taken: Array[Vector4] = []
var _large: int = 1 << 30
var _shadow: StandardMaterial3D = null
var _contacts: Array[Transform3D] = []


func _init(geometry: Hd2dCityGeometry) -> void:
	_geometry = geometry
	var spec: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(geometry.prop_rules, "flora"), "spread"
	)
	var maps: Array = spec.get("maps", [])
	active = geometry.map != null and maps.has(str(geometry.map.map_id))
	if not active:
		return
	gap = Hd2dSceneDesc.number(spec, "gap", gap)
	screen_x = Hd2dSceneDesc.number(spec, "screen_x", screen_x)
	_large = int(
		Hd2dSceneDesc.number(
			Hd2dSceneDesc.section(geometry.prop_rules, "flora"), "large_cluster_cells", _large
		)
	)
	var listed: Variant = spec.get("shrink", null)
	if listed is Array:
		shrink.clear()
		for value: Variant in listed:
			if value is float or value is int:
				var step: float = value
				shrink.append(step)
	house_clear = Hd2dSceneDesc.number(spec, "house_clear", house_clear)
	yard_clear = Hd2dSceneDesc.flag(spec, "yard_clear", yard_clear)
	canopy_round = clampf(Hd2dSceneDesc.number(spec, "round", 0.0), 0.0, 1.0)
	contact = clampf(Hd2dSceneDesc.number(spec, "contact", 0.0), 0.0, 1.0)
	contact_size = Hd2dSceneDesc.number(spec, "contact_size", contact_size)


## 树冠半径（米）：贴图不透明部分（Alpha 过半）宽度的一半；取不到图像时按整张贴图。
static func radius(texture: Texture2D) -> float:
	return _opaque(texture).x / Hd2dCityGeometry.PIXELS_PER_METER * 0.5


## 树高（米）：贴图不透明部分的高。
static func height(texture: Texture2D) -> float:
	return _opaque(texture).y / Hd2dCityGeometry.PIXELS_PER_METER


static func _opaque(texture: Texture2D) -> Vector2:
	var key: int = texture.get_instance_id()
	_lock.lock()
	var hit: bool = _widths.has(key)
	var cached: Vector2 = _widths[key] if hit else Vector2.ZERO
	_lock.unlock()
	if hit:
		return cached
	var size: Vector2 = texture.get_size()
	var image: Image = WorkerSyncGuard.pixels(texture, "flora.opaque")
	if image == null and WorkerSyncGuard.off_main():
		return size  # RC-409 兜底：线程里拿不到像素先按整图宽高，不记缓存，主线程下次照常量。
	if image != null:
		if image.is_compressed():
			image = image.duplicate() as Image
			image.decompress()
		var used: Rect2i = image.get_used_rect()
		if used.size.x > 0:
			size = Vector2(used.size)
	_lock.lock()
	if not _widths.has(key):
		_widths[key] = size
	var found: Vector2 = _widths[key]
	_lock.unlock()
	return found


## 一片植被簇里试栽的格：生效且是小簇时为全部格（按格散列排序），否则照旧用网点 grid。
func spots(cluster: Array[Vector2i], grid: Array[Vector2i]) -> Array[Vector2i]:
	if not active or cluster.size() > _large:
		return grid
	var order: Array[Vector2i] = cluster.duplicate()
	order.sort_custom(
		func(a: Vector2i, b: Vector2i) -> bool:
			return Hd2dCityGeometry.cell_hash(a) < Hd2dCityGeometry.cell_hash(b)
	)
	return order


## 在 at 栽这张贴图的树的缩放：原大放得下（不压别的树、房子、院子）为 1，否则按 shrink 依次缩小再试，
## 都放不下为 0（不栽）；放得下时记进已栽表。没生效时总是 1。
func fit(at: Vector3, texture: Texture2D) -> float:
	if not active or texture == null:
		return 1.0
	var steps: Array[float] = [1.0]
	steps.append_array(shrink)
	for scale: float in steps:
		var tree: Vector4 = Vector4(at.x, at.z, radius(texture) * scale, height(texture) * scale)
		if _free(tree):
			_taken.append(tree)
			return scale
	return 0.0


func _free(tree: Vector4) -> bool:
	var flat: Vector2 = Vector2(tree.x, tree.y)
	var reach: float = tree.z
	for other: Vector4 in _taken:
		var apart: float = flat.distance_to(Vector2(other.x, other.y))
		if apart < gap * (reach + other.z) * 0.5:
			return false
		if absf(tree.x - other.x) < (reach + other.z) * screen_x and _stacked(tree, other):
			return false
	var clear: float = reach * house_clear
	for house: Hd2dCityHouses.House in _geometry.houses.houses:
		var near: Vector2 = Vector2(
			clampf(flat.x, house.wx0, house.wx1), clampf(flat.y, house.wz0, house.wz1)
		)
		if flat.distance_to(near) < clear:
			return false
	return not (yard_clear and _near_yard(flat, reach))


## 两棵树在画面上的竖向范围（树干到树梢，按俯角投影）是否重叠。
static func _stacked(a: Vector4, b: Vector4) -> bool:
	var low_a: float = -a.y * sin(PITCH)
	var low_b: float = -b.y * sin(PITCH)
	var high_a: float = low_a + a.w * cos(PITCH)
	var high_b: float = low_b + b.w * cos(PITCH)
	return low_a < high_b - SCREEN_SLACK and low_b < high_a - SCREEN_SLACK


func _near_yard(flat: Vector2, reach: float) -> bool:
	var size: float = _geometry.cell_size
	var span: int = ceili(reach / size)
	var center: Vector2i = Vector2i(floori(flat.x / size), floori(flat.y / size))
	for dy: int in range(-span, span + 1):
		for dx: int in range(-span, span + 1):
			var cell: Vector2i = center + Vector2i(dx, dy)
			if not _geometry.houses.yards.has(cell):
				continue
			var middle: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * size
			if flat.distance_to(middle) < reach:
				return true
	return false


## 树的公告板材质加树冠球面法线（canopy_round）。
## 阴影通道里不转向（billboard_fixed_shadow），树冠上不再压出斜向硬阴影线。
func shade(material: ShaderMaterial) -> void:
	if not active:
		return
	material.set_shader_parameter(&"billboard_fixed_shadow", true)
	if canopy_round > 0.0:
		material.set_shader_parameter(&"canopy_round", canopy_round)


## 根部接地影：贴地的一块径向渐变暗斑（不投影、不受光），记下位置，最后由 contacts 合成一批；没配 contact 时不记。
func add_contact(at: Vector3, texture: Texture2D, scale: float) -> void:
	if not active or contact <= 0.0 or texture == null:
		return
	var width: float = radius(texture) * 2.0 * contact_size * scale
	var basis: Basis = Basis.from_scale(Vector3(width, 1.0, width * 0.7))
	_contacts.append(Transform3D(basis, at + Vector3(0.0, 0.02, 0.0)))


## 全部接地影合成一个 MultiMesh（单位大小的平面按实例缩放）；没有时为 null。
func contacts() -> MultiMeshInstance3D:
	if _contacts.is_empty():
		return null
	var multi: MultiMesh = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2.ONE
	multi.mesh = plane
	multi.instance_count = _contacts.size()
	for index: int in _contacts.size():
		multi.set_instance_transform(index, _contacts[index])
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = "FloraContacts"
	node.multimesh = multi
	node.material_override = _shadow_material()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func _shadow_material() -> StandardMaterial3D:
	if _shadow != null:
		return _shadow
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, Color(0.0, 0.0, 0.0, contact))
	gradient.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 64
	texture.height = 64
	_shadow = StandardMaterial3D.new()
	_shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow.albedo_texture = texture
	_shadow.albedo_color = Color.WHITE
	_shadow.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return _shadow
