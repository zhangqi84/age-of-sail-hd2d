# hd2d.md §6：俯视倾斜镜头，小视野角近似正交；也支持真正的正交投影。
# 焦点按像素网格对齐（§5 精灵 64 像素/米），避免镜头平移时像素精灵闪烁。
# 取景限位（hd2d.md §6，2026-10-25 主导定）：给了 bounds 时，镜头实际对准的点限制在“画面四角射向地面的
# 交点都落在 bounds 内”的范围里，主角靠近地图边时不再居中，画面不露出地图外；focus 仍记主角位置。
# 主角可见优先：画面是梯形（上沿比主角所在行宽），只按四角限位时主角贴着地图边会被推出画面，所以再要求
# focus 留在画面安全框里：画面扣掉界面占用的 insets（顶栏、右侧命令列，像素）后，四边各留可用区的
# SAFE_FRACTION（主角在地图中部时仍居中，不够时缩小，至少 SAFE_FRACTION_MIN），
# 头部另留 HEAD_GROUND_M；两者冲突时以主角可见为准，画面边角露出的地图外由城市地面与港内水面外延兜底
# （Hd2dCityGround、Hd2dCityHarbor）。
class_name Hd2dCameraRig
extends Node3D

const PERSPECTIVE: StringName = &"perspective"
const ORTHOGONAL: StringName = &"orthogonal"
## 安全框四边各留“画面扣掉界面后的可用区”宽、高的比例（主导 10-25 定）；为让主角在地图中部居中可缩小，
## 最少留 SAFE_FRACTION_MIN。
const SAFE_FRACTION: float = 0.15
const SAFE_FRACTION_MIN: float = 0.05
## 头部的余量（地面米数）：拉伸后约 2.8 米高的人物，在安全框上沿附近（视线俯角约 35°）相当于地面上约 4 米。
const HEAD_GROUND_M: float = 4.5
## 画面四角（左下、右下、左上、右上；归一化，x 向右、y 向上）。
const CORNERS: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
var camera: Camera3D
var projection: StringName = PERSPECTIVE
## 俯角：镜头视线与地平面的夹角。
var pitch_degrees: float = 52.0
## 绕竖轴的偏转；0 时画面上方为 -Z（逻辑格 y 减小的方向）。
var yaw_degrees: float = 0.0
var fov_degrees: float = 30.0
## 焦点到镜头的距离（米）。透视时决定取景范围，正交时只影响裁剪。
var distance: float = 36.0
## 正交投影时画面竖直方向覆盖的米数。
var ortho_size: float = 18.0
## 视野角按画面宽度算（Camera3D.KEEP_WIDTH），各种宽高比下横向取景相同；默认按高度。
var keep_width: bool = false
## 透视时画面横向（keep_width）或纵向覆盖的米数；大于 0 时由它和视野角反推 distance（海上航行镜头用）。
var view_meters: float = 0.0
var pixels_per_meter: float = 64.0
## 焦点是否按 1/pixels_per_meter 米取整（场景描述 camera.snap_focus，缺省取整）。透视镜头取整后画面
## 按 2、1、1 像素的节奏跳着平移，走路一顿一顿；城市实测关掉后每帧位移均匀、闪动像素更少（P0 用户试玩）。
var snap_focus: bool = true
var focus: Vector3 = Vector3.ZERO
## 取景限位的地面范围（xz 平面，米，position.y 对应 z）；尺寸为零时不限位。城市视图设为整张地图。
var bounds: Rect2 = Rect2()
## 界面在画面四边占去的像素（左、上、右、下，即 Vector4 的 x、y、z、w）；安全框在此之内再留 SAFE_FRACTION。
var insets: Vector4 = Vector4.ZERO
## 镜头摇晃偏移（米，加在对齐像素网格之后）；海上暴风特效用，默认为零。
var shake_offset: Vector3 = Vector3.ZERO:
	set(value):
		shake_offset = value
		_apply()


