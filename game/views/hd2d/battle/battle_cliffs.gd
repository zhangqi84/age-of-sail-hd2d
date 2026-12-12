# hd2d.md §11.4 V5、海战陆地第六轮：陡坎上的岩壁网格。34° 俯角下高度图陡坎只是一道窄坡，着色看不出“坎”，
# 这里沿陡坎补一圈竖直、参差的岩壁，用区块地表纹理数组的岩石层上色，有体积、有投影。
# 陡坎位置按离岸格数场（BattleTerrain.inland_cells）取等值线（marching squares），每段按向海一侧的法线
# 立墙：墙脚在陡坎下沿，先近乎竖直升到坎高的大半，再收向台地边沿，盖住高度图的坡面。
# 只画朝镜头一侧与侧面的墙（镜头朝北，背向镜头的墙看不见）。顶点参差按世界坐标散列，相邻段接得上。
# 只读地形场，不读规则状态、不碰规则随机流。
class_name BattleCliffs
extends Node3D

const SHADER: Shader = preload("res://game/views/hd2d/battle/battle_cliff.gdshader")
## 每段墙分几列、几行。
const ROWS: int = 4
const COLUMN_UNITS: float = 0.45
## 法线朝北（背向镜头）超过这个程度的墙不建。
const BACK_FACING: float = -0.35

## 建出的墙段数与顶点数（测试与性能核对用）。
var segments: int = 0
var vertices: int = 0


## steps 为陡坎列表，每项 Vector2(下沿, 上沿)（离岸格数）；maps 为岸崖贴图（cliff、cliff_top、cliff_foot，
## 可缺）；jag 为参差幅度（格）；tint 为岩色乘数。
func build(
	terrain: BattleTerrain,
	steps: Array[Vector2],
	layers: Texture2DArray,
	maps: Dictionary,
	rock_tint: Color,
	jag: float,
	tier: int
) -> void:
	var cell: float = terrain.projection.cell_size
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for step: Vector2 in steps:
		for segment: PackedVector2Array in contour(terrain, step.x):
			_wall(tool, terrain, segment[0], segment[1], step, cell, jag)
	if vertices == 0:
		return
	tool.generate_normals()
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = "CliffWalls"
	instance.mesh = tool.commit()
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHADER
	if layers != null:
		material.set_shader_parameter("ground", layers)
		material.set_shader_parameter("use_layers", true)
	material.set_shader_parameter("rock_tint", Vector3(rock_tint.r, rock_tint.g, rock_tint.b))
	# 岸崖贴图（hd2d:battle:land:{set}:mat:cliff|cliff_top|cliff_foot）；缺图时退回地表岩石层。
	for key: String in ["cliff", "cliff_top", "cliff_foot"]:
		var texture: Texture2D = maps.get(key)
		if texture != null:
			material.set_shader_parameter(key + "_tex", texture)
			material.set_shader_parameter("use_" + key, true)
	instance.material_override = material
	instance.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if tier >= Hd2dStage.TIER_MEDIUM
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	add_child(instance)


## 离岸格数场在 iso 处的等值线段（世界 xz），marching squares。
static func contour(terrain: BattleTerrain, iso: float) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	var image: Image = terrain.inland_image()
	if image == null:
		return result
	var size: Vector2i = Vector2i(image.get_width(), image.get_height())
	var step: Vector2 = terrain.region.size / Vector2(size)
	var origin: Vector2 = terrain.region.position + step * 0.5
	for y: int in size.y - 1:
		for x: int in size.x - 1:
			var corners: Array[Vector2] = [
				Vector2(x, y), Vector2(x + 1, y), Vector2(x + 1, y + 1), Vector2(x, y + 1)
			]
			var values: Array[float] = []
			for corner: Vector2 in corners:
				values.append(image.get_pixel(int(corner.x), int(corner.y)).r)
			var hits: PackedVector2Array = []
			for edge: int in 4:
				var a: float = values[edge]
				var b: float = values[(edge + 1) % 4]
				if (a < iso) != (b < iso):
					var t: float = (iso - a) / (b - a)
					var grid: Vector2 = corners[edge].lerp(corners[(edge + 1) % 4], t)
					hits.append(origin + grid * step)
			# 四个交点（鞍点）按两段处理，取相邻配对。
			for first: int in range(0, hits.size() - 1, 2):
				result.append(PackedVector2Array([hits[first], hits[first + 1]]))
	return result


func _wall(
	tool: SurfaceTool,
	terrain: BattleTerrain,
	from: Vector2,
	to: Vector2,
	step: Vector2,
	cell: float,
	jag: float
) -> void:
	var length: float = from.distance_to(to)
	if length < 0.001:
		return
	var middle: Vector2 = (from + to) * 0.5
	# 向海的法线：离岸格数下降的方向。
	var probe: float = cell * 0.3
	var along: Vector2 = (to - from) / length
	var normal: Vector2 = Vector2(along.y, -along.x)
	if (
		terrain.inland_cells(middle + normal * probe)
		> terrain.inland_cells(middle - normal * probe)
	):
		normal = -normal
		var swap: Vector2 = from
		from = to
		to = swap
	if normal.y < BACK_FACING:
		return
	segments += 1
	var depth: float = (step.y - step.x) * cell
	var columns: int = maxi(1, ceili(length / COLUMN_UNITS))
	var grid: Array[PackedVector3Array] = []
	var tops: PackedFloat32Array = []
	for column: int in columns + 1:
		var base: Vector2 = from.lerp(to, float(column) / columns)
		var bottom: float = terrain.ground_height(base + normal * cell * 0.15) - 0.35
		var top: float = terrain.ground_height(base - normal * depth) + 0.03
		var points: PackedVector3Array = []
		for row: int in ROWS + 1:
			var t: float = float(row) / ROWS
			# 剖面：前 3/4 高度近乎竖直，最后一段收向台地边沿。
			var back: float = smoothstep(0.6, 1.0, t) * depth
			var key: Vector2 = (base * 7.0 + Vector2(row * 13.0, 0.0)).floor()
			var bump: float = (_hash(key) - 0.5) * jag * cell * (1.0 - t * 0.6)
			var flat: Vector2 = base - normal * (back - bump)
			points.append(Vector3(flat.x, lerpf(bottom, top, t), flat.y))
		grid.append(points)
		tops.append(top)
	for column: int in columns:
		for row: int in ROWS:
			var a: Vector3 = grid[column][row]
			var b: Vector3 = grid[column + 1][row]
			var c: Vector3 = grid[column + 1][row + 1]
			var d: Vector3 = grid[column][row + 1]
			var near: float = tops[column]
			var far: float = tops[column + 1]
			# UV 按世界坐标，一张贴图 4 单位（hd2d-battle-cliffs.md §4）；UV2.y 为本列墙顶高度（墙顶收边用）。
			for pair: Array in [[a, near], [c, far], [b, far], [a, near], [d, near], [c, far]]:
				var corner: Vector3 = pair[0]
				var crest: float = pair[1]
				tool.set_uv(Vector2(corner.x + corner.z, -corner.y) * 0.25)
				tool.set_uv2(Vector2(0.0, crest))
				tool.add_vertex(corner)
				vertices += 1


static func _hash(point: Vector2) -> float:
	var h: int = (int(point.x) * 73856093) ^ (int(point.y) * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h >> 8) & 0xffff) / 65535.0
