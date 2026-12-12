# A2 海战子层帧 17（定稿 local/ui-spec/a2-battle/final/17_敌舰队名单.png，用户 11-11 选 B）：敌舰队名单。
# 底部羊皮纸通栏“敌舰队”：舰队卡横排（圆像章头像、提督名、艘数、敌方／友军签），选中卡金底，友军卡淡绿底；
# 操作提示照定稿帧写在通栏右上角（羊皮纸上的深墨小字，按设备给键位；主导 11-16：不压深底提示条）。用户 11-16 定：
# 不画总耐久条（原版没有的情报不加）。船全沉／全撤出的舰队照原版仍列出，卡片内容压暗（同道具灰行），仍可选中、作答。
# 光标移上或点一下＝选中（视图在地图上标出该舰队），再点或按确认＝作答；右键或取消键＝关闭。
# 只是画面：作答交回视图（卡片下标、BACK）。
class_name HdBattleFleetList
extends Control

signal picked(value: int)
signal selected(index: int)

const BACK: int = -1
## 版式（1920 像素，定稿帧 17：左缘贴屏、宽 1640、底边贴屏、高 300；卡 382×150）。
const STRIP: Rect2 = Rect2(0, 780, 1640, 300)
const CARD: Vector2 = Vector2(382, 150)
const CARD_GAP: float = 16.0
const MEDAL: float = 124.0
const NAME_SIZE: int = 26
const COUNT_SIZE: int = 22
## 通栏右上角操作提示：字号、距通栏右缘与上缘（定稿帧 17）。
const PROMPT_SIZE: int = 20
const PROMPT_INSET: Vector2 = Vector2(28, 18)
## 提示里各项之间的分隔（两个全角空格）；最后一项是“关闭”（右键关闭／Esc 关闭／Ⓑ 关闭）。
const PROMPT_GAP: String = "　　"
## 提示里“关闭”那一项悬停时的字色（金，同选中卡金底的色相；RC-354：不加下划线、字样与位置不变）。
const CLOSE_HOVER: Color = Color(0.78, 0.56, 0.16)
## 选中卡金底（定稿帧 17 首张的金色）。
const CHOSEN_TINT: Color = Color(1.0, 0.86, 0.5)
## 友军卡淡绿底（与选中金底叠用时以选中为准）。
const ALLY_TINT: Color = Color(0.78, 0.92, 0.72)

## 宿主面板：偏好打开时（paused）不接键。
var host: HdCombatHud
var strip: PanelContainer
var title: PanelContainer
var prompt: Label
## 盖在提示最后一项上的可点字（平时透明，悬停时金色），点了关闭名单（RC-354）。
var close_hint: Label
var cards: Array[Button] = []
var open: bool = false
var current: int = 0
var _art: ArtResolver
var _k: float = 1.0
var _allies: Array[bool] = []
var _prompt_text: String = ""


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


func set_art(art: ArtResolver, k: float) -> void:
	_art = art
	_k = k


## entries 每张卡 {name, count, side, ally, face}；heading 标题。操作提示由底部提示条按设备写。
func show_list(heading: String, entries: Array[Dictionary]) -> void:
	_clear()
	open = true
	strip = (HdWidgets.panel(_art, &"s", _k) if _art != null else PanelContainer.new())
	strip.mouse_filter = Control.MOUSE_FILTER_STOP
	strip.gui_input.connect(_on_click)
	add_child(strip)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", roundi(8 * _k))
	strip.add_child(column)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", roundi(CARD_GAP * _k))
	column.add_child(row)
	for index: int in entries.size():
		row.add_child(_card(index, entries[index]))
	title = HdWidgets.title(self, _art, heading, _k, 30)
	prompt = Label.new()
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.add_theme_font_override(&"font", UiSkinHd.font(false))
	prompt.add_theme_font_size_override(&"font_size", ceili(PROMPT_SIZE * _k))
	prompt.add_theme_color_override(&"font_color", ParchmentSkin.MUTED)
	prompt.text = _prompt_text
	add_child(prompt)
	var hint: Label = Label.new()
	close_hint = hint
	close_hint.name = "CloseHint"
	close_hint.mouse_filter = Control.MOUSE_FILTER_STOP
	close_hint.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close_hint.add_theme_font_override(&"font", UiSkinHd.font(false))
	close_hint.add_theme_font_size_override(&"font_size", ceili(PROMPT_SIZE * _k))
	close_hint.add_theme_color_override(&"font_color", CLOSE_HOVER)
	close_hint.modulate.a = 0.0
	# 闭包抓局部变量：名单关闭时成员已清空，离开回调仍会来。
	close_hint.mouse_entered.connect(func() -> void: hint.modulate.a = 1.0)
	close_hint.mouse_exited.connect(func() -> void: hint.modulate.a = 0.0)
	close_hint.gui_input.connect(_on_close_hint)
	add_child(close_hint)
	show()
	_layout()
	current = clampi(current, 0, maxi(cards.size() - 1, 0))
	_select(current)
	if not cards.is_empty():
		cards[current].grab_focus.call_deferred()


