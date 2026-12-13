# #299/#302 · 契约23：整行投影、框体机关和指针生命周期只由本组件持有。
class_name FrameScrollController
extends Node2D

## RC-120：鼠标离开记录点这么远才算在用鼠标，悬停才接管焦点。
const HOVER_SLOP: float = 4.0
## 行内部件带这个标记就自己接鼠标（RC-279）。
const OWN_CLICK: StringName = &"own_click"

var scroll: ScrollContainer
var column: VBoxContainer
var frame: Control
var art: ArtResolver
var gate: Callable
var up: FacilityScrollHint
var down: FacilityScrollHint
var footer: Button
var extra_buttons: Array[Button] = []
## 改键页的设备/返回按钮位于列表框外，仍由同一指针生命周期管理。
var extra_buttons_frame: Control
var pitch: int = 0
var visual_scale: float = 1.0
var page_handler: Callable
var wheel_pages: bool = false
var _pointer: int = -1
var _start: Vector2
var _dragged: bool = false
var _scroll_start: int = 0
var _pressed: Button
## 按下处的灰项；原地松开时回一声拒绝音（按下被本组件接走，灰项自己收不到）。
var _refused: Button
## 被整行显隐设成透明的行；移出列表（如迁成页脚“返回”）后由下一次刷新还原。
var _faded: Array[Control] = []
## RC-120：键盘/手柄操作、列表打开或滚动时记下鼠标位置，悬停暂不改焦点；鼠标真的移开后才恢复。
## 远程桌面等会在鼠标没动时补发移动事件，停在第 3 行的光标曾把高亮第 1 行的读档焦点抢走。
var _hover_anchor: Vector2 = Vector2.INF
var _hover_live: bool = false
var _last_mouse: Vector2 = Vector2.INF
## 鼠标所在的菜单行（mouse_entered 记下、mouse_exited 清掉）；悬停生效那一刻让它取得焦点。
var _hovered: Button = null
## RC-392：跳首末与按住铆扣连翻（与 RivetPager 共用判定）。
var _keys: RivetInput = RivetInput.new()
## RC-391：最后一次要求延迟露出的行；同帧连翻时先排队的旧行不能再把滚动拉回去。
var _reveal_id: int = 0


static func row_pitch(design_height: float, scale_factor: float) -> int:
	return maxi(1, roundi(design_height * scale_factor))


func bind(
	viewport: ScrollContainer,
	rows: VBoxContainer,
	border: Control,
	resolver: ArtResolver,
	allowed: Callable
) -> void:
	scroll = viewport
	column = rows
	frame = border
	art = resolver
	gate = allowed
	up = FacilityScrollHint.new(false)
	up.name = "FacilityScrollUp"
	add_child(up)
	down = FacilityScrollHint.new(true)
	down.name = "FacilityScrollDown"
	add_child(down)
	for hint: FacilityScrollHint in [up, down]:
		hint.pressed.connect(_hint_pressed.bind(-1 if hint == up else 1))
		hint.button_down.connect(_keys.hold_started)
	scroll.follow_focus = false
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.get_v_scroll_bar().value_changed.connect(refresh, CONNECT_DEFERRED)
	scroll.resized.connect(_geometry_changed, CONNECT_DEFERRED)
	column.resized.connect(_geometry_changed, CONNECT_DEFERRED)
	frame.resized.connect(refresh, CONNECT_DEFERRED)
	set_process_input(true)
	hold_hover()
	refresh.call_deferred()


func layout(scale_factor: float, uniform_pitch: float = 0.0) -> void:
	visual_scale = scale_factor
	pitch = roundi(uniform_pitch)
	refresh.call_deferred()


func reset_pointer() -> void:
	MenuPress.end(_pressed)
	_pointer = -1
	_dragged = false
	_pressed = null
	_refused = null


func allowed() -> bool:
	return (
		is_inside_tree()
		and is_instance_valid(frame)
		and frame.is_visible_in_tree()
		and (not gate.is_valid() or gate.call())
	)


func rows() -> Array[Control]:
	var result: Array[Control] = []
	if not is_instance_valid(column):
		return result
	for child: Node in column.get_children():
		if child is Control and (child as Control).visible:
			result.append(child as Control)
	return result


