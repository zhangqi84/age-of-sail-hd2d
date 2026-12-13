# A2 海上村落标记（用户 2026-11-18 定方向 1 茅草屋群；DEC-SEA-VILLAGE-DISCOVERY 2026-12-13：回归原版海图 2FD9:2FD2，
# 仅本局激活且已通过瞭望/传闻或调查发现的村落显示，excluded 空位/宝图挖掘点与未发现村落隐藏为普通海岸）。
# 每处发现物地点立一张公告板精灵，锚点对准 2×2 占地中心 (world_x + 1, world_y + 1)，
# 构图按地点 id 取模在 variants 里选；地基层按所在地貌染色，夜晚按地貌乘夜色。
# 【重要】夜里的柔光画在 2D 层（Hd2dSeaVillageGlow，挂在港口光晕下；用户 11-21 晚定不要窗灯）：夜间 LUT 把 3D 最亮处压成偏蓝灰（约 90,98,109），
# 3D 里的暖光透不出来（11-21 实测）。本层记下挂出的村落节点，视图每帧调 update_glow 把它们的屏幕矩形交给 2D 层。
# 难度 ≤ 0 的条目是原版占位（98、99 号，坐标在地图左上角）不画；未调用 sync_state 时（独立单元测试）默认全显示。
# 与港口徽标一样挂在区块节点下（随区块显示、东西向环绕时一起平移），由 Hd2dSeaGround.chunk_ready 驱动。
# 显示层可替换：maker 为 func(placement: Dictionary) -> Node3D，缺省用 make_sprite；摆放与选材都在本层算好。
# 配置在 sea.json 的 villages 段；enabled 在 sea.json 里已打开（RC-332，美术终稿 #1741 入库）；取不到图时什么都不画。
class_name Hd2dSeaVillageLayer
extends RefCounted

const SHADER: Shader = preload("runtime/hd2d_sea_village.gdshader")
const DEFAULT_SURFACE: String = "forest"

var enabled: bool = false
var resolver: ArtResolver
var cell_meters: float = 1.0
## 整张图宽对应地面几格
var width_cells: float = 2.2
## 精灵离地高度（格），防与地面闪烁
var raise_cells: float = 0.01
## 顶点沿视线往镜头拉近多少格（面片下半截不插进地面）
var lift_cells: float = 3.0
## 每种构图：{house, ground（美术 id）, size [宽, 高]（像素）, anchor_px [x, y]}
var variants: Array[Dictionary] = []
## 地貌 → {ground_tint [r, g, b]（0–255）, night_multiply [r, g, b]（地基层）,
## house_night_multiply [r, g, b]（屋子层；没有时用 night_multiply）}
var surfaces: Dictionary = {}
## 光照地貌档案（Hd2dSeaBiomeLight.keys）→ 地貌；没列的用 default_surface
var surface_by_biome: Dictionary = {}
var default_surface: String = DEFAULT_SURFACE
## 夜里的柔光（用户 11-21 晚：照港口夜景，从高处罩住整个村落；不要窗灯）：颜色、外半径与平台半径（格）、强度
var light_color: Color = Color("ffc890")
var light_radius_cells: float = 1.4
var light_inner_cells: float = 0.6
var light_strength: float = 0.35
## 美术取色时的画面曝光（白天预设）；当前曝光不同时精灵按比例补偿（见 set_exposure）
var reference_exposure: float = 0.9
var exposure: float = 0.9
## 夜里柔光的 2D 层（attach_glow 后才有）
var glow: Hd2dSeaVillageGlow
## 世界格坐标 → 光照地貌档案名（视图注入，按 Hd2dSeaBiomeLight 权重最大的档案）；未设时都按 default_surface
var biome_at: Callable
## 替换显示层：func(placement: Dictionary) -> Node3D
var maker: Callable
var night_amount: float = 0.0
## 画面锚点最多偏多少格（屋群压到海面时朝陆地偏，见 shift_of）
var max_shift_cells: float = 0.75
## 地点：{id, cell (Vector2i), shift (Vector2，画面锚点偏移，格), wet (int，偏到上限仍落在水格上的占地点数)}
var sites: Array[Dictionary] = []
## 材质缓存："构图|地貌|层" → ShaderMaterial（夜色统一改这里）
var _materials: Dictionary = {}
## 已挂到区块上的村落节点（区块释放后自动失效，update_glow 时剔除）
var _nodes: Array[Node3D] = []
## 每种构图的面片（make_sprite 与柔光层共用）
var _quads: Dictionary = {}
## 是否已同步局内发现状态（为假时保留全部地点可见，兼容未挂状态的单元测试）
var _has_state: bool = false
## 当前可见的有效村落编号集合（not excluded 且 rumor/discovered）
var _visible_ids: Dictionary[int, bool] = {}


