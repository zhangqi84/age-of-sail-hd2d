# RC-227（用户 2026-11-05 定）：视窗外敌舰的方位箭头。逻辑视窗外的敌舰不画，所以顶栏写着敌方有船、画面上却看不到时，
# 玩家不知道该往哪走。这里在屏幕边缘标出方向，方向相近的船并成一个箭头，圆盘里写船数。
# 只画不接输入：鼠标点格、手柄选格都不经过本层。样式取海战面板的深底金线与菜单三角。
class_name BattleBearingArrows
extends Control


## 一个箭头：屏幕位置、朝向（弧度，0 朝右、顺时针为正）、并入的船数。
class Mark:
	var at: Vector2
	var angle: float
	var count: int


## 设计稿（1920×1080）下的圆盘半径、尖角长度与半宽、离屏幕边的间隙、数字字号。
const RADIUS: float = 24.0
const TIP: float = 30.0
const TIP_HALF: float = 20.0
const EDGE_GAP: float = 12.0
const FONT_SIZE: float = 26.0
const RING_WIDTH: float = 2.0
## 方向差小于此值的船并成一个箭头。
const MERGE_RADIANS: float = deg_to_rad(24.0)
## 被面板挡住时沿方向往回退的步长（像素）。
const BACK_STEP: float = 8.0

var marks: Array[Mark] = []
var _scale: float = 1.0


func _init() -> void:
	name = "BearingArrows"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## anchor 为视窗中心的屏幕位置，targets 为视窗外敌舰的屏幕位置；箭头落在 area 边缘，避开 keepouts。
## k 为 1920 像素到当前像素的换算。全部是屏幕坐标。
func show_targets(
	anchor: Vector2, targets: Array[Vector2], area: Rect2, keepouts: Array[Rect2], k: float
) -> void:
	_scale = k
	marks = groups(anchor, targets)
	var reach: float = (RADIUS + TIP) * k
	var inner: Rect2 = area.grow(-(reach + EDGE_GAP * k))
	for mark: Mark in marks:
		mark.at = place(anchor, mark.angle, inner, keepouts, reach) - global_position
	queue_redraw()


func clear() -> void:
	marks = []
	queue_redraw()


## 按方向聚类：从最大的空档起绕一圈，与组内第一艘方向差小于 MERGE_RADIANS 的并入，朝向取组内平均。
static func groups(anchor: Vector2, targets: Array[Vector2]) -> Array[Mark]:
	var result: Array[Mark] = []
	var angles: Array[float] = []
	for target: Vector2 in targets:
		if target != anchor:
			angles.append((target - anchor).angle())
	if angles.is_empty():
		return result
	angles.sort()
	var start: int = 0
	var widest: float = -1.0
	for index: int in angles.size():
		var previous: float = angles[index - 1] - (TAU if index == 0 else 0.0)
		if angles[index] - previous > widest:
			widest = angles[index] - previous
			start = index
	var first: float = 0.0
	var sum: Vector2 = Vector2.ZERO
	var count: int = 0
	for offset: int in angles.size():
		var angle: float = angles[(start + offset) % angles.size()]
		if count > 0 and absf(angle_difference(first, angle)) >= MERGE_RADIANS:
			result.append(_mark(sum, count))
			count = 0
			sum = Vector2.ZERO
		if count == 0:
			first = angle
		sum += Vector2.from_angle(angle)
		count += 1
	result.append(_mark(sum, count))
	return result


## 从 anchor 沿 angle 走到 inner 的边，再往回退到箭头的外接方块不碰 keepouts；退到 anchor 仍碰就停在 anchor。
static func place(
	anchor: Vector2, angle: float, inner: Rect2, keepouts: Array[Rect2], reach: float
) -> Vector2:
	var direction: Vector2 = Vector2.from_angle(angle)
	var distance: float = maxf(_to_edge(anchor, direction, inner), 0.0)
	while distance > 0.0:
		var at: Vector2 = anchor + direction * distance
		if _clear(Rect2(at - Vector2.ONE * reach, Vector2.ONE * reach * 2.0), keepouts):
			return at
		distance -= BACK_STEP
	return anchor


func _draw() -> void:
	var font: Font = UiSkinHd.font(true)
	var font_size: int = ceili(FONT_SIZE * _scale)
	var radius: float = RADIUS * _scale
	for mark: Mark in marks:
		var forward: Vector2 = Vector2.from_angle(mark.angle)
		var side: Vector2 = forward.orthogonal() * TIP_HALF * _scale
		var base: Vector2 = mark.at + forward * radius * 0.6
		var tip: PackedVector2Array = [
			base + side, mark.at + forward * (radius + TIP * _scale), base - side
		]
		draw_colored_polygon(tip, UiSkinHd.PRIMARY_FILL)
		tip.append(tip[0])
		draw_polyline(tip, UiSkinHd.TRIANGLE_EDGE, RING_WIDTH * _scale, true)
		draw_circle(mark.at, radius, UiSkinHd.SECONDARY_FILL)
		draw_arc(mark.at, radius, 0.0, TAU, 48, UiSkinHd.GOLD_LINE, RING_WIDTH * _scale, true)
		var text: String = str(mark.count)
		var extent: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var baseline: float = (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
		draw_string(
			font,
			mark.at + Vector2(-extent.x * 0.5, baseline),
			text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size,
			UiSkinHd.CREAM
		)


static func _mark(sum: Vector2, count: int) -> Mark:
	var mark: Mark = Mark.new()
	mark.angle = sum.angle()
	mark.count = count
	return mark


## 从 origin 沿单位向量 direction 到矩形边的距离；origin 在矩形外时可能为负。
static func _to_edge(origin: Vector2, direction: Vector2, rect: Rect2) -> float:
	var distance: float = INF
	if direction.x > 0.0:
		distance = minf(distance, (rect.end.x - origin.x) / direction.x)
	elif direction.x < 0.0:
		distance = minf(distance, (rect.position.x - origin.x) / direction.x)
	if direction.y > 0.0:
		distance = minf(distance, (rect.end.y - origin.y) / direction.y)
	elif direction.y < 0.0:
		distance = minf(distance, (rect.position.y - origin.y) / direction.y)
	return distance


static func _clear(box: Rect2, keepouts: Array[Rect2]) -> bool:
	for rect: Rect2 in keepouts:
		if box.intersects(rect):
			return false
	return true