func refresh(_value: float = 0.0) -> void:
	if not is_instance_valid(scroll) or not is_instance_valid(column):
		return
	# 复合内容有自己的滚动拥有者；根级返回/入口仍是整行，样式不受交互门限制。
	_refresh_row_styles()
	_restore_departed()
	hold_hover()
	if not allowed():
		reset_pointer()
		up.hide()
		down.hide()
		return
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	# 直接赋值/原生ensure_visible也要吸附；真实末端可非整数pitch，保留最后整行。
	var limit: int = roundi(
		maxf(0.0, scroll.get_v_scroll_bar().max_value - scroll.get_v_scroll_bar().page)
	)
	if pitch > 0 and scroll.scroll_vertical < limit:
		var aligned: int = mini(limit, _snap(scroll.scroll_vertical))
		if aligned != scroll.scroll_vertical:
			scroll.scroll_vertical = aligned
	var area: Rect2 = scroll.get_global_rect().grow(0.05)
	for row: Control in rows():
		if not row.has_meta(&"whole_row_color"):
			row.set_meta(&"whole_row_color", row.modulate)
			row.set_meta(&"whole_row_mouse", row.mouse_filter)
		var color: Color = row.get_meta(&"whole_row_color")
		var mouse: int = row.get_meta(&"whole_row_mouse")
		if not area.encloses(row.get_global_rect()):
			color.a = 0.0
			mouse = Control.MOUSE_FILTER_IGNORE
			if row not in _faded:
				_faded.append(row)
		row.modulate = color
		row.mouse_filter = mouse
		for button: Button in _row_buttons(row):
			_plain_row(button)
			if not button.has_meta(&"frame_button_mouse"):
				button.set_meta(
					&"frame_button_mouse",
					row.get_meta(&"whole_row_mouse") if button == row else button.mouse_filter
				)
			var original_mouse: int = button.get_meta(&"frame_button_mouse")
			button.mouse_filter = original_mouse if color.a > 0 else Control.MOUSE_FILTER_IGNORE
			set_hit(button)
			if not button.focus_entered.is_connected(reveal.bind(row)):
				button.focus_entered.connect(reveal.bind(row))
	if is_instance_valid(footer):
		_plain_row(footer)
		set_hit(footer)
	for button: Button in extra_buttons:
		if is_instance_valid(button):
			_plain_row(button)
			set_hit(button)
	_refresh_hints()


## 首次进设施时“返回”还在列表里就被判成框外，迁出后若不还原会一直透明、点不到（本机截图 10-29）。
func _restore_departed() -> void:
	var kept: Array[Control] = []
	for row: Control in _faded:
		if not is_instance_valid(row):
			continue
		if row.get_parent() == column:
			kept.append(row)
			continue
		row.modulate = row.get_meta(&"whole_row_color", Color.WHITE)
		row.mouse_filter = row.get_meta(&"whole_row_mouse", row.mouse_filter)
		if row is Button and row.has_meta(&"frame_button_mouse"):
			row.mouse_filter = row.get_meta(&"frame_button_mouse")
	_faded = kept


## 6257374057：整行列表仅焦点画审定A框，普通/按压/禁用保留同边距纯文字。
func _plain_row(button: Button) -> void:
	_style_row(button)
	# 金底、羊皮纸列表和带框的返回钮都按焦点选中，不能用皮肤类型决定是否接鼠标。
	if button.has_meta(OWN_CLICK):
		return
	if not button.mouse_entered.is_connected(_hover_focus.bind(button)):
		button.mouse_entered.connect(_hover_focus.bind(button))
		button.mouse_exited.connect(_leave_hover.bind(button))


func _refresh_row_styles() -> void:
	# 只投影当前拥有者的直接按钮；不遍历复合子树、不接管其焦点或裁切。
	for row: Control in rows():
		if row is Button:
			_style_row(row as Button)
	if is_instance_valid(footer):
		_style_row(footer)
	for button: Button in extra_buttons:
		if is_instance_valid(button):
			_style_row(button)


