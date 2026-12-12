# hd2d-battle.md §4.1：战场格子贴花（格线、光标、移动范围、移动路径、射程、目标）。一个平面、一次绘制画完全图，
# 各格状态写进 52×48 的状态贴图（battle_grid.gdshader）。美术贴花 hd2d:battle:grid:{key} 入库后按 ID 取图着色，
# 缺图时着色器用程序画法并记一次 view.hd2d_placeholder（严格模式由 ArtResolver 记缺图）。
# 只是画面：范围与目标由视图从 core 只读查询得来，这里不判断规则。
class_name BattleGrid
extends MeshInstance3D

const SHADER: Shader = preload("res://game/views/hd2d/battle/battle_grid.gdshader")
const RANGE_NONE: int = 0
const RANGE_MOVE: int = 1
const RANGE_FIRE: int = 2
## 光标样式（battle_grid.gdshader 的 cursor_style）。
const CURSOR_PLAIN: int = 0
const CURSOR_GOAL: int = 1
const CURSOR_BLOCKED: int = 2
## 航线点数上限（着色器 route 数组）；末端让出目的地罗盘的距离。
const ROUTE_MAX: int = 64
const ROUTE_SAMPLES: int = 32
const ROUTE_GAP: float = 0.42
const ROUND_Y: float = 1.1547005
## 贴花键 → 着色器贴图参数与开关位（battle_grid.gdshader 的 textures_on）。
const DECALS: Dictionary = {
	"cell": ["tex_cell", 1],
	"cursor": ["tex_cursor", 2],
	"move_range": ["tex_move", 4],
	"move_path": ["tex_path", 8],
	"fire_range": ["tex_fire", 16],
	"target": ["tex_target", 32],
}

var shader_material: ShaderMaterial
var cell_size: float = 1.0
var cursor: Vector2i = Vector2i(-1, -1)
var _state: Image
var _texture: ImageTexture
var _dirty: bool = true
var _time: float = 0.0


func _init() -> void:
	name = "Grid"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shader_material = ShaderMaterial.new()
	shader_material.shader = SHADER
	material_override = shader_material
	_state = Image.create_empty(BattleMap.WIDTH, BattleMap.HEIGHT, false, Image.FORMAT_RGBA8)
	_texture = ImageTexture.create_from_image(_state)
	shader_material.set_shader_parameter("state", _texture)
	shader_material.set_shader_parameter("map_size", Vector2(BattleMap.WIDTH, BattleMap.HEIGHT))


## 平面盖住整个战场（奇数列下移半格，纵向多半格），每格两段细分以便随浪起伏。
func configure(size: float, resolver: ArtResolver) -> void:
	cell_size = size
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(BattleMap.WIDTH, BattleMap.HEIGHT + 0.5) * cell_size
	plane.subdivide_width = BattleMap.WIDTH * 2 - 1
	plane.subdivide_depth = BattleMap.HEIGHT * 2
	mesh = plane
	position = Vector3(plane.size.x * 0.5, 0.0, plane.size.y * 0.5)
	extra_cull_margin = 1.0
	shader_material.set_shader_parameter("cell_size", cell_size)
	var bits: int = 0
	for key: String in DECALS:
		var texture: Texture2D = null
		if resolver != null:
			texture = resolver.resolve(id_for(key), &"hd2d") as Texture2D
		var entry: Array = DECALS[key]
		var parameter: StringName = entry[0]
		var bit: int = entry[1]
		if texture != null:
			shader_material.set_shader_parameter(parameter, texture)
			bits |= bit
	if bits != 63:
		Hd2dPlaceholder.warn(&"battle_grid", {"stage": &"battle", "decals": bits})
	shader_material.set_shader_parameter("textures_on", bits)


static func id_for(key: String) -> StringName:
	return StringName("hd2d:battle:grid:%s" % key)


## 规则视窗（格线在窗内清楚、窗外淡出）。
func set_view(rect: Rect2i) -> void:
	shader_material.set_shader_parameter(
		"view_rect", Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y)
	)


func set_cursor(cell: Vector2i) -> void:
	cursor = cell
	shader_material.set_shader_parameter(
		"cursor", Vector2(cell) if cell.x >= 0 else Vector2(-1, -1)
	)


## 清掉范围、路径与目标（格线与光标不动）。
func clear_marks() -> void:
	_state.fill(Color(0, 0, 0, 0))
	_dirty = true
	shader_material.set_shader_parameter("move_on", false)
	shader_material.set_shader_parameter("board_on", false)
	shader_material.set_shader_parameter("quiet_on", false)
	set_cursor_style(CURSOR_PLAIN)
	set_route([])


func set_range(cells: Array[Vector2i], kind: int) -> void:
	for cell: Vector2i in cells:
		_put(cell, 0, kind)
	# 移动范围与射程都画金线海图（A2 第 1 帧，用户 11-11 选 B）。
	if kind == RANGE_MOVE or kind == RANGE_FIRE:
		shader_material.set_shader_parameter("move_on", true)
	if kind == RANGE_FIRE:
		shader_material.set_shader_parameter("quiet_on", true)


