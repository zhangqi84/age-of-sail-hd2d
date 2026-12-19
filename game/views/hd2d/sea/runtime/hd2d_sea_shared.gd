# 各区块共用的资源：地表图集、树冠法线、海面法线、树模型、扇区网格、着色器。整个海上视图只建一份。
# 数据来自区块根目录下的 shared.res 与 trees/（离线预烘焙，见 README「区块文件格式」）；不读原型与美术源目录。
# load_all() 可以在后台线程里调用；树模型按名字第一次用到时载入（加锁，后台线程安全）。
# Godot 4.7.2 在工作线程里 ResourceLoader.load 一个不在缓存里的资源，每次会漏一个引擎内部 RefCounted（#567，
# 主线程发起 load_threaded_request 不漏）。所以海上地形由主线程载好 shared.res 交给 load_all(res)，
# 树模型先用 request_trees / collect_tree 在主线程载好；load_all() 不带参数、tree_mesh 缓存未命中时仍自己载（会漏）。
class_name Hd2dSeaShared
extends RefCounted

const GROUND_SHADER: Shader = preload("hd2d_sea_ground.gdshader")
const WATER_SHADER: Shader = preload("hd2d_sea_water.gdshader")
## 地形、海面扇区边长（格）
const SECTOR: int = 16
## 树投影替身椭球的分段（见 ellipsoid_around）
const ELLIPSOID_SEGMENTS: int = 6
const ELLIPSOID_RINGS: int = 3

## RC-369：海上视图建好的共用资源（shared.res 路径 → 弱引用），海战地形同一区块根时直接借用，开战不再在主线程重建。
## 只在主线程读写；弱引用不延长寿命，海上视图释放后自然失效。
static var _built: Dictionary = {}

var source: Hd2dSeaChunkSource = null
var ground_layers: Texture2DArray = null
var canopy_normal: Texture2DArray = null
var water_normal: Texture2D = null
var floe_mesh: BoxMesh = null
var _terrain_mesh: Array[PlaneMesh] = [null, null, null]
var _water_mesh: Array[PlaneMesh] = [null, null, null]
var _trees: Dictionary = {}  # 名字 → Mesh
var _shadow_proxies: Dictionary = {}  # 名字 → Mesh（树投影替身，见 tree_shadow_mesh）
var _mutex: Mutex = Mutex.new()


func _init(src: Hd2dSeaChunkSource) -> void:
	source = src


## 主线程：登记一份已建好的共用资源（load_all 成功后）。
static func remember(built: Hd2dSeaShared) -> void:
	if built != null and built.source != null and built.ground_layers != null:
		_built[built.source.shared_path()] = weakref(built)


## 主线程：同一份 shared.res 已有建好的共用资源就返回它，否则 null。
static func reuse(src: Hd2dSeaChunkSource) -> Hd2dSeaShared:
	if src == null:
		return null
	var ref: WeakRef = _built.get(src.shared_path())
	var alive: Variant = ref.get_ref() if ref != null else null
	if not alive is Hd2dSeaShared:
		return null
	var built: Hd2dSeaShared = alive
	return built if built.ground_layers != null else null


## res 为主线程已载好的 shared.res；为空时在当前线程自己载。
func load_all(res: Resource = null) -> bool:
	if res == null:
		res = ResourceLoader.load(source.shared_path(), "", ResourceLoader.CACHE_MODE_REUSE)
	var format: int = res.get_meta("format", 0) if res != null else 0
	if res == null or format != Hd2dSeaChunkSource.FORMAT:
		push_error("海上区块共用资源缺失或格式不符：%s" % source.shared_path())
		return false
	var ground: Array = res.get_meta("ground")
	var canopy: Array = res.get_meta("canopy")
	var normal: Image = res.get_meta("water_normal")
	ground_layers = _layers(ground)
	canopy_normal = _layers(canopy)
	water_normal = ImageTexture.create_from_image(normal)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.93, 0.96, 1.0)
	mat.roughness = 0.7
	floe_mesh = BoxMesh.new()
	floe_mesh.size = Vector3(1, 0.35, 1)
	floe_mesh.material = mat
	for tier: int in 3:
		var seg: int = Hd2dSeaQuality.TERRAIN_SEGMENTS[tier]
		var tm: PlaneMesh = PlaneMesh.new()
		tm.size = Vector2(SECTOR, SECTOR)
		tm.subdivide_width = SECTOR * seg - 1
		tm.subdivide_depth = SECTOR * seg - 1
		_terrain_mesh[tier] = tm
		var ws: int = Hd2dSeaQuality.WATER_SEGMENTS[tier]
		var wm: PlaneMesh = PlaneMesh.new()
		wm.size = Vector2(SECTOR, SECTOR)
		wm.subdivide_width = SECTOR * ws - 1
		wm.subdivide_depth = SECTOR * ws - 1
		_water_mesh[tier] = wm
	return true


func terrain_mesh(tier: int) -> PlaneMesh:
	return _terrain_mesh[Hd2dSeaQuality.clamp_tier(tier)]


func water_mesh(tier: int) -> PlaneMesh:
	return _water_mesh[Hd2dSeaQuality.clamp_tier(tier)]


func tree_mesh(name: String) -> Mesh:
	_mutex.lock()
	var m: Mesh = _trees.get(name, null)
	_mutex.unlock()
	if m != null:
		return m
	m = ResourceLoader.load(source.tree_path(name), "", ResourceLoader.CACHE_MODE_REUSE)
	_mutex.lock()
	_trees[name] = m
	_mutex.unlock()
	return m


