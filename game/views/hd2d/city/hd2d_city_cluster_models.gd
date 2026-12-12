# RC-320（docs/art/china-cart-horse.md）：图块道具“整簇模型”摆法。tile_props 里 mount 为 cluster_model 的键，
# 映射表行带 anchor 为真的格是一簇的左上角，按摆法的 cols × rows 格放一件 glb（摆法的 model 键）：
# 模型原点在占地中心、正面 +Z、底面贴地、按 1 格＝1 米做，这里只平移到簇中心并乘格长，不转向（朝向在模型里）。
# 缺图（LFS 未入库、内容包没有）时什么都不放，那些格按映射表照旧铺平地。只读几何的公有查询，不抽随机。
class_name Hd2dCityClusterModels
extends RefCounted

const MOUNT: String = "cluster_model"


## 一簇的左上角格 → 道具键（分户建筑盖住的簇不算）。
static func anchors(geometry: Hd2dCityGeometry) -> Dictionary:
	var result: Dictionary = {}
	for y: int in geometry.map.height:
		for x: int in geometry.map.width:
			var cell: Vector2i = Vector2i(x, y)
			var key: String = geometry.tile_prop(cell)
			if key.is_empty():
				continue
			if Hd2dSceneDesc.text(geometry.tile_prop_spec(key), "mount", "") != MOUNT:
				continue
			if not Hd2dSceneDesc.flag(geometry._row(cell), "anchor", false):
				continue
			if geometry.houses != null and geometry.houses.covers(cell):
				continue
			result[cell] = key
	return result


## 簇中心（世界坐标，地面高 0）。
static func center(geometry: Hd2dCityGeometry, anchor: Vector2i, spec: Dictionary) -> Vector3:
	var cols: float = Hd2dSceneDesc.number(spec, "cols", 1.0)
	var rows: float = Hd2dSceneDesc.number(spec, "rows", 1.0)
	return Vector3(
		(anchor.x + cols * 0.5) * geometry.cell_size,
		0.0,
		(anchor.y + rows * 0.5) * geometry.cell_size
	)


## 把各簇的模型挂到 holder 下（节点名 ClusterModel_<键>_<x>_<y>）；返回放了几件。
static func add_to(geometry: Hd2dCityGeometry, holder: Node3D) -> int:
	if geometry.art == null:
		return 0
	var placed: int = 0
	var found: Dictionary = anchors(geometry)
	for cell: Vector2i in found:
		var key: String = found[cell]
		var spec: Dictionary = geometry.tile_prop_spec(key)
		var scene: PackedScene = Hd2dCityHouseModels._scene(
			geometry.art, Hd2dSceneDesc.text(spec, "model", "")
		)
		if scene == null:
			continue
		var node: Node3D = scene.instantiate() as Node3D
		if node == null:
			continue
		node.name = "ClusterModel_%s_%d_%d" % [key, cell.x, cell.y]
		node.position = center(geometry, cell, spec)
		node.scale = Vector3.ONE * geometry.cell_size
		holder.add_child(node)
		placed += 1
	return placed
