# hd2d.md §11.4 V5、hd2d-battle.md §2：海战战场的海面与陆地，复用 H3 海上的着色器与材质
# （runtime/hd2d_sea_water.gdshader、hd2d_sea_ground.gdshader、Hd2dSeaSwell 浪涌）。
#
# 海上区块的贴图是按世界格烘焙的；战场是 52×48 的规则格（CombatService.get_terrain_class），两者对不上，
# 所以几何类贴图（高度、离岸距离、水深）按战场格类别在后台线程现算，地貌调色（pw_*、pg_*、biome）取战场所在
# 世界位置（BattleSide.world_position）那一点的区块参数，铺成整片同一套颜色：与切换前的海上画面同一地貌。
# 地表纹理数组、海面法线取区块共用资源。没有区块数据（测试环境、素材缺失）时退回纯色占位，接口不变。
#
# 只读规则状态；所有“随机”起伏用格坐标散列，不碰规则随机流。
class_name BattleTerrain
extends Node3D

signal built

## 地形场的网格与高度常量见 BattleTerrainFields；这里保留外部引用的别名。
const MARGIN: Vector2i = BattleTerrainFields.MARGIN
const COARSE: int = BattleTerrainFields.COARSE
const FINE: int = BattleTerrainFields.FINE
const HRANGE: Vector2 = BattleTerrainFields.HRANGE
const HSCALE: float = BattleTerrainFields.HSCALE
const COAST_RANGE: float = BattleTerrainFields.COAST_RANGE
const PAINTED_LAND: float = BattleTerrainFields.PAINTED_LAND
const PAINT_INSET: float = BattleTerrainFields.PAINT_INSET
## 文化区 → 岸崖岩性（docs/art/hd2d-battle-cliffs.md §2）。
const CLIFF_SETS: Dictionary = {
	"south_europe": "limestone",
	"islamic": "limestone",
	"north_europe": "granite",
	"japan": "granite",
	"china": "granite",
	"africa": "laterite",
	"india": "laterite",
	"southeast_asia": "laterite",
	"americas": "sandstone",
}

var projection: BattleHexProjection = BattleHexProjection.new()
var swell: Hd2dSeaSwell = Hd2dSeaSwell.new()
var tier: int = Hd2dStage.TIER_HIGH
## 用的是区块材质（否则纯色占位）。
var streaming: bool = false
var water_material: ShaderMaterial
var ground_material: ShaderMaterial
var water: MeshInstance3D
var ground: MeshInstance3D
var placeholder: Node3D
var region: Rect2 = Rect2()
## 海面观感（battle.json water：调色、暴风压暗、高光闪点，见 BattleWaterLook）。
var water_look: BattleWaterLook = BattleWaterLook.new()
## 不受光的海岸绘制图跟着光照预设的 sprite_tint 变暗（BattleLook）。
var light_tint: Color = Color.WHITE
## RC-419 第二轮：碎浪与浅水的色相补偿（BattleWaterLook.hue_comp，白天为 1）。
var light_hue: Vector3 = Vector3.ONE
## 碎浪明度倍数（BattleWaterLook.surf_gain，白天为 1）。
var surf_gain: float = 1.0
## 岸上城镇（battle.json town）与房屋材质的文化区、切图；town 为空不建。
var town_desc: Dictionary = {}
## 陆地（battle.json land）：起伏参数；grass 为 0–1 时把地表模式按此比例换成草原（盖过区块的森林底）。
var land_desc: Dictionary = {}
## 画面所见的世界范围（xz），城镇按镇摆时镇心取在这附近。
var town_focus: Rect2 = Rect2()
var town_region: StringName = &"south_europe"
var art: ArtResolver
var town: BattleShoreTown
## 岸后树林（battle.json trees）；空则不建。
var trees_desc: Dictionary = {}
var trees: BattleTrees
## 陡坎岩壁（land.walls 为真时建）。
var cliffs: BattleCliffs
## 整张海岸绘制图（land.profile 为 painted 且找到图时建；找不到图退回程序装饰）。
var paint: BattleCoastPaint
## 暴风雨幕、闪电与雾层（BattleWeather，挂在父节点下，release 不清）。
var weather_fx: Hd2dSeaWeatherFx
## 建图前按规则地形选定的绘制图方位（east、west、north、south）。
var paint_direction: String = ""
## 本次建图用的规则地形类别（绘制图的规则海格检查用）。
var rule_classes: PackedByteArray = []
## 绘制图变体（按海战地点散列，BattleCoastPaint.variant_for）。
var paint_variant: int = 1
## release() 之后、rebuild() 之前为真。
var released: bool = false
## RC-369 量帧用：本次搭建各段的时刻（微秒）与后台作业各段耗时（build_usec、loaded_usec、finished_usec、job_*）。
var timing: Dictionary = {}
var _height: Image
var _inland: Image
var _wind_dir: Vector2 = Vector2(1, 0)
var _wind01: float = 0.4
var _storm: float = 0.0
var _task: int = -1
## 共用资源与区块由主线程发起载入，两份都到了再起后台计算（后台 load 每场漏 2 个 RefCounted，见该类）。
var _loads: Hd2dThreadedLoads = Hd2dThreadedLoads.new()
var _compute_args: Array = []
## RC-369：海岸绘制图解码的后台任务与结果槽（建图时就起，与地形场计算并行）。
var _coast_task: int = -1
var _coast_out: Dictionary = {}
## RC-369：建图时借到的海上共用资源（起算时交给后台作业；没借到为 null，照旧载 shared.res 自建）。
var _borrowed: Hd2dSeaShared = null
## 上一次 build 的参数与原始 land 段（release 后 rebuild 用；build 遇缺图会把 land_desc 换成 fallback）。
var _build_args: Array = []
var _land_source: Dictionary = {}
## 当前这次后台计算的结果槽（每次起任务换新字典绑给任务，见 BattleTerrainJob）。
var _result: Dictionary = {}
var _wake: Vector4 = Vector4.ZERO
var _wake_fwd: Vector2 = Vector2(1, 0)
var _wake_length: float = 2.0


