# A2 海上视图侧叠层（Hd2dSeaWayfinding 每帧填数据，这里只画）：CanvasLayer 第 8 层，低于 HUD，不接输入。
# 切图（美术 #1230）：ui:hd2d.sea.target_ring.{gold,red}（N4）、sea.dest.marker（N5）、
# sea.port_plate.highlight（N7）、sea.landing.{anchor,blocked}（N11、N12）。
# N6 航线虚线、N10 侦察框按 README 规格程序画，不切图；缺图时用同色占位。
class_name Hd2dSeaWayfindingOverlay
extends Control

## 设计尺寸（1920 宽），乘界面倍率 k = UiScale.factor / 1.5。
## 目的地标记（N5，一格大小的淡金虚化圈＋中心点）：图形中心即画布中心。
const DEST_SIZE: Vector2 = Vector2(64, 56)
const LANDING_SIZE: float = 56.0
## 登陆锚标底下垫的深色圆与外圈亮金线：压在树林、沙滩上白天夜间都看得清。
const LANDING_BACK: Color = Color(0.12, 0.08, 0.04, 0.42)
const LANDING_RIM: float = 3.0
## 悬停的登陆格放大与外圈光晕（定稿帧 15 分镜“悬停格高亮”）。
const LANDING_HOT_SCALE: float = 1.2
const LANDING_GLOW: Color = Color8(255, 230, 160, 150)
## 锚标提亮后的金色（接近目的地标记白天那档淡金）；切图原色是暗金，压在树林上不显眼。
const LANDING_GOLD: Color = Color8(250, 222, 150)
## 航线虚线（N6）：与目的地圈同色的淡金、同样的线宽，画成一条平缓的弧，底下垫一条宽而淡的同色线当羽化。
const ROUTE_WIDTH: float = 2.5
const ROUTE_FEATHER: float = 5.0
const ROUTE_FEATHER_ALPHA: float = 0.25
const ROUTE_DASH: float = 10.0
const ROUTE_GAP: float = 8.0
const ROUTE_COLOR: Color = Color8(244, 208, 124)
## 弧高占弦长的比例与上限（设计像素）；弧一律朝屏幕上方拱，线越接近竖直拱得越少，过竖直时不跳边。
const ROUTE_ARC: float = 0.15
const ROUTE_ARC_MAX: float = 96.0
const ROUTE_SAMPLES: int = 40
## 叠层在画布层上，不随 3D 光照变暗：按夜晚程度减淡。圈图按白天浓度出（原样画），夜间乘 0.78；
## 航线白天 0.90、夜间 0.70（美术 #1349 给的数）。
const DEST_NIGHT_ALPHA: float = 0.78
const ROUTE_DAY_ALPHA: float = 0.9
const ROUTE_NIGHT_ALPHA: float = 0.7
## 侦察框（定稿帧 09，用户 2026-11-20 定样式）：约 3 像素金色细线、不发光；内格线很淡的蓝白。
const SCOUT_WIDTH: float = 3.0
const SCOUT_COLOR: Color = Color8(240, 196, 70)
const SCOUT_GRID: Color = Color(0.82, 0.9, 1.0, 0.14)
## 框外压暗到 65%：盖一层 35% 不透明的黑。
const SCOUT_SHADE: Color = Color(0, 0, 0, 0.35)
const RING_GOLD: Color = Color8(240, 196, 70)
const RING_RED: Color = Color8(200, 40, 36)

var art: ArtResolver
## 手动转舵尚未完成时，旗舰旁的金色空心箭头指向目标航向。
var helm_point: Vector2
var helm_direction: Vector2
## 目标船圈：船体投影框（空为不画）与是否敌对。
var ring: Rect2 = Rect2()
var ring_hostile: bool = false
## 目标船圈的不透明度：跟船一起淡（RC-438 远泊位进港淡出淡入）。
var ring_alpha: float = 1.0
## 目的地标记的屏幕点（-1 为不画）与旗舰 → 目的地的航线（两点）。
var destination: Vector2 = Vector2(-1, -1)
var moored := PackedVector2Array()
var safe_curve := PackedVector2Array()
var route: PackedVector2Array = PackedVector2Array()
## 夜晚程度 0–1（Hd2dSeaDaylight.night_amount）。
var night: float = 0.0
## 悬停中的港名牌框（空为不画）。
var highlight: Rect2 = Rect2()
## 侦察框四角（顺时针）与内格线（成对端点）。
var scout: PackedVector2Array = PackedVector2Array()
var scout_lines: PackedVector2Array = PackedVector2Array()
## 登陆点：{"point": Vector2, "ok": bool}。
var landing: Array[Dictionary] = []
var _textures: Dictionary[StringName, Texture2D] = {}


