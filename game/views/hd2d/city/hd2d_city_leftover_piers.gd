# 独立高柱压成矮墙墩（RC-478，RC-455 后续，用户 2026-12-07 看样张定“统一改矮墩”）：分户没接管的留存格里，紧贴
# 某户、一格宽的高窄墙（Hd2dCityBoxes._strip）、不嵌在实心体之间（_embedded 为假）的格，原样立成 3.2 米白墙红瓦方柱
# 戳在街上；分户规则写了 leftover_pier 段（南欧）时改成矮墙墩：墩身用所贴户的墙面材质，上加一块压顶石，没有屋顶。
# 与换材质不同，顶面与相邻留存盒连成一条（_joined）的也压（那不勒斯 (78,23) 样张，主导 12-07：与普查 30 处同口径）。
# 只换画面，碰撞与走格照原版不动；立面底行落在墩格上的门窗贴花随柱去掉（Hd2dCityHouses.covers_face）。
class_name Hd2dCityLeftoverPiers
extends RefCounted

## 墩身比格子四边内收（米）；压顶石：厚、比墩身四边挑出（米）。与王宫段矮墙墩（Hd2dCityPalaceOttoman）同尺寸。
const INSET: float = Hd2dCityPalaceOttoman.PIER_INSET
const CAP: Vector2 = Hd2dCityPalaceOttoman.PIER_CAP


## 本城压成矮墩的格 → 所贴的户（贴着几户时取先分出的那户）；分户规则没有 leftover_pier 段时为空。
## 分户与留存格压低之后调用（Hd2dCityHouses.lower_leftovers 末尾）。
static func cells(geometry: Hd2dCityGeometry) -> Dictionary:
	var found: Dictionary = {}
	if Hd2dSceneDesc.section(geometry.houses.spec, "leftover_pier").is_empty():
		return found
	var attached: Dictionary = Hd2dCityLeftoverBoxes.owners(geometry)
	for cell: Vector2i in attached.keys():
		if Hd2dCityBoxes._strip(geometry, cell) and not Hd2dCityBoxes._embedded(geometry, cell):
			found[cell] = attached[cell]
	return found


## 矮墩网格（户网格 Hd2dCityHouseMesh.build 在各户之后调用）：墩身四面直接用所贴户的墙面画法（_wall：同一个
## wall:<键> 材质实例、同一套墙脚带与离地压暗、顶点色乘户的 wall_tint），与旁边那户同样的墙面（主导 12-07：墩身与
## 相邻户墙同朝向受光面平均色各通道差不超过 6）；压顶石为 wall:<leftover_pier.cap> 石材方块，不乘色调。
static func draw(mesh: Hd2dCityHouseMesh, owner: Hd2dCityHouses) -> void:
	if owner.piers.is_empty():
		return
	var rule: Dictionary = Hd2dSceneDesc.section(owner.spec, "leftover_pier")
	var high: float = Hd2dSceneDesc.number(rule, "height", 1.1)
	var cap: String = "wall:" + Hd2dSceneDesc.text(rule, "cap", "")
	var size: float = owner.geometry.cell_size
	var none: Array[Rect2] = []
	var order: Array[Vector2i] = []
	for cell: Vector2i in owner.piers.keys():
		order.append(cell)
	order.sort_custom(_before)
	for cell: Vector2i in order:
		var house: Hd2dCityHouses.House = owner.piers[cell]
		var wall: String = "wall:%s" % house.wall_key
		mesh._chunk = (
			"%d_%d" % [cell.x / Hd2dCityGeometry.CHUNK_CELLS, cell.y / Hd2dCityGeometry.CHUNK_CELLS]
		)
		var low: Vector2 = Vector2(cell) * size + Vector2.ONE * INSET
		var top: Vector2 = Vector2(cell + Vector2i.ONE) * size - Vector2.ONE * INSET
		var nw: Vector2 = low
		var ne: Vector2 = Vector2(top.x, low.y)
		var sw: Vector2 = Vector2(low.x, top.y)
		mesh._wall(house, wall, nw, ne, Vector3.FORWARD, none, high)
		mesh._wall(house, wall, nw, sw, Vector3.LEFT, none, high)
		mesh._wall(house, wall, ne, top, Vector3.RIGHT, none, high)
		mesh._wall(house, wall, sw, top, Vector3.BACK, none, high)
		mesh.box(
			cap,
			Vector3(low.x - CAP.y, high, low.y - CAP.y),
			Vector3(top.x + CAP.y, high + CAP.x, top.y + CAP.y),
			Color.WHITE
		)


static func _before(a: Vector2i, b: Vector2i) -> bool:
	return a.y < b.y or (a.y == b.y and a.x < b.x)
