# hd2d-city.md 9.12.1–9.12.2：分户建筑的公共建筑部件与立面点缀（Hd2dCityHouseMesh 调用，网格写进同一组缓冲）。
# - 教堂：正殿山墙朝街（Hd2dCityHouses 定），这里加钟楼（方塔、四面钟窗、四坡尖顶）与正殿山尖上的铁十字；
#   钟楼尖顶的铁十字用原版图块道具的 3D 低模（Hd2dCityTileModels 经 Hd2dCityHouses.prop_anchor 移到尖顶）。
# - 宫殿：长立面檐下一道浅色檐口线脚。
# - 民居点缀（按户散列）：楼上空墙贴一块蓝瓷砖（贴花 ornament），楼上一扇关着的窗下挑石板阳台加铁栏杆
#   （贴花 balcony），底层店面挂条纹雨棚（贴花 awning）。挑出的部件都在 2.2 米以上、不超过 0.5 米（Q7）。
class_name Hd2dCityHouseExtras
extends RefCounted

const GAP: float = Hd2dCityHouseMesh.GAP
const IRON: Color = Hd2dCityHouseMesh.IRON_COLOR
const DARK: Color = Hd2dCityHouseMesh.DARK_COLOR
## 蓝瓷砖每块边长、阳台挑出与石板厚、店面雨棚底边高（米）。
const TILE_SIZE: float = 0.6
const BALCONY_OUT: float = 0.45
const BALCONY_SLAB: float = 0.12
const SHOP_BOTTOM: float = 0.5
## 阳台（9.13.12）：只挑在两层以上的户；板面在窗下 BALCONY_BELOW 米，宽不小于 BALCONY_WIDTH，栏杆高 BALCONY_RAIL。
const BALCONY_BELOW: float = 0.9
const BALCONY_WIDTH: float = 1.6
const BALCONY_RAIL: float = 1.0

var _mesh: Hd2dCityHouseMesh
var _owner: Hd2dCityHouses


func _init(mesh: Hd2dCityHouseMesh, owner: Hd2dCityHouses) -> void:
	_mesh = mesh
	_owner = owner


func build(house: Hd2dCityHouses.House, windows: Array[Dictionary]) -> void:
	if Hd2dCityHouseNative.on_stilts(_owner):
		Hd2dCityHouseNative.stilts(_mesh, house)
	match house.kind:
		&"church":
			if _owner.mosque:
				Hd2dCityHouseMosque.new(_mesh, _owner).minaret(house)
			else:
				_tower(house)
				if house.cross:
					_gable_cross(house)
		&"palace":
			_cornice(house)
		_:
			var upper: Array[Rect2] = _first_upper_row(windows)
			if house.azulejo:
				# 一层户檐口 3.2 米放不下门顶以上那排窗（9.40），蓝瓷砖改贴在底层窗之间。
				_azulejo(house, upper if not upper.is_empty() else _first_upper_row(windows, true))
			if house.balcony:
				_balcony(house, windows, upper)
			if _mesh.shops.has(house):
				var center: float = _mesh.shops[house]
				_shop(house, center)


## 楼上第一排窗洞（按 x 排序）；ground 为真时取底层窗洞。
static func _first_upper_row(windows: Array[Dictionary], ground: bool = false) -> Array[Rect2]:
	var row: float = INF
	for window: Dictionary in windows:
		var hole: Rect2 = window["hole"]
		if window["ground"] == ground:
			row = minf(row, hole.position.y)
	var found: Array[Rect2] = []
	for window: Dictionary in windows:
		var hole: Rect2 = window["hole"]
		if window["ground"] == ground and absf(hole.position.y - row) < 0.01:
			found.append(hole)
	found.sort_custom(
		func(left: Rect2, right: Rect2) -> bool: return left.position.x < right.position.x
	)
	return found