func _init() -> void:
	swell.configure(Hd2dSeaSwell.CALM, _wind_dir, 1.0, 0.35)


## classes 为 52×48 的 CombatService.TerrainClass（行优先）；chunk_root 为海图区块目录（空则占位）。
## world_cell 为战场所在世界格。区块就绪时先由主线程发起分线程载入，再在后台线程算贴图，完成后发 built。
func build(
	classes: PackedByteArray, cell_size: float, chunk_root: String, world_cell: Vector2i
) -> void:
	projection = BattleHexProjection.new(cell_size)
	_clear()
	released = false
	_build_args = [classes.duplicate(), cell_size, chunk_root, world_cell]
	_land_source = land_desc.duplicate(true)
	rule_classes = classes.duplicate()
	paint_variant = BattleCoastPaint.variant_for(world_cell)
	var grid: Vector2i = Vector2i(BattleMap.WIDTH, BattleMap.HEIGHT) + MARGIN * 2
	region = Rect2(Vector2(-MARGIN) * cell_size, Vector2(grid) * cell_size)
	var source: Hd2dSeaChunkSource = Hd2dSeaChunkSource.new(chunk_root)
	var chunk: Vector2i = Hd2dSeaChunkSource.chunk_of(Vector2(world_cell) + Vector2(0.5, 0.5))
	if (
		chunk_root.is_empty()
		or not source.has(chunk)
		or classes.size() != BattleMap.WIDTH * BattleMap.HEIGHT
	):
		Diagnostics.warn(&"view.hd2d_battle_terrain_placeholder", {"root": chunk_root})
		_build_placeholder(classes)
		built.emit()
		return
	# 整张绘制图（land.profile = painted）：按规则地形定陆地方位，这个方位缺图时改用 land.fallback 的程序地形
	# （第八轮：岩岸、台地、林冠）。
	var window: Rect2 = town_focus.grow(cell_size * 2.0) if town_focus.has_area() else Rect2()
	paint_direction = (
		BattleCoastPaint.direction_of(classes, projection, window)
		if classes.size() == BattleMap.WIDTH * BattleMap.HEIGHT
		else "east"
	)
	if (
		land_desc.get("profile", "") == "painted"
		and not BattleCoastPaint.available(art, town_region, paint_direction)
	):
		var fallback: Dictionary = land_desc.get("fallback", {})
		land_desc = fallback.duplicate()
	streaming = true
	# RC-369：要用的海岸绘制图在这里就定了（方位与变体只看规则地形和地点），交后台作业顺带解码。
	var coast_path: String = (
		BattleCoastPaint.expected_path(art, town_region, paint_variant, paint_direction)
		if land_desc.get("profile", "") == "painted"
		else ""
	)
	timing = {"build_usec": Time.get_ticks_usec()}
	if not coast_path.is_empty():
		_coast_out = {}
		_coast_task = WorkerThreadPool.add_task(
			BattleTerrainJob.decode_coast.bind(_coast_out, coast_path, paint_direction)
		)
	_compute_args = [classes.duplicate(), source, world_cell, land_desc.duplicate()]
	# RC-369：海上视图已建好同一份共用资源就借用，不再载 shared.res，只载本战场所在的区块。
	_borrowed = Hd2dSeaShared.reuse(source)
	var paths: PackedStringArray = [source.path(chunk)]
	if _borrowed == null:
		paths.insert(0, source.shared_path())
	_loads.request(paths)
	# RC-369：区块资源已在缓存里（海上视图正用着）就当场起后台计算，和开场这一帧余下的搭建并行，不等下一帧。
	if _loads.finished():
		_start_compute()


