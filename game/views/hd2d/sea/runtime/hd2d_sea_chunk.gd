# 一个海上区块的场景节点：地形扇区、海面扇区、树、山、浮冰。由 build_at_core() 在后台线程里从区块文件拼好（还不挂到场景树），
# 主线程只负责挂上、切换显示、按焦点上传或释放树扇区。坐标：世界格绝对坐标，1 格 = 1 单位，+x 东、+z 南；
# 节点放在区块左上角（东西向环绕时整块平移 2160 格，见 place_at_core）。
class_name Hd2dSeaChunk
extends Node3D

## 树扇区边长（格），与预烘焙一致
const TREE_SECTOR: int = 32
## 运行时把每个树扇区再按 TREE_SPLIT × TREE_SPLIT 切成小格（8 格见方），每小格一个 MultiMeshInstance3D。
## 视锥剔除按实例节点的包围盒做：32 格的大扇区只要露出一角整块都画（连同投影），画面只有约 34×24 格，
## 却要画 4–6 个大扇区的全部树；切小后只画看得见（及投影落在画面里）的小格。数据格式与预烘焙不变。
const TREE_SPLIT: int = 4
## 每棵树的字节字段数。按字段分平面存（n 棵树的第 i 个字段在 [i × n, (i + 1) × n)），整组 zstd 压缩。
## 各字段只留看得出差别的精度，档位放在高位、低位清零（压缩得更小）：
## 0–1 x（u16，块内 0–区块宽），2–3 z（u16），4–5 y（s16，/8192 格），6 朝向（高 6 位，64 档一圈），
## 7 横向缩放、8 纵向缩放（高 6 位，缩放的对数在组内范围 q 里分 63 段），9 明暗 tone（高 6 位，/31.5，即 G），
## 10 冷暖 warm（高 5 位，/31；R、B = tone × 组内颜色系数 c），11 抽稀序号（高 5 位，低档只画序号小于 keep × 32 的树）
const TREE_FIELDS: int = 12
## 区块文件里必须有的贴图（river 可选）
const REQUIRED_TEX: Array[String] = [
	"hmap",
	"depth",
	"coast",
	"biome",
	"pg_tint",
	"pg_a",
	"pg_b",
	"pg_sand",
	"pg_ice_a",
	"pg_ice_b",
	"pg_rock",
	"pg_mode",
	"pw_open",
	"pw_deep",
	"pw_shore",
	"pw_lagoon",
	"pw_misc",
	"pw_river"
]
## 每块地面、海面着色器最多照几盏港口夜灯（与 hd2d_sea_lamps.gdshaderinc 的 MAX_LAMPS 一致）；
## 块里（含照进块内的邻块灯）多于此数时取离镜头焦点最近的几盏，远处的灯只剩灯笼与屏幕光晕
const MAX_LAMPS: int = 4
## 海面在区块四周多铺的格数（大西洋接缝一侧不铺，那里与另一块并排显示）
const WATER_MARGIN: float = 40.0
## 地面着色器的 hscale 默认值（hd2d_sea_ground.gdshader，代码不改它）
const HSCALE: float = 0.9