func _style_row(button: Button) -> void:
	if button.theme_type_variation == &"HdFramedButton":
		# HD 带框按钮（返回等）自带四态框，不改成纯文字行。
		return
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var selected: MenuSelectionStyle = button.get_theme_stylebox(&"focus") as MenuSelectionStyle
	if selected == null:
		return
	var identity: int = selected.get_instance_id()
	if button.get_meta(&"plain_row_focus", 0) != identity:
		var empty: StyleBoxEmpty = StyleBoxEmpty.new()
		for side: int in 4:
			empty.set_content_margin(side, selected.get_content_margin(side))
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			button.add_theme_stylebox_override(state, empty)
		# RC-350：设置面板的行（SettingsRows）自己叠画名称与值，按钮自身整句文字各态都透明；
		# 不改它的禁用字色，否则全屏时灰显的“窗口尺寸”行会把整句透出来压在名称上。
		if not button.has_meta(&"settings_kind"):
			button.add_theme_color_override(&"font_disabled_color", UiSkin.disabled_ink())
		button.set_meta(&"plain_row_focus", identity)
		if not button.focus_entered.is_connected(_sync_hover_ink.bind(button)):
			button.focus_entered.connect(_sync_hover_ink.bind(button))
			button.focus_exited.connect(_sync_hover_ink.bind(button))
		_sync_hover_ink(button)


## RC-026：纯文字行的悬停、按下框是空的，只有取得焦点时才画选中条。鼠标停在没焦点的行上
## （菜单重建后鼠标未动、悬停暂不改焦点）时，字若仍按悬停色（选中条上的深字）画，暗底上几乎看不见，
## 设施菜单快照（HdMenuGhost）也会拍下这一帧。悬停、按下字色跟着焦点：有焦点用焦点色；
## 没焦点时用标题金（暗底上看得清、又与常态奶油色有别，不用白字）。
func _sync_hover_ink(button: Button) -> void:
	if not is_instance_valid(button):
		return
	var ink: Color = button.get_theme_color(&"font_color")
	if button.has_focus():
		ink = button.get_theme_color(&"font_focus_color")
	elif ink.a > 0.0 and ink != ParchmentSkin.INK:
		# RC-238：羊皮纸上保持深字；鼠标停在没有金条的行时，浅金字落在纸上看不清。
		ink = UiSkinHd.TITLE
	for state: StringName in [
		&"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"
	]:
		button.add_theme_color_override(state, ink)


## 行在静止的鼠标下换了位置（重建、滚动、键盘移动）后，要等鼠标再动才让悬停改焦点。
func hold_hover() -> void:
	_hover_live = false
	# 取同一条输入流的坐标。子视口转发事件时，系统光标位置不一定是最后一次移动的落点。
	_hover_anchor = _last_mouse
	if not _hover_anchor.is_finite() and is_inside_tree():
		_hover_anchor = get_viewport().get_mouse_position()


func _track_hover(event: InputEvent) -> void:
	if event is InputEventMouse:
		_last_mouse = (event as InputEventMouse).position
	if event is InputEventMouseMotion:
		if not MenuFocus.is_hover_motion(event):
			hold_hover()
			return
		if not _hover_anchor.is_finite():
			_hover_anchor = _last_mouse
		elif _last_mouse.distance_to(_hover_anchor) >= HOVER_SLOP and not _hover_live:
			_hover_live = true
			# 鼠标在行内动起来时 mouse_entered 不会再发：此刻就让鼠标下那一行取得焦点（画选中条）。
			# 跨行时由新行的 mouse_entered 接管，不先闪回刚离开的旧行。
			if is_instance_valid(_hovered) and _hovered.get_global_rect().has_point(_last_mouse):
				_hover_focus(_hovered)
	elif event is InputEventMouseButton:
		hold_hover()
	elif (
		(
			event is InputEventKey
			or event is InputEventJoypadButton
			or event is InputEventJoypadMotion
		)
		and event.is_pressed()
	):
		hold_hover()


func _leave_hover(button: Button) -> void:
	if _hovered == button:
		_hovered = null


func _hover_focus(button: Button) -> void:
	_hovered = button
	if (
		_hover_live
		and allowed()
		and button.focus_mode != Control.FOCUS_NONE
		and MenuFocus.can_hover(button)
	):
		button.grab_focus()