## 单挑期间释放地形（线 6 10-25 实测：单挑时海战地形贴图与子视口仍占约 135 MiB）：节点、材质、区块贴图
## 全部放掉，只留重建参数。船只此时不渲染，ship_pose 在无地形时返回零位姿。
func release() -> void:
	if released or _build_args.is_empty():
		return
	_clear()
	released = true


## 回到海战时按上一次的参数重建（后台线程算贴图，完成后发 built）。
func rebuild() -> void:
	if released:
		land_desc = _land_source.duplicate(true)
		var classes: PackedByteArray = _build_args[0]
		var cell_size: float = _build_args[1]
		var chunk_root: String = _build_args[2]
		var world_cell: Vector2i = _build_args[3]
		build(classes, cell_size, chunk_root, world_cell)


func is_ready() -> bool:
	return placeholder != null or water != null


## 后台计算是否已在跑；测试与截图可 await wait_built()。
func wait_built() -> void:
	while not is_ready():
		await get_tree().process_frame


func _exit_tree() -> void:
	_loads.drain()
	_task = BattleTerrainJob.drop(_task, _compute_args + [_result])
	_coast_task = BattleTerrainJob.drop(_coast_task, [_coast_out])
	_coast_out = {}
	_result = {}


func _process(delta: float) -> void:
	if _loads.pending() and _loads.finished():
		_start_compute()
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_compute_args = []
		var started: int = FrameLog.begin()
		timing["computed_usec"] = Time.get_ticks_usec()
		for key: String in ["job_palette_usec", "job_fields_usec"]:
			timing[key] = _result.get(key, 0)
		_finish()
		timing["finished_usec"] = Time.get_ticks_usec()
		FrameLog.lap(&"battle_terrain_finish", started)  # RC-369：地形装配（含海岸绘制图）
	swell.time += delta
	if water_material != null:
		water_material.set_shader_parameter("wave_time", swell.time)


func set_tier(value: int) -> void:
	tier = clampi(value, Hd2dStage.TIER_LOW, Hd2dStage.TIER_HIGH)
	if water_material != null:
		water_material.set_shader_parameter("detail", Hd2dSeaQuality.WATER_DETAIL[tier])
	if ground_material != null:
		ground_material.set_shader_parameter(
			"canopy_lit",
			Hd2dSeaQuality.CANOPY_LIT[tier] and Hd2dSceneDesc.flag(land_desc, "canopy", true)
		)


## 战场的风与天气：wind_direction 为规则六向（0 上，顺时针，风吹去的方向），strength 为规则风力，
## kind 为 WorldService.sea_weather()（clear、storm、calm、fog）。只影响海面画法。
func set_weather(kind: StringName, wind_direction: int, strength: int) -> void:
	var forward: Vector2 = BattleHexProjection.heading(wind_direction)
	_wind_dir = forward.rotated(Hd2dSeaSurface.VISUAL_SKEW)
	var s: float = clampf(strength / 7.0, 0.0, 1.0)
	_storm = water_look.storm if kind == &"storm" else 0.0
	match kind:
		&"storm":
			_wind01 = 0.9
			swell.configure(Hd2dSeaSwell.STORM, _wind_dir, 1.0, 0.3)
		&"calm":
			_wind01 = 0.1
			swell.configure(Hd2dSeaSwell.BECALMED, _wind_dir, 1.0, 0.35)
		_:
			_wind01 = lerpf(0.25, 0.55, s)
			swell.configure(Hd2dSeaSwell.CALM, _wind_dir, lerpf(0.7, 1.3, s), 0.35)
	_apply_waves()
	# 暴风雨幕、闪电与雾层（BattleWeather）：第一次遇到雨雾天时才建，晴天不占资源。
	if weather_fx == null and kind in [&"storm", &"fog"] and is_inside_tree():
		weather_fx = BattleWeather.attach(self, art)
	if weather_fx != null:
		weather_fx.set_weather(kind, false)


