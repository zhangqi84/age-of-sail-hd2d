# hd2d-city.md 第 4.3 节：城市几何的整片（footprint）图块道具分簇，如组 3 船台。
# 从 Hd2dCityGeometry 拆出的纯网格计算，只读几何的公有查询（map、tile_prop、tile_prop_spec）。
class_name Hd2dFootprintClusters
extends RefCounted


## 整片（footprint）图块道具的簇：同键四邻相连的格为一簇；摆法写了 split_columns 时按列切开并排的簇；
## 切开后的一块行数达到 long_min_rows 时改用 long_key（如 3×6 加船尾的船台用 slipway_long）。
## 返回 格 → {key, low, high}，同一块的格共用一项。
static func find(geometry: Hd2dCityGeometry) -> Dictionary:
	var map: CityMapDef = geometry.map
	var clusters: Dictionary = {}
	var seen: Dictionary = {}
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			var key: String = geometry.tile_prop(cell)
			if key.is_empty() or seen.has(cell):
				continue
			var spec: Dictionary = geometry.tile_prop_spec(key)
			if Hd2dSceneDesc.text(spec, "mount", "") != "footprint":
				continue
			var cells: Array[Vector2i] = _same_prop_cluster(geometry, cell, key, seen)
			var left: int = cells[0].x
			for member: Vector2i in cells:
				left = mini(left, member.x)
			var split: int = int(Hd2dSceneDesc.number(spec, "split_columns", 0))
			var groups: Dictionary = {}
			for member: Vector2i in cells:
				var group: int = (member.x - left) / split if split > 0 else 0
				if not groups.has(group):
					groups[group] = []
				var list: Array = groups[group]
				list.append(member)
			for group: int in groups:
				var members: Array = groups[group]
				var low: Vector2i = members[0]
				var high: Vector2i = members[0]
				for member: Vector2i in members:
					low = Vector2i(mini(low.x, member.x), mini(low.y, member.y))
					high = Vector2i(maxi(high.x, member.x), maxi(high.y, member.y))
				var chosen: String = key
				var long_key: String = Hd2dSceneDesc.text(spec, "long_key", "")
				var long_rows: int = int(Hd2dSceneDesc.number(spec, "long_min_rows", 1 << 20))
				if not long_key.is_empty() and high.y - low.y + 1 >= long_rows:
					chosen = long_key
				var entry: Dictionary = {"key": chosen, "low": low, "high": high}
				for member: Vector2i in members:
					clusters[member] = entry
	return clusters


## 与 start 四邻相连、图块道具键相同的格，记入 seen。
static func _same_prop_cluster(
	geometry: Hd2dCityGeometry, start: Vector2i, key: String, seen: Dictionary
) -> Array[Vector2i]:
	var map: CityMapDef = geometry.map
	var cluster: Array[Vector2i] = []
	var queue: Array[Vector2i] = [start]
	seen[start] = true
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		cluster.append(cell)
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if next.x < 0 or next.y < 0 or next.x >= map.width or next.y >= map.height:
				continue
			if seen.has(next) or geometry.tile_prop(next) != key:
				continue
			seen[next] = true
			queue.append(next)
	return cluster