func set_hit(button: Button) -> void:
	var rect: Rect2 = button.get_global_rect()
	var hot: Vector2 = rect.size.max(Vector2.ONE * 44 * UiScale.device_factor)
	# 无需扩张的轴保持原起点，避免中心减半在分数像素下产生微小内缩。
	var padding: Vector2 = (hot - rect.size) * 0.5
	button.set_meta(&"facility_hit_rect", Rect2(rect.position - padding, hot))


func _row_buttons(row: Control) -> Array[Button]:
	var result: Array[Button] = []
	if row is Button:
		result.append(row as Button)
	else:
		for child: Node in row.find_children("*", "Button", true, false):
			result.append(child as Button)
	return result


func _refresh_hints() -> void:
	var rect: Rect2 = frame.get_global_rect()
	var hot: float = maxf(44 * UiScale.device_factor, 44 * visual_scale)
	var border: StyleBox = frame.get_theme_stylebox(&"panel")
	var top: float = border.get_content_margin(SIDE_TOP) if border != null else 0.0
	var bottom: float = border.get_content_margin(SIDE_BOTTOM) if border != null else 0.0
	var upper_edge: float = top * 0.5
	var lower_edge: float = bottom * 0.5
	if border is StyleBoxTexture:
		upper_edge = (border as StyleBoxTexture).get_texture_margin(SIDE_TOP) * 0.5
		lower_edge = (border as StyleBoxTexture).get_texture_margin(SIDE_BOTTOM) * 0.5
		if border.has_meta(&"rivet_edge"):
			# 羊皮纸的九宫格边距含四角花饰，比外框宽得多；铆钉钉在外框线上。
			upper_edge = border.get_meta(&"rivet_edge")
			lower_edge = upper_edge
	var overflowing: bool = column.size.y > scroll.size.y + 0.05
	for button: FacilityScrollHint in [up, down]:
		button.visible = allowed() and overflowing
		var is_down: bool = button == down
		var enabled: bool = (
			scroll.scroll_vertical + scroll.size.y < column.size.y - 0.05
			if is_down
			else scroll.scroll_vertical > 0
		)
		var point: Vector2 = Vector2(
			rect.position.x, rect.end.y - bottom if is_down else rect.position.y + top - hot
		)
		var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
		var hit_size: Vector2 = Vector2(minf(rect.size.x, safe.size.x), hot)
		# 44pt触点可大于边框；贴图独立钉在九宫格边缘，不能跟着热区中心跑出框体。
		var image_center: Vector2 = Vector2(
			rect.get_center().x,
			rect.end.y - lower_edge if is_down else rect.position.y + upper_edge
		)
		var half_image: Vector2 = FacilityScrollHint.SLOT_SIZE * visual_scale * 0.5
		# 通常钉在原框体；只有贴图将被屏幕裁切时才向内限位。
		image_center = image_center.clamp(safe.position + half_image, safe.end - half_image)
		point.x = clampf(point.x, safe.position.x, safe.end.x - hit_size.x)
		point.y = clampf(point.y, safe.position.y, safe.end.y - hit_size.y)
		# RCW-0263 / RCW-0264：高 DPI 或高界面缩放下透明翻页热区不得侵入页脚、页签或同面板其他按钮。
		var clipped: Rect2 = _avoid_external_buttons(Rect2(point, hit_size), is_down)
		button.project(
			art,
			Rect2(to_local(clipped.position), clipped.size),
			visual_scale,
			enabled,
			to_local(image_center)
		)
		set_hit(button)


func _avoid_external_buttons(area: Rect2, is_down: bool) -> Rect2:
	var top_limit: float = area.position.y
	var bottom_limit: float = area.end.y
	for other: BaseButton in _external_buttons():
		if not other.is_visible_in_tree():
			continue
		var box: Rect2 = other.get_global_rect()
		if box.end.x <= area.position.x or box.position.x >= area.end.x:
			continue
		if is_down and box.position.y >= top_limit:
			bottom_limit = minf(bottom_limit, box.position.y)
		elif not is_down and box.end.y <= bottom_limit:
			top_limit = maxf(top_limit, box.end.y)
	var height: float = maxf(0.0, bottom_limit - top_limit)
	return Rect2(area.position.x, top_limit, area.size.x, height)


