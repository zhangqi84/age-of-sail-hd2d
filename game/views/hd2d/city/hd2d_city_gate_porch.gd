# hd2d-city.md 9.20：设施门的石砌门楼（pishtaq，Hd2dCityHouseMesh 调用，网格写进同一组缓冲）。
# 用户 2026-10-27（主导转）：门框像一张贴在墙上的补丁，四周硬边、左右停在墙中间、上沿停在半空。
# 有 houses.gate_porch 时，设施门外砌一座凸出墙面 depth 米的门楼：左右门墩与门洞上方的石块有侧面与顶面，
# 上沿顶到檐口（平顶即女儿墙脚）并压一道檐线，前沿两侧各一条线脚收口；左右宽取门框半宽，离较近的墙角
# 不足 snap_m 时伸到墙角（两侧对称，窄户整面都是门楼）；门楼范围内不开生成窗。石材按户墙取同一系列
# （stone 按墙材质键给门楼材质、门楼色与门框贴花色）。门楼正面只贴拱门本身（arch：拱圈、两侧小柱），
# 门框贴图外圈的方石与浮雕横带不贴（用户 2026-10-27：那一圈像补丁），由门楼砌石代替。
class_name Hd2dCityGatePorch
extends RefCounted

## 门楼砌石与门上拱门的遮挡淡出深度余量（墙为 0.5）：门楼凸出墙面，44° 俯角下门楼上段比墙更近镜头，
## 主角站门前时不算挡人；走到房后时深度差远大于此仍会淡出。
const FADE_DEPTH_MARGIN: float = 3.0


## 搭一座设施门：门扇（凹口底面）、门楼与门框，都以门位两格中心为中。art 为 _door_art 的结果（会改其中 scale）。
static func build(
	mesh: Hd2dCityHouseMesh, house: Hd2dCityHouses.House, column: int, art: Dictionary, back: float
) -> void:
	var cell: float = mesh._cell
	var a: float = column * cell
	var b: float = (column + 2) * cell
	var middle: float = (a + b) * 0.5
	var span: Dictionary = _span(mesh, house, column, art)
	var half: float = span["frame"]
	mesh._owner.geometry.gate_halves[Vector2i(column, house.z1)] = span["half"]
	# 悬停描边贴门框外沿（门格行 = 户南沿行 − 2，同 Hd2dCityWayfinding.tag_anchor）。
	var tall: float = art.get("height", 0.0)
	mesh._owner.note_gate(Vector2i(column, house.z1 - 2), half * 2.0, tall)
	var spec: Dictionary = Hd2dSceneDesc.section(mesh._owner.spec, "gate_porch")
	var stone: Dictionary = _stone(spec, house)
	var depth: float = span["depth"]
	var front: float = house.wz1 + depth
	var arch: Dictionary = Hd2dSceneDesc.section(spec, "arch")
	var decal: Color = Hd2dSceneDesc.color(stone, "decal", Color.WHITE)
	if depth > 0.0 and not arch.is_empty():
		# 马蹄拱门洞：门扇与拱洞同一轮廓，洞壁拱腹有进深，拱石凸出（Hd2dCityGateArch）。
		var texture: Texture2D = art["texture"]
		var shape: Dictionary = {
			"spec": arch,
			"center": _vector(arch, "center", Vector2(128, 128)),
			"outline": _outline(arch),
			"extrados": Hd2dSceneDesc.number(arch, "radius", 80.0),
			"columns": _vector(arch, "sides", Vector2(48, 208)),
			"size": Vector2(texture.get_size()),
			"meters": art["scale"] / Hd2dCityGeometry.PIXELS_PER_METER,
			"middle": middle,
		}
		_porch(mesh, house, a, b, span, stone, spec, shape)
		Hd2dCityGateArch.build(
			mesh, shape, front, _material(stone, house), _color(stone, house), decal
		)
		return
	mesh._decal(
		Hd2dCityHouseMesh.GATE, art, Vector3(middle, 0.0, back), Rect2(a, 0.0, b - a, house.eave)
	)
	if depth > 0.0:
		_porch(mesh, house, a, b, span, stone, spec, {})
	Hd2dCityGateFrame.build(
		mesh,
		art,
		mesh._gate_leaves(),
		Vector3(middle, 0.0, front),
		Rect2(middle - half, 0.0, half * 2.0, house.eave),
		decal
	)


## 去掉落在门楼范围内的生成窗（门楼盖住那段墙）。
static func keep_windows(
	mesh: Hd2dCityHouseMesh, house: Hd2dCityHouses.House, windows: Array[Dictionary]
) -> Array[Dictionary]:
	if Hd2dSceneDesc.section(mesh._owner.spec, "gate_porch").is_empty():
		return windows
	var spans: Array[Vector2] = []
	for column: int in house.notches:
		if house.door_keys.get(column, "") != Hd2dCityHouseMesh.GATE:
			continue
		var art: Dictionary = mesh._door_art(house, Hd2dCityHouseMesh.GATE)
		if art.is_empty():
			continue
		var span: Dictionary = _span(mesh, house, column, art)
		var middle: float = (column + 1) * mesh._cell
		var half: float = span["half"]
		spans.append(Vector2(middle - half, middle + half))
	var kept: Array[Dictionary] = []
	for window: Dictionary in windows:
		var hole: Rect2 = window["hole"]
		var clear: bool = true
		for range_x: Vector2 in spans:
			if hole.position.x < range_x.y and hole.end.x > range_x.x:
				clear = false
		if clear:
			kept.append(window)
	return kept


