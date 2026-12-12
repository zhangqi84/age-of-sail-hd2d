# hd2d-city.md 第 9 节：分户建筑的网格（Hd2dCityHouses 规划好每户，这里生成部件）。第二轮按 9.11 节改（2026-10-26）：
# - 墙面齐占地边线，不做凸出的石台；墙脚一道齐墙面的深色墙脚带，檐下压暗，两层以上户每层一道深色木梁线（顶点色）。
# - 正面：门位凹口在门楣下限（Q5，2.6 米）以上补门楣墙；原版画的门开 0.3 米深的门洞，门槛在墙厚里。
# - 窗：洞深 0.3 米，浅色灰泥窗框与窗台；底层窗小、加铁栅；楼上窗约三分之一的木板窗扇上悬外推（Q7，挑出不超过 0.5 米、
#   下沿不低于 2.2 米），其余关着。关着的窗洞底轮换贴 window_plank、window_lattice，外推窗扇用材质 shutter_plank，缺图时用纯色木板。
# - 屋顶见 Hd2dCityHouseRoof，网格写进这里的同一组缓冲。
# 同一分块同一材质合成一个网格，材质全部登记到遮挡半透明。B2 合并材质（2026-10-26）：纯色部件并成一种顶点色材质 flat，
# 脊瓦与檐口立边并进屋面材质，每个分块的材质种数从约 11 降到约 7。
class_name Hd2dCityHouseMesh
extends RefCounted

## 墙面亮度：墙脚带内 FOOT_SHADE；带上沿起 SHADE_GROUND，往上 SHADE_RISE 米恢复到 1；檐口以下 EAVE_BAND 米内渐暗到 EAVE_SHADE。
const FOOT_SHADE: float = 0.62
const SHADE_GROUND: float = 0.86
const SHADE_RISE: float = 1.4
const EAVE_BAND: float = 0.5
const EAVE_SHADE: float = 0.66
## 两层以上户的楼层木梁线（顶点色乘到墙材质上）与梁高。
const BEAM_COLOR: Color = Color(0.4, 0.32, 0.26)
const BEAM_HEIGHT: float = 0.15
## 屋面遮挡淡出时圆心处丢弃的像素比例（墙为 0.5）。
const ROOF_FADE: float = 0.75
## 东西两侧墙（含山墙）的暖色补偿（9.13.6）：白天天光偏蓝（light_presets day 的 ambient #b6cada），背光的侧墙
## 只受天光，比正面暖白偏蓝灰太多；侧墙顶点色压一点蓝绿，读起来和正面同一种灰泥。
const SIDE_WARM: Color = Color(1.0, 0.93, 0.84)
## 洞壁的亮度。
const REVEAL_SHADE: float = 0.7
const DARK_COLOR: Color = Color("231d19")
const SHUTTER_COLOR: Color = Color("6e5d4b")
const IRON_COLOR: Color = Color("2e2620")
## 贴花离面的距离（米）。
const GAP: float = 0.02
## 外推窗扇的材质键（hd2d:city:{区}:mat:shutter_plank）。
const SHUTTER_MATERIAL: String = "shutter_plank"
## 设施门（有挂牌的门）的贴花键：整张石砌拱门加木门扇（9.12.3）。
const GATE: String = "door_gate"
## 底层店面雨棚的贴花键。
const SHOP_DECAL: String = "awning"
const EPSILON: float = 0.001


## 网格缓冲：一种材质、一个分块的三角形（不建索引）。
class Buffer:
	extends RefCounted
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var uvs: PackedVector2Array = PackedVector2Array()

	func add(point: Vector3, normal: Vector3, color: Color, uv: Vector2) -> void:
		vertices.append(point)
		normals.append(normal)
		colors.append(color)
		uvs.append(uv)

	func commit() -> ArrayMesh:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		var mesh: ArrayMesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


## 有店面的户 → 店面中心（世界 x，米），窗位规划时定下，点缀按它贴雨棚。
var shops: Dictionary = {}
## 高脚屋整屋抬高的米数（Hd2dCityHouseNative）。
var lift: float = 0.0
## 画侧墙窗时把正面画法的坐标转到侧墙上（Hd2dCitySideWindows.frame），平时为单位变换。
var xform: Transform3D = Transform3D.IDENTITY
var _owner: Hd2dCityHouses
## “分块|材质名” → Buffer。
var _buffers: Dictionary = {}
var _chunk: String = ""
var _cell: float
var _thick: float
var _rules: Dictionary
var _rise: float
var _roofs: Hd2dCityHouseRoof
## 墙脚泥基（分户规则 plinth，9.38）：墙脚带改贴这张墙材质、不再压暗；本区没有这张图时为空。
var _plinth: String = ""
var _extras: Hd2dCityHouseExtras


func _init(owner: Hd2dCityHouses) -> void:
	_owner = owner
	_cell = owner.cell_meters
	_thick = owner.thick
	_rules = owner.window_rules
	_rise = Hd2dSceneDesc.number(owner.spec, "storey_rise", 3.0)
	var plinth: String = Hd2dSceneDesc.text(owner.spec, "plinth", "")
	if owner.geometry.art_texture("mat", plinth) != null:
		_plinth = "wall:%s" % plinth


