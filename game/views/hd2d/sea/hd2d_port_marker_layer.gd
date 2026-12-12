# hd2d.md §11.4 V3：港口标记层。每港一个标记，立在港口表 world_x、world_y 的 2×2 占地中心；
# 档位（补给港、小、中、大）读 content/hd2d/port_sizes.json（tools/hd2d/build_port_sizes.py 按原版开局经济生成，
# 草稿待主导审定），表里没有的港按 ports.default_size。
# 港名由界面层在旗舰靠近或点选港口时显示，本层不画字。
# 有区块地形时（Hd2dSeaGround.chunk_ready）港口画成挂牌徽标 hd2d:sea:port:plaque（审计 ART-6 定用徽标，迁自航行 demo），
# 挂在区块节点下：随区块显示隐藏、东西向环绕时一起平移；每港配一盏暖色夜灯，光照预设为 night 时点亮。
# 夜灯不用 OmniLight3D（NAV-23：画面里有一盏点光整帧就多约 1 ms）：照在地面、海面上的光由区块着色器按
# lamp_points() 自己算（Hd2dSeaChunk.set_lamps），这里只挂灯的位置节点与两盏自发光灯笼。
# 没有区块数据（占位地形）时仍画按档位缩放的占位标记。港口样式用户已定为 logo 木板，不做港镇微缩。
class_name Hd2dPortMarkerLayer
extends Node3D

const SIZES_FILE: String = "port_sizes.json"
## 徽标模型 plaque.glb 的半边长（模型单位，包围盒 ±0.53）；挂过徽标后改用实测值。
const PLAQUE_HALF: float = 0.53
## 停港船与徽标之间至少留的空隙（格）。
const BERTH_MARGIN: float = 0.1
## 找泊位的范围（格）：船长、航向放不下时往外找，塞维利亚这类窄水道港要到开阔处（RC-109）
const BERTH_REACH: int = 6
## 原航向放不下时（窄港多船停港），NPC 停港船换船头方向再找、找到这么远为止（RC-109 第二轮，主导 12-04 定方案甲）
const BERTH_REACH_TURNED: int = 10
## 船体沿船长取几个点查是否落在陆地上（两端各一，中间均分）
const HULL_SAMPLES: int = 9
## 船体半宽（格），沿两舷各再取一排点
const HULL_HALF_BEAM: float = 0.25
## 船体检查四周再留的余量（格）：海岸美术比逻辑海陆格往海里伸，按逻辑格刚好放下的船头会擦到沙滩（主导 2026-10-29）
const HULL_MARGIN: float = 0.3
## 别的船的泊位登记多少帧没刷新就不再占位（那艘船已离开视窗或起航）
const BERTH_STALE_FRAMES: int = 300
## 旗舰在泊位登记里的键（舰队 uid 都不为负）；旗舰的航向由视图写进 player_heading
const PLAYER_BERTH: int = -2
## 夜灯照地面、海面的默认强度倍数（见 surface_gain）。2026-10-28 按与旧点光的逐块对照定：
## 里斯本沙地 1.0 时偏暗约 4 色阶、1.4 时偏亮约 2 色阶，海面 1.4 时与点光一致
const SURFACE_GAIN: float = 1.25
## 夜里徽标被灯照亮的默认强度倍数（见 plaque_glow）：0.5、1、2 时徽标红通道比点光低 23、17、10 色阶，外推取 3.5
const PLAQUE_GLOW: float = 3.5
const PLAQUE_GLOW_SHADER: Shader = preload("runtime/hd2d_sea_plaque_glow.gdshader")
var cell_meters: float = 1.0
var color: Color = Color("c9b48a")
var default_size: String = "medium"
## 档位 → 标记边长（米）。
var size_meters: Dictionary = {"supply": 1.0, "small": 1.2, "medium": 1.6, "large": 2.2}
## 港口稳定 key（如 original:port:0）→ 档位；没有档位表时为空。
var sizes: Dictionary = {}
var resolver: ArtResolver
var plaque_id: StringName = &"hd2d:sea:port:plaque"
var plaque_scale: float = 1.25
var night: bool = false
## 夜晚程度 0–1（昼夜连续渐变，用户 2026-11-07）：夜灯照地面、海面与徽标的强度都乘它；大于 0 就点灯
var night_amount: float = 0.0
## 夜灯照地面、海面的强度倍数（乘在 night_light.energy 上），按与旧点光的逐像素对照调定
var surface_gain: float = SURFACE_GAIN
## 夜里徽标被灯照亮的强度倍数（乘在 night_light.energy 上），按与旧点光的对照截图调定
var plaque_glow: float = PLAQUE_GLOW
## 旗舰的规则航向（0–7），停港让位时按它查船体是否压岸（berth 的 key 为 PLAYER_BERTH 且没给航向时）
var player_heading: int = -1
var _light: Dictionary = {}
var _lights: Array[Node3D] = []
## 徽标里的网格（夜里挂 _glow 叠层）与按反照率贴图共用的叠层材质
var _plaque_meshes: Array[MeshInstance3D] = []
var _glows: Dictionary = {}
## 上次给区块点过夜灯（换到白天时要关一次）
var _lamps_lit: bool = false
var _streaming: bool = false
## 港口所在格（港口表 world_x、world_y），停港船让位用。
var _port_cells: Array[Vector2i] = []
## 停港船的泊位登记：船（舰队 uid）→ {cell, length, heading, spot, frame}。同一港后来的船避开已占的泊位，
## 同一艘船位置、船长、航向不变时沿用原泊位，不随别的船跳动（RC-109）。
var _berths: Dictionary = {}
## 旗舰最近一次画在哪：{spot, length, frame}（berth 以 PLAYER_BERTH 调用时记下，不论停港与否；不进 _berths）。
var _player: Dictionary = {}
## 徽标模型的包围盒（模型单位，未缩放）；第一次挂徽标时量出，量出前为空。
var _plaque_box: AABB = AABB()


