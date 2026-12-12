# docs/art/prop-models.md：城市道具低模（主导 2026-10-26 转用户要求：道具有纸片感，公告板全部改 3D）。
# 每件道具用引擎基本几何体（长方体、台体、球、圆环、三棱柱）拼成，底面中心落在格心，朝南（+z）为正面；
# 按 16×16 格分块、按材质合批成网格（Hd2dMeshBatch）。贴图走与墙相同的世界坐标平铺材质
# hd2d:city:{r}:mat:prop_{材质}（缺图时用底色）；水面、花朵只用纯色。圆形件段数随画质档位：低档 6 段，其余 10 段。
# 只读几何的公有查询，不抽随机：朝向按格坐标散列。
class_name Hd2dCityPropModels
extends RefCounted

## 材质 → 缺图时的底色（docs/art/prop-models.md 第 3 节）。
const BASE: Dictionary = {
	"wood": Color("#8a5a32"),
	"iron": Color("#3c3c42"),
	"stone": Color("#b3ad9f"),
	"rope": Color("#8f7348"),
	"cloth": Color("#d8c9a0"),
	"clay": Color("#b8643c"),
	"plaster": Color("#e8e0d0"),
	"leaf": Color("#4f7a3a"),
	"leaf_dark": Color("#3a5c2c"),
	"leaf_olive": Color("#62623a"),
	"leaf_olive_dark": Color("#47452a"),
	"bark": Color("#6b5a48"),
	"baobab_bark": Color("#8c7b66"),
	"water": Color("#4a7a9a"),
	"bloom": Color("#c83a32"),
	"brass": Color("#b8873a"),
	"rug": Color("#8a2e2a"),
	"rug_hang": Color("#8a2e2a"),
	"rug_roll": Color("#8a2e2a"),
	"date": Color("#a85a24"),
	"palm_bark": Color("#7e705e"),
	"frond": Color("#5a8238"),
	"frond_dark": Color("#3f6325"),
	"nut_a": Color("#6b6a2e"),
	"nut_b": Color("#7a5a2c"),
}
## 没有自己贴图时借用的贴图与乘色（树木，docs/art/prop-models.md 第 5 节）：暗叶用叶贴图压暗，树皮用木纹压灰。
const BORROW: Dictionary = {
	"leaf_dark": ["prop_leaf", Color(0.68, 0.74, 0.66)],
	"bark": ["prop_wood", Color(0.78, 0.74, 0.7)],
	"baobab_bark": ["prop_wood", Color(0.98, 0.9, 0.82)],
	"frond_dark": ["prop_frond", Color(0.7, 0.76, 0.66)],
	# 挂毯、毯卷专用花纹未入库时借地毯原图（画面同改前）
	"rug_hang": ["prop_rug", Color.WHITE],
	"rug_roll": ["prop_rug", Color.WHITE]
}
## 只用纯色、不找贴图的材质。
## 枯色灌木（印度，leaf_olive*）：借叶贴图乘色压不成橄榄色，用纯色。
const FLAT: Array[String] = [
	"water", "bloom", "date", "nut_a", "nut_b", "leaf_olive", "leaf_olive_dark"
]
## 按网格 UV 整张贴、不平铺的材质（地毯是一整块，Hd2dCityLocalIslamic.rug）。
const MESH_UV: Array[String] = ["rug", "rug_hang", "rug_roll"]
## 共用道具里有低模的键。
const COMMON: Array[String] = [
	"anchor",
	"barrel",
	"barrel_stack",
	"bench",
	"bollard",
	"cart",
	"crate",
	"crate_stack",
	"fishing_net",
	"flower_pot",
	"lantern_post",
	"rope_coil",
	"sacks",
	"stall",
	"water_trough",
	"well",
]
## 地域道具里有低模的（区:键）。
const LOCAL: Array[String] = [
	"south_europe:local_1",
	"south_europe:local_2",
	"south_europe:local_3",
	"south_europe:local_4",
	"islamic:local_1",
	"islamic:local_2",
	"islamic:local_3",
	"islamic:local_4",
]
## 部件名前缀：整件挂的美术模型（put_model）。
const MODEL_PART: String = "model:"
## 朝向：圆形件任意转，方形件在 ±JITTER 内偏转，其余朝南。
const ROUND: Array[String] = [
	"barrel", "bollard", "rope_coil", "flower_pot", "sacks", "well", "local_2", "local_3"
]
const SQUARE: Array[String] = ["crate", "crate_stack", "barrel_stack", "cart"]
const JITTER: float = 0.2094  # 12°
const CHUNK_CELLS: int = 16
## 道具伸进可走邻格不超过这么多格时不缩。
const FIT_SLACK: float = 0.08
## 树的部件材质键前缀：树另用一套材质，不随主角周围的圆淡出，只在挡住视线时整棵淡出（RC-045 复看）。
const TREE_PREFIX: String = "tree_"