## 每个分块每种材质一个 MeshInstance3D（meta chunk 为分块键）。
## 屋顶与点缀的生成器反过来引用本对象，只在 build 期间持有，结束时清空，免得成环、每次搭城整组泄漏。
func build() -> Array[MeshInstance3D]:
	_buffers.clear()
	shops.clear()
	_roofs = Hd2dCityHouseRoof.new(self, _owner)
	_extras = Hd2dCityHouseExtras.new(self, _owner)
	lift = Hd2dCityHouseNative.lift(_owner)
	var models: Hd2dCityHouseModels = Hd2dCityHouseModels.new(_owner)
	for house: Hd2dCityHouses.House in _owner.houses.filter(Hd2dCityHouseModels.lacks):
		_chunk = (
			"%d_%d"
			% [house.x0 / Hd2dCityGeometry.CHUNK_CELLS, house.z0 / Hd2dCityGeometry.CHUNK_CELLS]
		)
		_walls(house)
		_roofs.build(house)
	Hd2dCityLeftoverPiers.draw(self, _owner)
	_roofs = null
	_extras = null
	var nodes: Array[MeshInstance3D] = []
	var names: Array = _buffers.keys()
	names.sort()
	var materials: Dictionary = {}
	var ghosts: Dictionary = {}
	for name: String in names:
		var parts: PackedStringArray = name.split("|")
		if not materials.has(parts[1]):
			materials[parts[1]] = _material(parts[1])
		var buffer: Buffer = _buffers[name]
		var node: MeshInstance3D = MeshInstance3D.new()
		node.name = "Houses_%s" % parts[1].replace(":", "_")
		node.mesh = buffer.commit()
		node.material_override = materials[parts[1]]
		if parts[1].begins_with("decal:"):
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.set_meta(&"chunk", parts[0])
		# RC-284：挡人时整栋透明混合（Hd2dCityGhost）；幽灵材质也随主角位置收淡出盒、随夜里亮窗。
		var opaque: ShaderMaterial = materials[parts[1]]
		var ghost: ShaderMaterial = Hd2dCityGhost.attach(node, opaque, ghosts)
		if ghost != null:
			_owner.geometry.fade_materials.append(ghost)
			if parts[1] == "glow":
				_owner.glow_materials.append(ghost)
		nodes.append(node)
	_buffers.clear()
	nodes.append_array(models.build(lift))
	return nodes


## 材质名：wall:<键>、roof:<键>（UV 以米计平铺：坡面顺坡，脊瓦、檐口立边沿边）、flat（纯色部件：窗框窗台、
## 洞底暗色、铁栅、缺图时的木板窗，颜色全在顶点色里，B2 合并材质以压低绘制调用）、shutter（shutter_plank，
## 按网格 UV 取图）、decal:<键>（按网格 UV 取图，可平铺）、relief:<键>（同 decal 取图，乘顶点色、投影：
## 设施门门扇与拱石低模）、glow（夜里亮烛光的开窗洞底：与 flat 一样是暗色顶点色，
## 自发光由 Hd2dCityHouses.set_glow 按光照预设开关）。
func _material(name: String) -> ShaderMaterial:
	var kind: String = name.get_slice(":", 0)
	var key: String = name.get_slice(":", 1)
	var texture: Texture2D = null
	var color: Color = Color.WHITE
	match kind:
		"wall", "roof":
			texture = _owner.geometry.art_texture("mat", key)
			if texture == null:
				color = _owner.geometry.colors.get(kind, Hd2dCityGeometry.FALLBACK_BOX)
		"shutter":
			texture = _owner.geometry.art_texture("mat", SHUTTER_MATERIAL)
		"decal", "relief":
			texture = _owner.geometry.art_texture("decal", key)
	var decal: bool = kind in ["decal", "shutter", "relief"]
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = Hd2dCityGeometry.FADE_SHADER
	material.set_shader_parameter(&"albedo", color)
	# 墙与屋面都按网格 UV 平铺（每面墙、每个面各自起算，墙角与户界处断开，主导转用户 2026-10-27）。
	material.set_shader_parameter(&"use_texture", false)
	material.set_shader_parameter(&"use_uv_tiling", texture != null and not decal)
	material.set_shader_parameter(&"use_mesh_uv", decal)
	material.set_shader_parameter(&"use_vertex_color", kind != "decal")
	if texture != null:
		material.set_shader_parameter(&"albedo_texture", texture)
		material.set_shader_parameter(
			&"tile_meters", Hd2dCityGeometry.TILE_METERS * _owner.geometry.cell_size
		)
	if kind == "wall" and texture != null:
		Hd2dCityGrazing.apply(material, texture)
	if kind in ["wall", "roof"] and texture != null:
		Hd2dCityGrazing.apply_mipmaps(material, texture)
	if key == GATE or key.begins_with("ashlar"):
		# 门楼、拱门凸出墙面，主角站门前时不当挡人的墙淡出（主导 10-27）；拱石身后是户内，不参加屏幕圆淡出（RC-051 复看）
		material.set_shader_parameter(&"depth_margin", Hd2dCityGatePorch.FADE_DEPTH_MARGIN)
		material.set_shader_parameter(&"circle_fade", key != GATE)
	if kind == "roof":
		# 前排屋顶挡住主角时淡得比墙多一些（9.13.13），墙仍是一半；掀顶时连檐口以下的出檐一起隐去。
		material.set_shader_parameter(&"fade_max", ROOF_FADE)
		material.set_shader_parameter(&"roof_part", true)
	_owner.geometry.fade_materials.append(material)
	if kind == "glow":
		_owner.glow_materials.append(material)
	return material


func _buffer(material: String) -> Buffer:
	var name: String = "%s|%s" % [_chunk, material]
	if not _buffers.has(name):
		_buffers[name] = Buffer.new()
	return _buffers[name]