func configure(desc: Dictionary, meters: float, reader: Hd2dSceneDesc) -> void:
	LoadingPulse.beat()
	cell_meters = meters
	var ports: Dictionary = Hd2dSceneDesc.section(desc, "ports")
	color = Hd2dSceneDesc.color(ports, "color", color)
	default_size = Hd2dSceneDesc.text(ports, "default_size", default_size)
	plaque_id = StringName(Hd2dSceneDesc.text(ports, "plaque", String(plaque_id)))
	plaque_scale = Hd2dSceneDesc.number(ports, "plaque_scale", plaque_scale)
	_light = Hd2dSceneDesc.section(ports, "night_light")
	var meters_by_size: Dictionary = Hd2dSceneDesc.section(ports, "size_meters")
	for key: Variant in meters_by_size:
		size_meters[str(key)] = Hd2dSceneDesc.number(meters_by_size, str(key), 1.6)
	# 档位表未登记进索引时不读（不记错误），都按默认档位。
	if reader != null and reader.listed(SIZES_FILE):
		sizes = Hd2dSceneDesc.section(reader.read(SIZES_FILE), "ports")


func size_of(port_key: String) -> String:
	return Hd2dSceneDesc.text(sizes, port_key, default_size)


## 按港口表重建全部标记（每港一个，读档或换数据时调用）。
func build(data: GameData) -> void:
	LoadingPulse.beat()
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_port_cells.clear()
	if data == null:
		return
	for row: Dictionary in data.table(&"ports"):
		var port: PortDef = PortDef.new(row)
		if port.world_x < 0 or port.world_y < 0:
			continue
		LoadingPulse.beat()
		_port_cells.append(Vector2i(port.world_x, port.world_y))
		var edge: float = Hd2dSceneDesc.number(size_meters, size_of(port.key), 1.6) * cell_meters
		var marker: MeshInstance3D = Hd2dPlaceholder.marker(color, edge)
		marker.name = "Port_%d" % port.id
		marker.position = (
			Hd2dSeaFleetLayer.ship_point(Vector2i(port.world_x, port.world_y), cell_meters)
			+ Vector3(0, 0.62, 0)
		)
		marker.set_meta(&"port_id", port.id)
		marker.visible = not _streaming
		add_child(marker)