var geometry: Hd2dCityGeometry
## 每件道具在地面上的包围矩形（世界 x、z），按摆放顺序。
var footprints: Array[Rect2] = []
var _sides: int
## 分块键 → {材质 → Hd2dMeshBatch}。
var _batches: Dictionary = {}
var _chunk: String = ""
var _materials: Dictionary = {}
## 当前这件道具的部件：[材质, 基本几何体, 变换]。
var _staged: Array = []
## 整件挂的美术模型（put_model）：[模型 ID, 变换]，commit 时实例化。
var _models: Array = []


func _init(source: Hd2dCityGeometry) -> void:
	geometry = source
	_sides = 6 if source.detail <= 0 else 10


## 该键有没有低模（地域道具按本区）。
func has(key: String) -> bool:
	if key.begins_with("local_"):
		return LOCAL.has("%s:%s" % [geometry.region, key])
	return COMMON.has(key)


## 在 at（格心地面）摆一件道具。比一格大的道具（喷泉、推车、水槽等）不许伸进人物会站上的邻格：
## 先试原朝向，非圆形件再试转 90°，取伸出最少的；仍伸进可走邻格时以格心为中心等比缩小到不越界。
func add(key: String, cell: Vector2i, at: Vector3) -> void:
	_chunk = "%d_%d" % [cell.x / CHUNK_CELLS, cell.y / CHUNK_CELLS]
	var mix: int = Hd2dCityGeometry.cell_hash(cell + Vector2i(7, 11))
	var yaw: float = 0.0
	if ROUND.has(key):
		yaw = float(posmod(mix, 360)) * PI / 180.0
	elif SQUARE.has(key):
		yaw = (float(posmod(mix, 1000)) / 999.0 * 2.0 - 1.0) * JITTER
	var best: Array = []
	var best_fit: float = -1.0
	var turns: Array[float] = [0.0]
	if not ROUND.has(key):
		turns.append(PI / 2.0)
	for turn: float in turns:
		_staged = []
		var basis: Basis = Basis(Vector3.UP, yaw + turn).scaled(Vector3.ONE * geometry.cell_size)
		_build(key, Transform3D(basis, at))
		var fit: float = _fit(cell, at, _bounds(Transform3D()))
		if fit > best_fit + 0.001:
			best_fit = fit
			best = _staged
		if fit >= 1.0:
			break
	_staged = best
	var squeeze: Transform3D = Transform3D(
		Basis.from_scale(Vector3.ONE * best_fit), at - at * best_fit
	)
	var rect: Rect2 = _bounds(squeeze)
	footprints.append(rect)
	for entry: Array in best:
		var mesh: PrimitiveMesh = entry[1]
		var place: Transform3D = entry[2]
		if str(entry[0]).begins_with(MODEL_PART):
			# 包围盒替身：place 是盒心变换，entry[3] 把盒心换回模型原点
			var origin: Transform3D = entry[3]
			_models.append([str(entry[0]).trim_prefix(MODEL_PART), squeeze * place * origin])
			continue
		_append(str(entry[0]), mesh, squeeze * place)


