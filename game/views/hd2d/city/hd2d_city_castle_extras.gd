# RC-457 王宫的“宫”字部件（docs/art/hd2d-city-palace-castle.md 第 6 节设计依据，主导 2026-12-05 真实王宫调研）：
# 主楼四角小塔与穹顶（伦敦白塔）、大厅砖烟囱、门楼都铎凸窗、阶梯山墙（阿姆斯特丹参照 Muiderslot）、
# 圆塔圆锥顶、前庭棱堡顶的炮。几何都并进 Hd2dCityCastle 的批次（kit），材质由它统一给。从 Hd2dCityCastle 拆出。
class_name Hd2dCityCastleExtras
extends RefCounted

## 主楼角塔：半径、比主楼高出（米）、穹顶高（米）。
const TURRET: Vector3 = Vector3(1.2, 2.4, 1.6)
## 烟囱：截面边长、高出屋脊（米）。
const CHIMNEY: Vector2 = Vector2(0.7, 1.4)
## 阶梯山墙每侧台阶数、墙厚（米）。
const GABLE_STEPS: int = 4
const GABLE_THICK: float = 0.35
## 炮：炮管长、半径，炮架尺寸（米）。
const BARREL: Vector2 = Vector2(2.4, 0.26)
const CARRIAGE: Vector3 = Vector3(1.0, 0.5, 1.7)
## 炮轮：半径、厚（米）。
const WHEEL: Vector2 = Vector2(0.45, 0.14)
## 城堡网格批次名（Hd2dCityCastle.build 逐个建 Hd2dMeshBatch），空格分隔。
const BATCHES: String = (
	"stone glass dark wood fire core pole flag cap roof slate chimney "
	+ "white banner window slit gate leaf recess pane fruit garden_ground "
	+ "conifer apron stripe"
)
## 门洞外的大拱龛：拱圈厚、凸出墙面（米），拱圈分段数。
const ARCH: Vector2 = Vector2(0.45, 0.22)
const ARCH_SEGMENTS: int = 11
## 主楼角塔穹顶上的旗：杆高、旗面（米）。
const TURRET_POLE: float = 1.6
const TURRET_FLAG: Vector2 = Vector2(1.1, 0.7)


## 主楼四角小塔：角上圆柱高出主楼 rise，顶上一个 dome 高的穹顶，穹顶上插旗。spec 给 radius、rise、dome（米），
## 缺的取 TURRET（主导 r8：伦敦门前一屏上沿在主楼面上只到约 8.7 米，穹顶要压在这以内）。
static func turrets(kit: Dictionary, area: Rect2, tall: float, spec: Dictionary) -> void:
	var radius: float = Hd2dSceneDesc.number(spec, "radius", TURRET.x)
	var rise: float = Hd2dSceneDesc.number(spec, "rise", TURRET.y)
	var height: float = Hd2dSceneDesc.number(spec, "dome", TURRET.z)
	for corner: Vector2 in [
		area.position,
		Vector2(area.end.x, area.position.y),
		Vector2(area.position.x, area.end.y),
		area.end
	]:
		var inward: Vector2 = (area.get_center() - corner).sign() * radius * 0.4
		var base: Vector3 = Vector3(corner.x + inward.x, 0.0, corner.y + inward.y)
		Hd2dCityCastle._cylinder(kit, base, radius, tall + rise)
		var dome: SphereMesh = SphereMesh.new()
		dome.radius = radius + 0.1
		dome.height = height * 2.0
		dome.is_hemisphere = true
		dome.radial_segments = 16
		dome.rings = 6
		var top: Vector3 = base + Vector3.UP * (tall + rise)
		Hd2dCityCastle._b(kit, "slate").append(dome, Transform3D(Basis(), top))
		Hd2dCityCastle._flag(kit, top + Vector3.UP * height, TURRET_POLE, TURRET_FLAG)


## 屋脊上的砖烟囱（x 为原版格）：从墙顶起到屋脊以上 CHIMNEY.y。
static func chimneys(kit: Dictionary, area: Rect2, tall: float, ridge: float, xs: Array) -> void:
	var height: float = ridge + CHIMNEY.y
	for x: Variant in xs:
		var at: Vector3 = Vector3(Hd2dCityCastle._real(x), tall + height * 0.5, area.get_center().y)
		Hd2dCityCastle._box(
			Hd2dCityCastle._b(kit, "chimney"), at, Vector3(CHIMNEY.x, height, CHIMNEY.x)
		)