## 区块地形载好一块：给块里的每个港挂徽标与夜灯（取不到徽标模型时只挂夜灯，占位标记照常显示）。
func attach_chunk(chunk: Hd2dSeaChunk) -> void:
	if chunk == null:
		return
	var scene: PackedScene = resolver.resolve_model(plaque_id) if resolver != null else null
	set_streaming(scene != null)
	for raw: Variant in chunk.ports:
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var local: Vector3 = chunk.port_local(entry)
		if scene != null:
			var plaque: Node3D = scene.instantiate() as Node3D
			plaque.name = "Plaque_%d" % int(Hd2dSceneDesc.number(entry, "id", -1))
			plaque.scale = Vector3.ONE * plaque_scale * cell_meters
			plaque.position = local + Vector3(0.0, 0.01, 0.0)
			plaque.set_meta(&"port_id", int(Hd2dSceneDesc.number(entry, "id", -1)))
			chunk.add_child(plaque)
			if _plaque_box.size == Vector3.ZERO:
				_plaque_box = bounds_of(plaque)
			for found: Node in plaque.find_children("*", "MeshInstance3D", true, false):
				var mesh: MeshInstance3D = found
				mesh.material_overlay = _glow_for(mesh) if night else null
				_plaque_meshes.append(mesh)
		# 夜灯高度从区块原点（海平面）算，不加港口地面高度：与航行 demo 一致，灯离徽标近、照得亮。
		var lamp: Node3D = Node3D.new()
		lamp.name = "NightLight_%d" % int(Hd2dSceneDesc.number(entry, "id", -1))
		lamp.position = Vector3(
			local.x,
			Hd2dSceneDesc.number(_light, "height", 1.0) * cell_meters,
			local.z + Hd2dSceneDesc.number(_light, "offset", 0.6) * cell_meters
		)
		lamp.visible = night
		lamp.set_meta(&"port_point", local)
		chunk.add_child(lamp)
		_add_lantern(lamp, local)
		_lights.append(lamp)


## 木板前沿左右两盏自发光小灯笼（用户 2026-10-22：夜里港口要有明显的暖光）：亮度高过泛光阈值，夜间色调下也能晕出暖光；
## 两盏是为了旗舰停在港口格时至少露出一盏。挂在夜灯下，随夜灯一起显示、隐藏；高度按港口地面算。
func _add_lantern(lamp: Node3D, local: Vector3) -> void:
	var lantern: Dictionary = Hd2dSceneDesc.section(_light, "lantern")
	var radius: float = Hd2dSceneDesc.number(lantern, "radius", 0.0) * cell_meters
	if radius <= 0.0:
		return
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 8
	sphere.rings = 4
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color.BLACK
	material.emission_enabled = true
	material.emission = Hd2dSceneDesc.color(_light, "color", Color("ffb35c"))
	material.emission_energy_multiplier = Hd2dSceneDesc.number(lantern, "emission", 4.0)
	sphere.material = material
	var spread: float = Hd2dSceneDesc.number(lantern, "spread", 0.5) * cell_meters
	for side: int in [-1, 1]:
		var node: MeshInstance3D = MeshInstance3D.new()
		node.name = "Lantern" if side < 0 else "Lantern2"
		node.mesh = sphere
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var target: Vector3 = Vector3(
			local.x + spread * side,
			local.y + Hd2dSceneDesc.number(lantern, "height", 0.15) * cell_meters,
			local.z + Hd2dSceneDesc.number(lantern, "offset", 0.55) * cell_meters
		)
		node.position = target - lamp.position
		lamp.add_child(node)


## 夜灯开关（光照预设 night）。
func set_night(value: bool) -> void:
	set_night_amount(1.0 if value else 0.0)


## 夜晚程度（0–1）：灯随天色渐亮渐暗，不再整夜一下子开关。
func set_night_amount(value: float) -> void:
	# RC-443：逐帧日志分段 sea_night（日志关着时不记）
	var started: int = FrameLog.begin()
	_set_night_amount_body(value)
	FrameLog.lap(&"sea_night", started)


