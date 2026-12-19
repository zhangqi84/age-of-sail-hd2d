# RC-155 C 打磨 V2：酒馆招募后分配水手的整屏画面（DEC-CREW-ASSIGN-SCREEN，docs/art/ui-hd2d.md §6.5.1）。
# 接管 CrewAssignSpec；缺切图时由 GameInteraction 退回原版样式（2A8EB 面板加输数）。
# 上半是羊皮纸剖面图，三枚岗位徽章用引线连到岗位标签；下面一条全宽黄铜计量尺（滑块是这条船的人数，
# 红旗是需要人数，缺口红色斜纹，右端徽标“还差 N 名”）；再下面两张卡：左调总人数，右调三行岗位比例。
# 数据全由规则层下发：总人数在本视图里调、确认时作答；比例箭头只回 ratio_answer，规则层写回后再问一次，
# 本视图留住调到一半的总人数与选中行。随总人数变化的岗位人数、待分配人数用 CrewAssignSpec 的纯函数算。
# 键鼠与手柄：↑↓ 选总人数或岗位行，←→ 调，滚轮调总人数；确认键提交；右键、Esc、B 返回（经 GameUi）。
# 坐标按 1920×1080 设计稿，原点与倍率跟 FacilityView 同一套（design_area），与酒保立绘、顶栏对齐。
class_name CrewAssignView
extends UiScreen

const PANEL: Rect2 = Rect2(24, 112, 1360, 944)
const TITLE_BAR: Rect2 = Rect2(44, 132, 1320, 88)
const TITLE_MIDDLE: float = 176.0
const NAME_X: float = 72.0
const POOL_ICON: Vector2 = Vector2(1024, 156)
const POOL_LABEL_X: float = 1076.0
const POOL_RIGHT: float = 1332.0
const PARCHMENT: Rect2 = Rect2(64, 240, 1280, 300)
const PROFILE: Rect2 = Rect2(384, 265, 640, 250)
const PROFILE_TITLE: Vector2 = Vector2(94, 274)
const SCALE_BAR: Vector2 = Vector2(1114, 500)
## 岗位标签（驾驶、瞭望、甲板）：驾驶右上、瞭望左上、甲板左下。
const TAG_SIZE: Vector2 = Vector2(260, 78)
const TAGS: Array[Vector2] = [Vector2(1044, 336), Vector2(84, 336), Vector2(84, 428)]
## manifest 里锚点的键，次序同岗位行。
const ANCHOR_KEYS: Array[String] = ["drive", "lookout", "deck"]
## 剖面图缺锚点时用的比例坐标（大帆船）。
const DEFAULT_ANCHORS: Array[Vector2] = [
	Vector2(0.70, 0.56), Vector2(0.48, 0.30), Vector2(0.49, 0.74)
]
const STATION_COLORS: Array[Color] = [Color("e8c478"), Color("78bedc"), Color("96c878")]
const STATION_ICONS: Array[String] = ["command.sail", "sea.scout", "personnel.crew"]
const STATION_NAMES: Array[String] = [
	"pub.crew.panel.drive", "pub.crew.panel.lookout", "pub.crew.panel.deck"
]
## 计量尺：条的左上角、宽与高；“还差”徽标。
const GAUGE: Rect2 = Rect2(88, 614, 1002, 34)
const BADGE: Rect2 = Rect2(1126, 606, 194, 50)
const TOTAL_CARD: Rect2 = Rect2(64, 704, 470, 232)
const RATIO_CARD: Rect2 = Rect2(558, 704, 786, 232)
const STEP: float = 60.0
const DIVIDER_Y: float = 946.0
const HINT: Vector2 = Vector2(72, 988)
const CONFIRM: Rect2 = Rect2(988, 956, 170, 64)
const BACK: Rect2 = Rect2(1174, 956, 170, 64)
## 切图是 2560 尺度源像素，平铺时按 0.75 缩到 1920 设计稿。
const SOURCE_SCALE: float = 0.75
const INK: Color = Color("462e18")
const INK_TITLE: Color = Color("5a3a1a")
const INK_SOFT: Color = Color("6e4c1e")
const DARK: Color = Color("3b2416")
const BRASS: Color = Color("b0843e")
const BRASS_LO: Color = Color("6e4c1e")
const RULE_DARK: Color = Color("2b241d")
const RULE_LIGHT: Color = Color("4a3826")
const SHORT_FILL: Color = Color("4e1e18")
const ENOUGH_FILL: Color = Color("243c22")
const GOLD_TOP: Color = Color("fad678")
const GOLD_BOTTOM: Color = Color("be903c")
const POLE: Color = Color("e8d2aa")
const FLAG_TEXT: Color = Color("fff2e0")
const ENOUGH: Color = Color("78b060")
const ENOUGH_EDGE: Color = Color("345a28")
const SCALE_LIGHT: Color = Color("ecdcb8")
## HdFramedButton 各状态用的切图（同 ShipDetailView）。
const BUTTON_STATES: Array = [
	[&"normal", "normal"],
	[&"hover", "focus"],
	[&"focus", "focus"],
	[&"pressed", "pressed"],
	[&"hover_pressed", "pressed"],
	[&"disabled", "disabled"],
]

