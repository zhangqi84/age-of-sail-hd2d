# hd2d-city.md 第 9 节分户：进深超过 max_depth 格的块（回廊、深宅）按进深切成前后几排。
# 从 Hd2dCityHouses 拆出的纯网格计算，只读几何的公有查询（category、height）。
class_name Hd2dCityHouseDepth
extends RefCounted


## 块 rect 按进深切成的几排，各排进深尽量相等，返回从南往北；教堂不切。切出的一排南沿一行没有墙
## （全是屋面类图块：原版把平顶屋的屋面俯视画在立面北边几行）就不算房子，所以把它南边的切线往南挪，
## 挪到南沿有墙为止（每排不超过 max_depth 格，南边那排至少留 2 行）；挪不到时这条切线不切，两排并成一排
## （RC-111：伊斯坦布尔那排屋面原来不算房子，压成 0.6 米的浅灰平台露在主角前面）。
static func parts(
	geometry: Hd2dCityGeometry, rect: Rect2i, kind: StringName, inside: Dictionary, max_depth: int
) -> Array[Rect2i]:
	var result: Array[Rect2i] = []
	var count: int = ceili(float(rect.size.y) / max_depth)
	if kind == &"church" or count <= 1:
		result.append(rect)
		return result
	var top: int = rect.position.y
	for index: int in range(1, count):
		var cut: int = rect.position.y + floori(rect.size.y * index / float(count))
		var limit: int = rect.position.y + floori(rect.size.y * (index + 1) / float(count)) - 2
		while (
			cut < limit
			and cut - top < max_depth
			and not walled_front(geometry, _rows(rect, top, cut), inside)
		):
			cut += 1
		if walled_front(geometry, _rows(rect, top, cut), inside):
			result.push_front(_rows(rect, top, cut))
			top = cut
	result.push_front(_rows(rect, top, rect.end.y))
	return result


## 同 parts，但不切开门所在的那几行：块里最北的门面行往北再留一行、往南到南沿（门位凹口）整段归最南一排，
## 只把它北边的部分按进深切（新大陆减户，hd2d-city.md 9.29：进深调小后切线落进凹口，门前那排接管不了，
## 立回原版白墙盒体）。块不超过 max_depth、或北边不足 2 行时照旧按 parts 切。
static func door_safe(
	geometry: Hd2dCityGeometry,
	rect: Rect2i,
	kind: StringName,
	inside: Dictionary,
	max_depth: int,
	faces: Dictionary
) -> Array[Rect2i]:
	if kind == &"church" or rect.size.y <= max_depth:
		return parts(geometry, rect, kind, inside, max_depth)
	var keep: int = rect.end.y
	for face: Vector2i in faces:
		var deep: int = rect.end.y - 1 - face.y
		if rect.has_point(face) and deep > 0 and deep <= Hd2dCityNotches.MAX_DEPTH:
			keep = mini(keep, face.y - 1)
	if keep >= rect.end.y or keep - rect.position.y < 2:
		return parts(geometry, rect, kind, inside, max_depth)
	var result: Array[Rect2i] = [_rows(rect, keep, rect.end.y)]
	result.append_array(
		parts(geometry, _rows(rect, rect.position.y, keep), kind, inside, max_depth)
	)
	return result


static func _rows(rect: Rect2i, top: int, bottom: int) -> Rect2i:
	return Rect2i(rect.position.x, top, rect.size.x, bottom - top)


## 块的南沿一行有墙类（非屋面类）的立体格（Hd2dCityHouses._plan_block 按它定墙高，没有时不算房子）。
static func walled_front(geometry: Hd2dCityGeometry, rect: Rect2i, inside: Dictionary) -> bool:
	for x: int in range(rect.position.x, rect.end.x):
		var cell: Vector2i = Vector2i(x, rect.end.y - 1)
		if inside.has(cell) and geometry.category(cell) != "roof" and geometry.height(cell) > 0.0:
			return true
	return false