## 一棵树（Hd2dCityTrees 挑好位置与大小）：按 size 等比缩放、绕竖轴转 yaw，不再缩；占地只记树干一格
## （树冠在人头顶以上，灌木冠幅不出本格）。
## 返回这棵树各部件的世界包围盒（Hd2dCityOccluders 判断树是否挡住主角）。
func add_tree(species: String, cell: Vector2i, at: Vector3, size: float, yaw: float) -> AABB:
	_chunk = "%d_%d" % [cell.x / CHUNK_CELLS, cell.y / CHUNK_CELLS]
	_staged = []
	var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3.ONE * geometry.cell_size * size)
	Hd2dCityTrees.build(self, species, Transform3D(basis, at))
	var half: float = 0.25 * geometry.cell_size
	footprints.append(Rect2(at.x - half, at.z - half, half * 2.0, half * 2.0))
	var box: AABB = AABB(at, Vector3.ZERO)
	for entry: Array in _staged:
		var mesh: PrimitiveMesh = entry[1]
		var place: Transform3D = entry[2]
		box = box.merge(place * Hd2dMeshBatch.bounds_of(mesh))
		_append(TREE_PREFIX + str(entry[0]), mesh, place)
	_staged = []
	return box


## 一件道具的各部件（按 key 拼，部件先记进 _staged）。
func _build(key: String, t: Transform3D) -> void:
	if key.begins_with("local_") and geometry.region == Hd2dCityLocalIslamic.REGION:
		Hd2dCityLocalIslamic.build(self, key, t)
		return
	match key:
		"barrel":
			_barrel(t)
		"barrel_stack":
			for x: float in [-0.31, 0.31]:
				_barrel(t * _lying(Vector3(x, 0.3, 0.0)))
			_barrel(t * _lying(Vector3(0.0, 0.82, 0.0)))
		"crate":
			_crate(t, 0.6)
		"crate_stack":
			_crate(t, 0.8)
			_crate(t * Transform3D(Basis(Vector3.UP, 0.26), Vector3(0, 0.8, 0)), 0.62)
			_crate(t * Transform3D(Basis(Vector3.UP, -0.17), Vector3(0, 1.42, 0)), 0.46)
		"sacks":
			for spot: Vector3 in [Vector3(-0.2, 0.15, 0.05), Vector3(0.22, 0.15, -0.05)]:
				_ball("cloth", t, Vector3(0.28, 0.15, 0.28), spot)
			_ball("cloth", t, Vector3(0.26, 0.14, 0.26), Vector3(0.0, 0.4, 0.0))
		"cart":
			_cart(t)
		"well":
			_well(t)
		"lantern_post":
			_lantern_post(t)
		"bench":
			_bench(t)
		"stall":
			_stall(t)
		"fishing_net":
			_fishing_net(t)
		"anchor":
			_anchor(t)
		"bollard":
			_box("stone", t, Vector3(0.45, 0.15, 0.45), Vector3(0, 0.075, 0))
			_cyl("iron", t, 0.14, 0.14, 0.4, Vector3(0, 0.35, 0), Basis(), true, 0, true)
			_cyl("iron", t, 0.19, 0.19, 0.06, Vector3(0, 0.58, 0))
		"rope_coil":
			_ring("rope", t, 0.12, 0.3, Vector3(0, 0.09, 0))
			_ring("rope", t, 0.1, 0.26, Vector3(0, 0.25, 0))
		"flower_pot":
			_cyl("clay", t, 0.2, 0.14, 0.3, Vector3(0, 0.15, 0), Basis(), true, 0, true)
			_ball("leaf", t, Vector3(0.22, 0.12, 0.22), Vector3(0, 0.36, 0))
			for spot: Vector3 in [
				Vector3(-0.1, 0.45, 0.06), Vector3(0.1, 0.46, 0.04), Vector3(0, 0.5, -0.08)
			]:
				_ball("bloom", t, Vector3(0.06, 0.06, 0.06), spot)
		"water_trough":
			_water_trough(t)
		"local_1":
			_wine_rack(t)
		"local_2":
			for spot: Vector3 in [
				Vector3(-0.25, 0, -0.2),
				Vector3(0.25, 0, -0.15),
				Vector3(-0.1, 0, 0.2),
				Vector3(0.3, 0, 0.25)
			]:
				_jar(t * Transform3D(Basis(), spot))
		"local_3":
			_fountain(t)
		"local_4":
			_shrine(t)