func configure(desc: Dictionary, meters: float) -> void:
	LoadingPulse.beat()
	cell_meters = meters
	var section: Dictionary = Hd2dSceneDesc.section(desc, "villages")
	enabled = Hd2dSceneDesc.flag(section, "enabled", enabled)
	width_cells = Hd2dSceneDesc.number(section, "width_cells", width_cells)
	raise_cells = Hd2dSceneDesc.number(section, "raise_cells", raise_cells)
	lift_cells = Hd2dSceneDesc.number(section, "lift_cells", lift_cells)
	default_surface = Hd2dSceneDesc.text(section, "default_surface", default_surface)
	surfaces = Hd2dSceneDesc.section(section, "surfaces")
	surface_by_biome = Hd2dSceneDesc.section(section, "surface_by_biome")
	var light: Dictionary = Hd2dSceneDesc.section(section, "light")
	light_color = Color(Hd2dSceneDesc.text(light, "color", light_color.to_html(false)))
	light_radius_cells = Hd2dSceneDesc.number(light, "radius_cells", light_radius_cells)
	light_inner_cells = Hd2dSceneDesc.number(light, "inner_cells", light_inner_cells)
	light_strength = Hd2dSceneDesc.number(light, "strength", light_strength)
	max_shift_cells = Hd2dSceneDesc.number(section, "max_shift_cells", max_shift_cells)
	reference_exposure = Hd2dSceneDesc.number(section, "reference_exposure", reference_exposure)
	exposure = reference_exposure
	variants.clear()
	var raw: Variant = section.get("variants", [])
	for entry: Variant in raw if raw is Array else []:
		if entry is Dictionary:
			variants.append(entry)
	_materials.clear()


## 视图搭建时调：读 sea.json 的 villages 段，并跟着地面的区块就绪信号挂标记。
func mount(desc: Dictionary, meters: float, ground: Hd2dSeaGround) -> void:
	LoadingPulse.beat()
	configure(desc, meters)
	ground.chunk_ready.connect(attach_chunk)


## 拿到美术解析器后调：取图用它，地貌按光照地貌权重最大的档案。
func use_art(art: ArtResolver, biome: Hd2dSeaBiomeLight) -> void:
	LoadingPulse.beat()
	resolver = art
	biome_at = biome.dominant_at


## 光照变化时调：夜晚程度与当前曝光（见 set_night_amount、set_exposure）。
func set_light(night: float, current_exposure: float) -> void:
	# RC-443：逐帧日志分段 sea_night（日志关着时不记）
	var started: int = FrameLog.begin()
	_set_light_body(night, current_exposure)
	FrameLog.lap(&"sea_night", started)


func _set_light_body(night: float, current_exposure: float) -> void:
	set_night_amount(night)
	set_exposure(current_exposure)


## 按发现物表重建地点（读档或换数据时调用）。
func build(data: GameData) -> void:
	LoadingPulse.beat()
	sites.clear()
	if data == null:
		return
	for row: Dictionary in data.table(&"discoveries"):
		var site: DiscoveryDef = DiscoveryDef.new(row)
		if site.difficulty <= 0 or site.world_x < 0 or site.world_y < 0:
			continue
		LoadingPulse.beat()
		var cell: Vector2i = Vector2i(site.world_x, site.world_y)
		var shifted: Vector3 = shift_of(data.world_map(), site.id, Vector2(cell) + Vector2.ONE)
		(
			sites
			. append(
				{
					"id": site.id,
					"cell": cell,
					"shift": Vector2(shifted.x, shifted.y),
					"wet": int(shifted.z),
				}
			)
		)


