# 新游戏出航确认卡（A4③，定稿帧 新-05/06/07，用户 2026-11-14；流程见 docs/architecture/new-game-flow.md §2.4）：
# 选主角确认后盖在选主角画面上（背后压暗）。居中羊皮纸卡：红蜡封、原版问句“可以了吗？”作标题、方框头像、
# 全名（随输入变）、国旗＋“国籍 · 出发港出发”、名与姓两栏预填可改、一行说明、“出航”金钮与“重选主角”木钮。
# 输入框取焦点时描金框并在框内右端显示“已输入／上限”；字库缺字时描红框、说明行换成警示纸签、“出航”禁用。
# 本控件只收集答案；由 HeroSelectView 按规则层顺序依次回答五问。
# 坐标按 1920×1080 设计稿，由宿主传入原点与缩放。
class_name DeparturePanel
extends Control

## “出航”：两段名字已按规则过滤（空串表示保留原名）。
signal depart(first: String, last: String)
signal reselect

const CARD: Rect2 = Rect2(552, 282, 816, 556)
const SEAL: Rect2 = Rect2(915, 236, 90, 90)
const TITLE: Rect2 = Rect2(592, 338, 736, 56)
const FACE: Rect2 = Rect2(620, 410, 172, 172)
const NAME: Rect2 = Rect2(830, 434, 500, 56)
const FLAG: Rect2 = Rect2(830, 503, 40, 28)
const ORIGIN: Rect2 = Rect2(882, 494, 448, 46)
const CAPTION_X: Array[float] = [830.0, 1090.0]
const FIELD_X: Array[float] = [900.0, 1160.0]
const FIELD: Rect2 = Rect2(0, 562, 170, 60)
const CAPTION_WIDTH: float = 60.0
const HINT: Rect2 = Rect2(592, 644, 736, 44)
const BUTTON: Vector2 = Vector2(250, 58)
const BUTTON_X: Array[float] = [685.0, 985.0]
const BUTTON_Y: float = 735.0
const FOCUS_RING: Color = Color("c9993a")
const WARN_RING: Color = Color("b23a2a")

