# K15 表现层 · 回想画廊（#220，DEC-STORY-MODERN）。现代界面，从标题菜单的“回想”入口打开。
# 按主角分组列出 A 级事件：已解锁显示标题和场景预览，未解锁以封蜡遮住。确认后独立重看
# （StoryReplay），结束或跳过后回到画廊，焦点回到该事件。不回答标题菜单、不进规则、不碰随机。
# 输入一律走 GameInputActions：方向键/十字键移动焦点，确认动作选择，app_cancel 返回；
# 触屏直接点按钮（最小 44pt），“返回”按钮保证只用触屏也能离开。
class_name StoryGallery
extends PanelContainer

signal closed
signal ui_sound(kind: StringName)

const SystemPage = preload("res://game/ui/system_page.gd")
## 画廊组名与已有美术键的关联。新组没有像章时只显示组名和场景。
const FACES: Dictionary[String, StringName] = {
	"joao": &"original:person:0",
	"catalina": &"original:person:1",
	"otto": &"original:person:2",
	"ernst": &"original:person:3",
	"pieter": &"original:person:4",
	"al": &"original:person:5",
}
const SPREAD: Vector2 = Vector2(1490, 786)

var catalog: StoryGalleryCatalog = StoryGalleryCatalog.new()
var store: StoryGalleryStore
var replay: StoryReplay
var text_service: TextService
## 当前列出的事件按钮：事件键 → 按钮（未解锁的按钮禁用）。
var buttons: Dictionary[String, Button] = {}
var back_button: Button
var _scroll: ScrollContainer
var _column: VBoxContainer
var _frame_scroll: FrameScrollController
var _last_event: String = ""
var _area: Rect2
var _k: float
var _art: ArtResolver
var _canvas: Control
var _preview: TextureRect
var _medal: DialogMedallion
var _caption: Label
var _hero: Label
var _replay_button: Button
var _hints: HdKeyHints


func _init() -> void:
	name = "StoryGallery"


func _ready() -> void:
	GameInputActions.ensure()
	hide()


## 组合根注入：解锁记录、重看播放器（自带独立演出层）与文字服务。
func setup(unlocks: StoryGalleryStore, player: StoryReplay) -> void:
	store = unlocks
	replay = player
	replay.store = unlocks


## 打开画廊：每次重新扫描描述文件，清单随文件增减变化。
func open(text: TextService) -> void:
	text_service = text
	if replay != null:
		replay.text_service = text
	if not _area.has_area():
		fit_area(DisplayLayout.safe_rect(get_viewport().get_visible_rect().size))
	_build()
	show()
	_focus_default()


## 是否占用输入：画廊可见或正在重看。
func is_busy() -> bool:
	return visible or (replay != null and replay.playing)


## 关闭画廊（重看中先结束重看）。
func close() -> void:
	if replay != null and replay.playing:
		replay.request_skip()
		return
	if not visible:
		return
	hide()
	closed.emit()


## Android 返回键：重看中等于跳过，画廊中等于返回。
func handle_back() -> void:
	ui_sound.emit(&"cancel")
	close()


## 选中一个已解锁事件：隐藏画廊，独立重看，结束后回到画廊。
func play(event_key: String) -> void:
	if replay == null or replay.playing or store == null or not store.is_unlocked(event_key):
		return
	var description: StoryPresentation = catalog.description(event_key)
	if description == null:
		return
	_last_event = event_key
	ui_sound.emit(&"confirm")
	hide()
	await replay.play(description)
	_build()
	show()
	_focus_default()


func fit_area(area: Rect2) -> void:
	position = area.position
	size = area.size
	if _area == area and is_equal_approx(_k, _scale_for(area)):
		return
	_area = area
	if visible and is_instance_valid(_canvas):
		_build()
		_focus_default()


func _scale_for(area: Rect2) -> float:
	return minf(UiScale.factor / 1.5, minf(area.size.x / 1560.0, area.size.y / 960.0))


func _label(ref: TextRef) -> String:
	return text_service.plain(ref) if text_service != null else String(ref.id)