func _init() -> void:
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.near = 0.5
	camera.far = 400.0
	add_child(camera)
	_apply()


func configure(desc: Dictionary) -> void:
	var value: StringName = StringName(Hd2dSceneDesc.text(desc, "projection", String(projection)))
	projection = value if value in [PERSPECTIVE, ORTHOGONAL] else PERSPECTIVE
	pitch_degrees = clampf(Hd2dSceneDesc.number(desc, "pitch_degrees", pitch_degrees), 10.0, 90.0)
	yaw_degrees = Hd2dSceneDesc.number(desc, "yaw_degrees", yaw_degrees)
	fov_degrees = clampf(Hd2dSceneDesc.number(desc, "fov_degrees", fov_degrees), 5.0, 90.0)
	distance = maxf(1.0, Hd2dSceneDesc.number(desc, "distance", distance))
	ortho_size = maxf(1.0, Hd2dSceneDesc.number(desc, "ortho_size", ortho_size))
	pixels_per_meter = maxf(1.0, Hd2dSceneDesc.number(desc, "pixels_per_meter", pixels_per_meter))
	snap_focus = Hd2dSceneDesc.flag(desc, "snap_focus", snap_focus)
	keep_width = Hd2dSceneDesc.flag(desc, "keep_width", keep_width)
	view_meters = maxf(0.0, Hd2dSceneDesc.number(desc, "view_meters", view_meters))
	if view_meters > 0.0 and projection == PERSPECTIVE:
		distance = view_meters / 2.0 / tan(deg_to_rad(fov_degrees) / 2.0)
		camera.near = maxf(0.5, distance * 0.5)
		camera.far = maxf(400.0, distance * 3.0)
	_apply()


func focus_on(point: Vector3) -> void:
	focus = point
	_apply()


func make_current() -> void:
	camera.make_current()


## 视线方向（从镜头指向焦点）的单位向量。
func view_direction() -> Vector3:
	var pitch: float = deg_to_rad(pitch_degrees)
	var yaw: float = deg_to_rad(yaw_degrees)
	return Vector3(-sin(yaw) * cos(pitch), -sin(pitch), -cos(yaw) * cos(pitch)).normalized()


func _apply() -> void:
	if camera == null:
		return
	camera.projection = (
		Camera3D.PROJECTION_ORTHOGONAL
		if projection == ORTHOGONAL
		else Camera3D.PROJECTION_PERSPECTIVE
	)
	camera.fov = fov_degrees
	camera.keep_aspect = Camera3D.KEEP_WIDTH if keep_width else Camera3D.KEEP_HEIGHT
	camera.size = ortho_size
	var target: Vector3 = clamp_focus(focus)
	if snap_focus:
		target = snap(target, pixels_per_meter)
	target += shake_offset
	var eye: Vector3 = target - view_direction() * distance
	var up: Vector3 = Vector3.UP if pitch_degrees < 89.9 else Vector3.FORWARD
	camera.transform = Transform3D(Basis.looking_at(target - eye, up), eye)


## 把世界坐标对齐到像素网格；精灵与镜头焦点共用，保证像素不漂。
static func snap(point: Vector3, per_meter: float) -> Vector3:
	if per_meter <= 0.0:
		return point
	return (point * per_meter).round() / per_meter


