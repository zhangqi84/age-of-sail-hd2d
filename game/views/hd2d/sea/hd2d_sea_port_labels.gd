# NAV-17、world-map.md §4.6、DEC-HD2D-DETAILS 第 6 条：海上港名牌。
# 港口进入规则视窗（sea_origin 起 24×24，东西向首尾相接）或被点选时，在港口徽标上方显示港名牌，离开时淡出；
# 浓雾时只显示被点选的港口（实现约定）；暴风雨照平时规则（2026-11-21 对定稿 22 更正）；同屏最多 limit 个，按离旗舰远近取。
# 未知港（PortLocation.known 为假）显示“？”；补给港改过名的显示 custom_name。
# DEC-SEA-PORT-LABEL-NEAR（用户 12-06）：名牌只在旗舰接近时显示——离港口格不超过 show_cells 格才淡入，
# 超过 hide_cells 格才淡出（回差，不在边界上闪）；当前航行目标港也不例外。选点光标指着的港仍显示（正在选目的地）。
# 名牌是屏幕空间的 2D 控件（字清楚、用界面主题），每帧把锚点（港口格中心上方 lift 格）投到屏幕上。只画，不改规则状态。
class_name Hd2dSeaPortLabels
extends Control

const UNKNOWN_TEXT: String = "？"
var limit: int = 4
var lift: float = 1.4
var fade_seconds: float = 0.25
var font_size: int = 18
## 目标格离港口格不超过这么多格时，算作点选了这个港（任意点航行选到港口格时原版会偏移目标）。
var pick_reach: int = 2
## 旗舰离港口格（直线距离，格）不超过 show_cells 时名牌淡入，已显示的超过 hide_cells 才淡出；为负时不按距离限制。
var show_cells: float = 8.0
var hide_cells: float = 9.5
## 被点选的港是选点光标指着的（正在选目的地）：不受接近距离限制；是航行目的地时照样要接近才显示。
var cursor_pick: bool = false
## 鼠标悬停中的远处港口编号（拉远缩放时悬停徽标临时浮现该港名牌）；-1 为无。
var hovered_port_id: int = -1
## 名牌文字：TextRef → 字符串（界面层 GameUi.label）；未给时显示文本 ID。
var labeler: Callable
var resolver: ArtResolver
## 港口编号 → 名牌（PanelContainer，子节点 Label）。
var plates: Dictionary = {}
## 港口编号 → 锚点（世界坐标，已按旗舰就近换算东西向环绕）。
var _anchors: Dictionary = {}
var _shown: Dictionary = {}
## 港口编号 → 名牌所指的世界格（已按旗舰就近折回经度）。
var _cells: Dictionary = {}
var _order: Array[int] = []
var _hover_key: Array = []


## 名牌不接点击：点港口徽标仍落到海面拾取。
func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func configure(section: Dictionary, art: ArtResolver) -> void:
	LoadingPulse.beat()
	limit = maxi(0, int(Hd2dSceneDesc.number(section, "limit", limit)))
	lift = Hd2dSceneDesc.number(section, "lift_cells", lift)
	fade_seconds = maxf(0.0, Hd2dSceneDesc.number(section, "fade_seconds", fade_seconds))
	font_size = int(Hd2dSceneDesc.number(section, "font_size", font_size))
	pick_reach = int(Hd2dSceneDesc.number(section, "pick_reach", pick_reach))
	show_cells = Hd2dSceneDesc.number(section, "show_cells", show_cells)
	hide_cells = maxf(show_cells, Hd2dSceneDesc.number(section, "hide_cells", hide_cells))
	resolver = art


