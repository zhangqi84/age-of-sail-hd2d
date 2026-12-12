class_name Hd2dCityPalaceOttoman
extends RefCounted
## 托普卡帕宫崇敬门的部件（RC-457 第二批，主导 12-06）：门两侧的八角塔（tower.sides 为 8）与门前矮花坛
## （castle.planters）。参照照片：主检出 local/art/rc457_palace_b2/refs/istanbul/参考1_崇敬门正面_双尖塔.jpg。
##
## 高度按门前一屏定：这里玩家能一直走到门口，拉远后的游玩镜头在塔心那一排只看得到约 8 米高
## （线 1 12-06 用 r5 截图拟合），所以塔身、挑檐与尖锥合起来压在这个高度内，整座塔都进画面。
## 几何都并进城堡批次（cap 浅石、slate 铅灰、core 金色塔尖），材质由 Hd2dCityCastle 统一给。

## 塔身八面板厚（米）。
const PANEL: float = 0.3
## 塔顶挑檐：高、挑出（米）。挑檐顶是一圈走道，尖锥收在走道以内，不和雉堞相交（主导 r7：锥底破面）。
const BAND: Vector2 = Vector2(0.45, 0.3)
## 挑檐上的小雉堞：宽、高、厚（米），每面两个。
const CRENEL: Vector3 = Vector3(0.4, 0.4, 0.25)
## 塔脚、塔腰线脚：高、挑出（米）；塔腰在塔身高的这个比例处。
const MOLDING: Vector2 = Vector2(0.22, 0.08)
const WAIST: float = 0.55
## 塔窗：宽、直段高（米）。
const SLIT: Vector2 = Vector2(0.36, 0.55)
## 塔尖：半径、高（米）。
const FINIAL: Vector2 = Vector2(0.08, 0.35)
## 矮墙端头墩：比庭院矮墙高出、比格子内收（米）；压顶石厚、四边挑出（米）。主导 12-07：压顶石与矮墙压顶（厚 0.16）
## 对齐成一条线，墩只略高 0.06 米。
const PIER_RISE: float = 0.06
const PIER_INSET: float = 0.15
const PIER_CAP: Vector2 = Vector2(0.16, 0.05)
## 花坛：石沿高、比格子内收（米）；绿篱高、比石沿内收（米）。
const CURB: Vector2 = Vector2(0.5, 0.1)
const HEDGE: Vector2 = Vector2(0.6, 0.22)


## 塔：sides 为 8 时画八角塔，否则交回 Hd2dCityCastle._tower（圆塔）。
## 八角塔 spec：at（原版格中心）、radius（塔身外接圆半径，米）、height（塔身高）、cone（尖锥高）、
## cone_radius（锥底外接圆半径，默认塔身的 0.7）、window_at（塔身高的比例）。
static func tower(kit: Dictionary, spec: Dictionary, size: float) -> void:
	if int(Hd2dSceneDesc.number(spec, "sides", 0.0)) != 8:
		Hd2dCityCastle._tower(kit, spec, size)
		return
	var spot: Array = Hd2dCityCastle._list(spec, "at")
	if spot.size() < 2:
		return
	var x: float = Hd2dCityCastle._real(spot[0]) * size
	var z: float = Hd2dCityCastle._real(spot[1]) * size
	var center: Vector3 = Vector3(x, 0.0, z)
	var radius: float = Hd2dSceneDesc.number(spec, "radius", 1.6)
	var tall: float = Hd2dSceneDesc.number(spec, "height", 4.8)
	var cone: float = Hd2dSceneDesc.number(spec, "cone", 2.8)
	var foot: float = Hd2dSceneDesc.number(spec, "cone_radius", radius * 0.7)
	if not Hd2dMeshCheck.span_ok(radius, tall, "八角塔"):
		return
	var cap: Hd2dMeshBatch = Hd2dCityCastle._b(kit, "cap")
	_prism(cap, Vector3(center.x, tall * 0.5, center.z), radius, Vector2(tall, PANEL))
	# 塔脚、塔腰两道线脚（主导 r7：塔身要读得出是八角塔，不和城墙连成一片）。
	var ring: Vector2 = Vector2(MOLDING.x, MOLDING.y + PANEL)
	for height: float in [MOLDING.x * 0.5 + 0.1, tall * WAIST]:
		_prism(cap, Vector3(center.x, height, center.z), radius + MOLDING.y, ring)
	var band: float = tall + BAND.x * 0.5
	var outside: float = radius + BAND.y
	_prism(cap, Vector3(center.x, band, center.z), outside, Vector2(BAND.x, BAND.y + PANEL))
	var step: float = TAU / 8.0
	# 挑檐顶的走道面：八角薄板（CylinderMesh 八段转半格，边与塔身各面对齐）。
	var floor: CylinderMesh = CylinderMesh.new()
	floor.top_radius = outside
	floor.bottom_radius = outside
	floor.height = 0.06
	floor.radial_segments = 8
	floor.rings = 1
	var walk: Vector3 = center + Vector3.UP * (tall + BAND.x - 0.03)
	cap.append(floor, Transform3D(Basis(Vector3.UP, step * 0.5), walk))
	var outer: float = outside * cos(step * 0.5) - CRENEL.z * 0.5
	var edge: float = 2.0 * outside * sin(step * 0.5)
	for side: int in 8:
		var angle: float = step * side
		var out: Vector3 = Vector3(sin(angle), 0.0, cos(angle))
		var along: Vector3 = Vector3(cos(angle), 0.0, -sin(angle))
		for share: float in [-0.25, 0.25]:
			var spot_at: Vector3 = center + out * outer + along * edge * share
			cap.append(
				Hd2dCityCastle._cube(CRENEL),
				Transform3D(
					Basis(Vector3.UP, angle),
					spot_at + Vector3.UP * (tall + BAND.x + CRENEL.y * 0.5)
				)
			)
	var base: float = tall + BAND.x
	_pyramid(Hd2dCityCastle._b(kit, "slate"), center + Vector3.UP * base, foot, cone)
	var tip: CylinderMesh = CylinderMesh.new()
	tip.top_radius = 0.0
	tip.bottom_radius = FINIAL.x
	tip.height = FINIAL.y
	tip.radial_segments = 6
	tip.rings = 1
	var finial: Vector3 = center + Vector3.UP * (base + cone + FINIAL.y * 0.5 - 0.05)
	Hd2dCityCastle._b(kit, "core").append(tip, Transform3D(Basis(), finial))
	var front: Vector3 = (
		center + Vector3(0.0, 0.0, radius * cos(step * 0.5) + Hd2dCityCastle.FACE_GAP)
	)
	# 塔窗（主导 r7）：小而深的尖顶窗，窗心在塔身高 window_at 处，挨着挑檐下沿。
	var dark: Hd2dMeshBatch = Hd2dCityCastle._b(kit, "dark")
	for share: float in Hd2dCityCastle._shares(spec, "window_at", 0.78):
		var at: Vector3 = front + Vector3.UP * tall * share
		Hd2dCityCastle._box(dark, at, Vector3(SLIT.x, SLIT.y, 0.04))
		Hd2dCityCastle._half_disc(dark, at + Vector3.UP * SLIT.y * 0.5, SLIT.x * 0.5)