## 按 bounds 限位后的取景中心：先让画面四角都落在 bounds 内（比画面窄的方向取中线），再保证 point 留在
## 画面安全框里，两者冲突时以后者为准。先定纵向，再按 point 所在那一行的画面宽度定横向（画面是梯形，
## 下沿比中间窄）。不限位或画面角射不到地面时原样返回。
func clamp_focus(point: Vector3) -> Vector3:
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return point
	var corners: PackedVector2Array = ground_hits(CORNERS)
	var safe: Rect2 = safe_area()
	# 安全框的四角（左下、右下、左上、右上）与中竖线的下端、上端，归一化坐标。
	var safe_corners: Array[Vector2] = [
		Vector2(safe.position.x, safe.position.y),
		Vector2(safe.end.x, safe.position.y),
		Vector2(safe.position.x, safe.end.y),
		Vector2(safe.end.x, safe.end.y)
	]
	var middle: float = (safe.position.x + safe.end.x) * 0.5
	var safe_column: Array[Vector2] = [
		Vector2(middle, safe.position.y), Vector2(middle, safe.end.y)
	]
	var inner: PackedVector2Array = ground_hits(safe_corners)
	var column: PackedVector2Array = ground_hits(safe_column)
	if corners.is_empty() or inner.is_empty() or column.is_empty():
		return point
	var reach: Rect2 = _span(corners)
	# 纵向：point − 取景中心 要落在 [安全框上沿 + 头部余量, 安全框下沿] 之间。
	var z: float = _clamp_axis(
		point.z, bounds.position.y - reach.position.y, bounds.end.y - reach.end.y
	)
	z = _clamp_axis(z, point.z - column[0].y, point.z - (column[1].y + HEAD_GROUND_M))
	# 横向：point 所在那一行安全框的左右边，由左下—左上、右下—右上两条边按纵向偏移插值。
	var row: float = point.z - z
	var left: float = _edge_at(inner[0], inner[2], row)
	var right: float = _edge_at(inner[1], inner[3], row)
	var x: float = _clamp_axis(
		point.x, bounds.position.x - reach.position.x, bounds.end.x - reach.end.x
	)
	x = _clamp_axis(x, point.x - right, point.x - left)
	return Vector3(x, point.y, z)


## 安全框（归一化坐标，x 向右、y 向上，position 为左下）：画面扣掉 insets 后的可用区，四边各留可用区的
## SAFE_FRACTION；某一边留了这么多就让主角在地图中部时没法居中的，那一边缩到刚好能居中，但至少留
## SAFE_FRACTION_MIN。上沿“能居中”按主角头部（脚下往北 HEAD_GROUND_M 的地面点）算。
func safe_area() -> Rect2:
	var size: Vector2 = _view_size()
	var usable: Vector2 = size - Vector2(insets.x + insets.z, insets.y + insets.w)
	var head: float = screen_y_of(Vector3(0.0, 0.0, -HEAD_GROUND_M))
	# 每边离画面边的像素：[界面占用 + 最少余量, 界面占用 + 标准余量, 能居中的上限]。
	var left: float = _margin(insets.x, usable.x, size.x * 0.5)
	var right: float = _margin(insets.z, usable.x, size.x * 0.5)
	var bottom: float = _margin(insets.w, usable.y, size.y * 0.5)
	var top: float = _margin(insets.y, usable.y, (1.0 - head) * 0.5 * size.y)
	var low: Vector2 = Vector2(-1.0 + 2.0 * left / size.x, -1.0 + 2.0 * bottom / size.y)
	var high: Vector2 = Vector2(1.0 - 2.0 * right / size.x, 1.0 - 2.0 * top / size.y)
	return Rect2(low, high - low)


## 一边的安全余量（像素）：界面占用加可用区的 SAFE_FRACTION，超过 limit（再多就盖不住画面中心）时缩到
## limit，但不少于界面占用加 SAFE_FRACTION_MIN。
static func _margin(inset: float, usable: float, limit: float) -> float:
	var least: float = inset + maxf(usable, 0.0) * SAFE_FRACTION_MIN
	return maxf(least, minf(inset + maxf(usable, 0.0) * SAFE_FRACTION, limit))


## 相对取景中心的一点在画面上的纵坐标（归一化，上沿为 1、下沿为 −1）。
func screen_y_of(offset: Vector3) -> float:
	var forward: Vector3 = view_direction()
	var orientation: Basis = _orientation()
	var half: Vector2 = _half_extent()
	var local: Vector3 = orientation.inverse() * (offset + forward * distance)
	if projection == ORTHOGONAL:
		return local.y / half.y
	return local.y / maxf(-local.z, 0.0001) / half.y