func _set_night_amount_body(value: float) -> void:
	var amount: float = clampf(value, 0.0, 1.0)
	if is_equal_approx(amount, night_amount) and (amount > 0.0) == night:
		return
	night_amount = amount
	for glow: ShaderMaterial in _glows.values():
		glow.set_shader_parameter("glow", _plaque_glow_color())
	var lit: bool = amount > 0.0
	if lit == night:
		return
	night = lit
	_prune_lights()
	for lamp: Node3D in _lights:
		lamp.visible = night
	for mesh: MeshInstance3D in _plaque_meshes:
		mesh.material_overlay = _glow_for(mesh) if night else null


## 徽标网格夜里的受光叠层（NAV-23，见 hd2d_sea_plaque_glow.gdshader）：按网格第一个材质的反照率贴图与颜色共用一份。
func _glow_for(mesh: MeshInstance3D) -> ShaderMaterial:
	var texture: Texture2D = null
	var albedo: Color = Color.WHITE
	if mesh.mesh != null and mesh.mesh.get_surface_count() > 0:
		var material: Material = mesh.get_active_material(0)
		if material is BaseMaterial3D:
			var base: BaseMaterial3D = material
			texture = base.albedo_texture
			albedo = base.albedo_color
	var key: String = (
		"%s|%s" % [str(texture.get_rid()) if texture != null else "", albedo.to_html()]
	)
	var glow: ShaderMaterial = _glows.get(key, null)
	if glow == null:
		glow = ShaderMaterial.new()
		glow.shader = PLAQUE_GLOW_SHADER
		glow.set_shader_parameter("albedo_tex", texture)
		glow.set_shader_parameter("use_tex", texture != null)
		glow.set_shader_parameter("base_color", albedo)
		_glows[key] = glow
	glow.set_shader_parameter("glow", _plaque_glow_color())
	return glow


func _plaque_glow_color() -> Vector3:
	var linear: Color = lamp_color().srgb_to_linear()
	var strength: float = Hd2dSceneDesc.number(_light, "energy", 1.6) * plaque_glow * night_amount
	return Vector3(linear.r, linear.g, linear.b) * strength


## 有徽标挂在区块上时隐藏占位标记。
func set_streaming(value: bool) -> void:
	_streaming = value
	for child: Node in get_children():
		if child is Node3D:
			(child as Node3D).visible = not value


## 夜里要画屏幕暖光晕的港口（世界坐标）：夜灯亮着且所在区块显示中。
func glow_points() -> Array[Vector3]:
	var result: Array[Vector3] = []
	if not night:
		return result
	_prune_lights()
	for lamp: Node3D in _lights:
		var holder: Node3D = lamp.get_parent() as Node3D
		if holder == null or not lamp.is_visible_in_tree():
			continue
		var point: Vector3 = lamp.get_meta(&"port_point", Vector3.ZERO)
		result.append(holder.to_global(point))
	return result


## 夜里亮着、所在区块显示中的夜灯位置（世界坐标），交给区块着色器照地面、海面；白天为空。
func lamp_points() -> Array[Vector3]:
	var result: Array[Vector3] = []
	if not night:
		return result
	_prune_lights()
	for lamp: Node3D in _lights:
		if lamp.is_visible_in_tree():
			result.append(lamp.global_position)
	return result


## 每帧：夜灯照在显示中区块的地面、海面上（区块着色器自己算，见 Hd2dSeaChunk.set_lamps）；换到白天时关一次。
## focus 为镜头焦点（一块里灯多于 Hd2dSeaChunk.MAX_LAMPS 时取离它最近的）。
func light_chunks(chunks: Array[Hd2dSeaChunk], focus: Vector3) -> void:
	if not (night or _lamps_lit):
		return
	var points: Array[Vector3] = lamp_points()
	for chunk: Hd2dSeaChunk in chunks:
		chunk.set_lamps(points, focus, lamp_color(), lamp_energy(), lamp_range())
	_lamps_lit = night


## 夜灯的颜色、强度（已乘 surface_gain）与照射半径（米），区块着色器用。
func lamp_color() -> Color:
	return Hd2dSceneDesc.color(_light, "color", Color("ffb35c"))


func lamp_energy() -> float:
	return Hd2dSceneDesc.number(_light, "energy", 1.6) * surface_gain * night_amount


func lamp_range() -> float:
	return Hd2dSceneDesc.number(_light, "range", 2.0) * cell_meters