## 门楼尺寸：frame 门框半宽（整套按比例缩到放得下，art.scale 同步改）、half 门楼半宽、depth 凸出、
## apex 拱心高、top 门楼顶。
static func _span(
	mesh: Hd2dCityHouseMesh, house: Hd2dCityHouses.House, column: int, art: Dictionary
) -> Dictionary:
	var middle: float = (column + 1) * mesh._cell
	var room: float = minf(middle - house.wx0, house.wx1 - middle)
	var texture: Texture2D = art["texture"]
	var meters: float = 1.0 / Hd2dCityGeometry.PIXELS_PER_METER
	var scale: float = art["scale"]
	var natural: float = texture.get_width() * scale * 0.5 * meters
	if natural > room:
		scale *= room / natural
		art["scale"] = scale
	var frame: float = minf(natural, room)
	var spec: Dictionary = Hd2dSceneDesc.section(mesh._owner.spec, "gate_porch")
	var half: float = frame
	if not spec.is_empty() and room - frame < Hd2dSceneDesc.number(spec, "snap_m", 0.8):
		half = room
	var leaves: Rect2 = mesh._gate_leaves()
	return {
		"frame": frame,
		"half": half,
		"depth": Hd2dSceneDesc.number(spec, "depth", 0.0),
		"apex": (texture.get_height() - leaves.position.y) * scale * meters,
		"top": house.eave,
	}


## 本户墙材质对应的门楼石材：{material, tint, decal}；没登记时用本户墙材质、白色。
static func _stone(spec: Dictionary, house: Hd2dCityHouses.House) -> Dictionary:
	var stones: Dictionary = Hd2dSceneDesc.section(spec, "stone")
	var found: Dictionary = Hd2dSceneDesc.section(stones, house.wall_key)
	return found if not found.is_empty() else {"material": house.wall_key}


## 门墩、门洞上方石块、檐线与两侧线脚。
static func _porch(
	mesh: Hd2dCityHouseMesh,
	house: Hd2dCityHouses.House,
	a: float,
	b: float,
	span: Dictionary,
	stone: Dictionary,
	spec: Dictionary,
	shape: Dictionary
) -> void:
	var middle: float = (a + b) * 0.5
	var half: float = span["half"]
	var depth: float = span["depth"]
	var top: float = span["top"]
	var crown: float = span["apex"]
	var apex: float = minf(crown, top)
	var material: String = _material(stone, house)
	var color: Color = _color(stone, house)
	var trim: Color = color * Hd2dSceneDesc.number(spec, "trim_shade", 0.86)
	trim.a = 1.0
	var face: float = house.wz1
	var front: float = face + depth
	var left: float = middle - half
	var right: float = middle + half
	if shape.is_empty():
		mesh.box(material, Vector3(left, 0.0, face), Vector3(a, top, front), color)
		mesh.box(material, Vector3(b, 0.0, face), Vector3(right, top, front), color)
		mesh.box(material, Vector3(a, apex, face), Vector3(b, top, front), color)
	else:
		# 门楼两侧面、顶面，正面按门洞轮廓开洞。
		for side: Array in [[left, Vector3.LEFT], [right, Vector3.RIGHT]]:
			var x: float = side[0]
			var normal: Vector3 = side[1]
			mesh.quad(
				material,
				[
					Vector3(x, 0.0, face),
					Vector3(x, 0.0, front),
					Vector3(x, top, front),
					Vector3(x, top, face)
				],
				normal,
				[color]
			)
		mesh.quad(
			material,
			[
				Vector3(left, top, face),
				Vector3(right, top, face),
				Vector3(right, top, front),
				Vector3(left, top, front)
			],
			Vector3.UP,
			[color]
		)
		Hd2dCityGateArch.front_wall(mesh, shape, material, Vector3(left, right, top), front, color)
	var cornice: Vector2 = _pair(spec, "cornice", Vector2(0.18, 0.06))
	mesh.box(
		material,
		Vector3(left, top - cornice.x, front),
		Vector3(right, top, front + cornice.y),
		trim
	)
	var molding: Vector2 = _pair(spec, "molding", Vector2(0.1, 0.04))
	for edge: float in [left, right - molding.x]:
		mesh.box(
			material,
			Vector3(edge, 0.0, front),
			Vector3(edge + molding.x, top - cornice.x, front + molding.y),
			trim
		)


static func _material(stone: Dictionary, house: Hd2dCityHouses.House) -> String:
	return "wall:%s" % Hd2dSceneDesc.text(stone, "material", house.wall_key)


static func _color(stone: Dictionary, house: Hd2dCityHouses.House) -> Color:
	var color: Color = house.wall_tint * Hd2dSceneDesc.color(stone, "tint", Color.WHITE)
	color.a = 1.0
	return color


## arch.outline：左半拱弧像素点 [[x, y], …]，从拱顶到拱脚。
static func _outline(arch: Dictionary) -> PackedVector2Array:
	var result: PackedVector2Array = []
	var raw: Variant = arch.get("outline")
	if raw is Array:
		var list: Array = raw
		for item: Variant in list:
			if item is Array:
				var pair: Array = item
				result.append(Vector2(Hd2dCityHouses.real(pair[0]), Hd2dCityHouses.real(pair[1])))
	return result


static func _vector(spec: Dictionary, key: String, fallback: Vector2) -> Vector2:
	return _pair(spec, key, fallback)


static func _pair(spec: Dictionary, key: String, fallback: Vector2) -> Vector2:
	var raw: Variant = spec.get(key)
	if raw is Array:
		var list: Array = raw
		if list.size() != 2:
			return fallback
		return Vector2(Hd2dCityHouses.real(list[0]), Hd2dCityHouses.real(list[1]))
	return fallback