## 树投影替身（NAV-23）：包住树模型的 36 面椭球，只用来画阴影图，代替整棵树投影。
## 实测（Apple M4，1080p 高档）树投影占整帧约 1 ms，海上白天、夜晚因此掉到 60 帧以下；换成椭球后开销与不投影相同，
## 林冠处与原树投影逐像素平均只差 0.24 个灰阶（阴影模糊 1.5，树冠细节本来就投不出来）。
## RC-089：主线程在 load_trees / collect_tree 里先建好，区块后台任务只取缓存；缓存未命中时后台线程现建也安全
## （ellipsoid_around 只算顶点，不碰需要等主线程应答的渲染服务器调用）。
func tree_shadow_mesh(name: String) -> Mesh:
	_mutex.lock()
	var cached: Mesh = _shadow_proxies.get(name, null)
	_mutex.unlock()
	if cached != null:
		return cached
	var tree: Mesh = tree_mesh(name)
	if tree == null:
		return null
	var proxy: Mesh = ellipsoid_around(tree.get_aabb())
	_mutex.lock()
	_shadow_proxies[name] = proxy
	_mutex.unlock()
	return proxy


## 内切于 box 的椭球（6 段 × 3 环，只保留 SphereMesh 的非退化三角形，绕序不变）。
## RC-089：不能用 SphereMesh 生成——PrimitiveMesh.get_mesh_arrays 会向渲染服务器要回数组，在工作线程里要等主线程应答；
## 海上读档时主线程正同步等区块任务（Hd2dSeaTerrain.wait_idle），两边互等死锁。这里纯算顶点，后台线程安全。
static func ellipsoid_around(box: AABB) -> ArrayMesh:
	var points: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var center: Vector3 = box.get_center()
	var inverse: Vector3 = Vector3.ONE / box.size.max(Vector3.ONE * 1e-4)
	# 投影网格没有 UV 接缝。首尾共用一个经线点，两极各一个点。
	points.append(center + Vector3.UP * box.size.y * 0.5)
	normals.append(Vector3.UP)
	for ring: int in range(1, ELLIPSOID_RINGS + 1):
		var v: float = float(ring) / (ELLIPSOID_RINGS + 1)
		var w: float = sin(PI * v)
		for seg: int in ELLIPSOID_SEGMENTS:
			var u: float = float(seg) / ELLIPSOID_SEGMENTS
			var unit: Vector3 = Vector3(sin(u * TAU) * w, cos(PI * v), cos(u * TAU) * w)
			points.append(center + unit * 0.5 * box.size)
			normals.append((unit * inverse).normalized())
	var south: int = points.size()
	points.append(center + Vector3.DOWN * box.size.y * 0.5)
	normals.append(Vector3.DOWN)
	for ring: int in ELLIPSOID_RINGS + 1:
		var lower: int = 1 + ring * ELLIPSOID_SEGMENTS
		var upper: int = lower - ELLIPSOID_SEGMENTS
		for seg: int in ELLIPSOID_SEGMENTS:
			var next: int = (seg + 1) % ELLIPSOID_SEGMENTS
			if ring > 0:
				indices.append(upper + seg)
				indices.append(upper + next)
				indices.append(south if ring == ELLIPSOID_RINGS else lower + seg)
			if ring < ELLIPSOID_RINGS:
				indices.append(0 if ring == 0 else upper + next)
				indices.append(lower + next)
				indices.append(lower + seg)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## 主线程：为区块文件 res 里还没载过的树模型发起后台载入，返回发起了的名字（之后逐个 collect_tree）。
func request_trees(res: Resource) -> Array[String]:
	var names: Array[String] = []
	var data: Dictionary = res.get_meta("chunk", {})
	var groups: Array = data.get("trees", [])
	for raw: Variant in groups:
		var group: Dictionary = raw
		var tree_name: String = group.get("mesh", "")
		if tree_name.is_empty() or names.has(tree_name):
			continue
		_mutex.lock()
		var known: bool = _trees.get(tree_name, null) != null
		_mutex.unlock()
		if known:
			continue
		var path: String = source.tree_path(tree_name)
		if (
			ResourceLoader.load_threaded_request(path, "", false, ResourceLoader.CACHE_MODE_REUSE)
			== OK
		):
			names.append(tree_name)
	return names


## 主线程同步载入区块文件 res 里还没载过的树模型（无头时用，见 Hd2dSeaTerrain 的说明）。
func load_trees(res: Resource) -> void:
	var data: Dictionary = res.get_meta("chunk", {})
	var groups: Array = data.get("trees", [])
	for raw: Variant in groups:
		var group: Dictionary = raw
		var tree_name: String = group.get("mesh", "")
		if not tree_name.is_empty():
			tree_mesh(tree_name)
			tree_shadow_mesh(tree_name)


## 主线程：取回 request_trees 发起的树模型。还在载且 wait 为假时返回 false；载好或失败返回 true
## （失败时不记，tree_mesh 用到时再试）。
func collect_tree(tree_name: String, wait: bool = false) -> bool:
	var path: String = source.tree_path(tree_name)
	var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS and not wait:
		return false
	if status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return true
	var mesh: Mesh = ResourceLoader.load_threaded_get(path) as Mesh
	if mesh != null:
		_mutex.lock()
		_trees[tree_name] = mesh
		_mutex.unlock()
		tree_shadow_mesh(tree_name)
	return true


static func _layers(imgs: Array) -> Texture2DArray:
	var arr: Array[Image] = []
	for im: Image in imgs:
		arr.append(im)
	var t: Texture2DArray = Texture2DArray.new()
	t.create_from_images(arr)
	return t