func _external_buttons() -> Array[BaseButton]:
	var external: Array[BaseButton] = []
	if is_instance_valid(footer):
		external.append(footer)
	for extra: Button in extra_buttons:
		if is_instance_valid(extra) and not external.has(extra):
			external.append(extra)
	var owner: Node = get_parent()
	if owner is Control:
		_collect_external_buttons(owner as Control, external)
	return external


func _collect_external_buttons(root: Control, out: Array[BaseButton]) -> void:
	for child: Node in root.get_children():
		if child == self or child == scroll or child == up or child == down:
			continue
		if child is Control and (child as Control).top_level:
			continue
		if child is BaseButton:
			var button: BaseButton = child as BaseButton
			if button.mouse_filter != Control.MOUSE_FILTER_IGNORE and not out.has(button):
				out.append(button)
		if child is Control:
			_collect_external_buttons(child as Control, out)


func _anchors() -> Array[int]:
	var result: Array[int] = [0]
	for row: Control in rows():
		var value: int = maxi(0, roundi(row.position.y))
		if not result.has(value):
			result.append(value)
	result.sort()
	return result


func _snap(value: float) -> int:
	if pitch > 0:
		return roundi(value / pitch) * pitch
	var nearest: int = 0
	for anchor: int in _anchors():
		if absf(anchor - value) < absf(nearest - value):
			nearest = anchor
	return nearest


func turn_page(direction: int) -> void:
	if not allowed():
		return
	if page_handler.is_valid():
		page_handler.call(direction)
		return
	scroll.scroll_vertical = _snap(scroll.scroll_vertical + direction * scroll.size.y)
	refresh.call_deferred()


## 延迟队列只携带实例ID，行重建/释放后不会在typed参数转换阶段先报引擎错。
## 只露出最后要求的那一行（RC-391：同帧翻几页时，先排的旧页首行会把滚动拉回上一页）。
func reveal_later(row: Control) -> void:
	if is_instance_valid(row):
		_reveal_id = row.get_instance_id()
		_reveal_instance.call_deferred(_reveal_id)


func _reveal_instance(row_id: int) -> void:
	if row_id != _reveal_id:
		return
	var row: Control = instance_from_id(row_id) as Control
	if is_instance_valid(row):
		reveal(row)


func reveal(row: Control) -> void:
	if not allowed() or not is_instance_valid(row) or row.get_parent() != column:
		return
	var lower: float = row.position.y + row.size.y - scroll.size.y
	if row.position.y < scroll.scroll_vertical:
		scroll.scroll_vertical = roundi(row.position.y)
	elif lower > scroll.scroll_vertical:
		for anchor: int in _anchors():
			if anchor >= lower - 0.05:
				scroll.scroll_vertical = anchor
				break
	refresh.call_deferred()


func _geometry_changed() -> void:
	if not allowed():
		refresh()
		return
	var focus: Control = get_viewport().gui_get_focus_owner()
	if is_instance_valid(focus) and focus.get_parent() == column:
		reveal(focus)
	refresh()


func _input(event: InputEvent) -> void:
	# pressed可同步重建并移出本节点；先保存viewport，禁止回树查询悬空宿主。
	var viewport: Viewport = get_viewport()
	if handle_event(event):
		if is_instance_valid(viewport):
			viewport.set_input_as_handled()


func handle_event(event: InputEvent) -> bool:
	if not allowed():
		reset_pointer()
		return false
	# GameUi 关闭了本节点的 _input 并直接转发到这里，两条输入路径都要更新悬停。
	_track_hover(event)
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		return _touch(touch)
	if event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event as InputEventScreenDrag
		return _drag(drag.position, drag.index)
	if event is InputEventMouseButton:
		return _mouse_button(event as InputEventMouseButton)
	if event is InputEventMouseMotion:
		return _mouse_motion(event as InputEventMouseMotion)
	return RivetInput.jump_key(event) and _jump(event)


