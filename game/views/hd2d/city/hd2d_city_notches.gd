# 门位凹口（hd2d-city.md 9.27）：原版在门格南边留出可走的两格宽凹口，两侧是墙格。南欧、北欧、伊斯兰图块组的凹口
# 一行深；新大陆（图块组 3）的设施门凹口两行深。原来只认一行深，门两列切不进两侧的块，门那段立成留存盒体，
# 夹在两户中间（用户 2026-11-03 否决 #993）。现在凹口按实际深度补平（至多 MAX_DEPTH 行），整段归门所在的户，
# 门开在凹口底面。
class_name Hd2dCityNotches
extends RefCounted

## 凹口最多补平的行数。
const MAX_DEPTH: int = 3


## 补平簇里各门面南边的凹口：门面两格都在簇里、往南每一行两格都不在簇里且左右两侧都是簇里的格，就把这一行
## 两格补进 filled 并记进返回的表（凹口格 → 真）；凹口格不归户、照旧可走。
static func fill(inside: Dictionary, filled: Dictionary, faces: Dictionary) -> Dictionary:
	var notched: Dictionary = {}
	for face: Vector2i in faces:
		if not inside.has(face) or not inside.has(face + Vector2i.RIGHT):
			continue
		var below: Vector2i = face + Vector2i.DOWN
		for row: int in MAX_DEPTH:
			if (
				filled.has(below)
				or filled.has(below + Vector2i.RIGHT)
				or not inside.has(below + Vector2i.LEFT)
				or not inside.has(below + Vector2i(2, 0))
			):
				break
			for cell: Vector2i in [below, below + Vector2i.RIGHT]:
				filled[cell] = true
				notched[cell] = true
			below += Vector2i.DOWN
	return notched


## 门面 face 到块南沿 front 之间的凹口行数：中间每一行两格都是凹口格（不在簇里）时为 front - face.y，否则为 0。
static func depth(face: Vector2i, front: int, inside: Dictionary, notched: Dictionary) -> int:
	if front <= face.y or front - face.y > MAX_DEPTH:
		return 0
	for y: int in range(face.y + 1, front + 1):
		for x: int in [face.x, face.x + 1]:
			var cell: Vector2i = Vector2i(x, y)
			if inside.has(cell) or not notched.has(cell):
				return 0
	return front - face.y