func _ready() -> void:
	name = "SeaWayfindingOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func scale_k() -> float:
	return UiScale.factor / 1.5


## 目的地标记的绘制框：按中心对齐，圆心落在目的地格中心，也就是航线虚线的端点。
static func dest_rect(point: Vector2, k: float) -> Rect2:
	var size: Vector2 = DEST_SIZE * k
	return Rect2(point - size * 0.5, size)


## 随昼夜的不透明度：白天 day，夜间 dark，晨昏按夜晚程度线性过渡。
static func fade(night_amount: float, day: float, dark: float) -> float:
	return lerpf(day, dark, clampf(night_amount, 0.0, 1.0))


## 航线弧上的采样点（二次贝塞尔）：两端落在船与目的地圆心，控制点取中点朝屏幕上方偏移。
static func route_curve(start: Vector2, end: Vector2, k: float) -> PackedVector2Array:
	var span: Vector2 = end - start
	var length: float = span.length()
	var points: PackedVector2Array = PackedVector2Array()
	if length < 1.0:
		points.append(start)
		points.append(end)
		return points
	var normal: Vector2 = Vector2(-span.y, span.x) / length
	if normal.y > 0.0:
		normal = -normal
	var height: float = minf(length * ROUTE_ARC, ROUTE_ARC_MAX * k) * absf(normal.y)
	var control: Vector2 = (start + end) * 0.5 + normal * height * 2.0
	for index: int in ROUTE_SAMPLES + 1:
		var t: float = float(index) / ROUTE_SAMPLES
		points.append(start.lerp(control, t).lerp(control.lerp(end, t), t))
	return points


## 沿折线按弧长等距切虚线段：每段是一小截折线，从起点起“实 dash、空 gap”交替。
## phase > 0 时按 (dash + gap) 取模跳过前段相位，使屏外裁剪后仍保持虚线在世界空间里稳定不跳动。
static func route_dashes(
	points: PackedVector2Array, dash: float, gap: float, phase: float = 0.0
) -> Array[PackedVector2Array]:
	var dashes: Array[PackedVector2Array] = []
	if points.size() < 2 or dash <= 0.0 or gap < 0.0:
		return dashes
	var cycle: float = dash + gap
	var offset: float = fposmod(phase, cycle) if cycle > 0.0 and phase > 0.0 else 0.0
	var drawing: bool = offset < dash
	var left: float = (dash - offset) if drawing else (cycle - offset)
	var current: PackedVector2Array = (
		PackedVector2Array([points[0]]) if drawing else PackedVector2Array()
	)
	for index: int in points.size() - 1:
		var from: Vector2 = points[index]
		var to: Vector2 = points[index + 1]
		var remain: float = from.distance_to(to)
		while remain > left:
			from = from.move_toward(to, left)
			remain -= left
			if drawing:
				current.append(from)
				if current.size() >= 2:
					dashes.append(current)
				current = PackedVector2Array()
				left = gap
			else:
				current = PackedVector2Array([from])
				left = dash
			drawing = not drawing
		left -= remain
		if drawing:
			current.append(to)
	if drawing and current.size() >= 2:
		dashes.append(current)
	return dashes