## 门楼都铎凸窗：南面凸出的石匣，下有托座、上有压檐，正面一组 count 扇窗（默认三联）。
## spec：width、height、depth、bottom（米）、count。
static func oriel(kit: Dictionary, middle: float, face: float, spec: Dictionary) -> void:
	var width: float = Hd2dSceneDesc.number(spec, "width", 2.6)
	var height: float = Hd2dSceneDesc.number(spec, "height", 1.6)
	var depth: float = Hd2dSceneDesc.number(spec, "depth", 0.6)
	var bottom: float = Hd2dSceneDesc.number(spec, "bottom", 4.4)
	var stone: Hd2dMeshBatch = Hd2dCityCastle._b(kit, "stone")
	var cap: Hd2dMeshBatch = Hd2dCityCastle._b(kit, "cap")
	var center: Vector3 = Vector3(middle, bottom + height * 0.5, face + depth * 0.5)
	Hd2dCityCastle._box(stone, center, Vector3(width, height, depth))
	Hd2dCityCastle._box(
		cap,
		Vector3(middle, bottom - 0.25, face + depth * 0.35),
		Vector3(width * 0.7, 0.5, depth * 0.7)
	)
	Hd2dCityCastle._box(
		cap,
		Vector3(middle, bottom + height + 0.1, face + depth * 0.5),
		Vector3(width + 0.2, 0.2, depth + 0.15)
	)
	var count: int = maxi(1, roundi(Hd2dSceneDesc.number(spec, "count", 3.0)))
	var scale: float = Hd2dSceneDesc.number(spec, "window_scale", 0.55)
	for index: int in count:
		var x: float = middle + width * ((index + 0.5) / count - 0.5)
		var spot: Vector3 = Vector3(
			x, bottom + height * 0.55, face + depth + Hd2dCityCastle.FACE_GAP
		)
		Hd2dCityCastle._window(kit, spot, Vector3.BACK, scale)


## 门洞外的大拱龛（主导 r7：门楼读成“楼”）：两侧壁柱从地面到 spring，上面一道半圆拱圈，内半径 inner，
## 都用垛口石材、凸出墙面 ARCH.y；拱圈外径约为门宽的 1.6 倍。返回拱顶外沿高度。
static func arch(
	kit: Dictionary, middle: float, face: float, inner: float, spring: float, point: float = 0.0
) -> float:
	var cap: Hd2dMeshBatch = Hd2dCityCastle._b(kit, "cap")
	var outer: float = inner + ARCH.x
	var z: float = face + ARCH.y * 0.5
	for x: float in [middle - inner - ARCH.x * 0.5, middle + inner + ARCH.x * 0.5]:
		Hd2dCityCastle._box(cap, Vector3(x, spring * 0.5, z), Vector3(ARCH.x, spring, ARCH.y))
	# point 大于 0：双心尖拱（伊斯坦布尔），两段圆弧圆心在拱脚线上离中线 point×inner，与门扇同心（Hd2dCityPalaceGate）。
	var shift: float = point * inner
	var ring: float = inner + shift + ARCH.x * 0.5
	var top: float = acos(clampf(shift / ring, -1.0, 1.0))
	# 每段：x 圆心、y 起角、z 止角；半圆仍是一段 ARCH_SEGMENTS 块（与第一批定稿一致）。
	var arcs: Array[Vector3] = [Vector3(middle, 0.0, PI)]
	if shift > 0.0:
		arcs = [Vector3(middle - shift, 0.0, top), Vector3(middle + shift, PI - top, PI)]
	for arc: Vector3 in arcs:
		var count: int = maxi(2, roundi(ARCH_SEGMENTS * (arc.z - arc.y) / PI))
		var step: float = (arc.z - arc.y) / count
		var piece: float = step * ring + 0.06
		for index: int in count:
			var angle: float = arc.y + step * (index + 0.5)
			var spot: Vector3 = Vector3(arc.x + cos(angle) * ring, spring + sin(angle) * ring, z)
			var turn: Basis = Basis(Vector3.BACK, angle - PI * 0.5)
			cap.append(
				Hd2dCityCastle._cube(Vector3(piece, ARCH.x, ARCH.y)), Transform3D(turn, spot)
			)
	return spring + Hd2dCityPalaceGate.rise(0.0, outer, shift / outer)