## 按分块与材质合成网格，挂到 holder 下（PropModels_{分块}_{材质}）。
## 部件里挂一件美术模型（.glb，原点在底面中心、正面朝 +Z）：模型 ID 在 hd2d 美术索引里登记了且取得到时，
## 按 place 摆（随道具一起转向与等比缩小），返回真；没登记（入库前）时不摆、返回假，调用方照旧用基本几何体。
func put_model(id: String, place: Transform3D) -> bool:
	if geometry.art == null or not Hd2dCityHouseStyle.available(geometry.art, {"requires": [id]}):
		return false
	var box: AABB = Hd2dCityHouseModels.model_box(geometry.art, id, {})
	if box.size == Vector3.ZERO:
		return false
	var proxy: BoxMesh = BoxMesh.new()
	proxy.size = box.size
	var center: Vector3 = box.get_center()
	_staged.append(
		[
			MODEL_PART + id,
			proxy,
			place * Transform3D(Basis(), center),
			Transform3D(Basis(), -center)
		]
	)
	return true


func commit(holder: Node3D) -> void:
	for item: Array in _models:
		var scene: PackedScene = Hd2dCityHouseModels._scene(geometry.art, str(item[0]))
		var model: Node3D = scene.instantiate() as Node3D if scene != null else null
		if model == null:
			continue
		model.name = (
			"PropModel_%s" % str(item[0]).get_slice(":", str(item[0]).get_slice_count(":") - 1)
		)
		model.transform = item[1]
		holder.add_child(model)
	var chunks: Array = _batches.keys()
	chunks.sort()
	for chunk: Variant in chunks:
		var batches: Dictionary = _batches[chunk]
		var parts: Array = batches.keys()
		parts.sort()
		for part: Variant in parts:
			var batch: Hd2dMeshBatch = batches[part]
			var node: MeshInstance3D = MeshInstance3D.new()
			node.name = "PropModels_%s_%s" % [chunk, part]
			node.mesh = batch.commit()
			node.material_override = _material(str(part))
			holder.add_child(node)


## 木桶：底径 0.5、腰径 0.6、高 0.8 的鼓肚（两段台体），三道铁箍（低档省去）；原点在底面中心。
func _barrel(t: Transform3D) -> void:
	# 两段都不封腰部：下段倒过来放，只留桶底。
	_cyl("wood", t, 0.25, 0.3, 0.4, Vector3(0, 0.2, 0), Basis(Vector3.RIGHT, PI), true, 0, true)
	_cyl("wood", t, 0.25, 0.3, 0.4, Vector3(0, 0.6, 0), Basis(), true, 0, true)
	if _sides < 10:
		return  # 低档不加铁箍
	for hoop: Vector2 in [Vector2(0.1, 0.27), Vector2(0.4, 0.31), Vector2(0.7, 0.27)]:
		_cyl("iron", t, hoop.y, hoop.y, 0.04, Vector3(0, hoop.x, 0), Basis(), false)


## 横放木桶的变换：桶轴沿东西向，center 是桶身中心。
func _lying(center: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, PI / 2.0), center + Vector3(0.4, 0, 0))


## 边长 size 的货箱：箱体加四条竖边框、前后上沿框（低档省去边框）。
func _crate(t: Transform3D, size: float) -> void:
	var half: float = size * 0.5 - 0.025
	_box("wood", t, Vector3.ONE * size, Vector3(0, size * 0.5, 0))
	if _sides < 10:
		return  # 低档不加边框
	for x: float in [-half, half]:
		for z: float in [-half, half]:
			_box("wood", t, Vector3(0.07, size, 0.07), Vector3(x, size * 0.5, z))
	for z: float in [-half, half]:
		_box("wood", t, Vector3(size, 0.07, 0.07), Vector3(0, size - 0.025, z))