## 一个面（3 或 4 个角，按周边顺序给）。Godot 以从法线一侧看顺时针为正面，叉积与法线同向时调换次序。
func quad(
	material: String,
	corners: PackedVector3Array,
	normal: Vector3,
	shades: PackedColorArray,
	coords: PackedVector2Array = PackedVector2Array()
) -> void:
	if xform != Transform3D.IDENTITY:
		corners = xform * corners
		normal = xform.basis * normal
	if coords.is_empty() and material.begins_with("wall:"):
		coords = Hd2dCityHouseStyle.face_coords(corners, normal, Vector3.ZERO)
	var order: Array[int] = [0, 1, 2]
	if corners.size() == 4:
		order = [0, 1, 2, 0, 2, 3]
	var facing: Vector3 = (corners[1] - corners[0]).cross(corners[2] - corners[0])
	if corners.size() == 4:
		facing += (corners[2] - corners[0]).cross(corners[3] - corners[0])
	if facing.length_squared() < EPSILON * EPSILON:
		return
	if facing.dot(normal) > 0.0:
		order.reverse()
	var buffer: Buffer = _buffer(material)
	for index: int in order:
		buffer.add(
			corners[index] + Vector3.UP * lift,
			normal,
			shades[mini(index, shades.size() - 1)],
			coords[index] if index < coords.size() else Vector2.ZERO
		)


## 平行六面体：从角 origin 沿三条棱 a、b、c 张开，六个面的法线朝外。每个面的 UV 为整张 0–1（贴图上方对着
## 第一个角）；meters 为真时按棱长以米计（屋面材质平铺用，脊瓦）。
func solid(
	material: String,
	origin: Vector3,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	shade: Color,
	meters: bool = false
) -> void:
	var shades: PackedColorArray = [shade]
	var center: Vector3 = origin + (a + b + c) * 0.5
	for pair: Array in [[a, b, c], [b, c, a], [c, a, b]]:
		var first: Vector3 = pair[0]
		var second: Vector3 = pair[1]
		var third: Vector3 = pair[2]
		for base: Vector3 in [origin, origin + third]:
			var corners: PackedVector3Array = [
				base, base + first, base + first + second, base + second
			]
			var span: Vector2 = Vector2(first.length(), second.length()) if meters else Vector2.ONE
			var coords: PackedVector2Array = [
				Vector2.ZERO, Vector2(span.x, 0), span, Vector2(0, span.y)
			]
			var middle: Vector3 = base + (first + second) * 0.5
			var normal: Vector3 = first.cross(second).normalized()
			if normal.dot(middle - center) < 0.0:
				normal = -normal
			if material.begins_with("wall:"):
				coords = Hd2dCityHouseStyle.face_coords(corners, normal, origin)
			quad(material, corners, normal, shades, coords)


func box(material: String, low: Vector3, high: Vector3, shade: Color, meters: bool = false) -> void:
	var size: Vector3 = high - low
	solid(
		material,
		low,
		Vector3(size.x, 0, 0),
		Vector3(0, size.y, 0),
		Vector3(0, 0, size.z),
		shade,
		meters
	)


## 墙面某高度的顶点色。band 为所在横带的下沿：墙脚带、木梁线是整带一色，其余按高度渐变。
func _shade(house: Hd2dCityHouses.House, height: float, band: float) -> Color:
	var foot: float = _owner.foot_band
	var tint: Color = house.wall_tint
	if band < foot - EPSILON:
		tint *= FOOT_SHADE if _plinth.is_empty() else 1.0
	elif _in_beam(house, band):
		tint *= BEAM_COLOR
	else:
		var value: float = lerpf(
			SHADE_GROUND, 1.0, clampf((height - foot) / maxf(0.01, SHADE_RISE - foot), 0.0, 1.0)
		)
		var below: float = house.eave - height
		if below < EAVE_BAND:
			value *= lerpf(EAVE_SHADE, 1.0, clampf(below / EAVE_BAND, 0.0, 1.0))
		tint *= value
	tint.a = 1.0
	return tint


## 第 k 层（1 起）楼板线的高度：门顶以上 0.7 米起，每层 storey_rise。
func _floor_line(house: Hd2dCityHouses.House, index: int) -> float:
	return _owner.door_top_of(house) + 0.7 + (index - 1) * _rise


func _in_beam(house: Hd2dCityHouses.House, band: float) -> bool:
	for index: int in range(1, house.storeys):
		var line: float = _floor_line(house, index)
		if band >= line - EPSILON and band < line + BEAM_HEIGHT - EPSILON:
			return true
	return false


## 门楣下沿：门位凹口在这个高度以上补墙；屋顶让出凹口的户不补（凹口通到屋面）。
func _lintel(house: Hd2dCityHouses.House, notch: int) -> float:
	if house.bites.has(notch):
		return INF
	var key: String = house.door_keys.get(notch, "")
	if key != GATE:
		return _owner.lintel_min
	# 设施门（9.13.9）：凹口顶到拱心高，拱心以上的拱圈与两侧壁柱贴在凹口外的立面上（Hd2dCityGateFrame）。
	var art: Dictionary = _door_art(house, key)
	if art.is_empty():
		return _owner.lintel_min
	var texture: Texture2D = art["texture"]
	var scale: float = art["scale"]
	var apex: float = texture.get_height() - _gate_leaves().position.y
	return minf(house.eave - 0.3, apex * scale / Hd2dCityGeometry.PIXELS_PER_METER)