## 停港的船画在哪一格（只改表现位置，逻辑坐标不变）：船 2×2 占地中心离某港徽标太近、会和徽标重叠时，
## 在 BERTH_REACH 格内找离 cell 最近的格，要求可航行（MoveRules.passable）、船与徽标互不重叠；给了航向
## heading（0–7）时还要整条船体（船长 length_cells，沿航向）落在海上；给了 key（舰队 uid）时避开别的船已占的
## 泊位。都满足的格找不到时退而只要可航行且不压徽标；仍找不到时原样返回。
## 用户 2026-10-22：船的模型不要和港口重叠，停港时画在徽标旁边的海面上。RC-109：塞维利亚港在两格宽的水道里，
## 只查 2×2 占地时 2.5–3.5 格长的船体压到岸上，几艘船还叠在同一个泊位。
func berth(
	cell: Vector2i, map: WorldMapDef, length_cells: float, key: int = -1, heading: int = -1
) -> Vector2i:
	# key：舰队 uid，旗舰为 PLAYER_BERTH，−1 表示不登记、不避让
	var spot: Vector2i = _berth(cell, map, length_cells, key, heading)
	if key == PLAYER_BERTH:
		# RC-109：旗舰在海上下锚时不登记泊位，但记下它画在哪，NPC 选泊位时把它当作已占位置
		_player = {"spot": spot, "length": length_cells, "frame": Engine.get_process_frames()}
	return spot


func _berth(
	cell: Vector2i, map: WorldMapDef, length_cells: float, key: int, heading: int
) -> Vector2i:
	if map == null or _port_cells.is_empty():
		return cell
	if key == PLAYER_BERTH and heading < 0:
		heading = player_heading
	var clear: float = plaque_half() + length_cells / 2.0 + BERTH_MARGIN
	if not _overlaps_plaque(cell, clear, map.width):
		_berths.erase(key)
		return cell
	var cached: Dictionary = _berths.get(key, {})
	if not cached.is_empty():
		var cached_cell: Vector2i = cached["cell"]
		var cached_length: float = cached["length"]
		var cached_heading: int = cached["heading"]
		if (
			cached_cell == cell
			and is_equal_approx(cached_length, length_cells)
			and cached_heading == heading
		):
			var kept: Vector2i = cached["spot"]
			# 旗舰后来停到这艘 NPC 的泊位上时重选（旗舰不动，让 NPC 让开）
			if key < 0 or not _hits_player(kept, length_cells):
				cached["frame"] = Engine.get_process_frames()
				return kept
	var spot: Vector2i = _find_berth(cell, map, length_cells, key, heading, clear, true)
	var face: int = heading
	if spot == cell and key >= 0 and heading >= 0:
		# RC-109 第二轮：原航向找不到时，NPC 停港船的画面船头可以不跟规则航向——换向、扩圈，再兜底
		var turned: Array = _find_turned(cell, map, length_cells, key, heading, clear)
		spot = turned[0]
		face = turned[1]
	if spot == cell:
		spot = _find_berth(cell, map, length_cells, key, heading, clear, false)
	if key != -1:
		_berths[key] = {
			"cell": cell,
			"length": length_cells,
			"heading": heading,
			"spot": spot,
			"face": face,
			"frame": Engine.get_process_frames()
		}
	return spot


## 撤掉舰队 key 的泊位登记（那支舰队不再画，泊位让给别的船；RC-453）。
func release_berth(key: int) -> void:
	_berths.erase(key)


## 舰队 key 停港时画面船头的航向（0–7）：通常同规则航向，窄港放不下时 berth 换过的方向；没有登记时为 −1。
func berth_face(key: int) -> int:
	var entry: Dictionary = _berths.get(key, {})
	if entry.is_empty():
		return -1
	var face: int = entry.get("face", -1)
	return face