var chunk: Vector2i = Vector2i.ZERO
var rect: Rect2 = Rect2()  # 区块（含四周边距）在世界里的范围，x 为当前摆放位置（可能平移过 2160 的整数倍）
var core: Rect2 = Rect2()  # 本块自己的 240×135 格（同样按摆放位置）
var ports: Array = []  # 港口 {id, x, y, h}（世界格原始坐标，不随摆放平移；h 为地面高度）
var ground_mat: ShaderMaterial = null
var water_mat: ShaderMaterial = null
var tier: int = Hd2dSeaQuality.HIGH
var tex_half: bool = false  # 载入时贴图减半过（低档）；与新档位不符时要重载，见 Hd2dSeaTerrain.set_tier
var _shared: Hd2dSeaShared = null
var _terrain: Array[MeshInstance3D] = []
var _water: Array[MeshInstance3D] = []
var _tree_q: Array[Vector4] = []  # 每组：横向缩放对数的下限、上限，纵向缩放对数的下限、上限
var _tree_c: Array[Vector4] = []  # 每组颜色系数：R = tone × (x + y × warm)，B = tone × (z + w × warm)
## 扇区 Vector2i → {"mmi": Array[MultiMeshInstance3D], "shadow": 与 mmi 一一对应的投影替身,
## "data": Array[{"n": 原长, "z": zstd 压缩的字段平面}], "group": Array[int], "up": bool}
## 树本身不投影；每个 mmi 旁挂一个只画阴影图的多实例（网格为椭球替身，实例数据相同），见 Hd2dSeaShared.tree_shadow_mesh
var _tree_secs: Dictionary = {}
var _peaks: Array[MultiMeshInstance3D] = []
## 上次写进着色器的夜灯（xyz 世界坐标；末尾多存一项 (灯色 × 强度, 范围)），没变就不重设
var _lamps: PackedVector4Array = PackedVector4Array()
## 每个格角的地面高度（与地面着色器 hm() 同算法，已乘 HSCALE），行优先、宽 rect.size.x + 1；
## 后台线程解码高度图时取样，村落标记等贴地摆放用（见 ground_local）
var _corner_heights: PackedFloat32Array = PackedFloat32Array()
var _corner_width: int = 0
## 海面离岸距离图（L8，0–255 对应 0–6 格，与海面着色器的 depth_tex 同一张）：船随浪按它在近岸衰减起伏（RC-456）
var _depth: Image = null


## 后台线程：按区块文件拼好节点。res 为主线程已载好的区块文件（Hd2dSeaTerrain 用 load_threaded_request 载，
## 见 Hd2dSeaShared 开头的引擎缺陷说明）；为空时按 path 在当前线程自己载。core_x 为本块核心（240×135 格）左上角的
## 摆放位置 x（东西向环绕时可差 2160 的整数倍），focus 为焦点世界格（先上传它附近的树扇区）
static func build_at_core(
	shared: Hd2dSeaShared,
	res: Resource,
	path: String,
	core_x: float,
	focus: Vector2,
	tier_level: int
) -> Hd2dSeaChunk:
	# 用 CACHE_MODE_REUSE：Godot 4.7 在工作线程里对同一路径第二次用 CACHE_MODE_IGNORE 载入会返回空（卸掉再载就失败）。
	# 区块数据只读，拼完节点就丢掉引用，不会常驻缓存
	if res == null:
		res = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REUSE)
	if res == null:
		push_error("海上区块读不到：%s" % path)
		return null
	var d: Dictionary = res.get_meta("chunk", {})
	var format: int = d.get("format", 0)
	var textures: Dictionary = d.get("tex", {})
	if format != Hd2dSeaChunkSource.FORMAT or not textures.has_all(REQUIRED_TEX):
		push_error("海上区块格式不符（要重新预烘焙）：%s" % path)
		return null
	var c: Hd2dSeaChunk = Hd2dSeaChunk.new()
	c._shared = shared
	c.tier = Hd2dSeaQuality.clamp_tier(tier_level)
	c.tex_half = Hd2dSeaQuality.TEX_HALF[c.tier]
	c.chunk = d["chunk"]
	c.ports = d.get("ports", [])
	var r: Rect2i = d["rect"]
	var cr: Rect2i = d["core"]
	var dx: float = core_x - cr.position.x
	c.rect = Rect2(Vector2(r.position.x + dx, r.position.y), r.size)
	c.core = Rect2(Vector2(core_x, cr.position.y), cr.size)
	c.name = "chunk_%02d_%02d" % [c.chunk.x, c.chunk.y]
	c.position = Vector3(c.rect.position.x, 0.0, c.rect.position.y)
	c._build_materials(d)
	c._build_sectors()
	var trees: Array = d["trees"]
	c._build_trees(trees)
	c._build_props(d)
	c.upload_trees_near(focus)
	return c


## 区块里的贴图都存成 PNG 字节（无损、比原始数据小得多）。两通道的（高度图的高低字节、离岸距离与浮冰、河道）
## PNG 里按灰度 + 透明存，读出后按原字节当 RG8 用（着色器读 .r、.g），不经过颜色换算
## half：每格 8 像素的贴图减半（低档）。格点贴图（高度，尺寸为格数 × 8 + 1）先补一行一列再取偶数下标，正好落在原格点上
static func _tex(png: PackedByteArray, as_rg: bool = false, half: bool = false) -> ImageTexture:
	return _texture_of(_img(png, as_rg, half))