## 四面墙、门、窗。
func _walls(house: Hd2dCityHouses.House) -> void:
	var wall: String = "wall:%s" % house.wall_key
	var empty: Array[Rect2] = []
	var windows: Array[Dictionary] = Hd2dCityGatePorch.keep_windows(
		self, house, _window_layout(house)
	)
	var west: Array[Dictionary] = Hd2dCitySideWindows.layout(self, house, -1, windows)
	var east: Array[Dictionary] = Hd2dCitySideWindows.layout(self, house, 1, windows)
	var nw: Vector2 = Vector2(house.wx0, house.wz0)
	var ne: Vector2 = Vector2(house.wx1, house.wz0)
	_wall(house, wall, nw, ne, Vector3.FORWARD, empty)
	var holes_w: Array[Rect2] = Hd2dCitySideWindows.wall_holes(-1, house, west)
	_wall(house, wall, nw, Vector2(house.wx0, house.wz1), Vector3.LEFT, holes_w)
	var holes_e: Array[Rect2] = Hd2dCitySideWindows.wall_holes(1, house, east)
	_wall(house, wall, ne, Vector2(house.wx1, house.wz1), Vector3.RIGHT, holes_e)
	var back: float = (house.z1 - house.notch_depth) * _cell
	var holes: Array[Rect2] = []
	for notch: int in house.notches:
		var a: float = notch * _cell
		holes.append(Rect2(a - house.wx0, 0.0, 2.0 * _cell, minf(_lintel(house, notch), 1000.0)))
	var doors: Array[Dictionary] = _drawn_doors(house)
	for door: Dictionary in doors:
		var hole: Rect2 = door["hole"]
		holes.append(Rect2(hole.position - Vector2(house.wx0, 0.0), hole.size))
	Hd2dCitySideWindows.draw(self, house, -1, west)
	Hd2dCitySideWindows.draw(self, house, 1, east)
	for window: Dictionary in windows:
		var hole: Rect2 = window["hole"]
		holes.append(Rect2(hole.position - Vector2(house.wx0, 0.0), hole.size))
	_owner.geometry.openings[house] = holes
	var front: Vector2 = Vector2(house.wx0, house.wz1)
	_wall(house, wall, front, Vector2(house.wx1, house.wz1), Vector3.BACK, holes)
	for notch: int in house.notches:
		_notch(house, notch, back)
	for door: Dictionary in doors:
		_drawn_door(house, door)
	for window: Dictionary in windows:
		_window(house, window)
	_extras.build(house, windows)
	Hd2dCityWallCap.build(self, house)


## 一段竖直墙面：从 from 到 to（xz，米），外法线 normal；底为 0，顶到屋面下沿（过屋脊时折一下，山墙由此成形），
## 给了 top 时顶为该高度。holes 为沿墙距离 u、高度 v 的洞。按墙脚带、檐下、楼层木梁横切，顶点色由此压暗。
func _wall(
	house: Hd2dCityHouses.House,
	material: String,
	from: Vector2,
	to: Vector2,
	normal: Vector3,
	holes: Array[Rect2],
	top: float = NAN
) -> void:
	var length: float = from.distance_to(to)
	if length < EPSILON:
		return
	var warm: Color = SIDE_WARM if absf(normal.x) > 0.5 else Color.WHITE
	var stops: Array[float] = [0.0, length]
	var lo: float = from.y if house.ridge_x else from.x
	var hi: float = to.y if house.ridge_x else to.x
	# 阶梯山墙（Hd2dCityHouseStyle）：正面墙顶按台阶分段取平。
	var stepped: bool = house.stepped and is_nan(top) and normal == Vector3.BACK
	if stepped:
		stops.append_array(Hd2dCityHouseStyle.step_stops(length))
	elif (
		is_nan(top)
		and house.ridge > minf(lo, hi) + EPSILON
		and house.ridge < maxf(lo, hi) - EPSILON
	):
		stops.append(absf(house.ridge - lo))
	for hole: Rect2 in holes:
		stops.append(clampf(hole.position.x, 0.0, length))
		stops.append(clampf(hole.end.x, 0.0, length))
	stops = unique(stops)
	var cuts: Array[float] = [0.0, _owner.foot_band, SHADE_RISE, house.eave - EAVE_BAND, house.eave]
	for index: int in range(1, house.storeys):
		cuts.append(_floor_line(house, index))
		cuts.append(_floor_line(house, index) + BEAM_HEIGHT)
	for index: int in stops.size() - 1:
		var ua: float = stops[index]
		var ub: float = stops[index + 1]
		var pa: Vector2 = from.lerp(to, ua / length)
		var pb: Vector2 = from.lerp(to, ub / length)
		var top_a: float = top if not is_nan(top) else _owner.under(house, pa)
		var top_b: float = top if not is_nan(top) else _owner.under(house, pb)
		if stepped:
			top_a = Hd2dCityHouseStyle.step_top(house, length, (ua + ub) * 0.5)
			top_b = top_a
		var levels: Array[float] = cuts.duplicate()
		for hole: Rect2 in holes:
			if hole.position.x < ub - EPSILON and hole.end.x > ua + EPSILON:
				levels.append(hole.position.y)
				levels.append(hole.end.y)
		var kept: Array[float] = []
		for level: float in unique(levels):
			if level == 0.0 or level < minf(top_a, top_b) - EPSILON:
				kept.append(level)
		for band: int in kept.size():
			var va: float = kept[band]
			var last: bool = band == kept.size() - 1
			var vb_a: float = top_a if last else kept[band + 1]
			var vb_b: float = top_b if last else kept[band + 1]
			var middle: Vector2 = Vector2((ua + ub) * 0.5, (va + minf(vb_a, vb_b)) * 0.5)
			if _in_holes(holes, middle):
				continue
			var shift: float = Hd2dCityHouseStyle.wall_shift(house)
			var plinth: bool = (
				va < _owner.foot_band - EPSILON and material == "wall:%s" % house.wall_key
			)
			quad(
				_plinth if plinth and not _plinth.is_empty() else material,
				[
					Vector3(pa.x, va, pa.y),
					Vector3(pb.x, va, pb.y),
					Vector3(pb.x, vb_b, pb.y),
					Vector3(pa.x, vb_a, pa.y)
				],
				normal,
				[
					_shade(house, va, va) * warm,
					_shade(house, va, va) * warm,
					_shade(house, vb_b, va) * warm,
					_shade(house, vb_a, va) * warm
				],
				[
					Vector2(shift + ua, -va),
					Vector2(shift + ub, -va),
					Vector2(shift + ub, -vb_b),
					Vector2(shift + ua, -vb_a)
				]
			)


static func unique(values: Array[float]) -> Array[float]:
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	var result: Array[float] = []
	for value: float in sorted:
		if result.is_empty() or value - result[result.size() - 1] > EPSILON:
			result.append(value)
	return result