func _cart(t: Transform3D) -> void:
	_box("wood", t, Vector3(1.2, 0.05, 0.65), Vector3(0, 0.45, 0))
	for z: float in [-0.3, 0.3]:
		_box("wood", t, Vector3(1.2, 0.25, 0.04), Vector3(0, 0.58, z))
		_box("wood", t, Vector3(0.6, 0.05, 0.05), Vector3(-0.9, 0.45, z * 0.8))
		_cyl(
			"wood",
			t,
			0.32,
			0.32,
			0.06,
			Vector3(0.1, 0.32, z * 1.25),
			Basis(Vector3.RIGHT, PI / 2.0)
		)
	for x: float in [-0.6, 0.6]:
		_box("wood", t, Vector3(0.04, 0.25, 0.65), Vector3(x, 0.58, 0))
	_cyl("iron", t, 0.03, 0.03, 0.9, Vector3(0.1, 0.32, 0), Basis(Vector3.RIGHT, PI / 2.0))
	_box("wood", t, Vector3(0.05, 0.43, 0.05), Vector3(-0.55, 0.21, 0))


func _well(t: Transform3D) -> void:
	_cyl("stone", t, 0.6, 0.6, 0.6, Vector3(0, 0.3, 0), Basis(), true, _sides * 2, true)
	_cyl("water", t, 0.48, 0.48, 0.02, Vector3(0, 0.61, 0))
	for x: float in [-0.55, 0.55]:
		_box("wood", t, Vector3(0.1, 1.6, 0.1), Vector3(x, 0.8, 0))
	_cyl("wood", t, 0.04, 0.04, 1.1, Vector3(0, 1.35, 0), Basis(Vector3.BACK, PI / 2.0))
	_cyl("wood", t, 0.1, 0.09, 0.18, Vector3(0, 0.95, 0))
	_prism("wood", t, Vector3(0.9, 0.4, 1.4), Vector3(0, 1.8, 0), Basis(Vector3.UP, PI / 2.0))


## 16 世纪木杆灯：方木杆、铁挑臂、方灯笼加四坡顶。
func _lantern_post(t: Transform3D) -> void:
	_box("wood", t, Vector3(0.24, 0.3, 0.24), Vector3(0, 0.15, 0))
	_box("wood", t, Vector3(0.12, 2.2, 0.12), Vector3(0, 1.1, 0))
	_box("iron", t, Vector3(0.5, 0.04, 0.04), Vector3(0.25, 2.1, 0))
	_box("iron", t, Vector3(0.2, 0.26, 0.2), Vector3(0.45, 1.85, 0))
	_cyl("iron", t, 0.0, 0.16, 0.12, Vector3(0.45, 2.04, 0), Basis(Vector3.UP, PI / 4.0), true, 4)


func _bench(t: Transform3D) -> void:
	_box("wood", t, Vector3(1.2, 0.06, 0.35), Vector3(0, 0.42, 0))
	for x: float in [-0.5, 0.5]:
		_box("wood", t, Vector3(0.06, 0.42, 0.3), Vector3(x, 0.21, 0))
		_box("wood", t, Vector3(0.06, 0.4, 0.05), Vector3(x, 0.65, -0.16))
	_box("wood", t, Vector3(1.2, 0.2, 0.04), Vector3(0, 0.75, -0.16))


func _stall(t: Transform3D) -> void:
	for x: float in [-0.75, 0.75]:
		_box("wood", t, Vector3(0.08, 1.6, 0.08), Vector3(x, 0.8, 0.35))
		_box("wood", t, Vector3(0.08, 1.95, 0.08), Vector3(x, 0.975, -0.35))
	_box("wood", t, Vector3(1.6, 0.8, 0.7), Vector3(0, 0.4, 0))
	_box("cloth", t, Vector3(1.8, 0.04, 1.0), Vector3(0, 1.8, 0), Basis(Vector3.RIGHT, 0.3))
	_ball("clay", t, Vector3(0.12, 0.12, 0.12), Vector3(-0.45, 0.88, 0.1))
	_ball("leaf", t, Vector3(0.16, 0.08, 0.16), Vector3(0.0, 0.86, 0.05))
	_ball("clay", t, Vector3(0.12, 0.12, 0.12), Vector3(0.45, 0.88, -0.05))