var _spec: CrewAssignSpec
var _art: ArtResolver
var _origin: Vector2 = Vector2.ZERO
## 1920 设计像素到屏幕像素的倍率。
var _k: float = 1.0
## 本视图里调到的总人数；比例作答后规则层再问同一条船时留住。
var _total: int = 0
## 选中行：0 为总人数，1..3 为驾驶、瞭望、甲板。
var _row: int = 0
var _keep_uid: int = -1
var _dragging: bool = false
var _ratio_drag: int = -1
var _ratio_preview: Array[int] = []
var _ratio_tracks: Array[Rect2] = []
var _canvas: Control
var _confirm: Button
var _people: SpinBox
var _back: Button
## 点击区（设计单位）与对应动作：[Rect2, Callable]。
var _hits: Array[Array] = []
var _hover_rows: Dictionary[Rect2, int] = {}
## 本次排版用的剖面图与锚点（比例坐标），换船时重取。
var _profile: Texture2D
var _anchors: Array[Vector2] = []


## 这一屏能不能接管：HD 皮肤且切图已就绪；否则退回原版样式。
static func covers(menu: MenuSpec) -> bool:
	return menu is CrewAssignSpec and HdMenuLayout.art != null


## 小刻度：1、2、5 × 10ⁿ 里使“上限 ÷ 刻度 ≤ 20”的最小值；大刻度为其 5 倍（§6.5.1）。
static func tick_step(capacity: int) -> int:
	var base: int = 1
	while true:
		for factor: int in [1, 2, 5]:
			if capacity <= base * factor * 20:
				return base * factor
		base *= 10
	return base


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas = Control.new()
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.draw.connect(_draw_screen)
	_canvas.gui_input.connect(_pointer)
	add_child(_canvas)
	_confirm = _button(_submit_total)
	_people = HdEditableNumber.field(0, 1, 0, 30, _preview_total)
	_people.name = "CrewTotal"
	_people.get_line_edit().focus_entered.connect(_select.bind(0))
	_canvas.add_child(_people)
	HdEditableNumber.bind_submit(_people, null, _preview_total, [_confirm])
	_back = _button(_cancel)
	_confirm.focus_neighbor_right = _back.get_path()
	_back.focus_neighbor_left = _confirm.get_path()
	UiScale.listen(_layout)
	hide()


func present(menu: MenuSpec) -> bool:
	if not covers(menu):
		return false
	var spec: CrewAssignSpec = menu as CrewAssignSpec
	if spec.ship_uid != _keep_uid:
		_total = spec.current
		_row = 0
	_keep_uid = -1
	_dragging = false
	_ratio_drag = -1
	_ratio_preview.clear()
	_spec = spec
	_total = clampi(_total, _spec.minimum, _spec.maximum)
	HdEditableNumber.reset(_people)
	_people.min_value = _spec.minimum
	_people.max_value = _spec.maximum
	_people.editable = _spec.maximum > _spec.minimum
	_people.set_value_no_signal(_total)
	if _art != HdMenuLayout.art:
		_set_art(HdMenuLayout.art)
	_pick_profile()
	_confirm.text = _text(TextRef.ui("common.confirm"))
	_back.text = _text(TextRef.ui("common.back"))
	show()
	_layout()
	_confirm.grab_focus()
	return true


func spec() -> CrewAssignSpec:
	return _spec


func total() -> int:
	return _total


func selected_row() -> int:
	return _row


## 本次用的剖面图（测试用）。
func profile() -> Texture2D:
	return _profile


func handle_input(event: InputEvent) -> bool:
	if HdEditableNumber.handle_digit(event, _people):
		return true
	if HdEditableNumber.digit_char(event) == "0":
		return true
	for pair: Array in [[&"app_left", -1], [&"app_right", 1]]:
		var action: StringName = pair[0]
		var direction: int = pair[1]
		if GameInputActions.pressed(event, action, true):
			_adjust(direction)
			return true
	for pair: Array in [[&"app_up", -1], [&"app_down", 1]]:
		var action: StringName = pair[0]
		var step: int = pair[1]
		if GameInputActions.pressed(event, action, true):
			_select(clampi(_row + step, 0, CrewAssignSpec.ROWS))
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		var focused: Button = get_viewport().gui_get_focus_owner() as Button
		(focused if focused in [_confirm, _back] else _confirm).pressed.emit()
		return true
	return false


## 选中行上的 ←→：总人数行改本地人数，岗位行交规则层改比例。
func _adjust(direction: int) -> void:
	if _row == 0:
		_set_total(_total + direction)
	else:
		_ratio(_row - 1, direction)


func _select(row: int) -> void:
	_row = row
	_canvas.queue_redraw()


func _set_total(value: int) -> void:
	HdEditableNumber.adjust(_people, value, _preview_total)


