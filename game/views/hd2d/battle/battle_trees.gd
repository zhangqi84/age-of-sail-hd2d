# hd2d.md §11.4 V5、海战陆地第三轮（docs/validation/hd2d-battle-land/terrain-plan.md）：岸后山坡上的树林。
# 复用海上区块同地区的低模树（content/art/hd2d/sea/chunks/trees/*，Hd2dSeaShared.tree_mesh），按格点散列摆在
# 离岸 from_cells–to_cells 的陆地上：台地稀疏、山坡成片，避开房屋。树高按网格包围盒归一到 height_cells 格，
# 不依赖模型原尺寸。一种树一个 MultiMesh。只读地形场，不读规则状态、不碰规则随机流。
class_name BattleTrees
extends Node3D

## 文化区 → 树模型名（缺省时用 fallback）。
const DEFAULT_MESHES: Dictionary = {
	"south_europe": "s1_broadleaf",
	"north_europe": "boreal_conifer2",
	"islamic": "desert_palm",
	"africa": "w_africa_canopy",
	"india": "india_canopy",
	"southeast_asia": "se_asia_canopy",
	"china": "east_asia_canopy",
	"japan": "east_asia_canopy",
	"americas": "s_america_canopy",
}
const FALLBACK_MESH: String = "s1_broadleaf"
## 画质档位：树的比例（低档稀疏）与是否投影（同 Hd2dSeaQuality.TREE_KEEP、TREE_SHADOW）。
const KEEP: Array[float] = [0.35, 0.65, 1.0]

var count: int = 0
var points: PackedVector2Array = []


## desc 为 battle.json 的 trees 段：from_cells、to_cells 离岸范围，terrace_to 台地外缘（以内稀疏），
## spacing_cells 格点间距，density 0–1，height_min_cells、height_max_cells 树高（格），meshes 文化区 → 模型名。
## avoid 为房屋中心（世界 xz），树不压在房上。
func build(
	terrain: BattleTerrain,
	shared: Hd2dSeaShared,
	desc: Dictionary,
	region_key: StringName,
	avoid: PackedVector2Array,
	tier: int
) -> void:
	var meshes: Dictionary = desc.get("meshes", DEFAULT_MESHES)
	var mesh_name: String = meshes.get(String(region_key), FALLBACK_MESH)
	var mesh: Mesh = shared.tree_mesh(mesh_name) if shared != null else null
	if mesh == null:
		Diagnostics.warn(&"view.hd2d_battle_trees_missing", {"mesh": mesh_name})
		return
	var cell: float = terrain.projection.cell_size
	var from: float = Hd2dSceneDesc.number(desc, "from_cells", 1.6)
	var to: float = Hd2dSceneDesc.number(desc, "to_cells", 16.0)
	var terrace_to: float = Hd2dSceneDesc.number(desc, "terrace_to", 4.0)
	var spacing: float = Hd2dSceneDesc.number(desc, "spacing_cells", 0.45) * cell
	var density: float = (
		Hd2dSceneDesc.number(desc, "density", 0.7) * KEEP[clampi(tier, 0, KEEP.size() - 1)]
	)
	var low: float = Hd2dSceneDesc.number(desc, "height_min_cells", 0.35) * cell
	var high: float = Hd2dSceneDesc.number(desc, "height_max_cells", 0.6) * cell
	var clearance: float = Hd2dSceneDesc.number(desc, "house_clearance_cells", 0.45) * cell
	var bounds: AABB = mesh.get_aabb()
	var base_height: float = maxf(bounds.size.y, 0.001)
	var area: Rect2 = terrain.region
	var steps: Vector2i = Vector2i((area.size / spacing).floor())
	var placed: Array[Transform3D] = []
	var colors: Array[Color] = []
	for j: int in steps.y:
		for i: int in steps.x:
			var key: Vector2 = Vector2(i, j)
			var jitter: Vector2 = Vector2(_hash(key, 2) - 0.5, _hash(key, 3) - 0.5) * spacing * 0.9
			var point: Vector2 = area.position + (key + Vector2(0.5, 0.5)) * spacing + jitter
			var inland: float = terrain.inland_cells(point)
			if inland < from or inland > to:
				continue
			# 台地上只零星几棵，山坡成片；成片处再用低频噪声留出林间空地。
			var chance: float = density * (0.15 if inland < terrace_to else 1.0)
			chance *= smoothstep(0.25, 0.6, _noise(point / cell * 0.35))
			if _hash(key, 1) > chance:
				continue
			if _near(avoid, point, clearance):
				continue
			var height: float = lerpf(low, high, _hash(key, 5))
			var size: float = height / base_height
			var yaw: float = _hash(key, 6) * TAU
			var origin: Vector3 = Vector3(
				point.x, terrain.ground_height(point) - bounds.position.y * size - 0.05, point.y
			)
			placed.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), origin))
			var tone: float = lerpf(0.82, 1.08, _hash(key, 7))
			colors.append(Color(tone * 0.96, tone, tone * 0.9))
			points.append(point)
	count = placed.size()
	if placed.is_empty():
		return
	var multi: MultiMesh = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = placed.size()
	for index: int in placed.size():
		multi.set_instance_transform(index, placed[index])
		multi.set_instance_color(index, colors[index])
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.name = "Trees"
	instance.multimesh = multi
	instance.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if Hd2dSeaQuality.TREE_SHADOW[clampi(tier, 0, 2)]
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	add_child(instance)


static func _near(avoid: PackedVector2Array, point: Vector2, radius: float) -> bool:
	for other: Vector2 in avoid:
		if other.distance_squared_to(point) < radius * radius:
			return true
	return false


## 平滑值噪声（格坐标），0–1。
static func _noise(point: Vector2) -> float:
	var cell: Vector2 = point.floor()
	var f: Vector2 = point - cell
	f = f * f * (Vector2(3, 3) - 2.0 * f)
	var a: float = _hash(cell, 31)
	var b: float = _hash(cell + Vector2(1, 0), 31)
	var c: float = _hash(cell + Vector2(0, 1), 31)
	var d: float = _hash(cell + Vector2(1, 1), 31)
	return lerpf(lerpf(a, b, f.x), lerpf(c, d, f.x), f.y)


static func _hash(point: Vector2, salt: int) -> float:
	var h: int = (int(point.x) * 73856093) ^ (int(point.y) * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h >> 8) & 0xffff) / 65535.0