## 晾网架：两根立柱、横杆，网用几道斜交的绳。
func _fishing_net(t: Transform3D) -> void:
	for x: float in [-0.9, 0.9]:
		_box("wood", t, Vector3(0.08, 1.7, 0.08), Vector3(x, 0.85, 0))
	_cyl("wood", t, 0.04, 0.04, 1.9, Vector3(0, 1.65, 0), Basis(Vector3.BACK, PI / 2.0))
	for step: int in 5:
		var x: float = -0.6 + 0.3 * step
		var drop: float = 0.9 - absf(x) * 0.5
		for lean: float in [-0.35, 0.35]:
			_box(
				"rope",
				t,
				Vector3(0.025, drop, 0.025),
				Vector3(x, 1.63 - drop * 0.5, 0.02),
				Basis(Vector3.BACK, lean)
			)


## 锚：铁锚杆、木横杆、两条斜臂加锚爪、顶上铁环，锚冠着地。
func _anchor(t: Transform3D) -> void:
	_box("iron", t, Vector3(0.08, 1.1, 0.08), Vector3(0, 0.65, 0))
	_box("wood", t, Vector3(0.08, 0.08, 0.7), Vector3(0, 1.1, 0))
	for side: float in [-1.0, 1.0]:
		_box(
			"iron",
			t,
			Vector3(0.07, 0.45, 0.07),
			Vector3(side * 0.17, 0.25, 0),
			Basis(Vector3.BACK, side * 0.9)
		)
		_box(
			"iron",
			t,
			Vector3(0.16, 0.12, 0.03),
			Vector3(side * 0.34, 0.38, 0),
			Basis(Vector3.BACK, side * 0.9)
		)
	_ring("iron", t, 0.06, 0.1, Vector3(0, 1.27, 0), Basis(Vector3.RIGHT, PI / 2.0))


func _water_trough(t: Transform3D) -> void:
	_box("stone", t, Vector3(1.6, 0.1, 0.5), Vector3(0, 0.05, 0))
	for z: float in [-0.215, 0.215]:
		_box("stone", t, Vector3(1.6, 0.45, 0.07), Vector3(0, 0.225, z))
	for x: float in [-0.765, 0.765]:
		_box("stone", t, Vector3(0.07, 0.45, 0.36), Vector3(x, 0.225, 0))
	_box("water", t, Vector3(1.46, 0.02, 0.36), Vector3(0, 0.38, 0))
	_box("stone", t, Vector3(0.15, 0.75, 0.15), Vector3(-0.55, 0.375, -0.32))
	_cyl("iron", t, 0.025, 0.025, 0.2, Vector3(-0.55, 0.62, -0.2), Basis(Vector3.RIGHT, PI / 2.0))


## 南欧葡萄酒桶架：木架两层，各放两只桶口朝南的横桶。
func _wine_rack(t: Transform3D) -> void:
	for x: float in [-0.75, 0.75]:
		for z: float in [-0.3, 0.3]:
			_box("wood", t, Vector3(0.07, 1.3, 0.07), Vector3(x, 0.65, z))
	for y: float in [0.05, 0.68]:
		for z: float in [-0.3, 0.3]:
			_box("wood", t, Vector3(1.57, 0.06, 0.06), Vector3(0, y, z))
	for y: float in [0.38, 1.0]:
		for x: float in [-0.35, 0.35]:
			_barrel(t * Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(x, y, -0.4)))


## 南欧陶罐：鼓肚加罐颈、口沿；原点在底面中心。
func _jar(t: Transform3D) -> void:
	_ball("clay", t, Vector3(0.2, 0.225, 0.2), Vector3(0, 0.24, 0))
	_cyl("clay", t, 0.07, 0.09, 0.12, Vector3(0, 0.5, 0), Basis(), true, 0, true)
	_cyl("clay", t, 0.1, 0.1, 0.03, Vector3(0, 0.575, 0))