func _build() -> void:
	for old: Node in get_children():
		remove_child(old)
		old.queue_free()
	buttons.clear()
	_k = _scale_for(_area)
	if _art == null:
		_art = HdMenuLayout.art if HdMenuLayout.art != null else ArtResolver.new()
	var shade: StyleBoxFlat = StyleBoxFlat.new()
	shade.bg_color = Color(0, 0, 0, 0.5)
	add_theme_stylebox_override(&"panel", shade)
	var layer: Control = Control.new()
	add_child(layer)
	_canvas = Control.new()
	_canvas.size = SPREAD * _k
	_canvas.position = ((_area.size - _canvas.size) * 0.5).round()
	_canvas.position.y = minf(_canvas.position.y, _area.size.y - _canvas.size.y - 104 * _k)
	layer.add_child(_canvas)
	_paper("ListPaper", Rect2(0, 0, 474, 786))
	_paper("ScenePaper", Rect2(502, 0, 988, 786))
	var title: Label = Label.new()
	title.text = _label(TextRef.ui("gallery.title"))
	SystemPage.title(title, _art, _k)
	_put(title, Rect2(17, -26, 440, 80))
	var rule: Control = HdWidgets.rule(_canvas, _art, _k)
	rule.position = Vector2(38, 654) * _k
	rule.size.x = 398 * _k
	back_button = HdWidgets.button(
		_canvas, _art, _label(TextRef.ui("common.back")), &"secondary", _k, Vector2(176, 64)
	)
	back_button.name = "Back"
	back_button.theme_type_variation = &"HdFramedButton"
	back_button.size = back_button.custom_minimum_size
	back_button.position = Vector2(149, 684) * _k
	back_button.pressed.connect(handle_back)
	_watch_cursor(back_button)
	_build_preview()
	_build_list()
	var action: String = ""
	for key: String in buttons:
		if not buttons[key].disabled:
			action = _replay_button.text
			break
	_hints = SystemPage.hints(self, _art, text_service, action)
	_hints.fit(_area, _k)


func _put(node: Control, rect: Rect2) -> void:
	_canvas.add_child(node)
	node.position = rect.position * _k
	node.size = rect.size * _k


func _paper(node_name: String, rect: Rect2) -> void:
	var panel: Panel = Panel.new()
	panel.name = node_name
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override(&"panel", HdWidgets.panel_style(_art, &"l", _k))
	_put(panel, rect)


func _build_preview() -> void:
	_preview = _picture()
	_preview.name = "Scene"
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_put(_preview, Rect2(551, 49, 890, 501))
	_medal = DialogMedallion.new()
	_canvas.add_child(_medal)
	_medal.set_art(_art)
	var scale: float = _k * 160.0 / DialogMedallion.CANVAS.size.x
	_medal.place(Vector2(660, 582) * _k - DialogMedallion.CANVAS.get_center() * scale, scale)
	_hero = _line(Rect2(766, 574, 610, 54), 28, ParchmentSkin.MUTED)
	_caption = _line(Rect2(766, 634, 440, 80), 38, ParchmentSkin.INK)
	_replay_button = HdWidgets.button(
		_canvas, _art, _label(TextRef.ui("gallery.replay")), &"primary", _k, Vector2(192, 64)
	)
	_replay_button.name = "Replay"
	_replay_button.theme_type_variation = &"HdFramedButton"
	_replay_button.position = Vector2(1218, 642) * _k
	_replay_button.size = _replay_button.custom_minimum_size
	_replay_button.disabled = true
	_replay_button.pressed.connect(func() -> void: play(_last_event))
	_watch_cursor(_replay_button)


