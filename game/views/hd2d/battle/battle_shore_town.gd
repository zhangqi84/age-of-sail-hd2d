# hd2d.md §11.4 V5：海战战场岸上的城镇感（效果图第四轮：岸后山坡上成片的白墙红瓦房屋）。
# 原版战场陆地没有建筑，这里只做画面：在离岸 1–band 格的陆地上按格坐标散列摆低模房屋（墙盒 + 坡顶），
# 墙面、屋顶用城市视图同一文化区的材质（hd2d:city:{region}:mat:wall_a|wall_b|roof_a|roof_b），
# 按世界坐标平铺（Hd2dCityGeometry.FADE_SHADER）。两种墙、两种顶各一个 MultiMesh，绘制调用固定为 6。
# 只读地形场，不读规则状态、不碰规则随机流。
class_name BattleShoreTown
extends Node3D

const WALLS: Array[String] = ["wall_a", "wall_b"]
const ROOFS: Array[String] = ["roof_a", "roof_b"]
## 缺图时的占位色：白墙、陶瓦。
const WALL_COLORS: Array[Color] = [Color("e8dfcf"), Color("d9c7a6")]
const ROOF_COLORS: Array[Color] = [Color("b5553a"), Color("9a4a35")]
const FALLBACK_REGION: StringName = &"south_europe"

## 摆放的房屋数与各房屋中心（世界 xz），测试与性能核对用（无头渲染不保留 MultiMesh 变换）。
var count: int = 0
var points: PackedVector2Array = []
## 各原因滤掉的格点数（排查用）。
var rejected: Dictionary = {}