static func _in_holes(holes: Array[Rect2], point: Vector2) -> bool:
	for hole: Rect2 in holes:
		if hole.has_point(point):
			return true
	return false


## 门窗贴花不透明部分的范围（像素，见 houses.openings；未登记时取整张）。
func _opening_box(key: String, texture: Texture2D) -> Rect2:
	var raw: Variant = Hd2dSceneDesc.section(_owner.spec, "openings").get(key)
	var box: Array = raw if raw is Array else []
	if box.size() == 4:
		var left: float = Hd2dCityHouses.real(box[0])
		var top: float = Hd2dCityHouses.real(box[1])
		return Rect2(
			left, top, Hd2dCityHouses.real(box[2]) - left, Hd2dCityHouses.real(box[3]) - top
		)
	return Rect2(Vector2.ZERO, Vector2(texture.get_size()))


## 门贴花：贴花底边落地，不透明部分顶到门顶高；返回 {texture, scale, width（不透明部分宽，米）}，缺图为空。
func _door_art(house: Hd2dCityHouses.House, key: String) -> Dictionary:
	var texture: Texture2D = _owner.geometry.art_texture("decal", key)
	if texture == null:
		return {}
	var box: Rect2 = _opening_box(key, texture)
	var tall: float = (texture.get_height() - box.position.y) / Hd2dCityGeometry.PIXELS_PER_METER
	# 设施门用整张石砌拱门：门扇正好填满 2 格宽的门位凹口，拱顶不高于檐口下 0.3 米（9.13.9）；
	# 民居门缩到门顶高（小平门）。
	var scale: float = minf(1.0, _owner.door_top_of(house) / tall)
	if key == GATE:
		var leaves: Rect2 = _gate_leaves()
		scale = minf(
			2.0 * _cell * Hd2dCityGeometry.PIXELS_PER_METER / leaves.size.x,
			(house.eave - 0.3) * Hd2dCityGeometry.PIXELS_PER_METER / texture.get_height()
		)
	return {
		"texture": texture,
		"scale": scale,
		"height": tall * scale,
		"width": box.size.x * scale / Hd2dCityGeometry.PIXELS_PER_METER
	}


## 朝南的贴花面：底边中点 bottom，整张贴图按 art（_door_art 的结果）里的 scale 缩放。
## 整张门贴花贴在凹口底面，裁到本户墙面 limit 以内（不伸出墙角和檐口）。
func _decal(key: String, art: Dictionary, bottom: Vector3, limit: Rect2) -> void:
	var texture: Texture2D = art["texture"]
	var scale: float = art["scale"]
	var size: Vector2 = Vector2(texture.get_size()) * scale / Hd2dCityGeometry.PIXELS_PER_METER
	var area: Rect2 = Rect2(bottom.x - size.x * 0.5, bottom.y, size.x, size.y)
	Hd2dCityGateFrame.panel(self, area, Rect2(0, 0, 1, 1), bottom.z + GAP, limit, key)


## 拱门贴图里门扇（拱圈以内）的像素框：houses.gate_leaves [左, 拱心, 右, 底]，缺省按南欧 door_gate。
func _gate_leaves() -> Rect2:
	var raw: Variant = _owner.spec.get("gate_leaves")
	var box: Array = raw if raw is Array else [50, 34, 206, 248]
	var left: float = Hd2dCityHouses.real(box[0])
	var top: float = Hd2dCityHouses.real(box[1])
	return Rect2(left, top, Hd2dCityHouses.real(box[2]) - left, Hd2dCityHouses.real(box[3]) - top)


## 门位凹口（门格可走）：两侧墙、底面墙到门楣下沿，门楣底面；门贴花贴在凹口底面。
func _notch(house: Hd2dCityHouses.House, column: int, back: float) -> void:
	var wall: String = "wall:%s" % house.wall_key
	var a: float = column * _cell
	var b: float = (column + 2) * _cell
	var lintel: float = _lintel(house, column)
	var top: float = NAN if is_inf(lintel) else lintel
	var empty: Array[Rect2] = []
	_wall(house, wall, Vector2(a, back), Vector2(a, house.wz1), Vector3.RIGHT, empty, top)
	_wall(house, wall, Vector2(b, back), Vector2(b, house.wz1), Vector3.LEFT, empty, top)
	_wall(house, wall, Vector2(a, back), Vector2(b, back), Vector3.BACK, empty, top)
	if not is_nan(top):
		var shade: Color = _shade(house, top, top) * REVEAL_SHADE
		shade.a = 1.0
		quad(
			wall,
			[
				Vector3(a, top, back),
				Vector3(b, top, back),
				Vector3(b, top, house.wz1),
				Vector3(a, top, house.wz1)
			],
			Vector3.DOWN,
			[shade]
		)
	var key: String = house.door_keys.get(column, Hd2dCityGeometry.DRAWN_DOOR_DECAL)
	var art: Dictionary = _door_art(house, key)
	if art.is_empty():
		return
	# 设施门：门扇、门楼、门框以门为中（Hd2dCityGatePorch，用户 2026-10-27）。
	if key == GATE:
		Hd2dCityGatePorch.build(self, house, column, art, back)
		return
	# 凹口底面的贴花只露出凹口宽，两侧在墙里看不见，裁掉。
	_decal(key, art, Vector3((a + b) * 0.5, 0.0, back), Rect2(a, 0.0, b - a, house.eave))


## 原版画的门：{column, hole（世界 x、高度 v）, key}，门洞宽为门贴花不透明部分宽加 0.1 米。
func _drawn_doors(house: Hd2dCityHouses.House) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for column: int in house.drawn:
		var key: String = house.door_keys.get(column, Hd2dCityGeometry.DRAWN_DOOR_DECAL)
		var art: Dictionary = _door_art(house, key)
		var width: float = art.get("width", 1.1) + 0.1
		var art_tall: float = art.get("height", 0.0)
		var tall: float = maxf(_owner.door_top_of(house), art_tall)
		var center: float = (column + 1) * _cell
		found.append(
			{"column": column, "key": key, "hole": Rect2(center - width * 0.5, 0.0, width, tall)}
		)
	return found


