# hd2d.md §11.4 V3：海上地面（地形与海面）。有区块数据时用海图会话的正式模块（runtime/：Hd2dSeaTerrain 区块流式
# 加载、Hd2dSeaSurface 浪涌与航迹），没有时退回 Hd2dSeaPlaceholderTerrain（灰盒与平面海）。视图只调本类，
# 不必关心用的是哪一种。区块根目录默认是美术目录下的 hd2d/sea/chunks（ArtResolver.art_directory），
# 可由视图的 chunk_root 覆盖（截图、本地验证）。正式地形只支持 1 格 = 1 米。
class_name Hd2dSeaGround
extends Node3D

## 正式地形载好一块区块（港口层挂徽标与夜灯用）。
signal chunk_ready(chunk: Hd2dSeaChunk)

## 区块根目录相对美术目录的路径。
const CHUNK_DIR: String = "hd2d/sea/chunks"
## 船长（格）：2×2 占地。
const SHIP_LENGTH: float = 2.0
var spray := preload("ocean/spray.gd").new()
var shoal := preload("ocean/shoal.gd").new()
var terrain: Hd2dSeaTerrain
var surface: Hd2dSeaSurface
var placeholder: Hd2dSeaPlaceholderTerrain
var tier: int = Hd2dStage.TIER_HIGH
var ship_center: Vector2 = Vector2.INF
var _desc: Dictionary = {}
var _meters: float = 1.0


func _init() -> void:
	shoal.name = "Shoal"
	add_child(shoal)
	add_child(spray)


func reset_ambient() -> void:
	spray.hide()
	shoal.reset()
	if surface != null:
		surface.reset_trail()


func animate_water(delta: float, center: Vector2, direction: Vector2, night: float) -> void:
	if surface != null:
		if terrain != null and tier != Hd2dSeaQuality.LOW and not shoal.is_warmed(true):
			_warm_ambient(center)
		spray.step(surface, center)
		shoal.advance(delta, center, direction, surface, night)


func _warm_ambient(center: Vector2) -> void:
	if terrain == null or tier == Hd2dSeaQuality.LOW:
		return
	spray.ensure_mesh()
	shoal.prepare_models(center, spray.mesh, spray.material)


func configure(desc: Dictionary, meters: float) -> void:
	LoadingPulse.beat()
	_desc = desc
	_meters = meters


## 区块根目录：显式给出的优先，其次美术目录下的 CHUNK_DIR；都没有时为空。
static func chunk_root(override: String, art: ArtResolver) -> String:
	if not override.is_empty():
		return override
	if art != null:
		return art.art_directory.path_join(CHUNK_DIR)
	return ""


## 第一次知道旗舰位置时搭建：起点块有数据就用正式地形，否则用占位。只搭一次。
func build(root: String, world: WorldService, cell: Vector2i) -> void:
	LoadingPulse.beat()
	if is_built():
		return
	var source: Hd2dSeaChunkSource = Hd2dSeaChunkSource.new(root)
	var center: Vector2 = Vector2(cell) + Vector2.ONE
	if (
		not root.is_empty()
		and is_equal_approx(_meters, 1.0)
		and source.has(Hd2dSeaChunkSource.chunk_of(center))
	):
		terrain = Hd2dSeaTerrain.new()
		terrain.name = "Terrain"
		add_child(terrain)
		terrain.chunk_ready.connect(_on_chunk_ready)
		terrain.configure({"tier": tier, "focus": Vector2i(center)}, source, 1.0)
		surface = Hd2dSeaSurface.new()
		surface.name = "Surface"
		add_child(surface)
		surface.bind_terrain(terrain)
		surface.set_tier(tier)
		if tier != Hd2dSeaQuality.LOW:
			_warm_ambient(center)
	else:
		Diagnostics.warn(&"view.hd2d_sea_chunks_missing", {"root": root, "placeholder": true})
		placeholder = Hd2dSeaPlaceholderTerrain.new()
		placeholder.name = "Placeholder"
		add_child(placeholder)
		placeholder.configure(_desc, _meters)
		placeholder.set_world(world)
		placeholder.set_tier(tier)


func is_built() -> bool:
	return terrain != null or placeholder != null