func _preview_total(value: int) -> void:
	_total = clampi(value, _spec.minimum, _spec.maximum)
	_people.set_value_no_signal(_total)
	_canvas.queue_redraw()


func _step_total(delta: int) -> void:
	_row = 0
	_set_total(_total + delta)


func _ratio(row: int, direction: int) -> void:
	_ratio_drag = -1
	_ratio_preview.clear()
	if visible and host != null and _spec != null:
		_row = row + 1
		_keep_uid = _spec.ship_uid
		host.submit(Choice.answer(CrewAssignSpec.ratio_answer(row, direction)))


func _ratio_set(row: int, percent: int) -> void:
	if visible and host != null and _spec != null:
		_row = row + 1
		_keep_uid = _spec.ship_uid
		host.submit(Choice.answer(CrewAssignSpec.ratio_set_answer(row, percent)))


func _shown_ratios() -> Array[int]:
	return _ratio_preview if _ratio_preview.size() == CrewAssignSpec.ROWS else _spec.ratios


func _drag_ratio_to(x: float) -> void:
	if _ratio_drag < 0 or _ratio_drag >= _ratio_tracks.size():
		return
	var track: Rect2 = _ratio_tracks[_ratio_drag]
	var target: int = clampi(roundi((x - track.position.x) / track.size.x * 100.0), 0, 100)
	_ratio_preview = CrewRules.preview_set_ratio(_spec.ratios, _ratio_drag, target)
	_canvas.queue_redraw()


func _finish_ratio_drag() -> void:
	var row: int = _ratio_drag
	var preview: Array[int] = _ratio_preview.duplicate()
	_ratio_drag = -1
	_ratio_preview.clear()
	if row >= 0 and row < preview.size() and _spec != null and preview[row] != _spec.ratios[row]:
		_ratio_set(row, preview[row])
	else:
		_canvas.queue_redraw()


func _cancel() -> void:
	_dragging = false
	_ratio_drag = -1
	_ratio_preview.clear()
	if visible and host != null:
		host.cancel()


func _submit_total() -> void:
	if HdEditableNumber.consume_or_commit(_people, null, _preview_total):
		return
	_dragging = false
	_ratio_drag = -1
	_ratio_preview.clear()
	if visible and host != null and _spec != null:
		host.submit(Choice.answer(_total))