## desc 为 battle.json 的 town 段：band_cells 离岸几格内建房、spacing_cells 房屋间距（格）、
## density 0–1、size_min_cells / size_max_cells 房宽（格）、tile_units 一张材质覆盖的世界单位、max_houses 上限，
## steep 四角高差与房高之比的上限（超过不建，默认不限），flat_ratio 平顶房比例（默认 0.1），wall_b_ratio 第二种墙的比例（默认 0.4）。
## layout：scatter 沿岸散布（默认）；cluster 聚成 clusters 个小镇，镇心在 focus（画面所见的世界范围）附近
## 离岸 1–2.5 格处，半径 radius_cells 格内越近镇心越密，房屋朝向按镇取两向，像街巷。
func build(
	terrain: BattleTerrain,
	desc: Dictionary,
	region_key: StringName,
	art: ArtResolver,
	focus: Rect2 = Rect2()
) -> void:
	var cell: float = terrain.projection.cell_size
	var band: float = Hd2dSceneDesc.number(desc, "band_cells", 5.0)
	var spacing: float = Hd2dSceneDesc.number(desc, "spacing_cells", 0.7) * cell
	var density: float = Hd2dSceneDesc.number(desc, "density", 0.6)
	var limit: int = int(Hd2dSceneDesc.number(desc, "max_houses", 900.0))
	var small: float = Hd2dSceneDesc.number(desc, "size_min_cells", 0.3) * cell
	var large: float = Hd2dSceneDesc.number(desc, "size_max_cells", 0.55) * cell
	var tile: float = Hd2dSceneDesc.number(desc, "tile_units", 0.8)
	var steep: float = Hd2dSceneDesc.number(desc, "steep", 99.0)
	var flat_ratio: float = Hd2dSceneDesc.number(desc, "flat_ratio", 0.1)
	var terrace_limit: float = terrain.town_limit()
	var wall_b_ratio: float = Hd2dSceneDesc.number(desc, "wall_b_ratio", 0.4)
	var walls: Array[Array] = [[], []]
	var roofs: Array[Array] = [[], []]
	var flats: Array[Array] = [[], []]
	var area: Rect2 = terrain.region
	var steps: Vector2i = Vector2i((area.size / spacing).floor())
	var cluster: bool = desc.get("layout", "scatter") == "cluster"
	var radius: float = Hd2dSceneDesc.number(desc, "radius_cells", 4.0) * cell
	var centers: PackedVector2Array = []
	var center_yaws: PackedFloat32Array = []
	if cluster:
		var wanted: int = int(Hd2dSceneDesc.number(desc, "clusters", 2.0))
		centers = _centers(terrain, steps, spacing, wanted, radius, focus)
		rejected["centers"] = centers.size()
		for index: int in centers.size():
			center_yaws.append(_hash(Vector2(index, wanted), 13) * PI)
	for j: int in steps.y:
		for i: int in steps.x:
			if count >= limit:
				break
			var key: Vector2 = Vector2(i, j)
			if _hash(key, 1) > density:
				continue
			var jitter: Vector2 = Vector2(_hash(key, 2) - 0.5, _hash(key, 3) - 0.5) * spacing * 0.6
			var point: Vector2 = area.position + (key + Vector2(0.5, 0.5)) * spacing + jitter
			var inland: float = terrain.inland_cells(point)
			# 岸边沙滩（离岸不到一格）不建；越往内陆越稀；有第二道坎时只建在坎前。
			if inland < 1.0 or inland > terrace_limit:
				rejected["inland"] = rejected.get("inland", 0) + 1
				continue
			var yaw: float = _hash(key, 8) * PI
			if cluster:
				var nearest: int = _nearest(centers, point)
				if nearest < 0:
					rejected["no_center"] = rejected.get("no_center", 0) + 1
					continue
				var reach: float = point.distance_to(centers[nearest]) / radius
				if reach > 1.0 or _hash(key, 4) > pow(1.0 - reach, 0.6):
					rejected["reach"] = rejected.get("reach", 0) + 1
					continue
				var turn: float = PI * 0.5 if _hash(key, 12) < 0.5 else 0.0
				yaw = center_yaws[nearest] + turn + (_hash(key, 8) - 0.5) * 0.15
			elif inland > band or _hash(key, 4) > 1.0 - (inland - 1.0) / band * 0.6:
				continue
			var width: float = lerpf(small, large, _hash(key, 5))
			var depth: float = width * lerpf(0.6, 0.9, _hash(key, 6))
			var tall: float = width * lerpf(0.55, 0.9, _hash(key, 7))
			# 房子按四角高程摆，墙往下埋一截，斜坡上不悬空；四角高差超过 steep 倍房高（跨在陡坎上）不建。
			var base: float = INF
			var top: float = -INF
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				var offset: Vector2 = (corner * Vector2(width, depth) * 0.5).rotated(-yaw)
				var ground: float = terrain.ground_height(point + offset)
				base = minf(base, ground)
				top = maxf(top, ground)
			if top - base > tall * steep:
				rejected["steep"] = rejected.get("steep", 0) + 1
				continue
			# 地板取最高角，墙一直埋到最低角以下，坡下一侧不露空。
			var bury: float = tall * 0.5 + (top - base)
			base = top
			var basis: Basis = Basis(Vector3.UP, yaw)
			var wall: Transform3D = Transform3D(
				basis.scaled(Vector3(width, tall + bury, depth)),
				Vector3(point.x, base + (tall - bury) * 0.5, point.y)
			)
			var style: int = 0 if _hash(key, 9) >= wall_b_ratio else 1
			walls[style].append(wall)
			var roof_style: int = 0 if _hash(key, 10) < 0.7 else 1
			if _hash(key, 11) >= flat_ratio:
				var pitch: float = width * 0.35
				var roof: Transform3D = Transform3D(
					basis.scaled(Vector3(width * 1.08, pitch, depth * 1.08)),
					Vector3(point.x, base + tall + pitch * 0.5, point.y)
				)
				roofs[roof_style].append(roof)
			else:
				flats[roof_style].append(wall)
			count += 1
			points.append(point)
	var box: BoxMesh = BoxMesh.new()
	var prism: PrismMesh = PrismMesh.new()
	for style: int in 2:
		var wall_material: ShaderMaterial = _material(
			art, region_key, WALLS[style], WALL_COLORS[style], tile, ""
		)
		_add(box, walls[style], wall_material, "Walls%d" % style)
		var roof_material: ShaderMaterial = _material(
			art, region_key, ROOFS[style], ROOF_COLORS[style], tile, ""
		)
		_add(prism, roofs[style], roof_material, "Roofs%d" % style)
		# 平顶房：墙盒顶面铺屋顶材质（use_top），墙面仍是墙。
		var flat_material: ShaderMaterial = _material(
			art, region_key, WALLS[style], WALL_COLORS[style], tile, ROOFS[style]
		)
		_add(box, flats[style], flat_material, "Flat%d" % style)