## 选出要显示名牌的港口编号（按离旗舰由近到远）。ports 每项 {id, cell: Vector2i}；
## origin 为规则视窗左上格，width 为世界地图宽（东西向环绕，0 表示不环绕）；picked 为被点选的港口编号（没有为 -1）。
## near_in ≥ 0 时视窗内的港还要离旗舰不超过 near_in 格；shown 里已显示的港放宽到 near_out 格（回差）。
static func choose(
	ports: Array[Dictionary],
	origin: Vector2i,
	window: int,
	flagship: Vector2i,
	width: int,
	picked: int,
	picked_only: bool,
	count: int,
	near_in: float = -1.0,
	near_out: float = -1.0,
	shown: Dictionary = {},
	pick_exempt: bool = true,
	hovered: int = -1
) -> Array[int]:
	var ranked: Array = []
	for entry: Dictionary in ports:
		var id: int = entry["id"]
		var cell: Vector2i = entry["cell"]
		var dx: int = _nearest(cell.x - flagship.x, width)
		var dy: int = cell.y - flagship.y
		var reach: float = maxf(near_in, near_out) if shown.get(id, false) else near_in
		var near: bool = near_in < 0.0 or dx * dx + dy * dy <= reach * reach
		var inside: bool = (
			not picked_only
			and _wrap_delta(cell.x - origin.x, width) >= 0
			and _wrap_delta(cell.x - origin.x, width) < window
			and cell.y >= origin.y
			and cell.y < origin.y + window
			and near
		)
		var by_hover: bool = not picked_only and hovered >= 0 and id == hovered
		if not inside and not by_hover and not (id == picked and (pick_exempt or near)):
			continue
		# 被点选或悬停的港排在最前，不会被数量上限挤掉。
		ranked.append([0 if id == picked or by_hover else 1, dx * dx + dy * dy, id])
	ranked.sort()
	var result: Array[int] = []
	for row: Array in ranked:
		if result.size() >= count:
			break
		var id: int = row[2]
		result.append(id)
	return result


## 东西向环绕下把 delta 换到 [0, width)；width 为 0 时不变。
static func _wrap_delta(delta: int, width: int) -> int:
	return posmod(delta, width) if width > 0 else delta


## 东西向环绕下离得最近的差值（-width/2..width/2）；width 为 0 时不变。
static func _nearest(delta: int, width: int) -> int:
	if width <= 0:
		return delta
	var wrapped: int = posmod(delta, width)
	return wrapped - width if wrapped * 2 > width else wrapped


## 按港口表与港口状态更新名牌：window 为规则视窗（东西向环绕），flagship 为旗舰格；
## has_focus 时取 focus 周围 pick_reach 格内最近的港作为被点选的港；锚点按旗舰就近换算环绕，挂在港口格中心上方。
func update(
	data: GameData,
	locations: Array[PortLocation],
	window: Rect2i,
	flagship: Vector2i,
	focus: Vector2i,
	has_focus: bool,
	picked_only: bool,
	cell_size: float
) -> void:
	var map: WorldMapDef = data.world_map()
	var width: int = map.width if map != null else 0
	var by_id: Dictionary = {}
	for location: PortLocation in locations:
		by_id[location.id] = location
	var entries: Array[Dictionary] = []
	for row: Dictionary in data.table(&"ports"):
		var port: PortDef = PortDef.new(row)
		if port.world_x >= 0 and port.world_y >= 0:
			entries.append({"id": port.id, "cell": Vector2i(port.world_x, port.world_y)})
	var picked: int = nearest_port(entries, focus, width) if has_focus else -1
	var chosen: Array[int] = choose(
		entries,
		window.position,
		window.size.x,
		flagship,
		width,
		picked,
		picked_only,
		limit,
		show_cells,
		hide_cells,
		_shown,
		cursor_pick,
		hovered_port_id
	)
	var texts: Dictionary = {}
	var anchors: Dictionary = {}
	_cells.clear()
	for entry: Dictionary in entries:
		var id: int = entry["id"]
		if not id in chosen:
			continue
		var cell: Vector2i = entry["cell"]
		cell.x = flagship.x + _nearest(cell.x - flagship.x, width)
		var location: PortLocation = by_id.get(id, null)
		texts[id] = text_of(location)
		_cells[id] = cell
		anchors[id] = Vector3(cell.x + 0.5, lift, cell.y + 0.5) * cell_size
	show_ports(chosen, texts, anchors)


