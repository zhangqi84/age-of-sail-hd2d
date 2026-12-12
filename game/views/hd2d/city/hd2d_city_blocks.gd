# 分户前把一簇切成矩形块（hd2d-city.md 9.11）：按南沿对齐，自南往北一层层切；从 Hd2dCityHouses 挪出（原文件满 1000 行）。
# merge 为真时（spec 的 merge_blocks，常经 map_rules 只给某张图）南沿不齐的相邻列也并成一块，块的南沿取两者较北的一行，
# 深出来的格留给下一轮另切：补给港地图 100 的原版屋块 6 格宽、南沿错开一两行，按南沿切会切成两户 3 格宽的窄屋
# （主导转用户 2026-11-12：小屋要加宽到 5–6 格）。
class_name Hd2dCityBlocks
extends RefCounted

## 并块后块的进深至少这么多格，不够就不并。
const MIN_JOINED_DEPTH: int = 3


## 已有组 group（列连续、南沿 group.end.y - 1）能否并入下一列 run（x 为北端、y 为南端行）：顶行取两者较南的，
## 南沿取两者较北的，进深至少 MIN_JOINED_DEPTH。
static func _joinable(group: Rect2i, run: Vector2i) -> bool:
	var top: int = maxi(group.position.y, run.x)
	var bottom: int = mini(group.end.y - 1, run.y)
	return bottom - top + 1 >= MIN_JOINED_DEPTH


static func _joined(group: Rect2i, run: Vector2i) -> Rect2i:
	var top: int = maxi(group.position.y, run.x)
	var bottom: int = mini(group.end.y - 1, run.y)
	return Rect2i(group.position.x, top, group.size.x + 1, bottom - top + 1)


static func cut(filled: Dictionary, merge: bool = false) -> Array[Rect2i]:
	var remaining: Dictionary = filled.duplicate()
	var blocks: Array[Rect2i] = []
	while not remaining.is_empty():
		var runs: Dictionary = {}
		for cell: Vector2i in remaining:
			var run: Vector2i = runs.get(cell.x, Vector2i(-1, -1))
			if cell.y > run.y:
				runs[cell.x] = Vector2i(cell.y, cell.y)
		for x: int in runs:
			var run: Vector2i = runs[x]
			while remaining.has(Vector2i(x, run.x - 1)):
				run.x -= 1
			runs[x] = run
		var xs: Array = runs.keys()
		xs.sort()
		var groups: Array[Rect2i] = []
		for x: int in xs:
			var run: Vector2i = runs[x]
			var last: int = groups.size() - 1
			if last >= 0 and groups[last].end.x == x and groups[last].end.y - 1 == run.y:
				var group: Rect2i = groups[last]
				var top: int = maxi(group.position.y, run.x)
				groups[last] = Rect2i(group.position.x, top, group.size.x + 1, run.y - top + 1)
			elif merge and last >= 0 and groups[last].end.x == x and _joinable(groups[last], run):
				groups[last] = _joined(groups[last], run)
			else:
				groups.append(Rect2i(x, run.x, 1, run.y - run.x + 1))
		for index: int in groups.size():
			var group: Rect2i = groups[index]
			if group.size.x != 1:
				continue
			var run: Vector2i = runs[group.position.x]
			for side: int in [index - 1, index + 1]:
				if side < 0 or side >= groups.size():
					continue
				var other: Rect2i = groups[side]
				var touching: bool = (
					other.end.x == group.position.x or other.position.x == group.end.x
				)
				if (
					touching
					and other.size.x >= 2
					and other.position.y >= run.x
					and other.end.y - 1 <= run.y
				):
					groups[side] = other.merge(Rect2i(group.position.x, other.position.y, 1, 1))
					groups[index] = Rect2i()
					break
		for index: int in groups.size():
			var group: Rect2i = groups[index]
			if group.size == Vector2i.ZERO:
				continue
			if group.size.x >= 2 and group.size.y >= 2:
				blocks.append(group)
				for y: int in range(group.position.y, group.end.y):
					for x: int in range(group.position.x, group.end.x):
						remaining.erase(Vector2i(x, y))
			else:
				# 切不出块：这一列（组）最下面一段丢掉，下一轮再看北边的格。
				for x: int in range(group.position.x, group.end.x):
					var run: Vector2i = runs[x]
					for y: int in range(run.x, run.y + 1):
						remaining.erase(Vector2i(x, y))
	blocks.sort_custom(
		func(left: Rect2i, right: Rect2i) -> bool:
			return (
				left.position.y < right.position.y
				or (left.position.y == right.position.y and left.position.x < right.position.x)
			)
	)
	return blocks