## 门洞：洞深 hole_depth，洞壁、门槛（在墙厚里），门贴花贴在洞底。
func _drawn_door(house: Hd2dCityHouses.House, door: Dictionary) -> void:
	var hole: Rect2 = door["hole"]
	var depth: float = Hd2dSceneDesc.number(_rules, "door_depth", 0.3)
	_reveals(house, hole, depth, false)
	var inner: float = house.wz1 - depth
	box(
		"wall:%s" % house.wall_key,
		Vector3(hole.position.x, 0.0, inner),
		Vector3(hole.end.x, 0.15, house.wz1),
		_shade(house, 0.0, 0.0)
	)
	var key: String = door["key"]
	var art: Dictionary = _door_art(house, key)
	if not art.is_empty():
		var limit: Rect2 = Rect2(house.wx0, 0.0, house.wx1 - house.wx0, house.eave)
		_decal(key, art, Vector3(hole.get_center().x, 0.0, inner), limit)


## 洞壁：上、左、右（with_bottom 时加下）四面，从墙面往里 depth。
func _reveals(house: Hd2dCityHouses.House, hole: Rect2, depth: float, with_bottom: bool) -> void:
	var wall: String = "wall:%s" % house.wall_key
	var face: float = house.wz1
	var inner: float = face - depth
	var u0: float = hole.position.x
	var u1: float = hole.end.x
	var v0: float = hole.position.y
	var v1: float = hole.end.y
	var reveal: Color = _shade(house, (v0 + v1) * 0.5, v1) * REVEAL_SHADE
	reveal.a = 1.0
	var shade: PackedColorArray = [reveal]
	if with_bottom:
		quad(
			wall,
			[
				Vector3(u0, v0, face),
				Vector3(u1, v0, face),
				Vector3(u1, v0, inner),
				Vector3(u0, v0, inner)
			],
			Vector3.UP,
			shade
		)
	quad(
		wall,
		[
			Vector3(u0, v1, face),
			Vector3(u1, v1, face),
			Vector3(u1, v1, inner),
			Vector3(u0, v1, inner)
		],
		Vector3.DOWN,
		shade
	)
	quad(
		wall,
		[
			Vector3(u0, v0, face),
			Vector3(u0, v1, face),
			Vector3(u0, v1, inner),
			Vector3(u0, v0, inner)
		],
		Vector3.RIGHT,
		shade
	)
	quad(
		wall,
		[
			Vector3(u1, v0, face),
			Vector3(u1, v1, face),
			Vector3(u1, v1, inner),
			Vector3(u1, v0, inner)
		],
		Vector3.LEFT,
		shade
	)


## 窗位：{hole（世界 x、高度 v）, ground, open, order（户内序号）}。底层窗 ground_size（0.7×1.0），窗台高 ground_sill，避开门洞；
## 楼上每层 upper_size（0.8×1.2），一层户在门顶以上开一排（窗顶不高于檐口以下 below_eave，放不下时降低窗高，
## 低于 0.8 米不开）；两层以上户每层楼板线以上 upper_sill_above_floor 开一排。楼上窗约 1/open_every 窗扇外推。
func _window_layout(house: Hd2dCityHouses.House) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var width: float = house.wx1 - house.wx0
	var ground: Vector2 = _size("ground_size", Vector2(0.7, 1.0))
	var upper: Vector2 = _size("upper_size", Vector2(0.8, 1.2))
	var below: float = Hd2dSceneDesc.number(_rules, "below_eave", 0.3)
	var blocked: Array[Vector2] = []
	# 高过门顶的门（设施拱门）：(左, 右, 顶)，楼上窗在它上方留出 0.2 米。
	var tall: Array[Vector3] = []
	for notch: int in house.notches:
		# 设施门的拱圈比凹口宽（两侧壁柱），窗要让开整个拱圈，高到拱顶。
		var span: Vector2 = Vector2(notch * _cell, (notch + 2) * _cell)
		var top: float = minf(_lintel(house, notch), 100.0)
		var key: String = house.door_keys.get(notch, "")
		var art: Dictionary = _door_art(house, key) if key == GATE else {}
		if not art.is_empty():
			var ring: float = art["width"]
			var arch_top: float = art["height"]
			var middle: float = (span.x + span.y) * 0.5
			span = Vector2(middle - ring * 0.5, middle + ring * 0.5)
			top = arch_top
		blocked.append(span)
		tall.append(Vector3(span.x, span.y, top))
	for door: Dictionary in _drawn_doors(house):
		var hole: Rect2 = door["hole"]
		blocked.append(Vector2(hole.position.x, hole.end.x))
		tall.append(Vector3(hole.position.x, hole.end.x, hole.end.y))
	for slot: Vector2 in Hd2dCitySigns.window_blocks(self, house):
		blocked.append(slot)
		tall.append(Vector3(slot.x, slot.y, 100.0))
	# 底层店面（9.12.2）：在空墙里占一段，底层窗让开。
	if house.shop:
		var shop: Vector2 = shop_size()
		var spot: Array[float] = _free_centers(house, shop.x + 0.2, 1, blocked)
		if not spot.is_empty():
			shops[house] = spot[0]
			blocked.append(Vector2(spot[0] - shop.x * 0.5, spot[0] + shop.x * 0.5))
	var ground_count: int = (
		1 if width < Hd2dSceneDesc.number(_rules, "two_ground_width", 6.0) else 2
	)
	var sill: float = Hd2dSceneDesc.number(_rules, "ground_sill", 0.9)
	for center: float in _free_centers(house, ground.x, ground_count, blocked):
		found.append(
			{
				"hole": Rect2(center - ground.x * 0.5, sill, ground.x, ground.y),
				"ground": true,
				"open": false,
				"order": found.size()
			}
		)
	var rows: Array[float] = []
	# 单层户门顶以上那排窗；新大陆 B、C 类单层茅屋不开（single_upper: false，用户 2026-11-04 巴拿马城）。
	if house.storeys <= 1 and Hd2dSceneDesc.flag(_owner.spec, "single_upper", true):
		rows.append(
			_owner.door_top_of(house) + Hd2dSceneDesc.number(_rules, "sill_above_door", 0.45)
		)
	else:
		for index: int in range(1, house.storeys):
			rows.append(
				(
					_floor_line(house, index)
					+ Hd2dSceneDesc.number(_rules, "upper_sill_above_floor", 0.8)
				)
			)
	var per_row: int = clampi(
		floori(width / Hd2dSceneDesc.number(_rules, "upper_pitch", 2.2)), 2, 3
	)
	if house.storeys <= 1 and width < 6.0:
		per_row = 1
	if house.kind == &"palace":
		# 宫殿长立面：每层按固定窗距排一整排。
		per_row = maxi(2, floori(width / Hd2dSceneDesc.number(_rules, "palace_pitch", 2.4)))
	var every: int = maxi(1, int(Hd2dSceneDesc.number(_rules, "open_every", 3)))
	var counter: int = 0
	for row: float in rows:
		var height: float = minf(upper.y, house.eave - below - row)
		if height < 0.8:
			continue
		for index: int in per_row:
			var center: float = house.wx0 + width * (index + 0.5) / per_row
			var opened: bool = (
				posmod((house.mix >> 3) + counter, every) == 0 and house.kind == &"house"
			)
			counter += 1
			if _under_tall_door(tall, center, upper.x, row):
				continue
			found.append(
				{
					"hole": Rect2(center - upper.x * 0.5, row, upper.x, height),
					"ground": false,
					"open": opened,
					"order": found.size()
				}
			)
	return found