## focus 周围 pick_reach 格内最近的港口编号；没有时为 -1。
func nearest_port(entries: Array[Dictionary], focus: Vector2i, width: int) -> int:
	var best: int = -1
	var best_distance: int = pick_reach * pick_reach * 2 + 1
	for entry: Dictionary in entries:
		var cell: Vector2i = entry["cell"]
		var dx: int = _nearest(cell.x - focus.x, width)
		var dy: int = cell.y - focus.y
		if maxi(absi(dx), absi(dy)) > pick_reach:
			continue
		if dx * dx + dy * dy < best_distance:
			best = entry["id"]
			best_distance = dx * dx + dy * dy
	return best


## 名牌文字：未知港为“？”，补给港改过名的用 custom_name，其余用港名文本。
func text_of(location: PortLocation) -> String:
	if location == null or not location.known:
		return UNKNOWN_TEXT
	if not location.custom_name.is_empty():
		return location.custom_name
	var ref: TextRef = TextRef.of(StringName(location.name_text_id))
	return labeler.call(ref) if labeler.is_valid() else location.name_text_id


## 按选中的港口更新名牌：新出现的淡入，离开的淡出后隐藏；anchors 为港口编号 → 世界坐标锚点。
func show_ports(chosen: Array[int], texts: Dictionary, anchors: Dictionary) -> void:
	_anchors = anchors
	_order = chosen.duplicate()
	var keep: Dictionary = {}
	for id: int in chosen:
		keep[id] = true
		var plate: PanelContainer = plates.get(id, null)
		if plate == null:
			plate = _plate(id)
		var label: Label = plate.get_child(0)
		label.text = texts.get(id, UNKNOWN_TEXT)
		if not _shown.get(id, false):
			_shown[id] = true
			plate.visible = true
			_fade(plate, 1.0)
	for id: int in plates:
		if not keep.has(id) and _shown.get(id, false):
			_shown[id] = false
			var leaving: PanelContainer = plates[id]
			_fade(leaving, 0.0)


## 每帧把锚点投到屏幕上（名牌底边中点对准锚点，并夹回视口安全边距内且互相避让）；锚点在镜头背后时隐藏。
func place(camera: Camera3D) -> void:
	if camera == null:
		return
	var viewport: Vector2 = get_viewport_rect().size
	var margin: float = 8.0 * UiScale.factor
	var gap: float = 4.0 * UiScale.factor
	var placed: Array[Rect2] = []
	var ordered: Array[int] = []
	for id: int in _order:
		if plates.has(id) and not ordered.has(id):
			ordered.append(id)
	for id: int in plates:
		if not ordered.has(id):
			ordered.append(id)
	for id: int in ordered:
		var plate: PanelContainer = plates[id]
		if not plate.visible or not _anchors.has(id):
			continue
		var anchor: Vector3 = _anchors[id]
		if camera.is_position_behind(anchor):
			continue
		var point: Vector2 = camera.unproject_position(anchor)
		plate.reset_size()
		var pos: Vector2 = point - Vector2(plate.size.x / 2.0, plate.size.y)
		# RCW-0274：港徽标贴近视口边缘时把长港名牌夹回屏内，多牌同边夹回时按序避让防遮挡误点。
		if viewport.x > 0.0 and viewport.y > 0.0:
			pos = _clamp_pos(pos, plate.size, viewport, margin)
			pos = _avoid_overlap(pos, plate.size, placed, viewport, margin, gap)
		plate.position = pos
		placed.append(Rect2(pos, plate.size))


static func _clamp_pos(pos: Vector2, sz: Vector2, viewport: Vector2, margin: float) -> Vector2:
	var max_x: float = maxf(margin, viewport.x - sz.x - margin)
	var max_y: float = maxf(margin, viewport.y - sz.y - margin)
	return Vector2(clampf(pos.x, margin, max_x), clampf(pos.y, margin, max_y))