## battle.json water 段：grade_r/g/b 海水调色，storm 暴风压暗程度。
func configure_water(desc: Dictionary) -> void:
	water_look = BattleWaterLook.from_desc(desc)


func set_light_tint(tint: Color, hue: Vector3 = Vector3.ONE, gain: float = 1.0) -> void:
	light_tint = tint
	light_hue = hue
	surf_gain = gain
	if paint != null:
		paint.set_tint(tint)
	_dim_shore()


## RC-419：绘制岸图海战的浅水带跟光照预设的 sprite_tint 一起压暗（黄昏、夜里不显得像一块亮色片）。
func _dim_shore() -> void:
	if water_material != null and land_desc.get("profile", "") == "painted":
		var tint: Vector3 = Vector3(light_tint.r, light_tint.g, light_tint.b)
		water_material.set_shader_parameter("shore_dim", tint)
		water_material.set_shader_parameter("surf_hue", light_hue)
		water_material.set_shader_parameter("surf_gain", surf_gain)
		water_material.set_shader_parameter("shore_dim_mix", water_look.shore_dim_mix)


## 一艘船的航迹与船首浪（海面着色器只画一艘）：point 为船中心（世界 xz），forward 为船头方向，speed01 0–1。
func set_wake(point: Vector2, forward: Vector2, length: float, speed01: float) -> void:
	_wake = Vector4(point.x, point.y, 0.0, clampf(speed01, 0.0, 1.0))
	if forward.length_squared() > 1e-6:
		_wake_fwd = forward.normalized()
	_wake_length = length
	if water_material == null:
		return
	water_material.set_shader_parameter("ship_pos", point)
	water_material.set_shader_parameter("ship_fwd", _wake_fwd)
	water_material.set_shader_parameter("ship_len", length)
	water_material.set_shader_parameter("ship_speed", _wake.w)


## 船随浪：(浮起高度, 纵摇, 横摇)，与海面同一组浪；占位海面无浪。
func ship_pose(point: Vector2, forward: Vector2, length: float) -> Vector3:
	if not streaming:
		return Vector3.ZERO
	return swell.ship_pose(point, forward.normalized(), length)


## 浪高（米），格子贴花随浪起伏用。
func wave_height(point: Vector2) -> float:
	return swell.at(point).z if streaming else 0.0


## 海面着色器的浪参数，格子贴花与海面共用。
## 风（世界 xz，长度为 0–1 的风力），烟顺风飘用。
func wind_vector() -> Vector2:
	return _wind_dir.normalized() * _wind01


func wave_uniforms() -> Dictionary:
	return {
		"waves": swell.uniform_array(),
		"wave_n": swell.waves.size() if streaming else 0,
		"wave_time": swell.time
	}


func _apply_waves() -> void:
	if water_material == null:
		return
	water_material.set_shader_parameter("waves", swell.uniform_array())
	water_material.set_shader_parameter("wave_n", swell.waves.size())
	water_material.set_shader_parameter("wave_amp_sum", swell.amp_sum)
	water_material.set_shader_parameter("wind_dir", _wind_dir)
	water_material.set_shader_parameter("wind", _wind01)
	water_material.set_shader_parameter("storm", _storm)


func _clear() -> void:
	_loads.drain()
	_task = BattleTerrainJob.drop(_task, _compute_args + [_result])
	_coast_task = BattleTerrainJob.drop(_coast_task, [_coast_out])
	_coast_out = {}
	_result = {}
	_compute_args = []
	_borrowed = null
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	water = null
	ground = null
	placeholder = null
	water_material = null
	ground_material = null
	town = null
	trees = null
	cliffs = null
	paint = null
	_height = null
	_inland = null
	streaming = false