## 楼上窗与高门相交：横向重叠且窗台低于门顶加 0.2 米。
static func _under_tall_door(
	tall: Array[Vector3], center: float, width: float, sill: float
) -> bool:
	for door: Vector3 in tall:
		if center + width * 0.5 > door.x - 0.2 and center - width * 0.5 < door.y + 0.2:
			if sill < door.z + 0.2:
				return true
	return false


## 店面雨棚的宽、高（米）：雨棚贴图按 shop_width 缩放。
func shop_size() -> Vector2:
	var texture: Texture2D = _owner.geometry.art_texture("decal", SHOP_DECAL)
	var width: float = Hd2dSceneDesc.number(_owner.spec, "shop_width", 3.2)
	if texture == null:
		return Vector2(width, 0.0)
	return Vector2(width, width * texture.get_height() / texture.get_width())


func _size(field: String, fallback: Vector2) -> Vector2:
	var raw: Variant = _rules.get(field)
	var pair: Array = raw if raw is Array else []
	if pair.size() != 2:
		return fallback
	return Vector2(Hd2dCityHouses.real(pair[0]), Hd2dCityHouses.real(pair[1]))


## 底层窗的中心：墙面去掉两端 0.6 米与门洞左右各 0.4 米后的空段里，最长的 count 段各放一扇（居中）。
func _free_centers(
	house: Hd2dCityHouses.House, width: float, count: int, blocked: Array[Vector2]
) -> Array[float]:
	var free: Array[Vector2] = [Vector2(house.wx0 + 0.6, house.wx1 - 0.6)]
	for span: Vector2 in blocked:
		var next: Array[Vector2] = []
		for part: Vector2 in free:
			var cut_low: float = span.x - 0.4
			var cut_high: float = span.y + 0.4
			if cut_high <= part.x or cut_low >= part.y:
				next.append(part)
				continue
			if cut_low > part.x:
				next.append(Vector2(part.x, cut_low))
			if cut_high < part.y:
				next.append(Vector2(cut_high, part.y))
		free = next
	var fitting: Array[Vector2] = []
	for part: Vector2 in free:
		if part.y - part.x >= width:
			fitting.append(part)
	fitting.sort_custom(
		func(left: Vector2, right: Vector2) -> bool:
			return (
				left.y - left.x > right.y - right.x + EPSILON
				or (absf((left.y - left.x) - (right.y - right.x)) <= EPSILON and left.x < right.x)
			)
	)
	var centers: Array[float] = []
	for index: int in mini(count, fitting.size()):
		centers.append((fitting[index].x + fitting[index].y) * 0.5)
	centers.sort()
	return centers