## 镇心：格点里离岸 1–2.5 格的点，按离 focus 中心由近到远排（加一点散列错开），彼此相隔 2 个半径以上。
## 这样第一个镇总落在画面里看得到的那段岸上（第一轮按散列排，镇心常落到画面边上）。
static func _centers(
	terrain: BattleTerrain,
	steps: Vector2i,
	spacing: float,
	wanted: int,
	radius: float,
	focus: Rect2
) -> PackedVector2Array:
	var area: Rect2 = terrain.region
	var middle: Vector2 = focus.get_center() if focus.has_area() else area.get_center()
	var cell: float = terrain.projection.cell_size
	var scored: Array[Vector3] = []
	for j: int in steps.y:
		for i: int in steps.x:
			var point: Vector2 = area.position + (Vector2(i, j) + Vector2(0.5, 0.5)) * spacing
			var inland: float = terrain.inland_cells(point)
			if inland >= 1.0 and inland <= minf(2.5, terrain.town_limit() - 0.5):
				var gap: float = point.distance_to(middle) + _hash(Vector2(i, j), 21) * cell * 2.0
				scored.append(Vector3(point.x, point.y, gap))
	scored.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z < b.z)
	var result: PackedVector2Array = []
	for candidate: Vector3 in scored:
		if result.size() >= wanted:
			break
		var point: Vector2 = Vector2(candidate.x, candidate.y)
		if (
			_nearest(result, point) < 0
			or (point.distance_to(result[_nearest(result, point)]) > radius * 2.0)
		):
			result.append(point)
	return result


static func _nearest(centers: PackedVector2Array, point: Vector2) -> int:
	var best: int = -1
	var least: float = INF
	for index: int in centers.size():
		var gap: float = point.distance_squared_to(centers[index])
		if gap < least:
			least = gap
			best = index
	return best


func _add(mesh: Mesh, placed: Array, material: ShaderMaterial, label: String) -> void:
	if placed.is_empty():
		return
	var multi: MultiMesh = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = placed.size()
	for index: int in placed.size():
		var placed_transform: Transform3D = placed[index]
		multi.set_instance_transform(index, placed_transform)
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.name = label
	instance.multimesh = multi
	instance.material_override = material
	add_child(instance)


static func _material(
	art: ArtResolver, region_key: StringName, key: String, fallback: Color, tile: float, top: String
) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = Hd2dCityGeometry.FADE_SHADER
	var texture: Texture2D = _texture(art, region_key, key)
	material.set_shader_parameter(&"albedo", Color.WHITE if texture != null else fallback)
	material.set_shader_parameter(&"use_texture", texture != null)
	material.set_shader_parameter(&"tile_meters", tile)
	if texture != null:
		material.set_shader_parameter(&"albedo_texture", texture)
	if not top.is_empty():
		var roof: Texture2D = _texture(art, region_key, top)
		if roof != null:
			material.set_shader_parameter(&"use_top", true)
			material.set_shader_parameter(&"top_texture", roof)
	return material


static func _texture(art: ArtResolver, region_key: StringName, key: String) -> Texture2D:
	if art == null:
		return null
	# 本区没有的图不走 resolve（RC-131：严格模式会记缺图），直接回退南欧。
	for candidate: StringName in [region_key, FALLBACK_REGION]:
		var id: StringName = StringName("hd2d:city:%s:mat:%s" % [candidate, key])
		if not art.asset_path(id, &"hd2d").is_empty():
			return art.resolve(id, &"hd2d") as Texture2D
	return null


## 画面散列：格点坐标加盐，0–1。
static func _hash(point: Vector2, salt: int) -> float:
	var h: int = (int(point.x) * 73856093) ^ (int(point.y) * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h >> 8) & 0xffff) / 65535.0