func _pointer(event: InputEvent) -> void:
	if _spec == null:
		return
	var point: Vector2 = Vector2.ZERO
	if event is InputEventMouse:
		point = ((event as InputEventMouse).position - _origin) / _k
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event as InputEventMouseButton
		if (
			button.pressed
			and button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]
		):
			_step_total(1 if button.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
			_canvas.accept_event()
			return
		if button.button_index != MOUSE_BUTTON_LEFT:
			return
		if not button.pressed:
			_dragging = false
			if _ratio_drag >= 0:
				_finish_ratio_drag()
				_canvas.accept_event()
			return
		if _press_left(point):
			_canvas.accept_event()
	elif event is InputEventMouseMotion:
		if _dragging:
			_drag_to(point.x)
			_canvas.accept_event()
		elif _ratio_drag >= 0:
			_drag_ratio_to(point.x)
			_canvas.accept_event()
		elif MenuFocus.is_hover_motion(event) and host.active:
			# 自绘的整行与加减钮热区有重叠，悬停只选行，不能触发调配。
			for area: Rect2 in _hover_rows:
				if area.has_point(point):
					if _row != _hover_rows[area]:
						_select(_hover_rows[area])
					break


func _press_left(point: Vector2) -> bool:
	if GAUGE.grow_individual(0, 16, 0, 16).has_point(point):
		_dragging = true
		_drag_to(point.x)
		return true
	for index: int in _ratio_tracks.size():
		if _ratio_tracks[index].grow_individual(6, 12, 6, 12).has_point(point):
			_ratio_drag = index
			_row = index + 1
			_drag_ratio_to(point.x)
			return true
	for hit: Array in _hits:
		var area: Rect2 = hit[0]
		if area.has_point(point):
			var action: Callable = hit[1]
			action.call()
			return true
	return false


func _register_row(area: Rect2, index: int) -> void:
	_hover_rows[area] = index
	_hits.append([area, _select.bind(index)])


func _drag_to(x: float) -> void:
	var capacity: int = maxi(1, _spec.capacity)
	_row = 0
	_set_total(roundi((x - GAUGE.position.x) / GAUGE.size.x * capacity))


func _set_art(art: ArtResolver) -> void:
	_art = art
	for row: Array in BUTTON_STATES:
		var state: StringName = row[0]
		var slice: String = row[1]
		var source: StyleBox = UiSkin.box(art, StringName("hd2d.button." + slice))
		var style: StyleBox = source.duplicate() as StyleBox
		style.content_margin_top = 0
		style.content_margin_bottom = 0
		for button: Button in [_confirm, _back]:
			button.add_theme_stylebox_override(state, style)


## 剖面图按船型取 original:ship_type:<id>:profile；没有就按规则层排好的回退次序借图，锚点跟图走。
func _pick_profile() -> void:
	_profile = null
	_anchors.assign(DEFAULT_ANCHORS)
	var manifest: Dictionary = ArtResolver._object(
		_art.art_directory.path_join("shared/ship_profiles/manifest.json")
	)
	var assets: Dictionary = manifest.get("assets", {})
	var candidates: Array[int] = _spec.profile_candidates.duplicate()
	if candidates.is_empty():
		candidates.append(_spec.ship_type)
	for type_id: int in candidates:
		var key: StringName = StringName("original:ship_type:%d:profile" % type_id)
		if type_id < 0 or not FacilityView.indexed(_art, key):
			continue
		_profile = _art.resolve(key, &"shared") as Texture2D
		var row: Dictionary = assets.get(str(type_id), {})
		var anchors: Dictionary = row.get("anchors", {})
		for index: int in ANCHOR_KEYS.size():
			var pair: Array = anchors.get(ANCHOR_KEYS[index], [])
			if pair.size() == 2:
				var x: float = pair[0]
				var y: float = pair[1]
				_anchors[index] = Vector2(x, y)
		return


## 宿主改界面倍率（UiScale.rescale_controls）后按设计稿重排。
func refresh_ui_scale() -> void:
	_layout()


func _layout() -> void:
	if not visible or _spec == null:
		return
	var facility: FacilityView = host.facility_view if host != null else null
	var scale: float = 1.0
	if is_instance_valid(facility):
		_origin = facility.design_area().position
		scale = facility.layout_scale()
	else:
		var design: Rect2 = DisplayLayout.design_rect(get_viewport().get_visible_rect().size)
		_origin = design.position
		scale = design.size.x / 1280.0
	_k = scale / 1.5
	for pair: Array in [[_confirm, CONFIRM], [_back, BACK]]:
		var button: Button = pair[0]
		var rect: Rect2 = pair[1]
		button.custom_minimum_size = Vector2.ZERO
		button.position = _origin + rect.position * _k
		button.size = rect.size * _k
		_set_font(button, 20.0)
	_canvas.queue_redraw()


func _draw_screen() -> void:
	if _spec == null or _art == null:
		return
	_hits.clear()
	_hover_rows.clear()
	_ratio_tracks.clear()
	_canvas.draw_style_box(UiSkinHd.panel(_art), _screen(PANEL))
	_draw_header()
	_draw_parchment()
	_draw_gauge()
	_draw_total_card()
	_draw_ratio_card()
	_divider(PANEL.position.x + 40, DIVIDER_Y, PANEL.size.x - 80)
	# A0 硬约束：1280×720 下最小 16 像素（单位按 1280 设计，见 _pixels）。
	_label(HINT, TextRef.ui("pub.crew.assign.hint"), 16, UiSkinHd.SECONDARY)


func _draw_header() -> void:
	_box(&"hd2d.panel.title", TITLE_BAR)
	var name_width: float = _label(
		Vector2(NAME_X, TITLE_MIDDLE), _spec.title, 36, UiSkinHd.TITLE, true
	)
	if _spec.captain != null:
		_label(
			Vector2(NAME_X + name_width + 28, TITLE_MIDDLE), _spec.captain, 18, UiSkinHd.SECONDARY
		)
	_icon("verb.hire", Rect2(POOL_ICON, Vector2(40, 40)))
	_label(
		Vector2(POOL_LABEL_X, TITLE_MIDDLE),
		TextRef.ui("pub.crew.assign.pool"),
		18,
		UiSkinHd.SECONDARY
	)
	_label(
		Vector2(POOL_RIGHT, TITLE_MIDDLE),
		TextRef.ui("pub.crew.assign.people", [_spec.remaining(_total)]),
		26,
		UiSkinHd.CREAM,
		true,
		1
	)


## 羊皮纸剖面图：底纹平铺加暗角，外框 4 像素黄铜、内缩 10 一道墨线；船图居中，三张岗位标签用墨线
## 折线连到船上的徽章。
func _draw_parchment() -> void:
	var paper: Rect2 = PARCHMENT
	_tile(&"ui:hd2d.crew.parchment", paper)
	_box(&"hd2d.crew.parchment.vignette", paper)
	_canvas.draw_rect(_screen(paper), BRASS, false, maxf(1.0, 4.0 * _k))
	_canvas.draw_rect(_screen(paper.grow(-10)), INK, false, maxf(1.0, _k))
	if _spec.ship_type_name != null:
		_label(
			PROFILE_TITLE,
			TextRef.ui("pub.crew.assign.profile", [_spec.ship_type_name]),
			15,
			INK_TITLE,
			true
		)
	for cell: int in 5:
		var rect: Rect2 = Rect2(SCALE_BAR + Vector2(cell * 36, 0), Vector2(36, 8))
		_canvas.draw_rect(_screen(rect), INK if cell % 2 == 0 else SCALE_LIGHT)
		_canvas.draw_rect(_screen(rect), INK, false, maxf(1.0, _k))
	if _profile != null:
		_canvas.draw_texture_rect(_profile, _screen(PROFILE), false)
	var ratios: Array[int] = _shown_ratios()
	var counts: Array[int] = CrewRules.split(_total, ratios[0], ratios[1])
	for index: int in CrewAssignSpec.ROWS:
		var pin: Vector2 = PROFILE.position + PROFILE.size * _anchors[index]
		var tag: Rect2 = Rect2(TAGS[index], TAG_SIZE)
		var left: bool = tag.position.x < pin.x
		var anchor: Vector2 = Vector2(tag.end.x if left else tag.position.x, tag.get_center().y)
		var bend: Vector2 = anchor + Vector2(30 if left else -30, 0)
		_canvas.draw_polyline(
			PackedVector2Array([_point(anchor), _point(bend), _point(pin)]),
			INK,
			maxf(1.0, 3.0 * _k),
			true
		)
		_canvas.draw_circle(_point(anchor), 4.0 * _k, INK)
		_draw_tag(tag, index, counts[index], ratios[index])
		_medal(pin, 48, index)
		var medal: Rect2 = Rect2(pin - Vector2(24, 24), Vector2(48, 48))
		_register_row(tag, index + 1)
		_register_row(medal, index + 1)


func _draw_tag(tag: Rect2, index: int, count: int, percent: int) -> void:
	_box(&"hd2d.crew.tag", tag)
	var bar: Rect2 = Rect2(tag.position + Vector2(3, 3), Vector2(7, tag.size.y - 6))
	_canvas.draw_rect(_screen(bar), STATION_COLORS[index])
	var icon: Rect2 = Rect2(tag.position + Vector2(20, tag.size.y * 0.5 - 18), Vector2(36, 36))
	_icon(STATION_ICONS[index], icon)
	_label(tag.position + Vector2(64, 26), TextRef.ui(STATION_NAMES[index]), 18, DARK, true)
	_label(
		tag.position + Vector2(64, 56),
		TextRef.ui("pub.crew.assign.ratio_line", [percent]),
		13,
		INK_SOFT
	)
	_label(
		Vector2(tag.position.x + 244, tag.get_center().y),
		TextRef.ui("pub.crew.assign.people", [count]),
		22,
		DARK,
		true,
		1
	)


## 岗位编号徽章：内盘按岗位色调制，上面叠黄铜外圈，中间编号。
func _medal(center: Vector2, diameter: float, index: int) -> void:
	var rect: Rect2 = Rect2(center - Vector2.ONE * diameter * 0.5, Vector2.ONE * diameter)
	var fill: Texture2D = _art.resolve(&"ui:hd2d.crew.medal.fill", &"shared") as Texture2D
	var ring: Texture2D = _art.resolve(&"ui:hd2d.crew.medal.ring", &"shared") as Texture2D
	if fill != null:
		_canvas.draw_texture_rect(fill, _screen(rect), false, STATION_COLORS[index])
	if ring != null:
		_canvas.draw_texture_rect(ring, _screen(rect), false)
	_raw_label(center, str(index + 1), 13, DARK, true, 0)


## 计量尺（§6.5.1）：黄铜框；不足段暗红、够数段暗绿；金色填到当前人数，缺口平铺红色斜纹；
## 刻度、需要旗标、上限端标、当前人数滑块与标签；右端徽标写还差几名或人数够了。
func _draw_gauge() -> void:
	var bar: Rect2 = GAUGE
	var capacity: int = maxi(1, _spec.capacity)
	var need: int = clampi(_spec.required, 0, capacity)
	var now: int = clampi(_total, 0, capacity)
	_box(&"hd2d.crew.gauge.frame", bar.grow(6))
	var inner: Rect2 = bar.grow_individual(0, -2, 0, -2)
	var need_x: float = _gauge_x(need, capacity)
	var now_x: float = _gauge_x(now, capacity)
	var short: Rect2 = Rect2(inner.position, Vector2(need_x - inner.position.x, inner.size.y))
	_canvas.draw_rect(_screen(short), SHORT_FILL)
	var enough: Rect2 = Rect2(
		Vector2(need_x, inner.position.y), Vector2(inner.end.x - need_x, inner.size.y)
	)
	_canvas.draw_rect(_screen(enough), ENOUGH_FILL)
	_gold(Rect2(inner.position, Vector2(now_x - inner.position.x, inner.size.y)))
	if now < need:
		var gap: Rect2 = Rect2(
			Vector2(now_x, inner.position.y), Vector2(need_x - now_x, inner.size.y)
		)
		_tile(&"ui:hd2d.crew.gap.stripe", gap)
	_draw_ticks(bar, capacity)
	var top: float = bar.position.y
	_canvas.draw_line(
		_point(Vector2(need_x, top - 46)),
		_point(Vector2(need_x, top + 38)),
		POLE,
		maxf(1.0, 3 * _k)
	)
	var flag: Texture2D = _art.resolve(&"ui:hd2d.crew.flag", &"shared") as Texture2D
	var flag_rect: Rect2 = Rect2(Vector2(need_x + 2, top - 46), Vector2(104, 28))
	if flag != null:
		_canvas.draw_texture_rect(flag, _screen(flag_rect), false)
	_label(
		Vector2(need_x + 48, top - 32),
		TextRef.ui("pub.crew.assign.need", [need]),
		15,
		FLAG_TEXT,
		true,
		0
	)
	_label(
		Vector2(bar.end.x, top - 22),
		TextRef.ui("pub.crew.assign.cap", [_spec.capacity]),
		15,
		UiSkinHd.SECONDARY,
		false,
		1
	)
	_canvas.draw_line(
		_point(Vector2(bar.end.x, top - 10)),
		_point(Vector2(bar.end.x, top)),
		UiSkinHd.SECONDARY,
		maxf(1.0, 2 * _k)
	)
	_draw_knob(now_x, bar, flag_rect)
	_draw_badge(need - now)


## 刻度画在条下沿往下 8 处：小刻度长 6 暗黄铜，大刻度长 14 黄铜并在 y+72 写数字；上限端也算大刻度。
func _draw_ticks(bar: Rect2, capacity: int) -> void:
	var minor: int = tick_step(capacity)
	var value: int = 0
	var width: float = maxf(1.0, 2 * _k)
	while value <= capacity:
		var major: bool = value % (minor * 5) == 0 or value == capacity
		_tick(bar, _gauge_x(value, capacity), major, value, width)
		value += minor
	if (capacity % minor) != 0:
		_tick(bar, bar.end.x, true, capacity, width)


func _tick(bar: Rect2, x: float, major: bool, value: int, width: float) -> void:
	var top: float = bar.end.y + 8
	_canvas.draw_line(
		_point(Vector2(x, top)),
		_point(Vector2(x, top + (14.0 if major else 6.0))),
		BRASS if major else BRASS_LO,
		width
	)
	if major:
		_raw_label(Vector2(x, bar.position.y + 72), str(value), 14, UiSkinHd.SECONDARY, false, 0)


## 当前人数：滑块加“现有 N”标签；标签与需要旗标相距不足 8 时挪到条下方，小尖朝上。
func _draw_knob(x: float, bar: Rect2, flag: Rect2) -> void:
	var knob: Texture2D = UiSkinHd.texture(_art, "slider.knob")
	var center: Vector2 = Vector2(x, bar.get_center().y)
	if knob != null:
		_canvas.draw_texture_rect(
			knob, _screen(Rect2(center - Vector2(23, 23), Vector2(46, 46))), false
		)
	var text: String = _text(TextRef.ui("pub.crew.assign.now", [_total]))
	var width: float = _measure(text, 15, true) + 24
	var tag: Rect2 = Rect2(x - width * 0.5, bar.position.y - 52, width, 32)
	var apart: bool = tag.end.x + 8 <= flag.position.x or flag.end.x + 8 <= tag.position.x
	var below: bool = not apart
	if below:
		tag.position.y = bar.position.y + 44
	_box(&"hd2d.crew.now.tag", tag)
	var pointer: Texture2D = _art.resolve(&"ui:hd2d.crew.now.pointer", &"shared") as Texture2D
	if pointer != null:
		var tip: Rect2 = Rect2(x - 7, tag.end.y if not below else tag.position.y - 8, 14, 8)
		var area: Rect2 = _screen(tip)
		if below:
			# 翻转：高度取负，从下沿往上画。
			area = Rect2(
				area.position + Vector2(0, area.size.y), Vector2(area.size.x, -area.size.y)
			)
		_canvas.draw_texture_rect(pointer, area, false)
	_raw_label(tag.get_center(), text, 15, DARK, true, 0)


func _draw_badge(short: int) -> void:
	if short > 0:
		_box(&"hd2d.crew.short.badge", BADGE)
		var stripe: Rect2 = Rect2(BADGE.position + Vector2(16, 6), Vector2(22, BADGE.size.y - 12))
		_tile(&"ui:hd2d.crew.gap.stripe", stripe)
		_label(
			BADGE.get_center() + Vector2(12, 0),
			TextRef.ui("pub.crew.assign.short", [short]),
			18,
			FLAG_TEXT,
			true,
			0
		)
	else:
		_canvas.draw_style_box(_flat(ENOUGH, 25, ENOUGH_EDGE, 3), _screen(BADGE))
		_label(BADGE.get_center(), TextRef.ui("pub.crew.assign.enough"), 18, DARK, true, 0)


func _draw_total_card() -> void:
	var content: Rect2 = _card(TOTAL_CARD, "status.crew", TextRef.ui("pub.crew.assign.total_card"))
	var middle: float = content.position.y + content.size.y * 0.42
	var bar: Rect2 = Rect2(content.position.x - 6, middle - 44, content.size.x + 12, 88)
	_box(&"hd2d.select.bar", bar)
	var minus: Rect2 = Rect2(content.position.x + 24, middle - STEP * 0.5, STEP, STEP)
	var plus: Rect2 = Rect2(content.end.x - 24 - STEP, middle - STEP * 0.5, STEP, STEP)
	for row: Array in [[minus, "minus", -1], [plus, "plus", 1]]:
		var area: Rect2 = row[0]
		var key: String = row[1]
		var delta: int = row[2]
		var texture: Texture2D = UiSkinHd.texture(_art, "number.%s.normal" % key)
		if texture != null:
			_canvas.draw_texture_rect(texture, _screen(area), false)
		_hits.append([area, _step_total.bind(delta)])
	_register_row(bar, 0)
	var area_total: Rect2 = _screen(
		Rect2(minus.end.x, middle - 32, plus.position.x - minus.end.x, 64)
	)
	_people.position = area_total.position
	_people.size = area_total.size
	_people.get_line_edit().add_theme_font_size_override(&"font_size", TextFit.font_size(36, _k))
	_label(
		Vector2(content.get_center().x, content.end.y - 22),
		TextRef.ui(
			"pub.crew.assign.range", [_spec.minimum, _spec.maximum, _spec.current, _spec.pool]
		),
		15,
		UiSkinHd.SECONDARY,
		false,
		0
	)


func _draw_ratio_card() -> void:
	var content: Rect2 = _card(
		RATIO_CARD, "personnel.crew_ratio", TextRef.ui("pub.crew.assign.ratio_card")
	)
	var ratios: Array[int] = _shown_ratios()
	var counts: Array[int] = CrewRules.split(_total, ratios[0], ratios[1])
	var height: float = content.size.y / CrewAssignSpec.ROWS
	var left_x: float = content.position.x + 186.0
	var track_x: float = left_x + 32.0
	var track_w: float = 264.0
	var right_x: float = track_x + track_w + 32.0
	var knob: Texture2D = UiSkinHd.texture(_art, "slider.knob")
	for index: int in CrewAssignSpec.ROWS:
		var top: float = content.position.y + index * height
		var middle: float = top + height * 0.5
		var row: Rect2 = Rect2(content.position.x - 6, top + 2, content.size.x + 12, height - 4)
		var selected: bool = _row == index + 1
		if selected:
			_box(&"hd2d.select.bar", row)
		var ink: Color = DARK if selected else UiSkinHd.CREAM
		_medal(Vector2(content.position.x + 22, middle), 34, index)
		_icon(STATION_ICONS[index], Rect2(content.position.x + 44, middle - 15, 30, 30))
		_label(
			Vector2(content.position.x + 82, middle),
			TextRef.ui(STATION_NAMES[index]),
			20,
			ink,
			true
		)
		_raw_label(Vector2(left_x, middle), "◁", 18, ink, false, 0)
		var track: Rect2 = Rect2(track_x, middle - 7.0, track_w, 14.0)
		_ratio_tracks.append(track)
		_draw_ratio_slider(track, ratios[index], index, selected, knob)
		_raw_label(Vector2(right_x, middle), "▷", 18, ink, false, 0)
		_label(
			Vector2(right_x + 68.0, middle),
			TextRef.ui("pub.crew.assign.percent", [ratios[index]]),
			20,
			ink,
			true,
			0
		)
		_label(
			Vector2(content.end.x - 10, middle),
			TextRef.ui("pub.crew.assign.people", [counts[index]]),
			22,
			ink,
			true,
			1
		)
		var size: Vector2 = Vector2(36, height - 4)
		_hits.append([Rect2(Vector2(left_x - 18, top + 2), size), _ratio.bind(index, -1)])
		_hits.append([Rect2(Vector2(right_x - 18, top + 2), size), _ratio.bind(index, 1)])
		_register_row(row, index + 1)


func _draw_ratio_slider(
	track: Rect2, percent: int, index: int, selected: bool, knob: Texture2D
) -> void:
	_canvas.draw_rect(_screen(track), RULE_DARK)
	var ratio: float = clampf(float(percent) / 100.0, 0.0, 1.0)
	var fill: Rect2 = Rect2(track.position, Vector2(track.size.x * ratio, track.size.y))
	if fill.size.x > 0.0:
		_canvas.draw_rect(_screen(fill), STATION_COLORS[index])
	_canvas.draw_rect(_screen(track), BRASS if selected else BRASS_LO, false, maxf(1.0, 2.0 * _k))
	var knob_x: float = track.position.x + track.size.x * ratio
	var center: Vector2 = Vector2(knob_x, track.get_center().y)
	if knob != null:
		_canvas.draw_texture_rect(
			knob, _screen(Rect2(center - Vector2(14, 14), Vector2(28, 28))), false
		)
	else:
		_canvas.draw_circle(_point(center), 10.0 * _k, GOLD_TOP)
		_canvas.draw_arc(_point(center), 10.0 * _k, 0, TAU, 24, DARK, maxf(1.0, 2.0 * _k), true)


## 卡片：number.field 框，标题行（40 图标加 20 号金色粗体）、标题下分隔线；返回内容区。
func _card(rect: Rect2, icon_key: String, title: TextRef) -> Rect2:
	_box(&"hd2d.number.field", rect)
	_icon(icon_key, Rect2(rect.position + Vector2(22, 16), Vector2(40, 40)))
	_label(rect.position + Vector2(74, 36), title, 20, UiSkinHd.TITLE, true)
	_divider(rect.position.x + 20, rect.position.y + 66, rect.size.x - 40)
	return Rect2(rect.position + Vector2(20, 76), rect.size - Vector2(40, 88))


func _divider(x: float, y: float, width: float) -> void:
	var dark: float = maxf(1.0, 2.0 * _k)
	_canvas.draw_line(_point(Vector2(x, y)), _point(Vector2(x + width, y)), RULE_DARK, dark)
	_canvas.draw_line(
		_point(Vector2(x, y + 2)), _point(Vector2(x + width, y + 2)), RULE_LIGHT, maxf(1.0, _k)
	)


## 金色纵向渐变填充（逐像素行画）。
func _gold(rect: Rect2) -> void:
	if rect.size.x <= 0:
		return
	var area: Rect2 = _screen(rect)
	var rows: int = maxi(1, ceili(area.size.y))
	for line: int in rows:
		var t: float = float(line) / maxf(1.0, float(rows - 1))
		var strip: Rect2 = Rect2(area.position.x, area.position.y + line, area.size.x, 1)
		_canvas.draw_rect(strip, GOLD_TOP.lerp(GOLD_BOTTOM, t))


## 平铺切图（2560 尺度源像素按 0.75 缩到设计稿）：先裁到矩形，再按倍率平铺。
func _tile(key: StringName, rect: Rect2) -> void:
	if rect.size.x <= 0 or rect.size.y <= 0:
		return
	var texture: Texture2D = _art.resolve(key, &"shared") as Texture2D
	if texture == null:
		return
	var area: Rect2 = _screen(rect)
	var scale: float = SOURCE_SCALE * _k
	_canvas.draw_set_transform(area.position, 0.0, Vector2(scale, scale))
	_canvas.draw_texture_rect(texture, Rect2(Vector2.ZERO, area.size / scale), true)
	_canvas.draw_set_transform(Vector2.ZERO)


func _box(id: StringName, rect: Rect2) -> void:
	_canvas.draw_style_box(UiSkin.box(_art, id), _screen(rect))


func _gauge_x(value: int, capacity: int) -> float:
	return GAUGE.position.x + GAUGE.size.x * float(value) / float(capacity)


func _icon(key: String, rect: Rect2) -> void:
	var texture: Texture2D = UiSkinHd.icon_or_blank(_art, key)
	if texture != null:
		_canvas.draw_texture_rect(texture, _screen(rect), false)


## 文字：anchor_x -1 左、0 中、1 右，at.y 为竖直中线；返回宽度（设计单位）。
func _label(
	at: Vector2, ref: TextRef, units: float, color: Color, bold: bool = false, anchor_x: int = -1
) -> float:
	return _raw_label(at, _text(ref), units, color, bold, anchor_x)


func _raw_label(
	at: Vector2, text: String, units: float, color: Color, bold: bool = false, anchor_x: int = -1
) -> float:
	var font: Font = UiSkinHd.font(bold)
	var size: int = _pixels(units)
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var origin: Vector2 = _point(at)
	origin.x -= width * (anchor_x + 1) * 0.5
	origin.y += (font.get_ascent(size) - font.get_descent(size)) * 0.5
	_canvas.draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	return width / _k


func _measure(text: String, units: float, bold: bool) -> float:
	var font: Font = UiSkinHd.font(bold)
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _pixels(units)).x / _k