## 通栏右上角的操作提示（视图按最近的输入设备给字）。
func set_prompt(text: String) -> void:
	_prompt_text = text
	if prompt != null and is_instance_valid(prompt):
		prompt.text = text
		_layout()


func close() -> void:
	open = false
	_clear()
	hide()


func _clear() -> void:
	for node: Control in [strip, title, prompt, close_hint]:
		if node != null and is_instance_valid(node):
			node.queue_free()
	strip = null
	title = null
	prompt = null
	close_hint = null
	cards.clear()
	_allies.clear()


func _card(index: int, entry: Dictionary) -> Button:
	var card: Button = Button.new()
	card.name = "Fleet%d" % index
	card.focus_mode = Control.FOCUS_ALL
	card.custom_minimum_size = CARD * _k
	card.pressed.connect(_press.bind(index))
	card.mouse_entered.connect(_select.bind(index))
	card.focus_entered.connect(_select.bind(index))
	var ally: Variant = entry.get("ally", false)
	var is_ally: bool = false
	if ally is bool:
		is_ally = ally
	_allies.append(is_ally)
	var line: HBoxContainer = HBoxContainer.new()
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 14 * _k
	line.offset_right = -14 * _k
	line.add_theme_constant_override(&"separation", roundi(14 * _k))
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(line)
	line.add_child(_medal(entry.get("face")))
	var facts: VBoxContainer = VBoxContainer.new()
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	facts.alignment = BoxContainer.ALIGNMENT_CENTER
	facts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(facts)
	var caption: Label = HdWidgets.line(
		facts, str(entry.get("name", "")), NAME_SIZE, ParchmentSkin.INK, _k, true
	)
	# C3：全名放不下用省略号，完整名挂在整张卡上；标签仍不接鼠标，悬停与点击都归卡。
	TextFit.apply(caption, TextFit.Mode.ELLIPSIS)
	caption.clip_text = true
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.resized.connect(
		func() -> void: card.tooltip_text = caption.text if TextFit.overflows(caption) else ""
	)
	var meta: HBoxContainer = HBoxContainer.new()
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	facts.add_child(meta)
	var count: Label = HdWidgets.line(
		meta, str(entry.get("count", "")), COUNT_SIZE, ParchmentSkin.INK, _k
	)
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	HdWidgets.tag(meta, _art, str(entry.get("side", "")), &"paper_warn", _k)
	var empty: Variant = entry.get("empty", false)
	if empty is bool and empty:
		line.modulate = HdBattleItems.TEXT_DISABLED
	cards.append(card)
	return card


func _medal(face: Variant) -> Control:
	var slot: Control = Control.new()
	slot.custom_minimum_size = Vector2.ONE * MEDAL * _k
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var picture: TextureRect = TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if face is Texture2D:
		picture.texture = face
	var inset: float = MEDAL * _k * 0.12
	picture.position = Vector2.ONE * inset
	picture.size = Vector2.ONE * (MEDAL * _k - inset * 2.0)
	slot.add_child(picture)
	var ring: TextureRect = TextureRect.new()
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.texture = UiSkinHd.texture(_art, "portrait.medal_round") if _art != null else null
	ring.size = Vector2.ONE * MEDAL * _k
	slot.add_child(ring)
	return slot