## 一扇窗：洞壁，灰泥窗框、窗台与底层铁栅（Hd2dCityWindowTrim）；关着的窗洞里是木板窗，外推的窗扇挂在洞口上沿、洞里露出暗色。
func _window(house: Hd2dCityHouses.House, window: Dictionary) -> void:
	var hole: Rect2 = window["hole"]
	var depth: float = Hd2dSceneDesc.number(_rules, "depth", 0.3)
	_reveals(house, hole, depth, true)
	var face: float = house.wz1
	var u0: float = hole.position.x
	var u1: float = hole.end.x
	var v0: float = hole.position.y
	var v1: float = hole.end.y
	var opened: bool = window["open"]
	var panel: float = face - depth + (0.0 if opened else 0.1)
	var art: String = "" if house.painted else _window_art(house, window)
	var lit: bool = opened and _owner.lit(house, hole)
	if opened:
		quad(
			"glow" if lit else "flat",
			[
				Vector3(u0, v0, panel),
				Vector3(u1, v0, panel),
				Vector3(u1, v1, panel),
				Vector3(u0, v1, panel)
			],
			Vector3.BACK,
			[DARK_COLOR]
		)
		# 亮烛光的窗不挂上悬外推窗扇（俯视时窗扇正好挡住窗洞，看不见光，9.13.7）。
		if not lit:
			_shutter(house, hole)
	elif house.painted:
		_louvre(house, Rect2(u0, v0, u1 - u0, v1 - v0), panel)
	elif not art.is_empty():
		var box: Rect2 = _window_face(art)
		quad(
			"decal:%s" % art,
			[
				Vector3(u0, v0, panel),
				Vector3(u1, v0, panel),
				Vector3(u1, v1, panel),
				Vector3(u0, v1, panel)
			],
			Vector3.BACK,
			[Color.WHITE],
			[
				Vector2(box.position.x, box.end.y),
				box.end,
				Vector2(box.end.x, box.position.y),
				box.position
			]
		)
	else:
		quad(
			"flat",
			[
				Vector3(u0, v0, panel),
				Vector3(u1, v0, panel),
				Vector3(u1, v1, panel),
				Vector3(u0, v1, panel)
			],
			Vector3.BACK,
			[SHUTTER_COLOR]
		)
	var ground: bool = window["ground"]
	Hd2dCityWindowTrim.build(self, _owner.spec, _rules, hole, face, ground, _owner.trim)


## 关着的窗洞底贴花：window_decals 里能解析到的键按户散列与窗序轮换；都没有时为空（用纯色木板）。
func _window_art(house: Hd2dCityHouses.House, window: Dictionary) -> String:
	var found: Array[String] = []
	var raw: Variant = _owner.spec.get("window_decals", [])
	var keys: Array = raw if raw is Array else []
	for key: Variant in keys:
		if _owner.geometry.art_texture("decal", str(key)) != null:
			found.append(str(key))
	if found.is_empty():
		return ""
	var order: int = window["order"]
	return found[posmod((house.mix >> 5) + order, found.size())]


## 窗贴花里窗面的 UV 范围（window_face 像素范围 [左, 上, 右, 下] 除以贴图尺寸；未登记时取整张）。
func _window_face(key: String) -> Rect2:
	var texture: Texture2D = _owner.geometry.art_texture("decal", key)
	var raw: Variant = _owner.spec.get("window_face", [])
	var box: Array = raw if raw is Array else []
	if box.size() != 4:
		return Rect2(0, 0, 1, 1)
	var size: Vector2 = Vector2(texture.get_size())
	var left: float = Hd2dCityHouses.real(box[0]) / size.x
	var top: float = Hd2dCityHouses.real(box[1]) / size.y
	return Rect2(
		left,
		top,
		Hd2dCityHouses.real(box[2]) / size.x - left,
		Hd2dCityHouses.real(box[3]) / size.y - top
	)


## 彩色百叶（9.12.2）：关着的窗洞里一对刷色窗扇（单面），中缝一道暗线，每 0.12 米一条横向百叶条压暗。
func _louvre(house: Hd2dCityHouses.House, hole: Rect2, panel: float) -> void:
	var paint: Color = _paint(house)
	var dark: Color = paint * 0.55
	dark.a = 1.0
	_front("flat", hole, panel, paint)
	var middle: float = hole.get_center().x
	_front("flat", Rect2(middle - 0.015, hole.position.y, 0.03, hole.size.y), panel + 0.005, dark)
	var y: float = hole.position.y + 0.1
	while y < hole.end.y - 0.08:
		_front(
			"flat", Rect2(hole.position.x + 0.05, y, hole.size.x - 0.1, 0.03), panel + 0.005, dark
		)
		y += 0.12


## 彩色百叶的顶点色（9.13.11）：顶点色在着色器里按线性值相乘，配置里的 sRGB 颜色直接写进去会被提亮成
## 发白的浅色；先转成线性值，显示出来就是配置的颜色。
static func _paint(house: Hd2dCityHouses.House) -> Color:
	var paint: Color = house.shutter_tint.srgb_to_linear()
	paint.a = 1.0
	return paint


## 朝南的单面矩形（x、高度范围 area，深度 z）。
func _front(material: String, area: Rect2, z: float, shade: Color) -> void:
	quad(
		material,
		[
			Vector3(area.position.x, area.position.y, z),
			Vector3(area.end.x, area.position.y, z),
			Vector3(area.end.x, area.end.y, z),
			Vector3(area.position.x, area.end.y, z)
		],
		Vector3.BACK,
		[shade]
	)


## 上悬外推的木板窗扇：铰在洞口上沿，向外张开，挑出不超过 part_overhang_max，下沿不低于 part_overhang_min_height。
func _shutter(house: Hd2dCityHouses.House, hole: Rect2) -> void:
	var length: float = hole.size.y
	var reach: float = minf(_owner.overhang_part_max, length * 0.9)
	var low: float = hole.end.y - _owner.overhang_part_min
	var angle: float = asin(clampf(reach / length, 0.0, 1.0))
	if length * cos(angle) > low:
		# 太低：缩短窗扇，让下沿停在下限。
		length = maxf(0.2, low / maxf(0.01, cos(angle)))
	var hinge: Vector3 = Vector3(hole.position.x, hole.end.y, house.wz1 + 0.01)
	var down: Vector3 = Vector3(0.0, -cos(angle), sin(angle)) * length
	var across: Vector3 = Vector3(hole.size.x, 0.0, 0.0)
	var thickness: Vector3 = Vector3(0.0, sin(angle), cos(angle)) * 0.04
	if house.painted:
		solid("flat", hinge, across, down, thickness, _paint(house))
	elif _owner.geometry.art_texture("mat", SHUTTER_MATERIAL) != null:
		solid("shutter", hinge, across, down, thickness, Color.WHITE)
	else:
		solid("flat", hinge, across, down, thickness, SHUTTER_COLOR)