## 用的是正式区块地形。
func is_streaming() -> bool:
	return terrain != null


## 焦点：旗舰左上格与连续坐标（船中心，补间中每帧给），以及航向（前方区块先预载）。
func follow(cell: Vector2i, center: Vector2, heading: Vector2) -> void:
	if terrain != null:
		terrain.set_focus_point(center)
		terrain.set_heading(heading)
		if tier != Hd2dSeaQuality.LOW and not shoal.is_warmed(true):
			_warm_ambient(center)
	elif placeholder != null:
		placeholder.set_focus(cell)
		placeholder.set_heading(heading)


## 海上缩放时同步更新区块的大西洋接缝边距与预载触发距离。
func set_view_half_width(half_width: float) -> void:
	if terrain != null:
		terrain.view_half_width = half_width


## 旗舰航迹、船首浪与随浪起伏使用的船长（格）：有船模取模型船长，无船模按场景描述表换算。
static func ship_length(ship: Hd2dSeaShip, ships_desc: Dictionary) -> float:
	if ship == null:
		return SHIP_LENGTH
	if ship.model != null and ship.length_cells > 0.0:
		return ship.length_cells
	if ship.ship_type >= 0 and not ships_desc.is_empty():
		return Hd2dSeaShip.length_for(ships_desc, ship.ship_type)
	return SHIP_LENGTH


## 旗舰的航迹与船首浪（正式海面）；速度为 0–1，length_cells 为旗舰船长（格，缺省按 SHIP_LENGTH）。
## ship_center 记最近一次给的位置（格），用例核对船首浪跟画面船位。
func set_ship(
	center: Vector2, heading: Vector2, speed01: float, length_cells: float = SHIP_LENGTH
) -> void:
	ship_center = center
	if surface != null:
		var length: float = length_cells if length_cells > 0.0 else SHIP_LENGTH
		surface.set_ship(center, heading, length, speed01)


## 船随浪起伏：(浮起高度, 纵摇, 横摇)；占位海面无浪，恒为零。
func ship_pose(center: Vector2, heading: Vector2, length_cells: float = SHIP_LENGTH) -> Vector3:
	if surface == null:
		return Vector3.ZERO
	var length: float = length_cells if length_cells > 0.0 else SHIP_LENGTH
	return surface.ship_pose(center, heading, length)


func set_weather(kind: StringName, wind_direction: int, wind_speed: int) -> void:
	if surface != null:
		surface.set_weather(kind, wind_direction, wind_speed)
	elif placeholder != null:
		placeholder.set_weather(kind)


func set_tier(value: int) -> void:
	tier = clampi(value, Hd2dStage.TIER_LOW, Hd2dStage.TIER_HIGH)
	if terrain != null:
		terrain.set_tier(tier)
		surface.set_tier(tier)
		if tier != Hd2dSeaQuality.LOW and not shoal.is_warmed(true):
			_warm_ambient(ship_center if ship_center.is_finite() else Vector2.ZERO)
	elif placeholder != null:
		placeholder.set_tier(tier)


## 叠层盖住海上舞台时释放区块（见 Hd2dSeaTerrain.suspend）；占位地形不释放。
func suspend() -> void:
	if terrain != null:
		terrain.suspend()


## 叠层离开后恢复载入。
func resume() -> void:
	if terrain != null:
		terrain.resume()


func loaded_chunks() -> int:
	if terrain != null:
		return terrain.loaded_chunks()
	return placeholder.loaded_chunks() if placeholder != null else 0


func is_ready_at(cell: Vector2i) -> bool:
	if terrain != null:
		return terrain.is_ready_at(cell)
	return placeholder != null and placeholder.is_ready_at(cell)


## 载入遮罩超时（RC-078）：改显示离焦点最近的已载区块，返回它的块号（没有可显示的为空串）。
func show_nearest() -> String:
	return terrain.show_nearest() if terrain != null else ""


## 各区块的载入状态（打日志用）。
func describe() -> String:
	return terrain.describe() if terrain != null else "placeholder"


func _on_chunk_ready(key: Vector2i) -> void:
	chunk_ready.emit(terrain.chunk_node(key))