## 主线程：资源都到了先装配共用资源（load 命中缓存）再起后台计算。参数由 _compute_args 持有到任务回收后，区块资源不在线程池里析构（RC-090 卡死）。
func _start_compute() -> void:
	var loaded: Array[Resource] = _loads.collect()
	if _compute_args.size() < 4:
		return
	var classes: PackedByteArray = _compute_args[0]
	var source: Hd2dSeaChunkSource = _compute_args[1]
	var world_cell: Vector2i = _compute_args[2]
	var land: Dictionary = _compute_args[3]
	timing["loaded_usec"] = Time.get_ticks_usec()
	# RC-369：海上视图已建好同一份共用资源就借用（只读），不在开战时于主线程重建贴图数组与网格。
	var shared: Hd2dSeaShared = _borrowed
	_borrowed = null
	var chunk_res: Resource = loaded[loaded.size() - 1] if not loaded.is_empty() else null
	if shared == null:
		shared = Hd2dSeaShared.new(source)
		if loaded.size() < 2 or loaded[0] == null or not shared.load_all():
			shared = null
	_compute_args = [shared, chunk_res]
	_result = {}
	var job: Callable = BattleTerrainJob.compute.bind(
		_result, classes, shared, chunk_res, world_cell, projection.cell_size, land
	)
	_task = WorkerThreadPool.add_task(job)


## 主线程：用后台算好的场与调色建网格、材质。
func _finish() -> void:
	var data: Dictionary = _result
	_result = {}
	var shared: Hd2dSeaShared = data.get("shared")
	if shared == null:
		# RC-485 审计：共用资源失败早退时也把已派出的海岸解码任务收尾，不留悬挂后台任务。
		_coast_task = BattleTerrainJob.drop(_coast_task, [_coast_out])
		_coast_out = {}
		Diagnostics.warn(&"view.hd2d_battle_terrain_placeholder", {"reason": "shared"})
		streaming = false
		_build_placeholder(PackedByteArray())
		built.emit()
		return
	var palette: Dictionary = data.get("palette", {})
	var depth_image: Image = data["depth"]
	var depth: ImageTexture = ImageTexture.create_from_image(depth_image)
	water_material = ShaderMaterial.new()
	water_material.shader = Hd2dSeaShared.WATER_SHADER
	water_material.set_shader_parameter("depth_tex", depth)
	water_material.set_shader_parameter("surf_own", land_desc.get("profile", "") == "painted")
	water_material.set_shader_parameter("normal_tex", shared.water_normal)
	water_material.set_shader_parameter("region_size", region.size)
	water_material.set_shader_parameter(
		"tile_off", Vector3(region.position.x, 0.0, region.position.y)
	)
	water_material.set_shader_parameter("wake_on", true)
	water_material.set_shader_parameter("trail_n", 0)
	water_look.apply(water_material)
	if land_desc.get("profile", "") == "painted":
		water_look.apply_shore(water_material, projection.cell_size)
		_dim_shore()
	for key: String in ["pw_open", "pw_deep", "pw_shore", "pw_lagoon", "pw_misc", "pw_river"]:
		if palette.has(key):
			var image: Image = palette[key]
			if key in ["pw_open", "pw_deep", "pw_shore", "pw_lagoon"]:
				image = graded(image, water_look.grade)
			water_material.set_shader_parameter(key, ImageTexture.create_from_image(image))
	water = MeshInstance3D.new()
	water.name = "Water"
	var water_mesh: PlaneMesh = PlaneMesh.new()
	water_mesh.size = region.size
	var segments: float = Hd2dSeaQuality.WATER_SEGMENTS[tier] / projection.cell_size  # 每格（非每单位）
	water_mesh.subdivide_width = int(region.size.x * segments) - 1
	water_mesh.subdivide_depth = int(region.size.y * segments) - 1
	water.mesh = water_mesh
	water.material_override = water_material
	water.position = Vector3(region.get_center().x, 0.0, region.get_center().y)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	_height = data.get("height")
	_inland = data.get("inland")
	if data.get("any_land", false):
		_build_ground(data, shared, palette)
		if land_desc.get("profile", "") == "painted":
			paint = BattleCoastPaint.new()
			paint.name = "CoastPaint"
			add_child(paint)
			var signed: Image = data["signed"]
			var hex: Image = data["hex"]
			var prepared: Dictionary = _take_coast()
			var painted_at: int = FrameLog.begin()
			paint.build(
				self,
				signed,
				art,
				town_region,
				town_focus,
				paint_direction,
				land_desc,
				hex,
				paint_variant,
				prepared
			)
			FrameLog.lap(&"battle_coast_build", painted_at)
			paint.set_tint(light_tint)
			water_look.apply_edge(paint, projection.cell_size)
		if paint == null or not paint.painted:
			_decorate(shared, palette)
	# RC-485 审计：无陆地或未走绘制岸图分支时也即时收尾海岸解码任务，不悬挂到场景退出。
	if _coast_task >= 0:
		_coast_task = BattleTerrainJob.drop(_coast_task, [_coast_out])
		_coast_out = {}
	set_tier(tier)
	_apply_waves()
	set_wake(Vector2(_wake.x, _wake.y), _wake_fwd, _wake_length, _wake.w)
	built.emit()