## 屋群占地不压水的画面锚点偏移（主导 11-21：通用规则，只动画面、规则格不变）。占地点为该构图屋子层不透明处
## 按海上镜头（俯角 55°）投到地面的位置（sea.json villages.variants[].footprint，格，y 向南）；落在逻辑水格
## （图块 < 0x34，同 Hd2dPortMarkerLayer.hull_on_water）上的算压水。由近到远（每 0.05 格）、16 个方向找第一个
## 全不压水的偏移；偏到 max_shift_cells 仍压水时取压水点最少的方向。返回 (偏移 x, 偏移 y, 剩余压水点数)。
func shift_of(map: WorldMapDef, id: int, center: Vector2) -> Vector3:
	if map == null or variants.is_empty():
		return Vector3.ZERO
	var footprint: Array[Vector2] = footprint_of(posmod(id, variants.size()))
	var wet: int = wet_points(map, center, footprint)
	if wet == 0:
		return Vector3.ZERO
	var best: Vector3 = Vector3(0.0, 0.0, wet)
	var steps: int = roundi(max_shift_cells / 0.05)
	for step: int in range(1, steps + 1):
		var distance: float = step * 0.05
		for direction: int in 16:
			var offset: Vector2 = Vector2.from_angle(direction * PI / 8.0) * distance
			var count: int = wet_points(map, center + offset, footprint)
			if count == 0:
				return Vector3(offset.x, offset.y, 0)
			if step == steps and count < best.z:
				best = Vector3(offset.x, offset.y, count)
	return best


## 占地点里落在水格上的个数（东西向首尾相接）。
static func wet_points(map: WorldMapDef, center: Vector2, footprint: Array[Vector2]) -> int:
	var count: int = 0
	for point: Vector2 in footprint:
		var at: Vector2 = center + point
		var cell: Vector2i = Vector2i(posmod(floori(at.x), maxi(map.width, 1)), floori(at.y))
		if map.tile(cell) < 0x34:
			count += 1
	return count


## 某构图的地面占地点（格，相对锚点，y 向南）；没配时只看锚点本身。
func footprint_of(variant_index: int) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var raw: Variant = variants[variant_index].get("footprint", [])
	for item: Variant in raw if raw is Array else []:
		var pair: Array = item if item is Array else []
		if pair.size() == 2:
			var x: float = pair[0]
			var y: float = pair[1]
			result.append(Vector2(x, y))
	if result.is_empty():
		result.append(Vector2.ZERO)
	return result


## 区块载好：给本块覆盖范围（含四周边距，不含与大西洋接缝邻块重叠）内的每个地点挂标记。关着、没有构图或取不到图时不挂。
func attach_chunk(chunk: Hd2dSeaChunk) -> void:
	if not enabled or chunk == null or variants.is_empty():
		return
	for site: Dictionary in sites:
		var cell: Vector2i = site["cell"]
		var id: int = site["id"]
		var center: Vector2 = Vector2(cell) + Vector2.ONE
		if not _chunk_has(chunk, center):
			continue
		var shift: Vector2 = site.get("shift", Vector2.ZERO)
		var placement: Dictionary = placement_of(site, chunk.ground_local(center + shift))
		var node: Node3D = maker.call(placement) if maker.is_valid() else make_sprite(placement)
		if node == null:
			continue
		node.name = "Village_%d" % id
		node.set_meta(&"discovery_id", id)
		node.set_meta(&"cell", cell)
		var variant_index: int = placement["variant"]
		node.set_meta(&"variant", variant_index)
		node.visible = _is_visible(id)
		chunk.add_child(node)
		_nodes.append(node)


## 一处标记的摆放：{id, cell, variant（下标）, surface, local（区块局部坐标，已抬离地面）}
func placement_of(site: Dictionary, local: Vector3) -> Dictionary:
	var cell: Vector2i = site["cell"]
	var id: int = site["id"]
	return {
		"id": id,
		"cell": cell,
		"variant": posmod(id, maxi(variants.size(), 1)),
		"surface": surface_of(Vector2(cell) + Vector2.ONE),
		"local": local + Vector3(0.0, raise_cells * cell_meters, 0.0),
	}


## 世界格坐标处的地貌：光照档案经 surface_by_biome 换算；没有地貌数据或档案没列时用 default_surface。
func surface_of(center: Vector2) -> String:
	var biome: String = str(biome_at.call(center)) if biome_at.is_valid() else ""
	var surface: String = Hd2dSceneDesc.text(surface_by_biome, biome, default_surface)
	return surface if surfaces.has(surface) else default_surface