static func _img(png: PackedByteArray, as_rg: bool, half: bool) -> Image:
	var img: Image = Image.new()
	if img.load_png_from_buffer(png) != OK:
		return null
	if as_rg:
		img = Image.create_from_data(
			img.get_width(), img.get_height(), false, Image.FORMAT_RG8, img.get_data()
		)
	if half:
		var w: int = img.get_width()
		var h: int = img.get_height()
		if w % 2 == 1:
			img.crop(w + 1, h + 1)
			w += 1
			h += 1
		img.resize(w / 2, h / 2, Image.INTERPOLATE_NEAREST)
	return img


static func _texture_of(img: Image) -> ImageTexture:
	if img == null:
		return null
	var t: ImageTexture = ImageTexture.create_from_image(img)
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		OS.delay_msec(6)  # 后台线程建的贴图在渲染队列里上传：每张之间停一下，分到多帧，免得主线程那一帧等上传
	return t


func _build_materials(d: Dictionary) -> void:
	var tx: Dictionary = d["tex"]
	var off: Vector3 = Vector3(rect.position.x, 0.0, rect.position.y)
	ground_mat = ShaderMaterial.new()
	ground_mat.shader = Hd2dSeaShared.GROUND_SHADER
	var hm_img: Image = _img(_bytes(tx, "hmap"), true, tex_half)
	var hm: ImageTexture = _texture_of(hm_img)
	ground_mat.set_shader_parameter("hmap", hm)
	ground_mat.set_shader_parameter("hgrid", Vector2(hm.get_width(), hm.get_height()))
	ground_mat.set_shader_parameter("hrange", d["hrange"])
	var hrange: Vector2 = d["hrange"]
	_sample_corners(hm_img, hrange)
	ground_mat.set_shader_parameter("region_size", rect.size)
	ground_mat.set_shader_parameter("coast_range", _number(d, "coast_range", 2.4))
	ground_mat.set_shader_parameter("ground", _shared.ground_layers)
	ground_mat.set_shader_parameter("canopy_normal", _shared.canopy_normal)
	ground_mat.set_shader_parameter("coast", _tex(_bytes(tx, "coast"), true, tex_half))
	for k: String in [
		"biome", "pg_tint", "pg_a", "pg_b", "pg_sand", "pg_ice_a", "pg_ice_b", "pg_rock", "pg_mode"
	]:
		ground_mat.set_shader_parameter(k, _tex(_bytes(tx, k)))
	water_mat = ShaderMaterial.new()
	water_mat.shader = Hd2dSeaShared.WATER_SHADER
	_depth = _img(_bytes(tx, "depth"), false, false)
	water_mat.set_shader_parameter("depth_tex", _texture_of(_depth))
	water_mat.set_shader_parameter("normal_tex", _shared.water_normal)
	water_mat.set_shader_parameter("region_size", rect.size)
	for k: String in ["pw_open", "pw_deep", "pw_shore", "pw_lagoon", "pw_misc", "pw_river"]:
		water_mat.set_shader_parameter(k, _tex(_bytes(tx, k)))
	if tx.has("river"):
		ground_mat.set_shader_parameter("river_on", true)
		water_mat.set_shader_parameter("river_tex", _tex(_bytes(tx, "river"), true, tex_half))
		water_mat.set_shader_parameter("river_on", true)
	ground_mat.set_shader_parameter("tile_off", off)
	water_mat.set_shader_parameter("tile_off", off)
	_apply_tier_params()