## 界面占用矩形（视口坐标）换成四边占去的像素：横跨过半画面宽或跨过竖中线的算顶栏或底栏，其余按中心在哪半边
## 算左列或右列。
static func insets_from(rects: Array[Rect2], size: Vector2) -> Vector4:
	var result: Vector4 = Vector4.ZERO
	for rect: Rect2 in rects:
		if not rect.has_area():
			continue
		var centre: Vector2 = rect.get_center()
		# 跨过画面竖中线的条（底边居中的操作提示条等）不是侧列：按上下算顶栏或底栏。
		var straddles: bool = rect.position.x < size.x * 0.5 and rect.end.x > size.x * 0.5
		if rect.size.x > size.x * 0.5 or straddles:
			if centre.y < size.y * 0.5:
				result.y = maxf(result.y, rect.end.y)
			else:
				result.w = maxf(result.w, size.y - rect.position.y)
		elif centre.x > size.x * 0.5:
			result.z = maxf(result.z, size.x - rect.position.x)
		else:
			result.x = maxf(result.x, rect.end.x)
	return result


## 画面上若干点（归一化坐标，x 向右、y 向上）射向焦点所在水平面的交点相对焦点的位置（xz，米），顺序同输入。
## 宽高比取镜头所在视口（不在场景树里时按 16:9）；有点射不到地面（视线接近水平）时返回空数组。
func ground_hits(points: Array[Vector2]) -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	var forward: Vector3 = view_direction()
	var orientation: Basis = _orientation()
	var eye: Vector3 = -forward * distance
	var half: Vector2 = _half_extent()
	for screen: Vector2 in points:
		var offset: Vector3 = Vector3(screen.x * half.x, screen.y * half.y, 0.0)
		var start: Vector3 = eye
		var direction: Vector3 = orientation * (offset + Vector3(0.0, 0.0, -1.0))
		if projection == ORTHOGONAL:
			start = eye + orientation * offset
			direction = forward
		if direction.y > -0.0001:
			return PackedVector2Array()
		var hit: Vector3 = start + direction * (-start.y / direction.y)
		result.append(Vector2(hit.x, hit.z))
	return result


## 镜头所在视口的像素尺寸；不在场景树里时按 1920×1080。
func _view_size() -> Vector2:
	if camera.is_inside_tree():
		var size: Vector2 = camera.get_viewport().get_visible_rect().size
		if size.x > 0.0 and size.y > 0.0:
			return size
	return Vector2(1920.0, 1080.0)


func _orientation() -> Basis:
	var up: Vector3 = Vector3.UP if pitch_degrees < 89.9 else Vector3.FORWARD
	return Basis.looking_at(view_direction(), up)


## 画面半宽、半高：透视时为视野角的正切，正交时为米数。
func _half_extent() -> Vector2:
	var size: Vector2 = _view_size()
	var aspect: float = size.x / size.y
	var half: Vector2
	if projection == ORTHOGONAL:
		half = Vector2(ortho_size * 0.5, ortho_size * 0.5)
	else:
		half = Vector2.ONE * tan(deg_to_rad(fov_degrees) * 0.5)
	if keep_width:
		half.y = half.x / aspect
	else:
		half.x = half.y * aspect
	return half


static func _span(points: PackedVector2Array) -> Rect2:
	var low: Vector2 = points[0]
	var high: Vector2 = points[0]
	for point: Vector2 in points:
		low = low.min(point)
		high = high.max(point)
	return Rect2(low, high - low)


## 画面一条侧边（下端 bottom、上端 top，地面坐标 x、z）在纵向偏移 row 处的横坐标。
static func _edge_at(bottom: Vector2, top: Vector2, row: float) -> float:
	if is_equal_approx(top.y, bottom.y):
		return bottom.x
	return lerpf(bottom.x, top.x, (row - bottom.y) / (top.y - bottom.y))


static func _clamp_axis(value: float, low: float, high: float) -> float:
	return (low + high) * 0.5 if low > high else clampf(value, low, high)