## 八角棱柱的侧面：八块平板（朝向 0°＝正南），at 中心（含高度一半），radius 外接圆半径，shape：x 高、y 板厚。
static func _prism(batch: Hd2dMeshBatch, at: Vector3, radius: float, shape: Vector2) -> void:
	var step: float = TAU / 8.0
	var apothem: float = radius * cos(step * 0.5)
	var width: float = 2.0 * radius * sin(step * 0.5) + 0.02
	if not Hd2dMeshCheck.size_ok(Vector3(width, shape.x, shape.y), "八角塔面板"):
		return
	for side: int in 8:
		var angle: float = step * side
		var out: Vector3 = Vector3(sin(angle), 0.0, cos(angle))
		batch.append(
			Hd2dCityCastle._cube(Vector3(width, shape.x, shape.y)),
			Transform3D(Basis(Vector3.UP, angle), at + out * (apothem - shape.y * 0.5))
		)


## 八角尖锥：八块三角板（PrismMesh 三角在 xy 平面、尖朝上），底边在 base 高度、外接圆半径 radius，高 height。
static func _pyramid(batch: Hd2dMeshBatch, base: Vector3, radius: float, height: float) -> void:
	var step: float = TAU / 8.0
	var apothem: float = radius * cos(step * 0.5)
	var width: float = 2.0 * radius * sin(step * 0.5) + 0.04
	var slant: float = sqrt(apothem * apothem + height * height)
	var lean: float = atan2(apothem, height)
	if not Hd2dMeshCheck.size_ok(Vector3(width, slant, 0.08), "八角尖锥"):
		return
	var face: PrismMesh = PrismMesh.new()
	face.left_to_right = 0.5
	face.size = Vector3(width, slant, 0.08)
	for side: int in 8:
		var angle: float = step * side
		var out: Vector3 = Vector3(sin(angle), 0.0, cos(angle))
		var turn: Basis = Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, -lean)
		var up: Vector3 = turn * Vector3.UP
		batch.append(face, Transform3D(turn, base + out * apothem + up * slant * 0.5))