## 按视口矩形裁剪折线并记录每段起点距原折线起点的累计弧长，用于维持虚线相位稳定。
static func clip_polyline_with_offset(
	points: PackedVector2Array, bounds: Rect2
) -> Array[Dictionary]:
	var runs: Array[Dictionary] = []
	if points.size() < 2 or bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return runs
	var current: PackedVector2Array = PackedVector2Array()
	var current_offset: float = 0.0
	var arc: float = 0.0
	for index: int in points.size() - 1:
		var a: Vector2 = points[index]
		var b: Vector2 = points[index + 1]
		var seg_len: float = a.distance_to(b)
		var clipped: PackedVector2Array = _clip_segment(a, b, bounds)
		if clipped.size() < 2:
			if current.size() >= 2:
				runs.append({"points": current, "offset": current_offset})
				current = PackedVector2Array()
			arc += seg_len
			continue
		var seg_offset: float = arc + a.distance_to(clipped[0])
		if not current.is_empty() and current[current.size() - 1].is_equal_approx(clipped[0]):
			current.append(clipped[1])
		else:
			if current.size() >= 2:
				runs.append({"points": current, "offset": current_offset})
			current = clipped
			current_offset = seg_offset
		arc += seg_len
	if current.size() >= 2:
		runs.append({"points": current, "offset": current_offset})
	return runs


## 按视口矩形裁剪折线（RCW-0262）：长距离委任航行时屏外目标港投影坐标可达数十万像素，
## 先经 Liang-Barsky 裁剪只保留落在屏幕扩展框内的可见连续段，避免每帧切出上万段屏外虚线拖垮帧率。
static func clip_polyline(points: PackedVector2Array, bounds: Rect2) -> Array[PackedVector2Array]:
	var runs: Array[PackedVector2Array] = []
	if points.size() < 2 or bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return runs
	var current: PackedVector2Array = PackedVector2Array()
	for index: int in points.size() - 1:
		var clipped: PackedVector2Array = _clip_segment(points[index], points[index + 1], bounds)
		if clipped.size() < 2:
			if current.size() >= 2:
				runs.append(current)
				current = PackedVector2Array()
			continue
		if not current.is_empty() and current[current.size() - 1].is_equal_approx(clipped[0]):
			current.append(clipped[1])
		else:
			if current.size() >= 2:
				runs.append(current)
			current = clipped
	if current.size() >= 2:
		runs.append(current)
	return runs


static func _clip_segment(a: Vector2, b: Vector2, bounds: Rect2) -> PackedVector2Array:
	if not a.is_finite() or not b.is_finite():
		return PackedVector2Array()
	var d: Vector2 = b - a
	var t0: float = 0.0
	var t1: float = 1.0
	var p_vals: Array[float] = [-d.x, d.x, -d.y, d.y]
	var q_vals: Array[float] = [
		a.x - bounds.position.x,
		bounds.end.x - a.x,
		a.y - bounds.position.y,
		bounds.end.y - a.y,
	]
	for index: int in 4:
		var p: float = p_vals[index]
		var q: float = q_vals[index]
		if is_zero_approx(p):
			if q < 0.0:
				return PackedVector2Array()
		else:
			var r: float = q / p
			if p < 0.0:
				if r > t1:
					return PackedVector2Array()
				if r > t0:
					t0 = r
			else:
				if r < t0:
					return PackedVector2Array()
				if r < t1:
					t1 = r
	return PackedVector2Array([a + d * t0, a + d * t1])


func _draw_helm(k: float) -> void:
	var tip: Vector2 = helm_direction * k
	var wing: Vector2 = tip.orthogonal()
	var nose: Vector2 = helm_point + tip * 14.0
	var base: Vector2 = helm_point - tip * 9.0
	var outline: PackedVector2Array = PackedVector2Array(
		[nose, base + wing * 12.0, helm_point - tip * 3.0, base - wing * 12.0, nose]
	)
	draw_polyline(outline, Color("312519"), 6.0 * k, true)
	draw_polyline(outline, LANDING_GOLD, 3.0 * k, true)