## 主线程：取回海岸绘制图的解码结果（建图时起的任务，此时一般早已做完；没做完则经 Hd2dTaskWait 带泵等待，
## 超时返回空字典改由主线程载入，绝不并发读仍在运行的后台任务字典，RC-485 审计）。
func _take_coast() -> Dictionary:
	if _coast_task < 0:
		return {}
	var task: int = _coast_task
	var out: Dictionary = _coast_out
	_coast_task = -1
	_coast_out = {}
	if not Hd2dTaskWait.join(task, "海战海岸绘制图", Callable(), [out]):
		return {}
	timing["job_coast_usec"] = out.get("usec", 0)
	return out


func _build_ground(data: Dictionary, shared: Hd2dSeaShared, palette: Dictionary) -> void:
	var hmap_image: Image = data["hmap"]
	var hmap: ImageTexture = ImageTexture.create_from_image(hmap_image)
	var hgrid: Vector2 = Vector2(hmap_image.get_width(), hmap_image.get_height())
	ground_material = ShaderMaterial.new()
	ground_material.shader = Hd2dSeaShared.GROUND_SHADER
	ground_material.set_shader_parameter("hmap", hmap)
	ground_material.set_shader_parameter("hgrid", hgrid)
	ground_material.set_shader_parameter("hrange", HRANGE)
	ground_material.set_shader_parameter("hscale", HSCALE)
	ground_material.set_shader_parameter("region_size", region.size)
	ground_material.set_shader_parameter("coast_range", COAST_RANGE)
	ground_material.set_shader_parameter("coast_from_height", false)
	for key: String in [
		"slope_rock", "slope_shade", "slope_from", "slope_to", "zone_forest_from", "zone_band"
	]:
		if land_desc.has(key):
			ground_material.set_shader_parameter(key, Hd2dSceneDesc.number(land_desc, key, 0.0))
	# 按离岸距离分区：台地草地、山坡林冠（battle.json 的 land.zone）。
	ground_material.set_shader_parameter("zone_on", Hd2dSceneDesc.flag(land_desc, "zone", false))
	if land_desc.has("slope_tint"):
		var tint: Color = Hd2dSceneDesc.color(land_desc, "slope_tint", Color.WHITE)
		ground_material.set_shader_parameter("slope_tint", Vector3(tint.r, tint.g, tint.b) * 2.0)
	var inland_image: Image = data["inland"]
	ground_material.set_shader_parameter(
		"zone_inland", ImageTexture.create_from_image(inland_image)
	)
	ground_material.set_shader_parameter("ground", shared.ground_layers)
	ground_material.set_shader_parameter("canopy_normal", shared.canopy_normal)
	var coast_image: Image = data["coast"]
	ground_material.set_shader_parameter("coast", ImageTexture.create_from_image(coast_image))
	ground_material.set_shader_parameter(
		"tile_off", Vector3(region.position.x, 0.0, region.position.y)
	)
	for key: String in [
		"biome", "pg_tint", "pg_a", "pg_b", "pg_sand", "pg_ice_a", "pg_ice_b", "pg_rock", "pg_mode"
	]:
		if palette.has(key):
			var image: Image = palette[key]
			if key == "pg_mode" and land_desc.has("grass"):
				image = grassed(image, Hd2dSceneDesc.number(land_desc, "grass", 0.0))
			# 草地两色（land_a、land_b）可由 land 段指定，A 通道（岩地、沙丘参数）沿用区块。
			var tint_key: String = {"pg_a": "land_a", "pg_b": "land_b"}.get(key, "")
			if not tint_key.is_empty() and land_desc.has(tint_key):
				image = recolored(image, Hd2dSceneDesc.color(land_desc, tint_key, Color.WHITE))
			ground_material.set_shader_parameter(key, ImageTexture.create_from_image(image))
	ground = MeshInstance3D.new()
	ground.name = "Ground"
	var mesh: PlaneMesh = PlaneMesh.new()
	mesh.size = region.size
	# 顶点正好落在高度图格点上（着色器 texelFetch 按格点取高）。
	mesh.subdivide_width = int(hgrid.x) - 2
	mesh.subdivide_depth = int(hgrid.y) - 2
	ground.mesh = mesh
	ground.material_override = ground_material
	ground.position = Vector3(region.get_center().x, 0.0, region.get_center().y)
	# 视锥剔除按网格原始包围盒（平面）算，顶点被着色器抬高后要放宽。
	ground.extra_cull_margin = (HRANGE.y - HRANGE.x) * HSCALE
	add_child(ground)