## RC-392：Home／End、LT／RT 跳到首末（与 RivetPager 一致），焦点跟到露出的第一行。
## 放得下、焦点在列表外（如编辑框、上层窗口）或这个键已绑给别的操作时不接。
func _jump(event: InputEvent) -> bool:
	var focus: Control = get_viewport().gui_get_focus_owner()
	if not up.visible or (focus != null and not _owns_focus(focus)):
		return false
	for action: StringName in GameInputActions.MENU_KEYS:
		if GameInputActions.matches(event, action):
			return false
	var side: int = _keys.jump(event)
	if side == 0:
		return false
	if page_handler.is_valid():
		page_handler.call(side * maxi(1, column.get_child_count()))
		return true
	var bar: ScrollBar = scroll.get_v_scroll_bar()
	scroll.scroll_vertical = 0 if side < 0 else roundi(maxf(0.0, bar.max_value - bar.page))
	for row: Control in rows():
		var top: float = row.position.y - scroll.scroll_vertical
		if top >= -0.5 and top + row.size.y <= scroll.size.y + 0.5:
			var target: Button = row as Button
			if target != null and not target.disabled and target.focus_mode != Control.FOCUS_NONE:
				target.grab_focus()
				break
	refresh()
	return true


func _owns_focus(focus: Control) -> bool:
	return column.is_ancestor_of(focus) or focus == footer or focus in extra_buttons


func _hint_pressed(direction: int) -> void:
	if _keys.click_turns():
		turn_page(direction)


func _process(delta: float) -> void:
	if not is_instance_valid(up) or not allowed():
		return
	var direction: int = _keys.held_turn(delta, up, down)
	if direction != 0:
		turn_page(direction)


func _mouse_button(mouse: InputEventMouseButton) -> bool:
	if mouse.pressed and scroll.get_global_rect().has_point(mouse.position):
		if (
			GameInputActions.pressed(mouse, &"app_scroll_up")
			or GameInputActions.pressed(mouse, &"app_scroll_down")
		):
			var step: int = pitch if pitch > 0 else _first_height()
			var direction: int = -1 if GameInputActions.pressed(mouse, &"app_scroll_up") else 1
			if wheel_pages:
				turn_page(direction)
			else:
				scroll.scroll_vertical = _snap(scroll.scroll_vertical + direction * step)
			refresh()
			return true
	if mouse.button_index == MOUSE_BUTTON_LEFT:
		if mouse.canceled and _pointer == -2:
			reset_pointer()
			return true
		return _point(mouse.position, mouse.pressed, -2)
	return false


func _mouse_motion(motion: InputEventMouseMotion) -> bool:
	if not motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if _pointer == -2:
			reset_pointer()
		return false
	return _drag(motion.position, -2)


func _touch(touch: InputEventScreenTouch) -> bool:
	if touch.canceled:
		if touch.index == _pointer:
			reset_pointer()
		return true
	return _point(touch.position, touch.pressed, touch.index)


func _first_height() -> int:
	var values: Array[Control] = rows()
	return maxi(1, roundi(values[0].size.y)) if not values.is_empty() else 1


func _point(point: Vector2, pressed: bool, pointer: int) -> bool:
	if pressed:
		return _begin_point(point, pointer)
	if pointer != _pointer:
		return false
	if not _dragged and point.distance_to(_start) > 6 * UiScale.device_factor:
		if page_handler.is_valid():
			var delta: Vector2 = point - _start
			InputDiag.note("scroll", "release_moved_paging delta=%s" % delta.round())
			reset_pointer()
			if absf(delta.y) >= UiScale.px(40) and absf(delta.y) > absf(delta.x):
				turn_page(-1 if delta.y > 0 else 1)
				return true
			return false
		_drag(point, pointer)
	_pointer = -1
	var selected: Button = _pressed
	MenuPress.end(selected)
	var refused: Button = _refused
	_pressed = null
	_refused = null
	var released_on: Button = button_at(point)
	var fire: bool = not _dragged and is_instance_valid(selected) and released_on == selected
	(
		InputDiag
		. note(
			"scroll",
			(
				"release pressed=%s released_on=%s dragged=%s fire=%s"
				% [
					InputDiag.describe(selected if is_instance_valid(selected) else null),
					InputDiag.describe(released_on),
					_dragged,
					fire,
				]
			)
		)
	)
	if fire:
		selected.grab_focus()
		selected.pressed.emit()
	elif not _dragged and is_instance_valid(refused) and button_at(point, true) == refused:
		DisabledHint.refuse(refused)
	return true