## 南欧喷泉：两级石池加水面，中央石柱托小钵与顶饰。
func _fountain(t: Transform3D) -> void:
	_cyl("stone", t, 1.05, 1.05, 0.1, Vector3(0, 0.05, 0), Basis(), true, _sides * 2, true)
	_cyl("stone", t, 0.95, 0.95, 0.4, Vector3(0, 0.2, 0), Basis(), true, _sides * 2)
	_cyl("water", t, 0.85, 0.85, 0.02, Vector3(0, 0.41, 0), Basis(), true, _sides * 2)
	_cyl("stone", t, 0.12, 0.12, 0.8, Vector3(0, 0.8, 0), Basis(), true, 0, true)
	_cyl("stone", t, 0.3, 0.12, 0.12, Vector3(0, 1.16, 0))
	_cyl("water", t, 0.26, 0.26, 0.01, Vector3(0, 1.22, 0))
	_ball("stone", t, Vector3(0.08, 0.08, 0.08), Vector3(0, 1.3, 0))


## 南欧圣像龛（alminha）：白灰泥龛身、深色龛口里一块圣像板、两坡小瓦顶。
func _shrine(t: Transform3D) -> void:
	_box("stone", t, Vector3(0.9, 0.12, 0.4), Vector3(0, 0.06, 0))
	_box("plaster", t, Vector3(0.8, 1.6, 0.3), Vector3(0, 0.92, 0))
	_box("iron", t, Vector3(0.45, 0.55, 0.02), Vector3(0, 1.1, 0.151))
	_box("clay", t, Vector3(0.3, 0.4, 0.02), Vector3(0, 1.1, 0.165))
	_prism("clay", t, Vector3(0.5, 0.25, 1.0), Vector3(0, 1.845, 0), Basis(Vector3.UP, PI / 2.0))


func _box(
	part: String, t: Transform3D, size: Vector3, center: Vector3, basis: Basis = Basis()
) -> void:
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	_put(part, box, t * Transform3D(basis, center))


## 台体（上下半径不同的圆柱）：segments 为 0 时按档位取段数；caps 为假时不封顶底（铁箍），open_bottom 只不封底。
func _cyl(
	part: String,
	t: Transform3D,
	upper: float,
	lower: float,
	tall: float,
	center: Vector3,
	basis: Basis = Basis(),
	caps: bool = true,
	segments: int = 0,
	open_bottom: bool = false
) -> void:
	var cylinder: CylinderMesh = CylinderMesh.new()
	cylinder.top_radius = upper
	cylinder.bottom_radius = lower
	cylinder.height = tall
	cylinder.radial_segments = segments if segments > 0 else _sides
	cylinder.rings = 0
	cylinder.cap_top = caps
	cylinder.cap_bottom = caps and not open_bottom
	_put(part, cylinder, t * Transform3D(basis, center))


## 椭球：size 为东西半径、半高、南北半径。
func _ball(part: String, t: Transform3D, size: Vector3, center: Vector3) -> void:
	var ball: SphereMesh = SphereMesh.new()
	ball.radius = size.x
	ball.height = size.y * 2.0
	ball.radial_segments = _sides
	ball.rings = maxi(3, _sides / 3)
	var squash: Basis = Basis.from_scale(Vector3(1.0, 1.0, size.z / size.x))
	_put(part, ball, t * Transform3D(squash, center))


func _ring(
	part: String,
	t: Transform3D,
	inner: float,
	outer: float,
	center: Vector3,
	basis: Basis = Basis()
) -> void:
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = inner
	torus.outer_radius = outer
	torus.rings = _sides
	torus.ring_segments = 4
	_put(part, torus, t * Transform3D(basis, center))


func _prism(
	part: String, t: Transform3D, size: Vector3, center: Vector3, basis: Basis = Basis()
) -> void:
	var prism: PrismMesh = PrismMesh.new()
	prism.size = size
	_put(part, prism, t * Transform3D(basis, center))


func _put(part: String, mesh: PrimitiveMesh, place: Transform3D) -> void:
	_staged.append([part, mesh, place])


## 已记部件经 extra 变换后在地面上的包围矩形（x、z）。
func _bounds(extra: Transform3D) -> Rect2:
	var rect: Rect2 = Rect2()
	var first: bool = true
	for entry: Array in _staged:
		var mesh: PrimitiveMesh = entry[1]
		var place: Transform3D = entry[2]
		var box: AABB = (extra * place) * Hd2dMeshBatch.bounds_of(mesh)
		var flat: Rect2 = Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		rect = flat if first else rect.merge(flat)
		first = false
	return rect