func _build_sectors() -> void:
	var s: float = Hd2dSeaShared.SECTOR
	var holder: Node3D = Node3D.new()
	holder.name = "terrain"
	add_child(holder)
	var aabb_t: AABB = AABB(Vector3(-s / 2.0, -2.0, -s / 2.0), Vector3(s, 8.0, s))
	for sz: int in ceili(rect.size.y / s):
		for sx: int in ceili(rect.size.x / s):
			var mi: MeshInstance3D = MeshInstance3D.new()
			mi.mesh = _shared.terrain_mesh(tier)
			mi.material_override = ground_mat
			mi.position = Vector3(sx * s + s / 2.0, 0.0, sz * s + s / 2.0)
			mi.custom_aabb = aabb_t
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(mi)
			_terrain.append(mi)
	var wh: Node3D = Node3D.new()
	wh.name = "water"
	add_child(wh)
	var ew: float = WATER_MARGIN if core.position.x > rect.position.x + 0.5 else 0.0
	var ee: float = WATER_MARGIN if core.end.x < rect.end.x - 0.5 else 0.0
	var aabb_w: AABB = AABB(Vector3(-s / 2.0, -1.0, -s / 2.0), Vector3(s, 2.0, s))
	var nx: int = ceili((rect.size.x + ew + ee) / s)
	var nz: int = ceili((rect.size.y + WATER_MARGIN * 2.0) / s)
	for sz: int in nz:
		for sx: int in nx:
			var cx: float = -ew + sx * s + s / 2.0
			if ee == 0.0 and cx + s / 2.0 > rect.size.x + 0.01:
				continue  # 接缝一侧不越界，免得与另一块的海面重叠
			var wmi: MeshInstance3D = MeshInstance3D.new()
			wmi.mesh = _shared.water_mesh(tier)
			wmi.material_override = water_mat
			wmi.position = Vector3(cx, -0.02, -WATER_MARGIN + sz * s + s / 2.0)
			wmi.custom_aabb = aabb_w
			wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wh.add_child(wmi)
			_water.append(wmi)


func _build_trees(groups: Array) -> void:
	var holder: Node3D = Node3D.new()
	holder.name = "trees"
	add_child(holder)
	for gi: int in groups.size():
		var g: Dictionary = groups[gi]
		_tree_q.append(g["q"])
		_tree_c.append(g["c"])
		var mesh_name: String = g["mesh"]
		var mesh: Mesh = _shared.tree_mesh(mesh_name)
		var proxy: Mesh = _shared.tree_shadow_mesh(mesh_name)
		var secs: Dictionary = g["sectors"]
		for sk: Vector2i in secs:
			if not _tree_secs.has(sk):
				_tree_secs[sk] = {"mmi": [], "shadow": [], "data": [], "group": [], "up": false}
			var e: Dictionary = _tree_secs[sk]
			var mmis: Array = e["mmi"]
			var shadows: Array = e["shadow"]
			var data: Array = e["data"]
			var group: Array = e["group"]
			# mmi 按 组 × 小格 排：第 i 组第 s 小格在 i × TREE_SPLIT² + s（与 decode_trees 的输出对齐）
			for part: int in TREE_SPLIT * TREE_SPLIT:
				var mmi: MultiMeshInstance3D = _tree_mmi(mesh)
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(mmi)
				mmis.append(mmi)
				var caster: MultiMeshInstance3D = _tree_mmi(proxy)
				caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				caster.visible = Hd2dSeaQuality.TREE_SHADOW[tier]
				holder.add_child(caster)
				shadows.append(caster)
			data.append(secs[sk])
			group.append(gi)


static func _tree_mmi(mesh: Mesh) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	return mmi


func _build_props(d: Dictionary) -> void:
	var holder: Node3D = Node3D.new()
	holder.name = "peaks"
	add_child(holder)
	for p: Dictionary in d.get("peaks", []):
		var peak_mesh: Mesh = p["mesh"]
		var peak_buf: PackedFloat32Array = p["buf"]
		var peak_n: int = p["n"]
		var mmi: MultiMeshInstance3D = _mm(peak_mesh, peak_buf, peak_n, false)
		mmi.cast_shadow = _peak_shadow()
		holder.add_child(mmi)
		_peaks.append(mmi)
	var fl: Dictionary = d.get("floes", {})
	var floe_n: int = fl.get("n", 0)
	if floe_n > 0:
		var floe_buf: PackedFloat32Array = fl["buf"]
		var f: MultiMeshInstance3D = _mm(_shared.floe_mesh, floe_buf, floe_n, false)
		f.name = "floes"
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(f)


static func _mm(mesh: Mesh, buf: PackedFloat32Array, n: int, colors: bool) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	mm.instance_count = n
	mm.buffer = buf
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	return mmi