func _pixels(units: float) -> int:
	return ceili(units * 1.5 * _k)


func _flat(fill: Color, radius: float, edge: Color, edge_width: float) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(roundi(radius * _k))
	style.border_color = edge
	style.set_border_width_all(maxi(1, roundi(edge_width * _k)))
	style.anti_aliasing = true
	return style


func _point(at: Vector2) -> Vector2:
	return _origin + at * _k


func _screen(rect: Rect2) -> Rect2:
	return Rect2(_origin + rect.position * _k, rect.size * _k)


## 登记逻辑字号，免得宿主换倍率时被 UiScale.rescale_controls 再放大一次（同 ShipDetailView）。
func _set_font(control: Control, units: float) -> void:
	var pixels: int = _pixels(units)
	control.add_theme_font_size_override(&"font_size", pixels)
	control.set_meta(&"ui_logical_font", pixels / UiScale.factor)


func _button(callback: Callable) -> Button:
	var button: Button = Button.new()
	button.theme_type_variation = &"HdFramedButton"
	button.clip_text = true
	button.add_theme_font_override(&"font", UiSkinHd.font())
	MenuFocus.follow_pointer(button)
	button.pressed.connect(callback)
	add_child(button)
	return button


func _text(ref: TextRef) -> String:
	if host != null:
		return host.label(ref)
	return String(ref.id)