var go: Button
var back: Button
var labeler: Callable
## 字库检查：宿主 GameUi.missing_glyphs；没有时不检查。
var missing_glyphs: Callable
var limit: int = NewGameFlow.NAME_CHARACTER_LIMIT
var _art: ArtResolver
var _dressed: float = 0.0
var _scale: float = 1.0
var _origin_at: Vector2 = Vector2.ZERO
var _defaults: Array[String] = ["", ""]
var _joiner: String = ""
var _bad: int = -1
var _dim: ColorRect
var _panel: PanelContainer
var _seal: TextureRect
var _title: Label
var _slot: TextureRect
var _face: TextureRect
var _name: Label
var _flag: TextureRect
var _origin: Label
var _captions: Array[Label] = []
var _edits: Array[LineEdit] = []
var _rings: Array[Panel] = []
var _counts: Array[Label] = []
var _status: Label
var _warn: PanelContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.45)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_seal = _texture(TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	_title = _label(HORIZONTAL_ALIGNMENT_CENTER)
	_slot = _texture(TextureRect.STRETCH_SCALE)
	_face = _texture(TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	_name = _label()
	_flag = _texture(TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	_origin = _label()
	for part: int in 2:
		_captions.append(_label())
		_add_edit(part)
	_status = _label(HORIZONTAL_ALIGNMENT_CENTER)
	go = _button(_go)
	back = _button(reselect.emit)
	# 引擎自带的方向键焦点导航也只在面板内走，不落到底下选主角画面的按钮上。
	_link(_edits[0], _edits[0], _edits[1], _edits[0], _edits[0])
	_link(_edits[1], _edits[0], go, _edits[1], _edits[1])
	_link(go, _edits[1], go, back, back)
	_link(back, _edits[1], back, go, go)
	hide()


func set_art(art: ArtResolver) -> void:
	_art = art
	_dressed = 0.0
	_seal.texture = UiSkinHd.texture(art, "commission.seal.story")
	_slot.texture = UiSkinHd.texture(art, "portrait.frame_square")


## 打开面板：预填当前名、姓，焦点放在“出航”（手柄按 A 即用默认名出航）。
func open(profile: HeroProfile) -> void:
	_face.texture = UiSkinHd.hero_face(_art, profile.id) if _art != null else null
	_flag.texture = (
		UiSkinHd.texture(_art, "flag." + profile.nation_key)
		if _art != null and not profile.nation_key.is_empty()
		else null
	)
	_title.text = _text(TextRef.ui("new_game.hero_confirm"))
	_origin.text = _text(TextRef.ui("new_game.depart.origin", [profile.nation, profile.port]))
	_defaults = [profile.first_name, profile.last_name]
	_joiner = _joiner_of(profile)
	for part: int in 2:
		_captions[part].text = _text(TextRef.ui("new_game.depart.%s" % ["first", "last"][part]))
		_edits[part].text = _defaults[part].left(limit)
	_status.text = _text(TextRef.ui("new_game.depart.hint", [limit]))
	go.text = _text(TextRef.ui("new_game.depart.go"))
	back.text = _text(TextRef.ui("new_game.depart.reselect"))
	show()
	_check()
	go.grab_focus()
	_mark()


func edits() -> Array[LineEdit]:
	return _edits


## 当前挂着的警示（缺字提示）；没有时为空串。
func warning() -> String:
	if not is_instance_valid(_warn):
		return ""
	var text: Label = _warn.get_child(0) as Label
	return text.text if text != null else ""


## 上下在名、姓、按钮之间移动；左右只在按钮间切换（输入框里的左右留给光标）。
func handle_input(event: InputEvent) -> bool:
	var focus: Control = get_viewport().gui_get_focus_owner()
	var order: Array[Control] = [_edits[0], _edits[1], go]
	# GameUi 在原生控件之前截走菜单键（含回车），输入框里的回车要在这里接住：名 → 姓 → “出航”。
	var editing: int = _edits.find(focus as LineEdit) if focus is LineEdit else -1
	if editing >= 0 and GameInputActions.pressed(event, &"app_confirm"):
		_submitted("", editing)
		return true
	# 输入框里的取消键只退出输入框（打字时按 Esc 收输入法很常见），再按一次才是“重选主角”。
	if editing >= 0 and GameInputActions.pressed(event, &"app_cancel"):
		_edits[editing].unedit()
		go.grab_focus()
		return true
	for action: StringName in [&"app_up", &"app_down"]:
		if GameInputActions.pressed(event, action, true):
			var at: int = order.find(go if focus == back else focus)
			var step: int = -1 if action == &"app_up" else 1
			var next: Control = order[clampi(at + step, 0, order.size() - 1) if at >= 0 else 2]
			_focus(next)
			return true
	if focus in [go, back]:
		for action: StringName in [&"app_left", &"app_right"]:
			if GameInputActions.pressed(event, action, true):
				(back if focus == go else go).grab_focus()
				return true
	return false


func layout(origin: Vector2, scale: float) -> void:
	_origin_at = origin
	_scale = scale
	_dim.position = Vector2.ZERO
	_dim.size = get_viewport_rect().size
	_dress()
	_place(_panel, CARD)
	_place(_seal, SEAL)
	_place(_title, TITLE)
	_place(_slot, FACE)
	_place(_face, FACE.grow(-FACE.size.x * 0.09))
	_place(_name, NAME)
	_place(_flag, FLAG)
	_place(_origin, ORIGIN if _flag.texture != null else ORIGIN.grow_side(SIDE_LEFT, 52))
	_ink(_title, 36, ParchmentSkin.INK, true)
	_ink(_name, 38, ParchmentSkin.INK, true)
	_ink(_origin, 26, ParchmentSkin.MUTED)
	for part: int in 2:
		var caption: Rect2 = Rect2(CAPTION_X[part], FIELD.position.y, CAPTION_WIDTH, FIELD.size.y)
		_place(_captions[part], caption)
		_ink(_captions[part], 28, ParchmentSkin.MUTED)
		_place(_edits[part], Rect2(Vector2(FIELD_X[part], FIELD.position.y), FIELD.size))
		_rings[part].size = _edits[part].size
		_ink(_counts[part], 20, ParchmentSkin.MUTED)
		_counts[part].size = _edits[part].size - Vector2(14 * scale, 0)
	_place(_status, HINT)
	_ink(_status, 21, ParchmentSkin.MUTED)
	for index: int in 2:
		var button: Button = [go, back][index]
		_place(button, Rect2(Vector2(BUTTON_X[index], BUTTON_Y), BUTTON))
	_mark()


## 每段过滤控制字符、去首尾空白、截到上限；未改动的预填值按空提交（保留原名，中文 35935）。
## 字库缺字时拦下、提示并把焦点放回该栏，不出航。
func _go() -> void:
	_check()
	if _bad >= 0:
		NameText.focus(_edits[_bad])
		return
	var names: Array[String] = []
	for part: int in 2:
		var value: String = _value(part)
		names.append("" if value == _defaults[part].left(limit) else value)
	depart.emit(names[0], names[1])


func _value(part: int) -> String:
	return NameText.trim(NameText.printable(_edits[part].text).left(limit))


## 重新检查两栏：全名随输入变；有字库里没有的字时记下出错的一栏，“出航”禁用，框下挂警示纸签。
func _check() -> void:
	var parts: Array[String] = []
	var missing: String = ""
	_bad = -1
	for part: int in 2:
		var value: String = _value(part)
		parts.append(value if not value.is_empty() else _defaults[part])
		var lacks: String = missing_glyphs.call(value) if missing_glyphs.is_valid() else ""
		if not lacks.is_empty() and _bad < 0:
			_bad = part
			missing = lacks
	_name.text = parts[0] + _joiner + parts[1]
	go.disabled = _bad >= 0
	if is_instance_valid(_warn):
		_warn.queue_free()
		_warn = null
	if _bad >= 0:
		_warn = HdWidgets.tag(
			self, _art, _text(TextRef.ui("name.missing_glyph", [missing])), &"warn", _scale
		)
	_mark()


## 全名里名与姓之间的间隔号：取自规则层给的全名，取不出时不加。
func _joiner_of(profile: HeroProfile) -> String:
	var full: String = profile.full_name
	if full.begins_with(profile.first_name) and full.ends_with(profile.last_name):
		var between: int = full.length() - profile.first_name.length() - profile.last_name.length()
		if between >= 0:
			return full.substr(profile.first_name.length(), between)
	return ""


## 输入框的描边与计数：出错的一栏描红，取焦点的一栏描金并显示“已输入／上限”；警示纸签挂在出错一栏下面。
func _mark() -> void:
	var focus: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	for part: int in _edits.size():
		var edit: LineEdit = _edits[part]
		var focused: bool = focus == edit
		var ring: Panel = _rings[part]
		ring.visible = focused or part == _bad
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.draw_center = false
		style.border_color = WARN_RING if part == _bad else FOCUS_RING
		style.set_border_width_all(maxi(2, roundi(3 * _scale)))
		style.set_corner_radius_all(roundi(3 * _scale))
		ring.add_theme_stylebox_override(&"panel", style)
		_counts[part].visible = focused
		_counts[part].text = "%d／%d" % [edit.text.length(), limit]
	# 警示签占说明行的位置、居中；说明行此时收起，两者不叠（主导 11-15）。
	_status.visible = not is_instance_valid(_warn)
	if not is_instance_valid(_warn):
		return
	_warn.reset_size()
	var row: Rect2 = Rect2(_origin_at + HINT.position * _scale, HINT.size * _scale)
	var under: float = _edits[0].position.y + _edits[0].size.y + 6.0 * _scale
	_warn.position = Vector2(
		row.get_center().x - _warn.size.x * 0.5,
		maxf(under, row.get_center().y - _warn.size.y * 0.5)
	)


## 羊皮纸切图按当前倍率换一次（倍率或素材变了才重做）。
func _dress() -> void:
	if _art == null or is_equal_approx(_dressed, _scale):
		return
	_dressed = _scale
	_panel.add_theme_stylebox_override(&"panel", HdPaper.panel(_art, _scale, Vector2.ZERO))
	var size: int = TextFit.font_size(28, _scale)
	for edit: LineEdit in _edits:
		var box: StyleBoxTexture = HdPaper.nine(_art, "parchment.field", HdPaper.PANEL, _scale)
		box.content_margin_left = 16 * _scale
		box.content_margin_right = 16 * _scale
		box.content_margin_top = 0
		box.content_margin_bottom = 0
		for state: StringName in [&"normal", &"focus", &"read_only"]:
			edit.add_theme_stylebox_override(state, box)
		edit.add_theme_font_override(&"font", UiSkinHd.font(true))
		edit.add_theme_font_size_override(&"font_size", size)
		edit.set_meta(&"ui_logical_font", size / UiScale.factor)
		for key: StringName in [&"font_color", &"caret_color", &"font_uneditable_color"]:
			edit.add_theme_color_override(key, ParchmentSkin.INK)
		edit.add_theme_color_override(&"selection_color", Color(ParchmentSkin.MUTED, 0.35))
	ParchmentSkin.button(go, _art, "primary", size)
	ParchmentSkin.button(back, _art, "step", size)
	for button: Button in [go, back]:
		button.set_meta(&"ui_logical_font", size / UiScale.factor)
	if is_instance_valid(_warn):
		_check()


func _filter(value: String, edit: LineEdit) -> void:
	var filtered: String = NameText.printable(value)
	if filtered != value:
		edit.text = filtered.left(limit)
		edit.caret_column = edit.text.length()
	_check()


## 输入框里按回车：名 → 姓 → “出航”，不直接出航，免得输入法确认字时误提交。
func _submitted(_value_text: String, part: int) -> void:
	get_viewport().set_input_as_handled()
	var next: Control = _edits[1] if part == 0 else go
	_focus(next)


## RC-305：方向键、回车还按着时移进输入框，LineEdit 不自动进编辑，要显式进编辑才能直接打字。
func _focus(target: Control) -> void:
	if target is LineEdit:
		NameText.focus(target as LineEdit)
	else:
		target.grab_focus()


func _link(control: Control, up: Control, down: Control, left: Control, right: Control) -> void:
	control.focus_neighbor_top = control.get_path_to(up)
	control.focus_neighbor_bottom = control.get_path_to(down)
	control.focus_neighbor_left = control.get_path_to(left)
	control.focus_neighbor_right = control.get_path_to(right)
	control.focus_next = control.get_path_to(down)
	control.focus_previous = control.get_path_to(up)


func _place(control: Control, rect: Rect2) -> void:
	control.position = _origin_at + rect.position * _scale
	control.size = rect.size * _scale


func _ink(label: Label, design: int, color: Color, bold: bool = false) -> void:
	var pixels: int = TextFit.font_size(design, _scale)
	ParchmentSkin.text(label, color, pixels, bold)
	label.set_meta(&"ui_logical_font", pixels / UiScale.factor)


func _add_edit(part: int) -> void:
	var edit: LineEdit = LineEdit.new()
	edit.max_length = limit
	edit.text_changed.connect(_filter.bind(edit))
	edit.text_submitted.connect(_submitted.bind(part))
	edit.focus_entered.connect(_mark)
	edit.focus_exited.connect(_mark)
	add_child(edit)
	_edits.append(edit)
	var ring: Panel = Panel.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.hide()
	edit.add_child(ring)
	_rings.append(ring)
	var count: Label = Label.new()
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count.hide()
	edit.add_child(count)
	_counts.append(count)


func _label(alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label: Label = Label.new()
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(label)
	return label


func _texture(stretch: TextureRect.StretchMode) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = stretch
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	return rect


func _button(callback: Callable) -> Button:
	var button: Button = Button.new()
	button.theme_type_variation = &"HdFramedButton"
	button.clip_text = true
	MenuFocus.follow_pointer(button)
	button.pressed.connect(callback)
	add_child(button)
	return button


func _text(ref: TextRef) -> String:
	if labeler.is_valid():
		var shown: String = labeler.call(ref)
		return shown
	return String(ref.id)