## 港口格中心在本区块节点下的局部坐标（y 为地面高度）；p 为 ports 里的一项
func port_local(p: Dictionary) -> Vector3:
	var orig_x: float = chunk.x * Hd2dSeaChunkSource.CHUNK_W - (core.position.x - rect.position.x)
	return Vector3(
		_number(p, "x", 0.0) + 0.5 - orig_x,
		_number(p, "h", 0.0),
		_number(p, "y", 0.0) + 0.5 - rect.position.y
	)


## 世界格坐标 point（原始坐标，可为格角）在本区块节点下的局部坐标，y 为该处地面高度（格角高度双线性插值）
func ground_local(point: Vector2) -> Vector3:
	var orig_x: float = chunk.x * Hd2dSeaChunkSource.CHUNK_W - (core.position.x - rect.position.x)
	var local: Vector2 = Vector2(point.x - orig_x, point.y - rect.position.y)
	return Vector3(local.x, corner_height(local), local.y)


## 本区块核心（240×135 格）是否含世界格坐标 point（原始坐标）
func core_has(point: Vector2) -> bool:
	var origin: Vector2 = Vector2(chunk.x * Hd2dSeaChunkSource.CHUNK_W, core.position.y)
	return Rect2(origin, core.size).has_point(point)


## 世界格坐标 point 处的离岸距离（格，0–6）：与海面着色器 shore_dist 同一张图、线性取样；区块外当外海 6
func shore_distance(point: Vector2) -> float:
	var local: Vector2 = point - rect.position
	if _depth == null or not Rect2(Vector2.ZERO, rect.size).has_point(local):
		return 6.0
	var w: int = _depth.get_width()
	var h: int = _depth.get_height()
	var f: Vector2 = local / rect.size * Vector2(w, h) - Vector2(0.5, 0.5)
	var x0: int = clampi(floori(f.x), 0, w - 1)
	var y0: int = clampi(floori(f.y), 0, h - 1)
	var x1: int = mini(x0 + 1, w - 1)
	var y1: int = mini(y0 + 1, h - 1)
	var t: Vector2 = (f - f.floor()).clamp(Vector2.ZERO, Vector2.ONE)
	var top: float = lerpf(_depth.get_pixel(x0, y0).r, _depth.get_pixel(x1, y0).r, t.x)
	var bottom: float = lerpf(_depth.get_pixel(x0, y1).r, _depth.get_pixel(x1, y1).r, t.x)
	return lerpf(top, bottom, t.y) * 6.0


## 区块局部平面坐标处的地面高度；没取样过时为 0
func corner_height(local: Vector2) -> float:
	if _corner_width <= 0:
		return 0.0
	var rows: int = _corner_heights.size() / _corner_width
	var fx: float = clampf(local.x, 0.0, _corner_width - 1.001)
	var fy: float = clampf(local.y, 0.0, rows - 1.001)
	var ix: int = floori(fx)
	var iy: int = floori(fy)
	var tx: float = fx - ix
	var ty: float = fy - iy
	var top: float = lerpf(
		_corner_heights[iy * _corner_width + ix], _corner_heights[iy * _corner_width + ix + 1], tx
	)
	var bottom: float = lerpf(
		_corner_heights[(iy + 1) * _corner_width + ix],
		_corner_heights[(iy + 1) * _corner_width + ix + 1],
		tx
	)
	return lerpf(top, bottom, ty)


## 按高度图（RG8，R 高字节、G 低字节）取每个格角的高度；格点间距 = rect.size / (图尺寸 − 1)
func _sample_corners(img: Image, hrange: Vector2) -> void:
	_corner_heights = PackedFloat32Array()
	_corner_width = 0
	if img == null or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var width: int = img.get_width()
	var height: int = img.get_height()
	var data: PackedByteArray = img.get_data()
	var columns: int = int(rect.size.x) + 1
	var rows: int = int(rect.size.y) + 1
	var step: Vector2 = Vector2(width - 1, height - 1) / rect.size
	_corner_heights.resize(columns * rows)
	for row: int in rows:
		var ty: int = clampi(roundi(row * step.y), 0, height - 1)
		for column: int in columns:
			var tx: int = clampi(roundi(column * step.x), 0, width - 1)
			var at: int = (ty * width + tx) * 2
			var raw: float = (data[at] * 256 + data[at + 1]) / 65535.0
			_corner_heights[row * columns + column] = lerpf(hrange.x, hrange.y, raw) * HSCALE
	_corner_width = columns