## 缺省显示层：地基层、屋子层两张面片叠画（屋子在上）。任一张图取不到时返回 null。
func make_sprite(placement: Dictionary) -> Node3D:
	var index: int = placement["variant"]
	var variant: Dictionary = variants[index]
	var surface: String = placement["surface"]
	var ground: ShaderMaterial = material(index, surface, true)
	var house: ShaderMaterial = material(index, surface, false)
	if ground == null or house == null:
		return null
	var root: Node3D = Node3D.new()
	var local: Vector3 = placement["local"]
	root.position = local
	var mesh: QuadMesh = quad(variant)
	for layer: ShaderMaterial in [ground, house]:
		var part: MeshInstance3D = MeshInstance3D.new()
		part.name = "Ground" if layer == ground else "House"
		part.mesh = mesh
		part.material_override = layer
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(part)
	return root


## 面片：宽 width_cells 格、按图的宽高比；锚点像素落在节点原点。
func quad(variant: Dictionary) -> QuadMesh:
	var key: int = variant.hash()
	if _quads.has(key):
		var cached: QuadMesh = _quads[key]
		return cached
	var size: Vector2 = _pair(variant, "size", Vector2(512, 512))
	var anchor: Vector2 = _pair(variant, "anchor_px", size / 2.0)
	var meters_per_pixel: float = width_cells * cell_meters / maxf(size.x, 1.0)
	var mesh: QuadMesh = QuadMesh.new()
	mesh.size = size * meters_per_pixel
	# QuadMesh 以中心为原点、y 向上；锚点（像素，y 向下）挪到原点
	mesh.center_offset = Vector3(
		(size.x / 2.0 - anchor.x) * meters_per_pixel,
		(anchor.y - size.y / 2.0) * meters_per_pixel,
		0.0
	)
	_quads[key] = mesh
	return mesh


## 某构图、某地貌、某层的材质（共用一份）；图取不到时为 null。
func material(variant_index: int, surface: String, ground: bool) -> ShaderMaterial:
	var key: String = "%d|%s|%s" % [variant_index, surface, "ground" if ground else "house"]
	if _materials.has(key):
		return _materials[key]
	var variant: Dictionary = variants[variant_index]
	var texture: Texture2D = _texture(
		Hd2dSceneDesc.text(variant, "ground" if ground else "house", "")
	)
	if texture == null:
		return null
	var look: Dictionary = Hd2dSceneDesc.section(surfaces, surface)
	var made: ShaderMaterial = ShaderMaterial.new()
	made.shader = SHADER
	made.render_priority = 0 if ground else 1
	made.set_shader_parameter("layer_tex", texture)
	made.set_shader_parameter("is_ground", ground)
	made.set_shader_parameter(
		"ground_tint", _rgb(look, "ground_tint", Vector3(0.75, 0.75, 0.75) * 255.0) / 255.0
	)
	var night_multiply: Vector3 = _rgb(look, "night_multiply", Vector3.ONE)
	if not ground:
		# 美术 11-21：屋子夜里单独提亮，地基仍用 night_multiply（两层共用会把地基提成亮斑）
		night_multiply = _rgb(look, "house_night_multiply", night_multiply)
	made.set_shader_parameter("night_multiply", night_multiply)
	made.set_shader_parameter("lift", lift_cells * cell_meters)
	made.set_shader_parameter("night", night_amount)
	made.set_shader_parameter("exposure_gain", _exposure_gain())
	_materials[key] = made
	return made


## 夜晚程度（0–1，与港口夜灯同一来源 Hd2dSeaDaylight.night_amount）。
func set_night_amount(value: float) -> void:
	var amount: float = clampf(value, 0.0, 1.0)
	if is_equal_approx(amount, night_amount):
		return
	night_amount = amount
	for made: ShaderMaterial in _materials.values():
		made.set_shader_parameter("night", amount)


## 场景当前的色调映射曝光（光照预设 exposure，随昼夜插值）。
func set_exposure(value: float) -> void:
	if is_equal_approx(value, exposure) or value <= 0.0:
		return
	exposure = value
	var gain: float = _exposure_gain()
	for made: ShaderMaterial in _materials.values():
		made.set_shader_parameter("exposure_gain", gain)


## 在港口光晕节点下挂柔光 2D 层：共用它的加色材质、CanvasLayer 与昼夜强度（modulate）。
func attach_glow(port_glow: Hd2dSeaPortGlow) -> void:
	if port_glow == null:
		return
	glow = Hd2dSeaVillageGlow.new()
	glow.name = "VillageGlow"
	glow.color = light_color
	glow.radius_cells = light_radius_cells
	glow.inner_cells = light_inner_cells
	glow.strength = light_strength
	glow.rebuild()
	port_glow.add_child(glow)