## 朝南的贴花面：x 范围 [left, right]、高度范围 [low, high]，离墙面 out 米。
func _decal(key: String, left: float, right: float, low: float, high: float, z: float) -> void:
	_mesh.quad(
		"decal:%s" % key,
		[
			Vector3(left, low, z),
			Vector3(right, low, z),
			Vector3(right, high, z),
			Vector3(left, high, z)
		],
		Vector3.BACK,
		[Color.WHITE],
		[Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	)


## 蓝瓷砖墙板（9.13.10）：平贴在楼上第一排窗之间（含墙两端）最宽的空墙上，门的正上方让开；
## 每块 TILE_SIZE 米，2 行、2–4 列成片平铺（贴图按网格 UV 重复），与窗同高居中。空墙不够两列宽时不贴。
func _azulejo(house: Hd2dCityHouses.House, upper: Array[Rect2]) -> void:
	if upper.is_empty() or _owner.geometry.art_texture("decal", "ornament") == null:
		return
	var busy: Array[Vector2] = []
	for hole: Rect2 in upper:
		busy.append(Vector2(hole.position.x - 0.5, hole.end.x + 0.5))
	for column: int in house.notches + house.drawn:
		busy.append(
			Vector2(column * _owner.cell_meters - 0.2, (column + 2) * _owner.cell_meters + 0.2)
		)
	if _mesh.shops.has(house):
		var shop_center: float = _mesh.shops[house]
		var shop_half: float = _mesh.shop_size().x * 0.5 + 0.3
		busy.append(Vector2(shop_center - shop_half, shop_center + shop_half))
	busy.sort_custom(func(left: Vector2, right: Vector2) -> bool: return left.x < right.x)
	var best: Vector2 = Vector2.ZERO
	var cursor: float = house.wx0 + 0.3
	busy.append(Vector2(house.wx1 - 0.3, house.wx1 - 0.3))
	for span: Vector2 in busy:
		if span.x - cursor > best.y - best.x:
			best = Vector2(cursor, span.x)
		cursor = maxf(cursor, span.y)
	var columns: int = mini(int((best.y - best.x) / TILE_SIZE), 4)
	if columns < 2:
		return
	var middle: Vector2 = Vector2((best.x + best.y) * 0.5, upper[0].get_center().y)
	var half: Vector2 = Vector2(columns, 2) * TILE_SIZE * 0.5
	_mesh.quad(
		"decal:ornament",
		[
			Vector3(middle.x - half.x, middle.y - half.y, house.wz1 + GAP),
			Vector3(middle.x + half.x, middle.y - half.y, house.wz1 + GAP),
			Vector3(middle.x + half.x, middle.y + half.y, house.wz1 + GAP),
			Vector3(middle.x - half.x, middle.y + half.y, house.wz1 + GAP)
		],
		Vector3.BACK,
		[Color.WHITE],
		[Vector2(0, 2), Vector2(columns, 2), Vector2(columns, 0), Vector2(0, 0)]
	)


## 阳台：楼上第一排里离户中最近、关着的一扇窗前，石板（挑出 BALCONY_OUT）加铁栏杆贴花。
func _balcony(house: Hd2dCityHouses.House, windows: Array[Dictionary], upper: Array[Rect2]) -> void:
	var texture: Texture2D = _owner.geometry.art_texture("decal", "balcony")
	if texture == null or upper.is_empty() or house.storeys < 2:
		return
	var middle: float = (house.wx0 + house.wx1) * 0.5
	var chosen: Rect2 = Rect2()
	for hole: Rect2 in upper:
		if _opened(windows, hole):
			continue
		if (
			chosen.size == Vector2.ZERO
			or absf(hole.get_center().x - middle) < absf(chosen.get_center().x - middle)
		):
			chosen = hole
	if chosen.size == Vector2.ZERO:
		return
	# 板面在楼板高（窗下 BALCONY_BELOW 米，栏杆齐窗台），下沿不低于挑出部件下限；宽不小于 BALCONY_WIDTH。
	var top: float = maxf(
		chosen.position.y - BALCONY_BELOW, _owner.overhang_part_min + BALCONY_SLAB
	)
	var half: float = maxf(chosen.size.x + 0.8, BALCONY_WIDTH) * 0.5
	var left: float = maxf(chosen.get_center().x - half, house.wx0 + 0.1)
	var right: float = minf(chosen.get_center().x + half, house.wx1 - 0.1)
	if right - left < BALCONY_WIDTH - 0.01:
		return
	if Hd2dSceneDesc.flag(_owner.spec, "cumba", false):
		_cumba(house, texture, left, right, top, chosen.end.y + 0.3)
		return
	_mesh.box(
		"flat",
		Vector3(left, top - BALCONY_SLAB, house.wz1),
		Vector3(right, top, house.wz1 + BALCONY_OUT),
		_owner.trim
	)
	_decal("balcony", left, right, top, top + BALCONY_RAIL, house.wz1 + BALCONY_OUT - 0.03)


## 木格栅凸窗（cumba，奥斯曼样式，hd2d-city.md 9.19）：楼上窗前挑出 BALCONY_OUT 米的封闭木盒，
## 正面贴 balcony 贴花（凸窗正视图，UV 取不透明部分），两侧与底面木板，顶上一块屋面材质的小檐。
func _cumba(
	house: Hd2dCityHouses.House,
	texture: Texture2D,
	left: float,
	right: float,
	bottom: float,
	top: float
) -> void:
	var face: float = house.wz1 + BALCONY_OUT
	var wood: Color = Color(0.82, 0.8, 0.78)
	_mesh.box(
		"wall:timber", Vector3(left, bottom, house.wz1), Vector3(right, top, face - 0.02), wood
	)
	var size: Vector2 = Vector2(texture.get_size())
	var art: Rect2 = Rect2(Vector2.ZERO, size)
	var raw: Variant = Hd2dSceneDesc.section(_owner.spec, "openings").get("balcony")
	var box: Array = raw if raw is Array else []
	if box.size() == 4:
		var corner: Vector2 = Vector2(Hd2dCityHouses.real(box[0]), Hd2dCityHouses.real(box[1]))
		art = Rect2(
			corner, Vector2(Hd2dCityHouses.real(box[2]), Hd2dCityHouses.real(box[3])) - corner
		)
	var u0: float = art.position.x / size.x
	var u1: float = art.end.x / size.x
	var v0: float = art.position.y / size.y
	var v1: float = art.end.y / size.y
	_mesh.quad(
		"decal:balcony",
		[
			Vector3(left, bottom, face),
			Vector3(right, bottom, face),
			Vector3(right, top, face),
			Vector3(left, top, face)
		],
		Vector3.BACK,
		[Color.WHITE],
		[Vector2(u0, v1), Vector2(u1, v1), Vector2(u1, v0), Vector2(u0, v0)]
	)
	var tint: Color = house.roof_tint
	tint.a = 1.0
	_mesh.box(
		"roof:%s" % house.roof_key,
		Vector3(left - 0.1, top, house.wz1),
		Vector3(right + 0.1, top + 0.12, face + 0.12),
		tint,
		true
	)


static func _opened(windows: Array[Dictionary], hole: Rect2) -> bool:
	for window: Dictionary in windows:
		var other: Rect2 = window["hole"]
		if other == hole:
			var opened: bool = window["open"]
			return opened
	return false


## 店面雨棚：窗位规划时在底层空墙里占好的一段，雨棚贴花底边离地 SHOP_BOTTOM。
func _shop(house: Hd2dCityHouses.House, center: float) -> void:
	var size: Vector2 = _mesh.shop_size()
	if size.y <= 0.0:
		return
	_decal(
		Hd2dCityHouseMesh.SHOP_DECAL,
		center - size.x * 0.5,
		center + size.x * 0.5,
		SHOP_BOTTOM,
		SHOP_BOTTOM + size.y,
		house.wz1 + GAP
	)
	if Hd2dSceneDesc.flag(_owner.spec, "shop_counter", false):
		_counter(house, center, size.x * 0.8)


## 放下式货台（北欧临街铺面，主导转用户 2026-10-27）：底层店面的下半扇窗板放平当货台，
## 离地 0.75 米、挑出 0.55 米的木板，两头各一根斜撑落在墙脚。
func _counter(house: Hd2dCityHouses.House, center: float, width: float) -> void:
	var left: float = center - width * 0.5
	var right: float = center + width * 0.5
	var face: float = house.wz1
	_mesh.box(
		"wall:timber", Vector3(left, 0.75, face), Vector3(right, 0.81, face + 0.55), Color.WHITE
	)
	for x: float in [left + 0.08, right - 0.14]:
		_mesh.box(
			"wall:timber",
			Vector3(x, 0.35, face),
			Vector3(x + 0.06, 0.75, face + 0.3),
			Color(0.8, 0.78, 0.75)
		)


## 宫殿檐口线脚：檐下 0.15–0.4 米一道浅色线脚，挑出 0.12 米。
func _cornice(house: Hd2dCityHouses.House) -> void:
	_mesh.box(
		"flat",
		Vector3(house.wx0, house.eave - 0.4, house.wz1),
		Vector3(house.wx1, house.eave - 0.15, house.wz1 + 0.12),
		_owner.trim
	)


## 钟楼：方塔（墙材质、户色），塔顶下四面各一个钟窗（暗色），四坡尖顶（屋面材质）。
func _tower(house: Hd2dCityHouses.House) -> void:
	if is_nan(house.tower.x):
		return
	var size: float = _owner.tower_size()
	var half: float = size * 0.5
	var top: float = _owner.tower_top(house)
	var low: Vector3 = Vector3(house.tower.x - half, 0.0, house.tower.y - half)
	var high: Vector3 = Vector3(house.tower.x + half, top, house.tower.y + half)
	var tint: Color = house.wall_tint
	tint.a = 1.0
	_mesh.box("wall:%s" % house.wall_key, low, high, tint)
	var opening: Vector2 = Vector2(minf(1.0, size * 0.35), 1.4)
	var bottom: float = top - 0.5 - opening.y
	for side: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT]:
		var across: Vector3 = Vector3(-side.z, 0.0, side.x) * opening.x * 0.5
		var at: Vector3 = Vector3(house.tower.x, bottom, house.tower.y) + side * (half + 0.01)
		_mesh.quad(
			"flat",
			[
				at - across,
				at + across,
				at + across + Vector3.UP * opening.y,
				at - across + Vector3.UP * opening.y
			],
			side,
			[DARK]
		)
	var spire: float = _owner.tower_spire(house)
	var apex: Vector3 = Vector3(house.tower.x, top + spire, house.tower.y)
	var eave: float = half + 0.15
	var corners: Array[Vector3] = [
		Vector3(-eave, 0, eave),
		Vector3(eave, 0, eave),
		Vector3(eave, 0, -eave),
		Vector3(-eave, 0, -eave)
	]
	var slant: float = sqrt(spire * spire + eave * eave)
	for index: int in 4:
		var a: Vector3 = Vector3(house.tower.x, top, house.tower.y) + corners[index]
		var b: Vector3 = Vector3(house.tower.x, top, house.tower.y) + corners[(index + 1) % 4]
		var normal: Vector3 = (b - a).cross(apex - a).normalized()
		if normal.y < 0.0:
			normal = -normal
		_mesh.quad(
			"roof:%s" % house.roof_key,
			[a, b, apex],
			normal,
			[house.roof_tint],
			[Vector2(0, slant), Vector2(eave * 2.0, slant), Vector2(eave, 0)]
		)


## 正殿山尖上的铁十字：竖杆 1 米，横杆 0.6 米，立在山尖。
func _gable_cross(house: Hd2dCityHouses.House) -> void:
	var apex: float = house.eave + house.slope * (house.wx1 - house.wx0) * 0.5 + _owner.thick
	var x: float = (house.wx0 + house.wx1) * 0.5
	var z: float = house.wz1 - 0.1
	_mesh.box(
		"flat", Vector3(x - 0.05, apex, z - 0.05), Vector3(x + 0.05, apex + 1.0, z + 0.05), IRON
	)
	_mesh.box(
		"flat", Vector3(x - 0.3, apex + 0.6, z - 0.05), Vector3(x + 0.3, apex + 0.7, z + 0.05), IRON
	)