## 东西向环绕：整块平移，使核心左上角落在 core_x；材质的 tile_off 一起改
func place_at_core(core_x: float) -> void:
	var dx: float = core_x - core.position.x
	if absf(dx) < 0.001:
		return
	rect.position.x += dx
	core.position.x = core_x
	position.x = rect.position.x
	var off: Vector3 = Vector3(rect.position.x, 0.0, rect.position.y)
	ground_mat.set_shader_parameter("tile_off", off)
	water_mat.set_shader_parameter("tile_off", off)


func set_tier(t: int) -> void:
	t = Hd2dSeaQuality.clamp_tier(t)
	if t == tier:
		return
	tier = t
	var tm: PlaneMesh = _shared.terrain_mesh(tier)
	for mi: MeshInstance3D in _terrain:
		mi.mesh = tm
	var wm: PlaneMesh = _shared.water_mesh(tier)
	for mi: MeshInstance3D in _water:
		mi.mesh = wm
	_apply_tier_params()
	# 树按新档位的抽稀比例重新解码：先全部释放，Hd2dSeaTerrain 会按焦点逐个扇区重新上传
	for sk: Vector2i in _tree_secs:
		var e: Dictionary = _tree_secs[sk]
		for mmi: MultiMeshInstance3D in e["mmi"]:
			mmi.multimesh.instance_count = 0
		for caster: MultiMeshInstance3D in e["shadow"]:
			caster.visible = Hd2dSeaQuality.TREE_SHADOW[tier]
			caster.multimesh.instance_count = 0
		e["up"] = false
	for mmi: MultiMeshInstance3D in _peaks:
		mmi.cast_shadow = _peak_shadow()


## 港口夜灯照在本块地面、海面上（NAV-23，代替 OmniLight3D，见 hd2d_sea_lamps.gdshaderinc）。
## points 为各盏灯的世界坐标（白天传空数组即关灯），focus 为镜头焦点；只取光照范围 reach 碰得到本块的灯，
## 多于 MAX_LAMPS 时取离焦点最近的。color 为灯色，energy 为强度（已乘增益）。返回实际用了几盏。
func set_lamps(
	points: Array[Vector3], focus: Vector3, color: Color, energy: float, reach: float
) -> int:
	var area: Rect2 = Rect2(Vector2(global_position.x, global_position.z), rect.size).grow(reach)
	var near: Array[Vector3] = []
	for point: Vector3 in points:
		if area.has_point(Vector2(point.x, point.z)):
			near.append(point)
	if near.size() > MAX_LAMPS:
		var flat: Vector2 = Vector2(focus.x, focus.z)
		near.sort_custom(
			func(a: Vector3, b: Vector3) -> bool:
				return (
					Vector2(a.x, a.z).distance_squared_to(flat)
					< Vector2(b.x, b.z).distance_squared_to(flat)
				)
		)
		near.resize(MAX_LAMPS)
	var packed: PackedVector4Array = PackedVector4Array()
	packed.resize(MAX_LAMPS)
	for index: int in near.size():
		packed[index] = Vector4(near[index].x, near[index].y, near[index].z, 0.0)
	var linear: Color = color.srgb_to_linear()
	var tint: Vector3 = Vector3(linear.r, linear.g, linear.b) * energy
	var key: PackedVector4Array = packed.duplicate()
	key.append(Vector4(tint.x, tint.y, tint.z, reach))
	if key == _lamps:
		return near.size()
	_lamps = key
	for material: ShaderMaterial in [ground_mat, water_mat]:
		if material == null:
			continue
		material.set_shader_parameter("lamps", packed)
		material.set_shader_parameter("lamp_count", near.size())
		material.set_shader_parameter("lamp_color", tint)
		material.set_shader_parameter("lamp_range", reach)
	return near.size()


func _apply_tier_params() -> void:
	ground_mat.set_shader_parameter("canopy_lit", Hd2dSeaQuality.CANOPY_LIT[tier])
	water_mat.set_shader_parameter("detail", Hd2dSeaQuality.WATER_DETAIL[tier])


func _peak_shadow() -> GeometryInstance3D.ShadowCastingSetting:
	return (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if tier >= Hd2dSeaQuality.MEDIUM
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)


# ---------------------------------------------------------------- 树扇区按焦点上传、释放