func _draw() -> void:
	var k: float = scale_k()
	if helm_direction != Vector2.ZERO:
		_draw_helm(k)
	if scout.size() == 4:
		_draw_scout(k)
	if route.size() >= 2:
		_draw_route(k)
	if destination.x >= 0.0:
		var dest_box: Rect2 = dest_rect(destination, k)
		if size.x <= 0.0 or size.y <= 0.0 or Rect2(Vector2.ZERO, size).intersects(dest_box):
			var tint: Color = Color(1, 1, 1, fade(night, 1.0, DEST_NIGHT_ALPHA))
			_image(&"sea.dest.marker", dest_box, ROUTE_COLOR * tint, false, tint)
	for center: Vector2 in moored:
		# 停港舰队下缘的小锚，避免与港口本身的可点击大锚重合。
		var at: Vector2 = center + Vector2(0, 19) * k
		draw_circle(at, 10.0 * k, Color("163549df"), true, -1.0, true)
		var ink := Color("ffe2a6")
		draw_arc(at + Vector2.UP * 4.0 * k, 2.0 * k, 0, TAU, 12, ink, 1.6 * k, true)
		draw_line(at - Vector2.DOWN * 2.0 * k, at + Vector2.DOWN * 6.0 * k, ink, 1.8 * k, true)
		draw_arc(at, 6.0 * k, 0.25, PI - 0.25, 12, ink, 1.8 * k, true)
	if ring.size.x > 0.0:
		var box: Rect2 = ring.grow(6.0 * k)
		var key: StringName = &"sea.target_ring.red" if ring_hostile else &"sea.target_ring.gold"
		var fallback: Color = RING_RED if ring_hostile else RING_GOLD
		_image(key, box, Color(fallback, ring_alpha), true, Color(1, 1, 1, ring_alpha))
	if highlight.size.x > 0.0:
		# 粗金框（定稿帧 06）：切图的框线较细，由内向外叠三层加粗。
		for step: float in [4.0, 7.0, 10.0]:
			_image(&"sea.port_plate.highlight", highlight.grow(step * k), SCOUT_COLOR, true)
	for mark: Dictionary in landing:
		var point: Vector2 = mark["point"]
		var ok: bool = mark["ok"]
		var hot: bool = mark.get("hot", false)
		var size: float = LANDING_SIZE * k * (LANDING_HOT_SCALE if hot else 1.0)
		var box: Rect2 = Rect2(point - Vector2(size, size) * 0.5, Vector2(size, size))
		if hot and ok:
			# 悬停：外圈一道淡金光晕。
			draw_arc(
				point,
				size * 0.5 + LANDING_RIM * 2.0 * k,
				0.0,
				TAU,
				48,
				LANDING_GLOW,
				LANDING_RIM * 2.0 * k,
				true
			)
		if ok:
			draw_circle(point, size * 0.5, LANDING_BACK)
			draw_arc(point, size * 0.5, 0.0, TAU, 48, LANDING_GOLD, LANDING_RIM * k, true)
			var bright: Texture2D = _bright(&"sea.landing.anchor")
			if bright != null:
				draw_texture_rect(bright, box, false)
				continue
		_image(
			&"sea.landing.anchor" if ok else &"sea.landing.blocked",
			box,
			SCOUT_COLOR if ok else RING_RED
		)


func _draw_route(k: float) -> void:
	var color: Color = ROUTE_COLOR
	color.a = fade(night, ROUTE_DAY_ALPHA, ROUTE_NIGHT_ALPHA)
	var soft: Color = color
	soft.a *= ROUTE_FEATHER_ALPHA
	# 从静止的目的地 route[-1] 往移动中的船 route[0] 取弧与相位，航行缩短弧长时各虚线段锚定在海面上不再爬行闪烁。
	var curve: PackedVector2Array = route.duplicate()
	curve.reverse()
	if not safe_curve.is_empty():
		curve = safe_curve
	var runs: Array[Dictionary]
	if size.x > 0.0 and size.y > 0.0:
		runs = clip_polyline_with_offset(
			curve, Rect2(Vector2.ZERO, size).grow(ROUTE_FEATHER * k + 16.0)
		)
	else:
		runs = [{"points": curve, "offset": 0.0}]
	for run: Dictionary in runs:
		var pts: PackedVector2Array = run["points"]
		var offset: float = run["offset"]
		for dash: PackedVector2Array in route_dashes(pts, ROUTE_DASH * k, ROUTE_GAP * k, offset):
			draw_polyline(dash, soft, ROUTE_FEATHER * k, true)
			draw_polyline(dash, color, ROUTE_WIDTH * k, true)