## 门前花坛：castle.planters 每项 rect（原版格）、tree。原版门前两排柱子格（第 17 行 2×1、第 22 行 2×3），原先
## 是素方墩与“白墙＋灰色四坡顶”的方块，主导 12-06 要成套的矮东西；试过柱廊（r6），拱与后墙同色只剩一片影子，
## 改成石砌花坛：花坛沿加一丛修剪绿篱，tree 为真时中间再栽一棵柏树（与前庭柏树庭院成套）。走格不动。
static func planters(kit: Dictionary, castle: Dictionary, size: float) -> void:
	var cap: Hd2dMeshBatch = Hd2dCityCastle._b(kit, "cap")
	var leaf: Hd2dMeshBatch = Hd2dCityCastle._b(kit, "leaf")
	for item: Variant in Hd2dCityCastle._list(castle, "planters"):
		var spec: Dictionary = item if item is Dictionary else {}
		var bed: Rect2 = Hd2dCityCastle._meters(Hd2dCityCastle._rect(spec, "rect"), size)
		if bed.size.x <= 0.0:
			continue
		var middle: Vector2 = bed.get_center()
		var curb: Vector2 = bed.size - Vector2.ONE * CURB.y * 2.0
		Hd2dCityPalaceParts._solid(
			cap, Vector3(middle.x, CURB.x * 0.5, middle.y), Vector3(curb.x, CURB.x, curb.y), "花坛沿"
		)
		var hedge: Vector2 = curb - Vector2.ONE * HEDGE.y * 2.0
		Hd2dCityPalaceParts._solid(
			leaf,
			Vector3(middle.x, CURB.x + HEDGE.x * 0.5 - 0.05, middle.y),
			Vector3(hedge.x, HEDGE.x, hedge.y),
			"花坛绿篱"
		)
		if Hd2dSceneDesc.flag(spec, "tree", false):
			_cypress(kit, Vector3(middle.x, CURB.x, middle.y))
	for item: Variant in Hd2dCityCastle._list(castle, "end_piers"):
		var spec: Dictionary = item if item is Dictionary else {}
		_end_pier(kit, spec, size)


## 矮墙端头墩（RC-455，主导 12-07 选 3）：原版王宫南面 z34、z36–38 的柱子格原来立成 3.2 米白色素方墩，像截断的
## 墙头；这些格在分户之后并进王宫段（Hd2dCityCastleExtras.pier_cells），改成与柏树庭院矮墙同高的端头墩，上加一块压顶石，材质跟矮墙（paint）。走格不变。
## 也用于王宫区以外独立戳在街上的单格高柱（RC-455，主导 12-07：形体本身扎眼，压成约 1.1 米的矮墙墩、带压顶石、
## 不要屋顶；这几城都有王宫段，格在分户之后并进王宫段，墩用王宫石材）。spec：rect（原版格）、paint、height（墩身高，米，
## 缺省与柏树庭院矮墙齐）。
static func _end_pier(kit: Dictionary, spec: Dictionary, size: float) -> void:
	var area: Rect2 = Hd2dCityCastle._meters(Hd2dCityCastle._rect(spec, "rect"), size)
	if not area.has_area():
		return
	var body: Vector2 = area.size - Vector2.ONE * PIER_INSET * 2.0
	var middle: Vector2 = area.get_center()
	var high: float = Hd2dSceneDesc.number(
		spec, "height", Hd2dCityPalaceParts.GARDEN_WALL.x + PIER_RISE
	)
	var wall: Hd2dMeshBatch = Hd2dCityCastle._b(kit, Hd2dCityCastle._paint_part(kit, spec, "stone"))
	Hd2dCityPalaceParts._solid(
		wall, Vector3(middle.x, high * 0.5, middle.y), Vector3(body.x, high, body.y), "矮墙端头墩"
	)
	var top: Vector2 = body + Vector2.ONE * PIER_CAP.y * 2.0
	Hd2dCityPalaceParts._solid(
		Hd2dCityCastle._b(kit, "cap"),
		Vector3(middle.x, high + PIER_CAP.x * 0.5, middle.y),
		Vector3(top.x, PIER_CAP.x, top.y),
		"端头墩压顶石"
	)


## 一棵柏树（与 Hd2dCityPalaceParts 花园里的柏树同形）：foot 树脚。
static func _cypress(kit: Dictionary, foot: Vector3) -> void:
	var trunk: CylinderMesh = CylinderMesh.new()
	trunk.top_radius = Hd2dCityPalaceParts.TRUNK.x
	trunk.bottom_radius = Hd2dCityPalaceParts.TRUNK.x * 1.3
	trunk.height = Hd2dCityPalaceParts.TRUNK.y
	trunk.radial_segments = 6
	trunk.rings = 1
	Hd2dCityCastle._b(kit, "wood").append(
		trunk, Transform3D(Basis(), foot + Vector3.UP * Hd2dCityPalaceParts.TRUNK.y * 0.5)
	)
	var crown: SphereMesh = SphereMesh.new()
	crown.radius = Hd2dCityPalaceParts.CROWN
	crown.height = Hd2dCityPalaceParts.CROWN * 1.8
	crown.radial_segments = 10
	crown.rings = 6
	var shape: Vector3 = Hd2dCityPalaceParts.CYPRESS
	var lift: float = Hd2dCityPalaceParts.TRUNK.y * 0.5 + Hd2dCityPalaceParts.CROWN * shape.y * 0.9
	Hd2dCityCastle._b(kit, "conifer").append(
		crown, Transform3D(Basis.from_scale(shape), foot + Vector3.UP * lift)
	)