## 每帧：把挂着、可见的村落面片交给 2D 层（白天或关着时清空，不算投影）。
func update_glow(camera: Camera3D) -> void:
	if glow == null:
		return
	var entries: Array[Dictionary] = []
	if enabled and night_amount > 0.0:
		var alive: Array[Node3D] = []
		for node: Variant in _nodes:
			if not is_instance_valid(node):
				continue
			var village: Node3D = node
			alive.append(village)
			if not village.is_visible_in_tree():
				continue
			var index: int = village.get_meta(&"variant", 0)
			entries.append({"anchor": village.global_position, "mesh": quad(variants[index])})
		_nodes = alive
	glow.update_glow(camera, entries, cell_meters)


## 同步本局村落可见性（原版 2FD9:2FD2：仅激活且已发现/已知传闻的村落显示）；同时刷新已挂载节点。
func sync_state(state: GameState) -> void:
	_has_state = state != null
	_visible_ids.clear()
	if state != null:
		for site: DiscoveryState in state.discoveries:
			if ArrivalRules.village_visible(site):
				_visible_ids[site.id] = true
	var alive: Array[Node3D] = []
	for node: Variant in _nodes:
		if not is_instance_valid(node):
			continue
		var village: Node3D = node
		alive.append(village)
		var id: int = village.get_meta(&"discovery_id", -1)
		village.visible = _is_visible(id)
	_nodes = alive


## 当前挂着、可见且在镜头前方的村落屏幕矩形列表：[{id, cell, rect}]（供点击命中、悬停提示与“登陆”钮挂点共用）。
func screen_entries(camera: Camera3D) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if not enabled or camera == null:
		return entries
	var alive: Array[Node3D] = []
	for node: Variant in _nodes:
		if not is_instance_valid(node):
			continue
		var village: Node3D = node
		alive.append(village)
		if not village.is_visible_in_tree():
			continue
		var anchor: Vector3 = village.global_position
		if camera.is_position_behind(anchor):
			continue
		var id: int = village.get_meta(&"discovery_id", -1)
		var cell: Vector2i = village.get_meta(&"cell", Vector2i(-1, -1))
		var index: int = village.get_meta(&"variant", 0)
		var rect: Rect2
		if index >= 0 and index < variants.size():
			rect = Hd2dSeaVillageGlow.screen_rect(camera, anchor, quad(variants[index]))
		else:
			var spot: Vector2 = camera.unproject_position(anchor)
			rect = Rect2(spot - Vector2(18.0, 18.0), Vector2(36.0, 36.0))
		entries.append({"id": id, "cell": cell, "rect": rect})
	_nodes = alive
	return entries


func _is_visible(id: int) -> bool:
	return true if not _has_state else _visible_ids.get(id, false)


## 本区块（含四周边距）在原始世界坐标下是否覆盖点 point；与 Hd2dSeaChunk.ground_local 共用 orig_x 换算，
## 解决跨区块边界村落（如 25、96 号泊位及 2.2× 远眺）在当前可见块里缺失的问题；大西洋接缝两侧无边距，不会双画。
static func _chunk_has(chunk: Hd2dSeaChunk, point: Vector2) -> bool:
	var orig_x: float = (
		chunk.chunk.x * Hd2dSeaChunkSource.CHUNK_W - (chunk.core.position.x - chunk.rect.position.x)
	)
	return Rect2(Vector2(orig_x, chunk.rect.position.y), chunk.rect.size).has_point(point)


func _exposure_gain() -> float:
	return reference_exposure / maxf(exposure, 0.01)


func _texture(id: String) -> Texture2D:
	if id.is_empty() or resolver == null:
		return null
	return resolver.resolve(StringName(id), &"hd2d") as Texture2D


static func _pair(section: Dictionary, key: String, fallback: Vector2) -> Vector2:
	var raw: Variant = section.get(key, [])
	var items: Array = raw if raw is Array else []
	if items.size() != 2 or not (items[0] is int or items[0] is float):
		return fallback
	var x: float = items[0]
	var y: float = items[1]
	return Vector2(x, y)


static func _rgb(section: Dictionary, key: String, fallback: Vector3) -> Vector3:
	var raw: Variant = section.get(key, [])
	var items: Array = raw if raw is Array else []
	if items.size() != 3 or not (items[0] is int or items[0] is float):
		return fallback
	var r: float = items[0]
	var g: float = items[1]
	var b: float = items[2]
	return Vector3(r, g, b)