## 选中一张卡：金底；其余卡普通底（友军卡淡绿）。发 selected 让视图在地图上标出。
func _select(index: int) -> void:
	if not open or index < 0 or index >= cards.size():
		return
	current = index
	for at: int in cards.size():
		_style_card(cards[at], at == index, _allies[at])
	selected.emit(index)


func _style_card(card: Button, chosen: bool, ally: bool) -> void:
	var box: StyleBox = StyleBoxEmpty.new()
	if _art != null:
		box = UiSkin.box(_art, &"hd2d.list.row.selected" if chosen else &"hd2d.list.row.hover")
	for part: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
		card.add_theme_stylebox_override(part, box)
	card.self_modulate = CHOSEN_TINT if chosen else (ALLY_TINT if ally else Color.WHITE)


func _press(index: int) -> void:
	if not open:
		return
	if index != current:
		_select(index)
		return
	picked.emit(index)


func _layout() -> void:
	if strip == null:
		return
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport_rect().size)
	strip.position = Vector2(safe.position.x, safe.end.y - STRIP.size.y * _k)
	strip.size = Vector2(STRIP.size.x * _k, STRIP.size.y * _k)
	title.reset_size()
	title.position = Vector2(
		strip.position.x + (strip.size.x - title.size.x) * 0.5,
		strip.position.y - title.size.y * 0.45
	)
	if prompt != null:
		prompt.reset_size()
		prompt.position = Vector2(
			strip.position.x + strip.size.x - prompt.size.x - PROMPT_INSET.x * _k,
			strip.position.y + PROMPT_INSET.y * _k
		)
		_place_close_hint()


func _on_click(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var click: InputEventMouseButton = event
		if click.pressed and click.button_index == MOUSE_BUTTON_RIGHT:
			accept_event()
			back()


## 提示最后一项（“关闭”）的可点区：与提示同字体字号，正好盖在那几个字上。
func _place_close_hint() -> void:
	if close_hint == null:
		return
	var text: String = prompt.text
	var at: int = text.rfind(PROMPT_GAP)
	var head: String = text.substr(0, at + PROMPT_GAP.length()) if at >= 0 else ""
	close_hint.text = text.substr(head.length())
	close_hint.visible = not close_hint.text.is_empty()
	var font: Font = prompt.get_theme_font(&"font")
	var points: int = prompt.get_theme_font_size(&"font_size")
	var left: float = font.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	close_hint.reset_size()
	close_hint.position = prompt.position + Vector2(left, 0)
	close_hint.size = Vector2(close_hint.size.x, prompt.size.y)


func _on_close_hint(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	# 左键点“关闭”；右键落在这几个字上也照常关闭（盖住了通栏的右键处理）。
	var buttons: Array[MouseButton] = [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]
	if click != null and click.pressed and click.button_index in buttons:
		accept_event()
		back()


## 关闭名单（右键、取消键、点提示里的“关闭”、再点停住的“情报”行）。
func back() -> void:
	if open:
		picked.emit(BACK)


func _input(event: InputEvent) -> void:
	if not open or (host != null and host.paused):
		return
	if GameInputActions.pressed(event, &"app_cancel", false):
		get_viewport().set_input_as_handled()
		back()
		return
	if event is InputEventMouseButton:
		var click: InputEventMouseButton = event
		if click.pressed and click.button_index == MOUSE_BUTTON_RIGHT:
			get_viewport().set_input_as_handled()
			back()
		return
	if event is InputEventMouse or cards.is_empty():
		return
	if GameInputActions.pressed(event, &"app_confirm", false):
		get_viewport().set_input_as_handled()
		picked.emit(current)
		return
	var delta: int = 0
	if GameInputActions.pressed(event, &"app_left", true):
		delta = -1
	elif GameInputActions.pressed(event, &"app_right", true):
		delta = 1
	if delta != 0:
		get_viewport().set_input_as_handled()
		cards[posmod(current + delta, cards.size())].grab_focus()
