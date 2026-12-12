# RC-051 第二轮 c（用户 2026-11-22：伊斯坦布尔“再改一轮地面和空墙”；主导硬约束：补的窗不能像贴纸——窗台对齐
# 同户已有窗、大小与同户窗一致、间隔均匀，拿不准的墙不补）：成簇两端外沿的侧墙（west_open、east_open）原来整面
# 无窗。分户规则写了 side_windows 的样式（奥斯曼）在朝街的侧墙上按同户正面各排的窗台高与窗尺寸补窗，各排共用
# 列位、沿进深均分。窗、窗洞侧壁与窗框沿用 Hd2dCityHouseMesh 的正面画法，画时把网格的 xform 设成侧墙坐标系。
class_name Hd2dCitySideWindows
extends RefCounted


## 一侧（side 为 -1 西、1 东）补的窗，墙面局部坐标（同正面：u 沿墙、v 高度，见 frame）。
## 不补：规则没写、非民居、不是簇的外沿、进深不足 min_depth、墙外不全是空地（贴着别的盒体或出图）、
## 正面一扇窗也没有（没有可对齐的窗台线）。列数 floor(进深 / pitch) 限 1..max，窗边离两头墙角不少于 margin。
static func layout(
	mesh: Hd2dCityHouseMesh, house: Hd2dCityHouses.House, side: int, front: Array[Dictionary]
) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var spec: Dictionary = Hd2dSceneDesc.section(mesh._owner.spec, "side_windows")
	var open: bool = house.west_open if side < 0 else house.east_open
	var depth: float = house.wz1 - house.wz0
	if spec.is_empty() or house.kind != &"house" or not open or front.is_empty():
		return found
	if depth < Hd2dSceneDesc.number(spec, "min_depth", 3.0) or not faces_street(mesh, house, side):
		return found
	# 同户正面各排：窗台高 → 窗洞尺寸（取每排第一扇）。
	var rows: Dictionary = {}
	for window: Dictionary in front:
		var hole: Rect2 = window["hole"]
		var sill: float = snappedf(hole.position.y, 0.01)
		if not rows.has(sill):
			rows[sill] = [hole.size, window["ground"]]
	var widest: float = 0.0
	for key: Variant in rows:
		var row: Array = rows[key]
		var size: Vector2 = row[0]
		widest = maxf(widest, size.x)
	var margin: float = Hd2dSceneDesc.number(spec, "margin", 0.6)
	var pitch: float = Hd2dSceneDesc.number(spec, "pitch", 2.2)
	var count: int = clampi(floori(depth / pitch), 1, int(Hd2dSceneDesc.number(spec, "max", 2)))
	while count > 0 and depth / count * 0.5 - widest * 0.5 < margin:
		count -= 1
	var sills: Array = rows.keys()
	sills.sort()
	for index: int in count:
		var along: float = house.wz0 + depth * (index + 0.5) / count
		var center: float = along if side < 0 else -along
		for key: Variant in sills:
			var sill: float = key
			var row: Array = rows[key]
			var size: Vector2 = row[0]
			found.append(
				{
					"hole": Rect2(center - size.x * 0.5, sill, size.x, size.y),
					"ground": row[1],
					"open": false,
					"order": 100 + found.size()
				}
			)
	return found


## 侧墙外紧邻的一列格（西侧 x0-1、东侧 x1）在墙的进深范围内都在图内且都不是盒体：墙朝街，看得见。
static func faces_street(mesh: Hd2dCityHouseMesh, house: Hd2dCityHouses.House, side: int) -> bool:
	var geometry: Hd2dCityGeometry = mesh._owner.geometry
	var column: int = house.x0 - 1 if side < 0 else house.x1
	if column < 0 or column >= geometry.map.width:
		return false
	for z: int in range(house.z0, house.z1):
		if geometry.is_solid(Vector2i(column, z)):
			return false
	return true


## 侧墙坐标系：把正面画法的局部坐标（u 沿墙、v 高、z 朝外，墙面在 z = wz1）转到侧墙上。西墙 u 为世界 z、
## 朝 -x；东墙 u 为负的世界 z、朝 +x（都是绕竖轴的转动，面的朝向与绕序不变）。
static func frame(house: Hd2dCityHouses.House, side: int) -> Transform3D:
	if side < 0:
		return Transform3D(
			Basis(Vector3(0, 0, 1), Vector3.UP, Vector3(-1, 0, 0)),
			Vector3(house.wx0 + house.wz1, 0.0, 0.0)
		)
	return Transform3D(
		Basis(Vector3(0, 0, -1), Vector3.UP, Vector3(1, 0, 0)),
		Vector3(house.wx1 - house.wz1, 0.0, 0.0)
	)


## 侧墙（Hd2dCityHouseMesh._wall 从 wz0 画到 wz1）上要留出的窗洞：沿墙位置从 wz0 量起。
static func wall_holes(
	side: int, house: Hd2dCityHouses.House, windows: Array[Dictionary]
) -> Array[Rect2]:
	var holes: Array[Rect2] = []
	for window: Dictionary in windows:
		var hole: Rect2 = window["hole"]
		var start: float = hole.position.x if side < 0 else -hole.end.x
		holes.append(Rect2(start - house.wz0, hole.position.y, hole.size.x, hole.size.y))
	return holes


## 按正面画法画侧墙上的窗（窗洞侧壁、窗板或贴花、窗框），画完把 xform 复原。
static func draw(
	mesh: Hd2dCityHouseMesh, house: Hd2dCityHouses.House, side: int, windows: Array[Dictionary]
) -> void:
	if windows.is_empty():
		return
	mesh.xform = frame(house, side)
	for window: Dictionary in windows:
		mesh._window(house, window)
	mesh.xform = Transform3D.IDENTITY