## 悬停接舷目标时射程整片改淡红（A2 第 3 帧）。
func set_board_tint(on: bool) -> void:
	shader_material.set_shader_parameter("board_on", on)


func set_cursor_style(style: int) -> void:
	shader_material.set_shader_parameter("cursor_style", style)


## 航线：从船到目的地的格子，画成一条带箭头的金色弧线。
func set_route(cells: Array[Vector2i]) -> void:
	var points: PackedVector2Array = PackedVector2Array()
	for cell: Vector2i in cells:
		var off: float = 0.5 if cell.x % 2 != 0 else 0.0
		points.append(Vector2(cell.x + 0.5, (cell.y + 0.5 + off) * ROUND_Y))
	shader_material.set_shader_parameter("route_dashed", false)
	if points.size() < 2:
		shader_material.set_shader_parameter("route_n", 0)
		return
	_send(_shortened(_curved(points), ROUTE_GAP))


## 炮击弹道（A2 V2）：从船到目标一道上抬的虚线弧，中点往画面上方抬 lift 格，末端带箭头。
func set_arc(from: Vector2i, to: Vector2i, lift: float = 2.2) -> void:
	var ends: PackedVector2Array = PackedVector2Array()
	for cell: Vector2i in [from, to]:
		var off: float = 0.5 if cell.x % 2 != 0 else 0.0
		ends.append(Vector2(cell.x + 0.5, (cell.y + 0.5 + off) * ROUND_Y))
	var middle: Vector2 = (ends[0] + ends[1]) * 0.5 + Vector2(0, -lift)
	_send(_shortened(_curved(PackedVector2Array([ends[0], middle, ends[1]])), ROUTE_GAP))
	shader_material.set_shader_parameter("route_dashed", true)


func _send(points: PackedVector2Array) -> void:
	var box: Rect2 = Rect2(points[0], Vector2.ZERO)
	for point: Vector2 in points:
		box = box.expand(point)
	box = box.grow(0.5)
	var count: int = points.size()
	points.resize(ROUTE_MAX)
	shader_material.set_shader_parameter("route", points)
	shader_material.set_shader_parameter("route_n", count)
	shader_material.set_shader_parameter(
		"route_box", Vector4(box.position.x, box.position.y, box.end.x, box.end.y)
	)


## 以格心为控制点取贝塞尔曲线：出发沿第一步，到达沿最后一步，中间是一道弧。
func _curved(points: PackedVector2Array) -> PackedVector2Array:
	if points.size() < 3:
		return points
	var result: PackedVector2Array = PackedVector2Array()
	for index: int in ROUTE_SAMPLES + 1:
		var level: PackedVector2Array = points.duplicate()
		var at: float = float(index) / ROUTE_SAMPLES
		while level.size() > 1:
			for step: int in level.size() - 1:
				level[step] = level[step].lerp(level[step + 1], at)
			level.resize(level.size() - 1)
		result.append(level[0])
	return result


## 从末端截掉一段长度；太短时留下一半。
func _shortened(points: PackedVector2Array, gap: float) -> PackedVector2Array:
	var result: PackedVector2Array = points.duplicate()
	var left: float = gap
	while result.size() > 2 and left > 0.0:
		var last: int = result.size() - 1
		var length: float = result[last].distance_to(result[last - 1])
		if length > left:
			result[last] = result[last].move_toward(result[last - 1], left)
			return result
		left -= length
		result.remove_at(last)
	if left > 0.0:
		var span: float = result[0].distance_to(result[1])
		result[1] = result[1].move_toward(result[0], minf(left, span * 0.5))
	return result


## 路径按顺序编号（1 起）；只画格点，方向由船身体现。
func set_path(cells: Array[Vector2i]) -> void:
	for index: int in cells.size():
		_put(cells[index], 1, mini(index + 1, 255))


## value：1 可选目标（虚线金圈），2 悬停目标（实线亮圈），3 舰队名单标出的舰队（随时实线亮圈）。
func set_targets(cells: Array[Vector2i], value: int = 1) -> void:
	for cell: Vector2i in cells:
		_put(cell, 2, value)


## 格子在某一层的值（测试与诊断用）：layer 0 范围、1 路径、2 目标。
func mark_at(cell: Vector2i, layer: int) -> int:
	if not CombatGeometry.inside(cell):
		return 0
	var color: Color = _state.get_pixelv(cell)
	match layer:
		0:
			return color.r8
		1:
			return color.g8
		2:
			return color.b8
	return 0


func _put(cell: Vector2i, layer: int, value: int) -> void:
	if not CombatGeometry.inside(cell):
		return
	var color: Color = _state.get_pixelv(cell)
	match layer:
		0:
			color.r8 = value
		1:
			color.g8 = value
		2:
			color.b8 = value
	_state.set_pixelv(cell, color)
	_dirty = true


## 与海面同一组浪（BattleTerrain.wave_uniforms），贴花随浪起伏。
func set_waves(uniforms: Dictionary) -> void:
	for key: String in uniforms:
		shader_material.set_shader_parameter(key, uniforms[key])


func _process(delta: float) -> void:
	_time += delta
	shader_material.set_shader_parameter("time", _time)
	if _dirty:
		_dirty = false
		_texture.update(_state)