## 地表模式权重图（R 雪原、G 沙丘、B 草原、A 水田，森林 = 1 − 合计）按 grass 比例换成草原：
## 其余模式同比缩小，草原补足。0 不变，1 全是草原。
static func grassed(image: Image, grass: float) -> Image:
	var result: Image = image.duplicate() as Image
	var weights: Color = result.get_pixel(0, 0)
	var keep: float = 1.0 - clampf(grass, 0.0, 1.0)
	var mixed: Color = Color(
		weights.r * keep, weights.g * keep, weights.b * keep + (1.0 - keep), weights.a * keep
	)
	result.set_pixel(0, 0, mixed)
	return result


## 1×1 调色图换 RGB，保留 A。
static func recolored(image: Image, color: Color) -> Image:
	var result: Image = image.duplicate() as Image
	var alpha: float = result.get_pixel(0, 0).a
	result.set_pixel(0, 0, Color(color.r, color.g, color.b, alpha))
	return result


## 1×1 调色图的 RGB 按线性空间乘 grade（A 是别的参数，不动）。
static func graded(image: Image, grade: Vector3) -> Image:
	var result: Image = image.duplicate() as Image
	var color: Color = result.get_pixel(0, 0)
	var linear: Color = color.srgb_to_linear()
	var scaled: Color = Color(linear.r * grade.x, linear.g * grade.y, linear.b * grade.z, 1.0)
	var back: Color = scaled.linear_to_srgb()
	result.set_pixel(0, 0, Color(back.r, back.g, back.b, color.a))
	return result


## 程序拼的陆地装饰（没有整张绘制图时）：小镇、岩壁、树林。
func _decorate(shared: Hd2dSeaShared, palette: Dictionary) -> void:
	if not town_desc.is_empty():
		town = BattleShoreTown.new()
		town.name = "Town"
		add_child(town)
		town.build(self, town_desc, town_region, art, town_focus)
	if Hd2dSceneDesc.flag(land_desc, "walls", false):
		_build_cliffs(shared, palette)
	if not trees_desc.is_empty():
		trees = BattleTrees.new()
		trees.name = "Trees"
		add_child(trees)
		var houses: PackedVector2Array = town.points if town != null else PackedVector2Array()
		trees.build(self, shared, trees_desc, town_region, houses, tier)


func _build_cliffs(shared: Hd2dSeaShared, palette: Dictionary) -> void:
	var steps: Array[Vector2] = [
		Vector2(
			Hd2dSceneDesc.number(land_desc, "cliff_from", 0.3),
			Hd2dSceneDesc.number(land_desc, "cliff_to", 1.2)
		)
	]
	if Hd2dSceneDesc.number(land_desc, "step_height", 0.0) > 0.0:
		var step_at: float = Hd2dSceneDesc.number(
			land_desc, "step_at", Hd2dSceneDesc.number(land_desc, "terrace_to", 4.0)
		)
		steps.append(Vector2(step_at, step_at + 0.5))
	var tint: Color = Color(0.62, 0.56, 0.48)
	if palette.has("pg_rock"):
		var rock: Image = palette["pg_rock"]
		tint = rock.get_pixel(0, 0)
	var extra: Color = Hd2dSceneDesc.color(land_desc, "slope_tint", Color(0.5, 0.5, 0.5))
	tint = Color(tint.r * extra.r * 2.0, tint.g * extra.g * 2.0, tint.b * extra.b * 2.0)
	var maps: Dictionary = {}
	var rock_set: String = CLIFF_SETS.get(String(town_region), "limestone")
	for key: String in ["cliff", "cliff_top", "cliff_foot"]:
		for candidate: String in [rock_set, "limestone"]:
			var texture: Texture2D = (
				(
					art.resolve(
						StringName("hd2d:battle:land:%s:mat:%s" % [candidate, key]), &"hd2d"
					)
					as Texture2D
				)
				if art != null
				else null
			)
			if texture != null:
				maps[key] = texture
				break
	cliffs = BattleCliffs.new()
	cliffs.name = "Cliffs"
	add_child(cliffs)
	cliffs.build(
		self,
		steps,
		shared.ground_layers,
		maps,
		tint,
		Hd2dSceneDesc.number(land_desc, "wall_jag", 0.12),
		tier
	)


