# hd2d.md §11.4 V3：没有区块数据时的占位地形（单元测试、CI、未随包分发区块的构建）。
# 正式地形是 runtime/ 下的 Hd2dSeaTerrain（区块文件来自海图会话的预烘焙）；本类只给视图用到的那几项接口：
# set_focus、set_focus_point、set_heading、set_tier、loaded_chunks、is_ready_at、chunk_ready，另带一块随焦点的
# 平面海（颜色按天气）。以旗舰为中心按区块（chunk_cells 见方）流式加载与卸载，半径按档位取 terrain.radius_chunks；
# 陆地、港口格画灰盒，类别只读 WorldService.get_sea_cell_kind。
class_name Hd2dSeaPlaceholderTerrain
extends Node3D

## 区块拼好、已挂到场景里。
signal chunk_ready(chunk: Vector2i)

var cell_meters: float = 1.0
var chunk_cells: int = 16
## 各档（低、中、高）以焦点区块为中心加载的半径（区块数）。
var radius_chunks: Array[int] = [1, 2, 2]
var land_height: float = 0.6
var land_color: Color = Color("7d7a62")
var port_color: Color = Color("c9b48a")
var tier: int = Hd2dStage.TIER_HIGH
var _world: WorldService
var _focus: Vector2i = Vector2i.ZERO
## 船头方向（世界格，+x 东、+z 南）；正式模块按它优先预载前方区块，占位不用。
var _heading: Vector2 = Vector2.ZERO
## 区块坐标 → 区块节点。
var _chunks: Dictionary = {}
## 平面海：边长（格）、各天气的颜色（scene sea.json 的 surface 段）。
var _sea_cells: int = 96
var _sea_colors: Dictionary = {}
var _sea: MeshInstance3D
var _sea_material: StandardMaterial3D


## 读场景描述 terrain 段与 surface 段；单位米。
func configure(desc: Dictionary, meters: float) -> void:
	cell_meters = meters
	var terrain: Dictionary = Hd2dSceneDesc.section(desc, "terrain")
	chunk_cells = maxi(4, int(Hd2dSceneDesc.number(terrain, "chunk_cells", chunk_cells)))
	land_height = Hd2dSceneDesc.number(terrain, "land_height", land_height)
	var radii: Array[float] = Hd2dSceneDesc.tiers(terrain, "radius_chunks", [1.0, 2.0, 2.0])
	radius_chunks = [int(radii[0]), int(radii[1]), int(radii[2])]
	var surface: Dictionary = Hd2dSceneDesc.section(desc, "surface")
	_sea_cells = maxi(24, int(Hd2dSceneDesc.number(surface, "size_cells", _sea_cells)))
	_sea_colors = Hd2dSceneDesc.section(surface, "colors")
	if _sea == null:
		_sea = Hd2dPlaceholder.ground(Vector2(_sea_cells, _sea_cells) * cell_meters, Color.WHITE)
		_sea.name = "Sea"
		_sea_material = StandardMaterial3D.new()
		_sea_material.roughness = 0.6
		_sea.material_override = _sea_material
		add_child(_sea)
	set_weather(&"clear")
	var colors: Dictionary = Hd2dSceneDesc.section(terrain, "colors")
	land_color = Hd2dSceneDesc.color(colors, "land", land_color)
	port_color = Hd2dSceneDesc.color(colors, "port", port_color)


## 换世界（读档、新游戏）时清空全部区块。
func set_world(world: WorldService) -> void:
	if world == _world:
		return
	_world = world
	_unload_all()


## 焦点格（旗舰左上格）；进入新区块时加载半径内的区块、卸载半径外的。平面海跟到旗舰 2×2 占地中心。
func set_focus(cell: Vector2i) -> void:
	_focus = cell
	if _sea != null:
		var half: float = _sea_cells * cell_meters * 0.5
		_sea.position = Vector3(
			(cell.x + 1.0) * cell_meters - half, -0.02, (cell.y + 1.0) * cell_meters - half
		)
	_stream()


## 平面海按天气（clear、storm、calm、fog）取色。
func set_weather(kind: StringName) -> void:
	if _sea_material != null:
		var clear: Color = Hd2dSceneDesc.color(_sea_colors, "clear", Color("2f5d78"))
		_sea_material.albedo_color = Hd2dSceneDesc.color(_sea_colors, String(kind), clear)


## 移动中的浮点格坐标（正式模块换块更平滑）；占位取所在格。
func set_focus_point(point: Vector2) -> void:
	set_focus(Vector2i(floori(point.x), floori(point.y)))


func set_heading(direction: Vector2) -> void:
	_heading = direction


## 该格所在区块已加载（首次进海上时可等它为真再揭幕）。
func is_ready_at(cell: Vector2i) -> bool:
	return is_loaded(chunk_of(cell))


func set_tier(value: int) -> void:
	tier = clampi(value, Hd2dStage.TIER_LOW, Hd2dStage.TIER_HIGH)
	_stream()


func loaded_chunks() -> int:
	return _chunks.size()


## 区块坐标（chunk_cells 见方，左上为 0,0）。
func chunk_of(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / chunk_cells), floori(float(cell.y) / chunk_cells))


func is_loaded(chunk: Vector2i) -> bool:
	return _chunks.has(chunk)


func _stream() -> void:
	if _world == null:
		return
	var center: Vector2i = chunk_of(_focus)
	var radius: int = radius_chunks[tier]
	var wanted: Dictionary = {}
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			wanted[center + Vector2i(dx, dy)] = true
	for chunk: Vector2i in _chunks.keys():
		if not wanted.has(chunk):
			var node: Node3D = _chunks[chunk]
			_chunks.erase(chunk)
			remove_child(node)
			node.queue_free()
	for chunk: Vector2i in wanted:
		if not _chunks.has(chunk):
			var node: Node3D = _build_chunk(chunk)
			_chunks[chunk] = node
			add_child(node)
			chunk_ready.emit(chunk)


func _unload_all() -> void:
	for node: Node3D in _chunks.values():
		remove_child(node)
		node.queue_free()
	_chunks.clear()


## 占位区块：陆地格、港口格各合成一组灰盒（MultiMesh）。
func _build_chunk(chunk: Vector2i) -> Node3D:
	var holder: Node3D = Node3D.new()
	holder.name = "Chunk_%d_%d" % [chunk.x, chunk.y]
	var land: Array[Transform3D] = []
	var ports: Array[Transform3D] = []
	var start: Vector2i = chunk * chunk_cells
	for y: int in chunk_cells:
		for x: int in chunk_cells:
			var cell: Vector2i = start + Vector2i(x, y)
			var kind: int = _world.get_sea_cell_kind(cell)
			if kind <= 0:
				continue
			var center: Vector3 = Hd2dPicker.square_center(cell, cell_meters, land_height * 0.5)
			(ports if kind == 2 else land).append(Transform3D(Basis.IDENTITY, center))
	var box: Vector3 = Vector3(cell_meters, land_height, cell_meters)
	if not land.is_empty():
		holder.add_child(Hd2dPlaceholder.boxes(land, land_color, box))
	if not ports.is_empty():
		holder.add_child(Hd2dPlaceholder.boxes(ports, port_color, box))
	return holder