static func _avoid_overlap(
	base: Vector2, sz: Vector2, placed: Array[Rect2], viewport: Vector2, margin: float, gap: float
) -> Vector2:
	var rect: Rect2 = Rect2(base, sz)
	if not _hits_any(rect, placed, gap):
		return base
	var best: Vector2 = base
	var best_dist: float = INF
	for other: Rect2 in placed:
		var candidates: Array[Vector2] = [
			Vector2(base.x, other.end.y + gap),
			Vector2(base.x, other.position.y - sz.y - gap),
			Vector2(other.end.x + gap, base.y),
			Vector2(other.position.x - sz.x - gap, base.y),
		]
		for cand: Vector2 in candidates:
			var clamped: Vector2 = _clamp_pos(cand, sz, viewport, margin)
			if not _hits_any(Rect2(clamped, sz), placed, gap):
				var dist: float = clamped.distance_squared_to(base)
				if dist < best_dist:
					best_dist = dist
					best = clamped
	return best


static func _hits_any(rect: Rect2, placed: Array[Rect2], gap: float) -> bool:
	var padded: Rect2 = rect.grow(gap * 0.5)
	for other: Rect2 in placed:
		if padded.intersects(other):
			return true
	return false


## 屏幕点落在哪块显示中的名牌上，按视觉绘制反序优先命中牌面本体，均未中再按扩充容错区命中；没点中为 (-1, -1)。
func hit_cell(point: Vector2) -> Vector2i:
	for margin: float in [0.0, 4.0]:
		for index: int in range(get_child_count() - 1, -1, -1):
			var plate: PanelContainer = get_child(index) as PanelContainer
			if plate == null or not plate.visible or not plate.has_meta(&"port_id"):
				continue
			var id: int = plate.get_meta(&"port_id", -1)
			if not _shown.get(id, false) or not _cells.has(id):
				continue
			var rect: Rect2 = Rect2(plate.position, plate.size)
			if margin > 0.0:
				rect = rect.grow(margin)
			if rect.has_point(point):
				return _cells[id]
	return Vector2i(-1, -1)


## 鼠标移动、镜头位移或缩放变化时检测是否悬停在远处港口徽标或名牌上；悬停目标变化时返回 true。
func sync_hover(view: Hd2dSeaView) -> bool:
	var viewport: Viewport = view.get_viewport() if view != null else null
	if viewport == null or view.stage == null or view.controls == null or view.controls.paused:
		_hover_key = []
		if hovered_port_id != -1:
			hovered_port_id = -1
			return true
		return false
	var mouse: Vector2 = viewport.get_mouse_position()
	var hovered_ui: Control = viewport.gui_get_hovered_control()
	var ui_blocked: bool = (
		hovered_ui != null and hovered_ui.mouse_filter != Control.MOUSE_FILTER_IGNORE
	)
	var key: Array = [mouse, view.stage.camera().global_position, view._view_cells, ui_blocked]
	if key == _hover_key:
		return false
	_hover_key = key
	var found: int = Hd2dSeaClick.hovered_port_id(view, mouse)
	if found == hovered_port_id:
		return false
	hovered_port_id = found
	return true


func shown_ids() -> Array[int]:
	var result: Array[int] = []
	for id: int in _shown:
		if _shown[id]:
			result.append(id)
	result.sort()
	return result


func _plate(id: int) -> PanelContainer:
	var plate: PanelContainer = PanelContainer.new()
	plate.name = "Port_%d" % id
	plate.set_meta(&"port_id", id)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.modulate.a = 0.0
	if resolver != null:
		plate.add_theme_stylebox_override(&"panel", UiSkin.box(resolver, &"hd2d.nameplate"))
	var label: Label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override(&"font_color", UiSkinHd.CREAM)
	label.add_theme_font_size_override(&"font_size", ceili(font_size * UiScale.factor))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(label)
	add_child(plate)
	plates[id] = plate
	return plate


func _fade(plate: PanelContainer, alpha: float) -> void:
	if plate.has_meta(&"fade"):
		var running: Tween = plate.get_meta(&"fade")
		if running != null and running.is_valid():
			running.kill()
	if fade_seconds <= 0.0 or not is_inside_tree():
		plate.modulate.a = alpha
		plate.visible = alpha > 0.0
		return
	var tween: Tween = create_tween()
	tween.tween_property(plate, ^"modulate:a", alpha, fade_seconds)
	if alpha <= 0.0:
		tween.tween_callback(plate.hide)
	plate.set_meta(&"fade", tween)