func _line(rect: Rect2, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ParchmentSkin.text(label, color, TextFit.font_size(font_size, _k), true)
	_put(label, rect)
	return label


func _picture() -> TextureRect:
	var picture: TextureRect = TextureRect.new()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.clip_contents = true
	return picture


func _build_list() -> void:
	var frame: PanelContainer = PanelContainer.new()
	var surround: StyleBoxEmpty = StyleBoxEmpty.new()
	surround.content_margin_top = 26 * _k
	surround.content_margin_bottom = 26 * _k
	frame.add_theme_stylebox_override(&"panel", surround)
	_put(frame, Rect2(31, 68, 412, 580))
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	frame.add_child(_scroll)
	_column = VBoxContainer.new()
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.add_theme_constant_override(&"separation", roundi(18 * _k))
	_scroll.add_child(_column)
	for group: Dictionary in catalog.groups():
		var events: Array = group["events"]
		for row: Dictionary in events:
			_event_button(row, group)
	_frame_scroll = FrameScrollController.new()
	add_child(_frame_scroll)
	_frame_scroll.extra_buttons = [back_button, _replay_button]
	_frame_scroll.extra_buttons_frame = _canvas
	_frame_scroll.bind(
		_scroll,
		_column,
		frame,
		_art,
		func() -> bool: return visible and not (replay != null and replay.playing)
	)
	_frame_scroll.layout(_k * 1.5, 0)
	_scroll.get_v_scroll_bar().value_changed.connect(_load_visible)
	_column.resized.connect(_load_visible)
	_load_visible.call_deferred()


func _event_button(row: Dictionary, group: Dictionary) -> void:
	var event_key: String = row["event"]
	var unlocked: bool = store != null and store.is_unlocked(event_key)
	var button: Button = Button.new()
	button.name = "Event_" + event_key.replace(":", "_")
	button.disabled = not unlocked
	button.focus_mode = FOCUS_ALL if unlocked else FOCUS_NONE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = roundi(90 * _k)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.clip_text = true
	button.add_theme_font_override(&"font", UiSkinHd.font(true))
	button.add_theme_font_size_override(&"font_size", TextFit.font_size(28, _k))
	SystemPage.row(button, _art, _k, 132)
	var thumb: TextureRect = _picture()
	thumb.name = "Thumbnail"
	thumb.position = Vector2(40, 13) * _k
	thumb.size = Vector2(80, 64) * _k
	button.add_child(thumb)
	if unlocked:
		var title_key: String = row["title"]
		button.text = (
			event_key if title_key.is_empty() else _label(TextRef.of(StringName(title_key)))
		)
		var hero_name: String = group["name"]
		var hero: String = group["hero"]
		var portrait: StringName = FACES.get(hero, &"")
		var caption: String = (
			_label(TextRef.of(StringName(hero_name))) if not hero_name.is_empty() else ""
		)
		button.focus_entered.connect(_select.bind(event_key, caption, portrait))
		button.pressed.connect(button.grab_focus)
		_watch_cursor(button)
	else:
		button.text = _label(TextRef.ui("gallery.locked"))
		thumb.texture = UiSkinHd.texture(_art, "commission.seal.story")
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_column.add_child(button)
	buttons[event_key] = button


## 只在已解锁事件进入可视区后取图，避免打开时解码全部章节。
func _load_visible(_value: float = 0.0) -> void:
	if not visible or not is_instance_valid(_scroll):
		return
	for key: String in buttons:
		var button: Button = buttons[key]
		if not button.disabled and _scroll.get_global_rect().intersects(button.get_global_rect()):
			_scene(key)


func _scene(key: String) -> Texture2D:
	var button: Button = buttons[key]
	var thumb: TextureRect = button.get_node(^"Thumbnail")
	if button.disabled or button.has_meta(&"preview_loaded"):
		return thumb.texture
	button.set_meta(&"preview_loaded", true)
	var description: StoryPresentation = catalog.description(key)
	if description == null:
		return null
	for beat: StoryBeat in description.beats:
		if (
			not beat.illustration.is_empty()
			and not _art.asset_path(beat.illustration, &"shared").is_empty()
		):
			thumb.texture = _art.resolve(beat.illustration, &"shared") as Texture2D
			if thumb.texture != null:
				return thumb.texture
	if description.backdrop != StoryPresentation.BACKDROP_BLACK:
		var backdrop: StringName = store.backdrop_for(key)
		if backdrop.is_empty() and replay != null and replay.fallback_backdrop.is_valid():
			backdrop = replay.fallback_backdrop.call(key)
		if not backdrop.is_empty() and not _art.asset_path(backdrop, &"shared").is_empty():
			thumb.texture = _art.resolve(backdrop, &"shared") as Texture2D
	return thumb.texture


func _select(key: String, hero_name: String, portrait: StringName) -> void:
	_last_event = key
	_preview.texture = _scene(key)
	if (
		_preview.texture == null
		and not portrait.is_empty()
		and not _art.asset_path(portrait, &"shared").is_empty()
	):
		_preview.texture = _art.resolve(portrait, &"shared") as Texture2D
	_medal.show_face(DialogMedallion.face_for(_art, portrait))
	if not _medal.visible:
		_hero.position.x = 551 * _k
		_caption.position.x = 551 * _k
		_caption.size.x = 650 * _k
	else:
		_hero.position.x = 766 * _k
		_caption.position.x = 766 * _k
		_caption.size.x = 440 * _k
	_hero.text = hero_name
	_caption.text = buttons[key].text
	_replay_button.disabled = false


func _focus_default() -> void:
	if buttons.has(_last_event) and not buttons[_last_event].disabled:
		buttons[_last_event].grab_focus()
		return
	for key: String in buttons:
		if not buttons[key].disabled:
			buttons[key].grab_focus()
			return
	if is_instance_valid(back_button):
		_caption.text = _label(TextRef.ui("gallery.empty"))
		_caption.position = Vector2(551, 634) * _k
		_caption.size.x = 650 * _k
		_preview.position = Vector2(906, 209) * _k
		_preview.size = Vector2.ONE * 180 * _k
		_preview.texture = UiSkinHd.texture(_art, "commission.seal.story")
		back_button.grab_focus()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and GameInputActions.pressed(event, &"app_cancel"):
		get_viewport().set_input_as_handled()
		handle_back()
		return
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
		return
	for action: StringName in [
		&"app_cancel",
		&"app_confirm",
		&"app_up",
		&"app_down",
		&"app_left",
		&"app_right",
		&"app_page_up",
		&"app_page_down"
	]:
		if GameInputActions.matches(event, action):
			get_viewport().set_input_as_handled()
			if GameInputActions.pressed(event, action, true):
				_gallery_action(action)
			return
	for action: StringName in [
		&"ui_accept",
		&"ui_cancel",
		&"ui_up",
		&"ui_down",
		&"ui_left",
		&"ui_right",
		&"ui_page_up",
		&"ui_page_down"
	]:
		if GameInputActions.matches(event, action):
			get_viewport().set_input_as_handled()
			return


func _gallery_action(action: StringName) -> void:
	if action == &"app_cancel":
		handle_back()
	elif action == &"app_confirm":
		var focus: Control = get_viewport().gui_get_focus_owner()
		if focus is Button and is_ancestor_of(focus) and not (focus as Button).disabled:
			if focus.get_parent() == _column:
				play(_last_event)
			else:
				(focus as Button).pressed.emit()
	elif action in [&"app_page_up", &"app_page_down"]:
		_frame_scroll.turn_page(-1 if action == &"app_page_up" else 1)
	else:
		var available: Array[Button] = []
		for child: Node in _column.get_children():
			if child is Button and not (child as Button).disabled:
				available.append(child as Button)
		available.append(back_button)
		var current: int = available.find(get_viewport().gui_get_focus_owner())
		var direction: int = -1 if action in [&"app_up", &"app_left"] else 1
		var next: Button = available[posmod(current + direction, available.size())]
		next.grab_focus()
		_frame_scroll.reveal(next)


func _watch_cursor(button: Button) -> void:
	button.focus_entered.connect(func() -> void: ui_sound.emit(&"cursor"))
	button.focus_entered.connect(
		func() -> void:
			if is_instance_valid(_frame_scroll):
				_frame_scroll.reveal(button)
	)
	button.mouse_entered.connect(
		func() -> void:
			if visible and not button.disabled:
				ui_sound.emit(&"cursor")
	)