## 地面高度（世界单位）：按地形场的细格高度双线性取样；没有地形场时为 0。
func ground_height(point: Vector2) -> float:
	return _sample(_height, point, region.size / Vector2(_size_of(_height) - Vector2i.ONE), 0.0)


## 小镇只建在第一层台地上：有第二道坎时为坎前 0.4 格，否则不限（离岸格数）。
func town_limit() -> float:
	if Hd2dSceneDesc.number(land_desc, "step_height", 0.0) <= 0.0:
		return INF
	var terrace_to: float = Hd2dSceneDesc.number(land_desc, "terrace_to", 4.0)
	return Hd2dSceneDesc.number(land_desc, "step_at", terrace_to) - 0.4


## 离岸格数场（粗格，R 为格数）；没有地形场时为 null。
func inland_image() -> Image:
	return _inland


## 离岸格数（陆地上到最近水面的格数，水上为 0）。
func inland_cells(point: Vector2) -> float:
	return _sample(
		_inland,
		point - Vector2.ONE * 0.5 * (region.size / Vector2(_size_of(_inland))),
		region.size / Vector2(_size_of(_inland)),
		0.0
	)


static func _size_of(image: Image) -> Vector2i:
	return Vector2i(image.get_width(), image.get_height()) if image != null else Vector2i(2, 2)


func _sample(image: Image, point: Vector2, step: Vector2, fallback: float) -> float:
	if image == null:
		return fallback
	var local: Vector2 = (point - region.position) / step
	var size: Vector2i = _size_of(image)
	var x0: int = clampi(floori(local.x), 0, size.x - 1)
	var y0: int = clampi(floori(local.y), 0, size.y - 1)
	var x1: int = mini(x0 + 1, size.x - 1)
	var y1: int = mini(y0 + 1, size.y - 1)
	var f: Vector2 = (local - Vector2(x0, y0)).clamp(Vector2.ZERO, Vector2.ONE)
	var top: float = lerpf(image.get_pixel(x0, y0).r, image.get_pixel(x1, y0).r, f.x)
	var bottom: float = lerpf(image.get_pixel(x0, y1).r, image.get_pixel(x1, y1).r, f.x)
	return lerpf(top, bottom, f.y)


static func _single(palette: Dictionary, key: String) -> ImageTexture:
	var image: Image = palette[key]
	return ImageTexture.create_from_image(image)


## 没有区块数据时的纯色占位：海面平面加海岸、陆地盒（与 V0 相同的画法）。
func _build_placeholder(classes: PackedByteArray) -> void:
	placeholder = Node3D.new()
	placeholder.name = "Placeholder"
	add_child(placeholder)
	var size: Vector2 = region.size
	var plane: MeshInstance3D = Hd2dPlaceholder.ground(size, Color("347b98"))
	plane.position = Vector3(region.get_center().x, -0.02, region.get_center().y)
	placeholder.add_child(plane)
	if classes.size() != BattleMap.WIDTH * BattleMap.HEIGHT:
		return
	var coast: Array[Transform3D] = []
	var land: Array[Transform3D] = []
	for y: int in BattleMap.HEIGHT:
		for x: int in BattleMap.WIDTH:
			var kind: int = classes[y * BattleMap.WIDTH + x]
			if kind == CombatService.TerrainClass.WATER:
				continue
			var tall: float = 0.2 if kind == CombatService.TerrainClass.COAST else 0.6
			var placed: Transform3D = Transform3D(
				Basis.IDENTITY.scaled(Vector3(1, tall, 1)),
				projection.center(Vector2i(x, y), tall * 0.5)
			)
			if kind == CombatService.TerrainClass.COAST:
				coast.append(placed)
			else:
				land.append(placed)
	var box: Vector3 = Vector3(projection.cell_size, 1.0, projection.cell_size)
	placeholder.add_child(Hd2dPlaceholder.boxes(coast, Color("b2a478"), box))
	placeholder.add_child(Hd2dPlaceholder.boxes(land, Color("67744e"), box))