## 焦点（世界格）半径内、还没上传的树扇区
func tree_sectors_wanted(focus: Vector2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var r: float = Hd2dSeaQuality.TREE_RADIUS[tier]
	var l: Vector2 = focus - rect.position
	for sk: Vector2i in _tree_secs:
		if not _tree_secs[sk]["up"] and _sector_dist(sk, l) < r:
			out.append(sk)
	out.sort_custom(
		func(a: Vector2i, b: Vector2i) -> bool: return _sector_dist(a, l) < _sector_dist(b, l)
	)
	return out


## 焦点半径（加 16 格回差）以外、已上传的树扇区：释放实例数据，不占显存
func release_far_trees(focus: Vector2) -> void:
	var r: float = Hd2dSeaQuality.TREE_RADIUS[tier] + 16.0
	var l: Vector2 = focus - rect.position
	for sk: Vector2i in _tree_secs:
		var e: Dictionary = _tree_secs[sk]
		if e["up"] and _sector_dist(sk, l) > r:
			for mmi: MultiMeshInstance3D in e["mmi"]:
				mmi.multimesh.instance_count = 0
			for caster: MultiMeshInstance3D in e["shadow"]:
				caster.multimesh.instance_count = 0
			e["up"] = false


func _sector_dist(sk: Vector2i, l: Vector2) -> float:
	var s: float = TREE_SECTOR
	var c: Vector2 = Vector2(
		clampf(l.x, sk.x * s, sk.x * s + s), clampf(l.y, sk.y * s, sk.y * s + s)
	)
	return c.distance_to(l)


## 解码一个树扇区的实例数据（纯计算，后台线程可调）：返回每组每小格一份 MultiMesh.buffer
## （第 i 组第 s 小格在 i × TREE_SPLIT² + s）；只解码本档要画的树
func decode_trees(sk: Vector2i) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = []
	var parts: int = TREE_SPLIT * TREE_SPLIT
	var part_cells: float = float(TREE_SECTOR) / TREE_SPLIT
	var origin: Vector2 = Vector2(sk) * TREE_SECTOR
	var e: Dictionary = _tree_secs[sk]
	var w: float = rect.size.x / 65535.0
	var h: float = rect.size.y / 65535.0
	var keep_ratio: float = Hd2dSeaQuality.TREE_KEEP[tier]
	var keep: int = roundi(keep_ratio * 32.0)
	var sectors: Array = e["data"]
	for i: int in sectors.size():
		var zd: Dictionary = sectors[i]
		var packed: PackedByteArray = zd["z"]
		var raw_size: int = zd["n"]
		var b: PackedByteArray = packed.decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
		var q: Vector4 = _tree_q[e["group"][i]]
		var cc: Vector4 = _tree_c[e["group"][i]]
		var n: int = b.size() / TREE_FIELDS
		var qx: float = (q.y - q.x) / 63.0
		var qy: float = (q.w - q.z) / 63.0
		# 先按小格计数（抽稀掉的记 −1），再按小格顺序写进同一份缓冲，最后按段切开
		var part_of: PackedInt32Array = PackedInt32Array()
		part_of.resize(n)
		var counts: PackedInt32Array = PackedInt32Array()
		counts.resize(parts)
		for k: int in n:
			if (b[n * 11 + k] >> 3) >= keep:
				part_of[k] = -1
				continue
			var x: float = (b[k] | (b[n + k] << 8)) * w
			var z: float = (b[n * 2 + k] | (b[n * 3 + k] << 8)) * h
			var part: int = (
				clampi(floori((z - origin.y) / part_cells), 0, TREE_SPLIT - 1) * TREE_SPLIT
				+ clampi(floori((x - origin.x) / part_cells), 0, TREE_SPLIT - 1)
			)
			part_of[k] = part
			counts[part] += 1
		var starts: PackedInt32Array = PackedInt32Array()
		starts.resize(parts)
		var total: int = 0
		for part: int in parts:
			starts[part] = total
			total += counts[part]
		var filled: PackedInt32Array = PackedInt32Array()
		filled.resize(parts)
		var buf: PackedFloat32Array = PackedFloat32Array()
		buf.resize(total * 16)
		for k: int in n:
			var part: int = part_of[k]
			if part < 0:
				continue
			var a: float = (b[n * 6 + k] >> 2) * (TAU / 64.0)
			var sxz: float = exp(q.x + (b[n * 7 + k] >> 2) * qx)
			var cs: float = cos(a) * sxz
			var sn: float = sin(a) * sxz
			var y: int = b[n * 4 + k] | (b[n * 5 + k] << 8)
			var f: int = (starts[part] + filled[part]) * 16
			filled[part] += 1
			buf[f] = cs
			buf[f + 2] = sn
			buf[f + 3] = (b[k] | (b[n + k] << 8)) * w
			buf[f + 5] = exp(q.z + (b[n * 8 + k] >> 2) * qy)
			buf[f + 7] = (y - 65536 if y >= 32768 else y) / 8192.0
			buf[f + 8] = -sn
			buf[f + 10] = cs
			buf[f + 11] = (b[n * 2 + k] | (b[n * 3 + k] << 8)) * h
			var tone: float = (b[n * 9 + k] >> 2) / 31.5
			var warm: float = (b[n * 10 + k] >> 3) / 31.0
			buf[f + 12] = tone * (cc.x + cc.y * warm)
			buf[f + 13] = tone
			buf[f + 14] = tone * (cc.z + cc.w * warm)
			buf[f + 15] = 1.0
		for part: int in parts:
			out.append(buf.slice(starts[part] * 16, (starts[part] + counts[part]) * 16))
	return out


## 把解码好的实例数据交给 MultiMesh（主线程，或块还没挂上场景树时的后台线程）
func apply_trees(sk: Vector2i, bufs: Array[PackedFloat32Array]) -> void:
	var e: Dictionary = _tree_secs[sk]
	for i: int in bufs.size():
		for list: String in ["mmi", "shadow"]:
			var mmi: MultiMeshInstance3D = e[list][i]
			var mm: MultiMesh = mmi.multimesh
			mm.instance_count = bufs[i].size() / 16
			if mm.instance_count > 0:
				mm.buffer = bufs[i]
	e["up"] = true


## 同步上传焦点半径内还没上传的树扇区（build 里在后台线程用）
func upload_trees_near(focus: Vector2) -> void:
	for sk: Vector2i in tree_sectors_wanted(focus):
		apply_trees(sk, decode_trees(sk))


## 本块占的显存估计（字节）：贴图（不含共用的地表图集）+ 树、山、浮冰的实例数据；网格是共用的不计。只读尺寸与格式，不回读显存
func vram_bytes() -> int:
	var n: int = 0
	var seen: Dictionary = {}
	for m: ShaderMaterial in [ground_mat, water_mat]:
		for k: String in [
			"hmap",
			"coast",
			"biome",
			"depth_tex",
			"river_tex",
			"pg_tint",
			"pg_a",
			"pg_b",
			"pg_sand",
			"pg_ice_a",
			"pg_ice_b",
			"pg_rock",
			"pg_mode",
			"pw_open",
			"pw_deep",
			"pw_shore",
			"pw_lagoon",
			"pw_misc",
			"pw_river"
		]:
			var t: Variant = m.get_shader_parameter(k)
			if t is ImageTexture and not seen.has(t):
				seen[t] = true
				var it: ImageTexture = t
				var bpp: int = (
					{
						Image.FORMAT_L8: 1,
						Image.FORMAT_R8: 1,
						Image.FORMAT_LA8: 2,
						Image.FORMAT_RG8: 2
					}
					. get(it.get_format(), 4)
				)
				n += it.get_width() * it.get_height() * bpp
	n += tree_instances() * 64 * 2  # 树与投影替身各一份实例数据
	for mmi: MultiMeshInstance3D in _peaks:
		n += mmi.multimesh.instance_count * 48
	return n


func tree_instances() -> int:
	var n: int = 0
	for sk: Vector2i in _tree_secs:
		for mmi: MultiMeshInstance3D in _tree_secs[sk]["mmi"]:
			var mm: MultiMesh = mmi.multimesh
			n += mm.instance_count
	return n


static func _bytes(d: Dictionary, key: String) -> PackedByteArray:
	var value: PackedByteArray = d[key]
	return value


static func _number(d: Dictionary, key: String, fallback: float) -> float:
	var value: float = d.get(key, fallback)
	return value