func _begin_point(point: Vector2, pointer: int) -> bool:
	if _pointer != -1:
		InputDiag.note("scroll", "press_swallowed pointer_busy=%d" % _pointer)
		return true
	# 铆扣仍走原生Button；不能抢走其按下/松开。
	for hint: Button in [up, down]:
		if hint.visible and not hint.disabled and hint.get_global_rect().has_point(point):
			return false
	var candidate: Button = button_at(point)
	if candidate != null and _owns_click(candidate, point):
		return false
	# 滑条/编辑框保留原生拖动，不转成列表拖滚。
	if candidate == null:
		for child: Node in column.find_children("*", "Control", true, false):
			if (
				(child is Slider or child is LineEdit or child is SpinBox)
				and (child as Control).get_global_rect().has_point(point)
			):
				return false
	if candidate == null and not scroll.get_global_rect().has_point(point):
		return false
	InputDiag.note("scroll", "press_taken candidate=%s" % InputDiag.describe(candidate))
	_pressed = candidate
	MenuPress.begin(candidate)
	_refused = button_at(point, true) if candidate == null else null
	_pointer = pointer
	_start = point
	_scroll_start = scroll.scroll_vertical
	_dragged = false
	return true


## RC-279：行里自己接点击的部件（设置行的 ◁ ▷、标了 own_click 的进度条）走原生输入；
## 否则按下被列表接走，松开时整行 pressed，◁ 反而成了“加一档”。
func _owns_click(row: Button, point: Vector2) -> bool:
	for child: Node in row.find_children("*", "Control", true, false):
		var part: Control = child as Control
		var button: BaseButton = part as BaseButton
		var active: bool = (button != null and not button.disabled) or part.has_meta(OWN_CLICK)
		if (
			active
			and part.mouse_filter == Control.MOUSE_FILTER_STOP
			and part.is_visible_in_tree()
			and part.get_global_rect().has_point(point)
		):
			return true
	return false


func _drag(point: Vector2, pointer: int) -> bool:
	if pointer != _pointer:
		return false
	if point.distance_to(_start) > 6 * UiScale.device_factor:
		MenuPress.end(_pressed)
		_dragged = true
	scroll.scroll_vertical = _snap(_scroll_start - (point.y - _start.y))
	refresh()
	return true


## refused 为真时只找灰项。
func button_at(point: Vector2, refused: bool = false) -> Button:
	for hint: Button in [up, down]:
		if hint.visible and not hint.disabled and hint.get_global_rect().has_point(point):
			return null
	var nearest: Button
	var distance: float = INF
	# RC-426：落在某个按钮自身矩形里的点只归这个按钮（灰项也算）。可点区按 44×设备倍率撑大后
	# （高 DPI 下远高于 1280 档行高）会盖过邻行；只在行间空隙里才按扩张区就近取。
	var exact: Button
	var candidates: Array[Control] = rows()
	if is_instance_valid(footer):
		candidates.append(footer)
	for button: Button in extra_buttons:
		if is_instance_valid(button):
			candidates.append(button)
	for row: Control in candidates:
		if row.modulate.a == 0:
			continue
		var external: bool = row == footer or (row is Button and row in extra_buttons)
		var clip: Rect2 = frame.get_global_rect() if external else scroll.get_global_rect()
		if row is Button and row in extra_buttons and is_instance_valid(extra_buttons_frame):
			clip = extra_buttons_frame.get_global_rect()
		if not clip.grow(0.05).encloses(row.get_global_rect()):
			continue
		for button: Button in _row_buttons(row):
			if not button.is_visible_in_tree() or button.modulate.a == 0:
				continue
			if exact == null and button.get_global_rect().has_point(point):
				exact = button
			if button.disabled != refused:
				continue
			var rect: Rect2 = button.get_meta(&"facility_hit_rect", button.get_global_rect())
			var candidate: float = button.get_global_rect().get_center().distance_squared_to(point)
			if rect.has_point(point) and candidate < distance:
				nearest = button
				distance = candidate
	if exact != null:
		return exact if exact.disabled == refused else null
	return nearest