## 阶梯山墙屋顶（阿姆斯特丹）：方块宽分成 count 段，每段一座南北向屋脊的双坡顶，南面一堵 GABLE_STEPS 级的阶梯山墙。
static func stepped_gables(
	kit: Dictionary, area: Rect2, tall: float, ridge: float, count: int
) -> void:
	var width: float = area.size.x / count
	var stone: Hd2dMeshBatch = Hd2dCityCastle._b(kit, "stone")
	var cap: Hd2dMeshBatch = Hd2dCityCastle._b(kit, "cap")
	for index: int in count:
		var middle: float = area.position.x + width * (index + 0.5)
		var roof: PrismMesh = PrismMesh.new()
		roof.size = Vector3(width + 0.1, ridge, area.size.y - GABLE_THICK)
		var place: Vector3 = Vector3(
			middle, tall + ridge * 0.5, area.get_center().y - GABLE_THICK * 0.5
		)
		Hd2dCityCastle._b(kit, "roof").append(roof, Transform3D(Basis(), place))
		var step: float = ridge / GABLE_STEPS
		var face: float = area.end.y - GABLE_THICK * 0.5
		for level: int in GABLE_STEPS:
			var span: float = width * (1.0 - float(level) / GABLE_STEPS)
			var at: Vector3 = Vector3(middle, tall + step * (level + 0.5), face)
			Hd2dCityCastle._box(stone, at, Vector3(span, step, GABLE_THICK))
			var lip: Vector3 = Vector3(middle, tall + step * (level + 1) + 0.05, face)
			Hd2dCityCastle._box(cap, lip, Vector3(span + 0.1, 0.1, GABLE_THICK + 0.1))


## 圆塔圆锥顶（阿姆斯特丹，参照 Muiderslot）：底比塔身宽出一圈檐，顶上可插旗。
static func cone(
	kit: Dictionary, center: Vector3, radius: float, tall: float, height: float
) -> void:
	var roof: CylinderMesh = CylinderMesh.new()
	roof.top_radius = 0.05
	roof.bottom_radius = radius + 0.2
	roof.height = height
	roof.radial_segments = Hd2dCityCastle.ROUND_SEGMENTS
	roof.rings = 1
	var place: Vector3 = center + Vector3.UP * (tall + height * 0.5)
	Hd2dCityCastle._b(kit, "slate").append(roof, Transform3D(Basis(), place))
	# 锥顶下一圈浅色石檐口（主导 r7：阿姆斯特丹太暗太素）。
	var eave: CylinderMesh = CylinderMesh.new()
	eave.top_radius = radius + 0.25
	eave.bottom_radius = radius + 0.25
	eave.height = 0.3
	eave.radial_segments = Hd2dCityCastle.ROUND_SEGMENTS
	eave.rings = 1
	eave.cap_top = false
	eave.cap_bottom = false
	var rim: Vector3 = center + Vector3.UP * (tall - 0.1)
	Hd2dCityCastle._b(kit, "cap").append(eave, Transform3D(Basis(), rim))


## 门楼立雉堞的边：gate.merlon_sides 写了就按它（伊斯坦布尔只立南边，主导 12-06：北边那排从门楼顶上又露出一排，
## 像叠了两层垛口）；没写时南北两边，merlons 写 false 的门楼（里斯本河岸宫）不立。
static func merlon_sides(gate: Dictionary) -> Array[String]:
	var result: Array[String] = []
	if not Hd2dSceneDesc.flag(gate, "merlons", true):
		return result
	var given: Array = Hd2dCityCastle._list(gate, "merlon_sides")
	if given.is_empty():
		return ["south", "north"] as Array[String]
	for side: Variant in given:
		result.append(str(side))
	return result


## castle.end_piers 各 rect 里的实心格（裁段里按原点平移、只留段内的格）。这些格不写进 claim，分户之后才并进王宫段。
static func pier_cells(geometry: Hd2dCityGeometry, spec: Dictionary) -> Dictionary:
	var found: Dictionary = {}
	var origin: Vector2i = Hd2dCityCastle._origin(geometry)
	var bounds: Rect2i = Rect2i(0, 0, geometry.map.width, geometry.map.height)
	for item: Variant in Hd2dCityCastle._list(Hd2dCityCastle.rules(spec), "end_piers"):
		var pier: Dictionary = item if item is Dictionary else {}
		var rect: Rect2i = Hd2dCityCastle._rect(pier, "rect")
		for z: int in range(rect.position.y, rect.end.y):
			for x: int in range(rect.position.x, rect.end.x):
				var cell: Vector2i = Vector2i(x, z) - origin
				if bounds.has_point(cell) and geometry.is_solid(cell):
					found[cell] = true
	return found