## 换向找泊位：先在 BERTH_REACH 内试与原航向夹 45°、90° 的船头（同一条船轴两头一样，只试四条轴），
## 再到 BERTH_REACH_TURNED 内连原航向一起试；同一圈里取最近的格，同距先取转得少的。
## 都找不到时兜底：船体在水上（任一轴）且离别的船泊位最远的格；没有在水上的格时返回 [cell, heading]。
func _find_turned(
	cell: Vector2i, map: WorldMapDef, length_cells: float, key: int, heading: int, clear: float
) -> Array:
	var turned: Array[int] = [
		posmod(heading + 1, 8), posmod(heading - 1, 8), posmod(heading + 2, 8)
	]
	var every: Array[int] = [heading]
	every.append_array(turned)
	for ring: int in range(1, BERTH_REACH_TURNED + 1):
		var headings: Array[int] = turned if ring <= BERTH_REACH else every
		var best: Vector2i = cell
		var best_face: int = heading
		var best_distance: float = INF
		for spot: Vector2i in _ring(cell, ring):
			if not MoveRules.passable(map, spot) or _overlaps_plaque(spot, clear, map.width):
				continue
			if _taken(spot, length_cells, key):
				continue
			var distance: float = Vector2(spot - cell).length()
			if distance >= best_distance:
				continue
			for face: int in headings:
				if hull_on_water(map, spot, face, length_cells):
					best = spot
					best_face = face
					best_distance = distance
					break
		if best_distance < INF:
			return [best, best_face]
	var fallback: Vector2i = cell
	var fallback_face: int = heading
	var roomiest: float = -INF
	for ring: int in range(1, BERTH_REACH_TURNED + 1):
		for spot: Vector2i in _ring(cell, ring):
			if not MoveRules.passable(map, spot) or _overlaps_plaque(spot, clear, map.width):
				continue
			for face: int in every:
				if hull_on_water(map, spot, face, length_cells):
					var room: float = _clearance(spot, key)
					if room > roomiest:
						fallback = spot
						fallback_face = face
						roomiest = room
					break
	return [fallback, fallback_face]