## 包围矩形伸进八邻里人物会站上的格时，以格心为中心等比缩小的系数（不缩为 1）；容差 FIT_SLACK 格。
## 斜邻只在两个方向都伸出半格时才算压到，缩到其中一个方向退回半格以内即可。
func _fit(cell: Vector2i, at: Vector3, rect: Rect2) -> float:
	var half: float = 0.5 * geometry.cell_size
	var slack: float = FIT_SLACK * geometry.cell_size
	var reach: Dictionary = {
		Vector2i(1, 0): rect.end.x - at.x,
		Vector2i(-1, 0): at.x - rect.position.x,
		Vector2i(0, 1): rect.end.y - at.z,
		Vector2i(0, -1): at.z - rect.position.y,
	}
	var fit: float = 1.0
	for step: Vector2i in reach:
		var out: float = reach[step]
		if out > half + slack and geometry.stands_on(cell + step):
			fit = minf(fit, half / out)
	for sx: int in [-1, 1]:
		for sy: int in [-1, 1]:
			var across: float = reach[Vector2i(sx, 0)]
			var along: float = reach[Vector2i(0, sy)]
			if across <= half + slack or along <= half + slack:
				continue
			if geometry.stands_on(cell + Vector2i(sx, sy)):
				fit = minf(fit, half / minf(across, along))
	return fit


func _append(part: String, mesh: PrimitiveMesh, place: Transform3D) -> void:
	if not _batches.has(_chunk):
		_batches[_chunk] = {}
	var batches: Dictionary = _batches[_chunk]
	if not batches.has(part):
		batches[part] = Hd2dMeshBatch.new()
	var batch: Hd2dMeshBatch = batches[part]
	batch.append(mesh, place)


## 材质：本区平铺贴图 prop_{part}（缺图时底色），随主角半透明；同一材质各分块共用。
## 树的部件（TREE_PREFIX）不用主角周围的圆，只在 Hd2dCityOccluders 判定挡住视线时整棵淡出。
func _material(key: String) -> ShaderMaterial:
	if _materials.has(key):
		return _materials[key]
	var tree: bool = key.begins_with(TREE_PREFIX)
	var part: String = key.trim_prefix(TREE_PREFIX)
	var texture: Texture2D = null if FLAT.has(part) else _texture("prop_" + part)
	var tint: Color = Color.WHITE
	if texture == null and BORROW.has(part):
		var borrowed: Array = BORROW[part]
		texture = _texture(str(borrowed[0]))
		tint = borrowed[1]
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = Hd2dCityGeometry.FADE_SHADER
	material.set_shader_parameter(&"circle_fade", not tree)
	material.set_shader_parameter(&"albedo", tint if texture != null else BASE[part])
	var mesh_uv: bool = texture != null and MESH_UV.has(part)
	material.set_shader_parameter(&"use_texture", texture != null and not mesh_uv)
	material.set_shader_parameter(&"use_mesh_uv", mesh_uv)
	if texture != null:
		material.set_shader_parameter(&"albedo_texture", texture)
		material.set_shader_parameter(
			&"tile_meters", Hd2dCityGeometry.TILE_METERS * geometry.cell_size
		)
	if tree:
		material.set_shader_parameter(&"box_fade", Hd2dCityGeometry.TREE_BOX_FADE)
		geometry.tree_fade_materials.append(material)
	else:
		geometry.fade_materials.append(material)
	_materials[key] = material
	return material


## 本区的道具材质，没有时退回南欧那张；只查已登记的图，缺图不记入严格报告（美术交付前用底色）。
func _texture(key: String) -> Texture2D:
	for region: StringName in [geometry.region, &"south_europe"]:
		var texture: Texture2D = Hd2dCityArt.texture(
			geometry, StringName("hd2d:city:%s:mat:%s" % [region, key])
		)
		if texture != null:
			return texture
	return null