## 框外压暗的四块梯形（外框与侦察框之间）。RC-343：侦察框伸出屏幕时，以屏幕矩形为外框的梯形会自交，
## 每帧报“Invalid polygon data, triangulation failed.”。外框改取屏幕与侦察框的并集再外扩，
## 侦察框统一成顺时针、从左上角起；框退化（面积近零）时不压暗。
static func scout_shades(screen: Rect2, quad: PackedVector2Array) -> Array[PackedVector2Array]:
	var shades: Array[PackedVector2Array] = []
	if quad.size() != 4:
		return shades
	var area: float = 0.0
	for i: int in 4:
		area += quad[i].cross(quad[(i + 1) % 4])
	if absf(area) < 2.0:
		return shades
	var inner: PackedVector2Array = quad.duplicate()
	if area < 0.0:
		inner.reverse()
	var first: int = 0
	for i: int in 4:
		if inner[i].x + inner[i].y < inner[first].x + inner[first].y:
			first = i
	inner = inner.slice(first) + inner.slice(0, first)
	var bounds: Rect2 = screen
	for point: Vector2 in inner:
		bounds = bounds.expand(point)
	bounds = bounds.grow(4.0)
	var outer: PackedVector2Array = PackedVector2Array(
		[
			bounds.position,
			Vector2(bounds.end.x, bounds.position.y),
			bounds.end,
			Vector2(bounds.position.x, bounds.end.y)
		]
	)
	for i: int in 4:
		var j: int = (i + 1) % 4
		var shade: PackedVector2Array = PackedVector2Array([outer[i], outer[j], inner[j], inner[i]])
		# 极端斜置时仍可能自交：剖不开的那块跳过，宁可少压暗一块也不刷错误。
		if not Geometry2D.triangulate_polygon(shade).is_empty():
			shades.append(shade)
	return shades


## 侦察框：框外四块压暗（屏幕矩形与框之间的四个梯形）、内格线、金色细外框。
func _draw_scout(k: float) -> void:
	for shade: PackedVector2Array in scout_shades(Rect2(Vector2.ZERO, size), scout):
		draw_colored_polygon(shade, SCOUT_SHADE)
	for i: int in range(0, scout_lines.size() - 1, 2):
		draw_line(scout_lines[i], scout_lines[i + 1], SCOUT_GRID, 1.0)
	var loop: PackedVector2Array = scout.duplicate()
	loop.append(scout[0])
	draw_polyline(loop, SCOUT_COLOR, SCOUT_WIDTH * k, true)


## 画切图 ui:hd2d.<key>；缺图时 outline 为真画同色框，否则画同色实心圆点。
func _image(
	key: StringName, box: Rect2, fallback: Color, outline: bool = false, tint: Color = Color.WHITE
) -> void:
	var texture: Texture2D = _texture(key)
	if texture != null:
		draw_texture_rect(texture, box, false, tint)
	elif outline:
		draw_rect(box, fallback, false, 3.0)
	else:
		draw_circle(box.get_center(), minf(box.size.x, box.size.y) * 0.3, fallback)


## 切图提亮成淡金的一份（按原图明暗保留层次，透明度不变）；只算一次。
func _bright(key: StringName) -> Texture2D:
	var cached: StringName = StringName(String(key) + ".bright")
	if _textures.has(cached):
		return _textures[cached]
	var result: Texture2D = null
	var source: Texture2D = _texture(key)
	var image: Image = source.get_image() if source != null else null
	if image != null and not image.is_empty():
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		for y: int in image.get_height():
			for x: int in image.get_width():
				var pixel: Color = image.get_pixel(x, y)
				var tone: float = lerpf(0.72, 1.0, clampf(pixel.v * 1.25, 0.0, 1.0))
				var lit: Color = LANDING_GOLD * tone
				lit.a = pixel.a
				image.set_pixel(x, y, lit)
		result = ImageTexture.create_from_image(image)
	_textures[cached] = result
	return result


func _texture(key: StringName) -> Texture2D:
	if not _textures.has(key):
		var found: Texture2D = null
		var id: StringName = StringName("ui:hd2d." + String(key))
		if art != null and FacilityView.indexed(art, id):
			found = art.resolve(id, &"shared") as Texture2D
		_textures[key] = found
	return _textures[key]