## 离 cell 恰好 ring 圈（切比雪夫距离）的格。
static func _ring(cell: Vector2i, ring: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for dy: int in range(-ring, ring + 1):
		for dx: int in range(-ring, ring + 1):
			if maxi(absi(dx), absi(dy)) == ring:
				cells.append(cell + Vector2i(dx, dy))
	return cells


## spot 到别的船（key 以外、未过期）泊位的最近距离（格）；没有别的船时为 INF。
func _clearance(spot: Vector2i, key: int) -> float:
	var now: int = Engine.get_process_frames()
	var nearest: float = INF
	for other: Variant in _berths:
		var entry: Dictionary = _berths[other]
		var frame: int = entry["frame"]
		if other == key or now - frame > BERTH_STALE_FRAMES:
			continue
		var other_spot: Vector2i = entry["spot"]
		nearest = minf(nearest, Vector2(spot - other_spot).length())
	if key != PLAYER_BERTH and not _player.is_empty():
		var player_frame: int = _player["frame"]
		if now - player_frame <= BERTH_STALE_FRAMES:
			var player_spot: Vector2i = _player["spot"]
			nearest = minf(nearest, Vector2(spot - player_spot).length())
	return nearest


## 由近到远逐圈找泊位：strict 时船体要整条在海上、不占别的船的泊位；否则只要可航行、不压徽标。找不到返回 cell。
func _find_berth(
	cell: Vector2i,
	map: WorldMapDef,
	length_cells: float,
	key: int,
	heading: int,
	clear: float,
	strict: bool
) -> Vector2i:
	var reach: int = BERTH_REACH if strict else 4
	for ring: int in range(1, reach + 1):
		var best: Vector2i = cell
		var best_distance: float = INF
		for dy: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var spot: Vector2i = cell + Vector2i(dx, dy)
				if not MoveRules.passable(map, spot) or _overlaps_plaque(spot, clear, map.width):
					continue
				if (
					strict
					and not (
						hull_on_water(map, spot, heading, length_cells)
						and not _taken(spot, length_cells, key)
					)
				):
					continue
				var distance: float = Vector2(dx, dy).length()
				if distance < best_distance:
					best = spot
					best_distance = distance
		if best_distance < INF:
			return best
	return cell


## 船（左上格 spot，2×2 占地中心）朝 heading 时整条船体是否都落在海上：沿船长（两端各加 HULL_MARGIN）取
## HULL_SAMPLES 个点，两舷各偏 HULL_HALF_BEAM + HULL_MARGIN 格再取一排。heading 为 −1（不知道航向）时不查。
static func hull_on_water(
	map: WorldMapDef, spot: Vector2i, heading: int, length_cells: float
) -> bool:
	if heading < 0 or heading > 7:
		return true
	var center: Vector2 = Vector2(spot) + Vector2.ONE
	var along: Vector2 = Vector2(MoveRules.VECTORS[heading]).normalized()
	var beam: Vector2 = along.orthogonal() * (HULL_HALF_BEAM + HULL_MARGIN)
	var span: float = length_cells + HULL_MARGIN * 2.0
	for index: int in HULL_SAMPLES:
		var point: Vector2 = center + along * (float(index) / (HULL_SAMPLES - 1) - 0.5) * span
		for side: Vector2 in [Vector2.ZERO, beam, -beam]:
			if map.tile(Vector2i((point + side).floor())) >= 0x34:
				return false
	return true


## spot 是否与别的船（key 以外、近 BERTH_STALE_FRAMES 帧内刷新过的登记）的泊位太近：两船中心至少相距两船长之和的一半。
func _taken(spot: Vector2i, length_cells: float, key: int) -> bool:
	var now: int = Engine.get_process_frames()
	for other: Variant in _berths:
		var entry: Dictionary = _berths[other]
		var frame: int = entry["frame"]
		if other == key or now - frame > BERTH_STALE_FRAMES:
			continue
		var other_length: float = entry["length"]
		var gap: float = (length_cells + other_length) / 2.0
		var other_spot: Vector2i = entry["spot"]
		if Vector2(spot - other_spot).length() < gap:
			return true
	return key != PLAYER_BERTH and _hits_player(spot, length_cells)


## NPC 船（左上格 spot、船长 length_cells）是否压到旗舰最近一次画的位置（近 BERTH_STALE_FRAMES 帧内）。
func _hits_player(spot: Vector2i, length_cells: float) -> bool:
	if _player.is_empty():
		return false
	var frame: int = _player["frame"]
	if Engine.get_process_frames() - frame > BERTH_STALE_FRAMES:
		return false
	var player_spot: Vector2i = _player["spot"]
	var player_length: float = _player["length"]
	return Vector2(spot - player_spot).length() < (length_cells + player_length) / 2.0


## 徽标半边长（格）：挂过徽标后按模型量，量出前用模型的已知包围盒。
func plaque_half() -> float:
	var half: float = PLAQUE_HALF
	if _plaque_box.size != Vector3.ZERO:
		half = maxf(absf(_plaque_box.position.x), absf(_plaque_box.end.x))
	return half * plaque_scale


## 船（左上格 cell，2×2 占地中心）与港口徽标（港口格 + 0.5 处）在 clear 格内是否重叠；东西向首尾相接。
func _overlaps_plaque(cell: Vector2i, clear: float, width: int) -> bool:
	var center: Vector2 = Vector2(cell) + Vector2.ONE
	for port: Vector2i in _port_cells:
		var dx: float = absf(center.x - (port.x + 0.5))
		if width > 0:
			dx = minf(dx, width - dx)
		if dx < clear and absf(center.y - (port.y + 0.5)) < clear:
			return true
	return false


## 节点下所有网格的合并包围盒（相对 root 的坐标）。
static func bounds_of(root: Node3D) -> AABB:
	var box: AABB = AABB()
	var first: bool = true
	for found: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = found
		var xform: Transform3D = Transform3D.IDENTITY
		var node: Node = mesh
		while node != root and node is Node3D:
			xform = (node as Node3D).transform * xform
			node = node.get_parent()
		var part: AABB = xform * mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box


## 当前挂着的夜灯（已随区块释放的不算）。
func night_lights() -> Array[Node3D]:
	_prune_lights()
	return _lights


## 去掉已随区块释放的夜灯与徽标网格。
func _prune_lights() -> void:
	var meshes: Array[MeshInstance3D] = []
	for mesh: Variant in _plaque_meshes:
		if is_instance_valid(mesh):
			meshes.append(mesh)
	_plaque_meshes = meshes
	var alive: Array[Node3D] = []
	for lamp: Variant in _lights:
		if is_instance_valid(lamp):
			alive.append(lamp)
	_lights = alive
