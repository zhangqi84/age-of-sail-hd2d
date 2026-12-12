# 映射表里立着的图块道具（hd2d-city.md 第 3 节 tile_props 的 ground、box_top）：每格一块竖轴公告板，
# 如墓地十字、钟楼十字。本区缺图回退南欧版，仍缺时不立（保留盒体）；有 3D 模型的、归户的格不立。
# 从 Hd2dCityGeometry._tile_props 拆出（文件行数上限）。只读几何的公有查询，不抽随机。
class_name Hd2dCityUprightProps
extends RefCounted


## 把整张图立着的图块道具（含整簇模型）挂到 holder 下。
static func add_to(geometry: Hd2dCityGeometry, holder: Node3D) -> void:
	for y: int in geometry.map.height:
		for x: int in geometry.map.width:
			var cell: Vector2i = Vector2i(x, y)
			var key: String = geometry.tile_prop(cell)
			var mount: String = Hd2dSceneDesc.text(geometry.tile_prop_spec(key), "mount", "")
			if mount != "box_top" and mount != "ground" or geometry.tile_models.has_model(key):
				continue
			if geometry.houses.covers(cell):
				continue
			var texture: Texture2D = geometry.tile_prop_texture(key)
			if texture == null:
				continue
			var lift: float = geometry.height(cell) if mount == "box_top" else 0.0
			var at: Vector3 = Hd2dPicker.square_center(cell, geometry.cell_size, lift)
			holder.add_child(geometry.upright("TileProp_%s_%d_%d" % [key, x, y], texture, at))
	# 整簇模型（RC-320 中国板车、驮马）：一簇一件 glb，见 Hd2dCityClusterModels。
	Hd2dCityClusterModels.add_to(geometry, holder)
