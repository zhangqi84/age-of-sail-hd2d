# 验收：无（A2 海上 10、11、12 定稿帧 B 版；用户 2026-11-11 批准还原计划）
# 海上遭遇画面：规则层发 sea.encounter_shown / hidden（SeaEncounterCue）时显示、收起遭遇卡；
# 被袭三选（菜单 combat.encounter）改成右下三枚横排大按钮（交战为取消时的默认项，标“默认”）；
# 侦察情报窗（voyage.scout.panel）由遭遇卡代替，速度与航向写在卡上，任意键或点击收起。
# 只换表现：选项、取消与回答仍经 GameUi.submit / cancel。缺图时不接管，沿用通用菜单。
class_name SeaEncounterView
extends UiScreen

signal target_shown(fleet_uid: int, hostile: bool)
signal target_hidden

const ENCOUNTER: StringName = &"combat.encounter"
const SCOUT: StringName = &"voyage.scout.panel"
## 1920 设计值：三种版式下遭遇卡的右下角锚点与最小尺寸（定稿帧 10、11、12）。
## talk 比定稿帧高一截：现行海上对白框（深底、左侧像章）顶边在 720 上下，卡停在它上面。
const CARD_RECTS: Dictionary[StringName, Rect2] = {
	&"row": Rect2(682, 858, 976, 206),
	&"talk": Rect2(922, 494, 976, 206),
	&"column": Rect2(1432, 118, 466, 300),
}
## 三选大按钮：整排矩形、间距、行内各件。
const CHOICES: Rect2 = Rect2(852, 732, 1046, 106)
const CHOICE_GAP: float = 20.0
## 按钮排底边离对白框上沿：25，使 1920 档按钮排上沿落在定稿帧 12 的 732（主导 11-20；框上沿 863 − 25 − 行高 106）。
const BOX_GAP: float = 25.0
const CHOICE_FONT: int = 32
const CHOICE_ICONS: Array[String] = ["sea.battle", "sail.depart", "sea.back"]
## 定稿帧 12 按钮内部（1920 设计值，11-20 逐像素量定稿）：图标可见部分左起约 25、宽约 54（图标切图 48 格里
## 可见 44，框按比例放大到 59）；主字与说明左起 98、主字上沿 16、说明上沿 64。焦点那枚整体右移 24 让出大三角。
const ICON_LEFT: float = 22.0
const ICON_SIZE: Vector2 = Vector2(59, 59)
const TEXT_LEFT: float = 98.0
const TEXT_RIGHT: float = 12.0
const TITLE_TOP: float = 16.0
const NOTE_TOP: float = 64.0
## 说明 20 号、“默认”20 号，低于 TextFit 下限 24：只这三枚按钮照定稿帧 12，2026-11-20 用户定（乙），不是通用豁免。
const NOTE_FONT: int = 20
const FOCUS_SHIFT: float = 24.0
## 焦点那枚的金三角：贴左边、约占按钮高度六成（定稿帧 12）。
const CARET_LEFT: float = 6.0
const CARET_SIZE: Vector2 = Vector2(20, 66)
## 定稿取色：浅金发亮一整块、细描边略深。
const CARET_FILL: Color = Color8(238, 189, 72)
const CARET_EDGE: Color = Color8(188, 141, 51)
## 说明小字墨色：定稿深褐，与主字同色系略浅（焦点、未选中两种底上取样都约 62/40/24）。
const NOTE_INK: Color = Color8(64, 41, 24)
## 焦点底：定稿比 sea.choice.focus 切图深一档（取样约 0.87／0.80／0.65 倍）。
const FOCUS_TINT: Color = Color(0.87, 0.80, 0.65)
## 未选中底：有 sea.choice.plain 切图（去三角的 normal，带纸纹与双线金边）就用；没有时浅米色素面细框（取色自定稿）。
const PLAIN_FILL: Color = Color8(214, 189, 135)
const PLAIN_EDGE: Color = Color8(150, 121, 66)
const PLAIN_EDGE_WIDTH: float = 2.0
## 主字下面一行说明小字（用户 11-19 要求照定稿恢复）。
const CHOICE_NOTES: Array[String] = [
	"sea.choice.note.battle", "sea.choice.note.flee", "sea.choice.note.surrender"
]
## “默认”小标签：离按钮上边、右边各 10，20 号（同上，用户特许）。
const TAG_FONT: int = 20
const TAG_INSET: float = 10.0
## 参谋的话（菜单标题）写在按钮上方的纸条里。
const PROMPT_HEIGHT: float = 52.0
const PROMPT_GAP: float = 10.0
const PROMPT_SIZE: int = 26

var card: HdEncounterCard = HdEncounterCard.new()
## func() -> Rect2：开着的对白框（组合根注入，没开时为空）。三选期间敌方开场白挂回底部
## （A2 海上 12），按钮整排让到框上沿之上，不压字。
var box: Callable
var buttons: Array[Button] = []
var prompt: Label
var _row: HBoxContainer
var _layout: StringName = &"row"
var _menu: MenuSpec
var _summary: Dictionary = {}


func _init() -> void:
	name = "SeaEncounterView"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	prompt = Label.new()
	prompt.name = "Prompt"
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt.autowrap_mode = TextServer.AUTOWRAP_OFF
	add_child(prompt)
	_row = HBoxContainer.new()
	_row.name = "Choices"
	add_child(_row)
	hide()


func _ready() -> void:
	# 遭遇卡挂在视图旁边：视图随作答收起，卡要留到流程说“收起”为止（交涉对白、来袭开场白期间都在）。
	get_parent().add_child.call_deferred(card)
	UiScale.listen(_place)
	# 内容排好后卡的大小才定：大小一变按右下角重新对位。
	card.resized.connect(_place)


## 规则层事件：显示或收起遭遇卡。label 为 GameUi.label。
func on_event(event: GameEvent, ctx: FlowContext, label: Callable) -> void:
	if event.type == SeaEncounterCue.HIDDEN:
		close_card()
		return
	if event.type != SeaEncounterCue.SHOWN or ctx == null or not _hd():
		return
	var data: Dictionary = event.data
	var uid: int = data.get("fleet_uid", -1)
	var disguised: bool = data.get("disguised", true)
	var summary: Dictionary = EncounterSummary.of(ctx, uid, disguised, label)
	if summary.is_empty():
		return
	var person_id: int = summary.get("person_id", -1)
	summary["face"] = UiSkinHd.person_face(HdMenuLayout.art, ctx.state, person_id)
	var hostile: bool = data.get("hostile", false)
	var layout: StringName = data.get("layout", &"row")
	open_card(summary, layout, label)
	target_shown.emit(uid, hostile)


func open_card(summary: Dictionary, layout: StringName, label: Callable) -> void:
	_summary = summary
	_layout = layout if CARD_RECTS.has(layout) else &"row"
	var column: bool = _layout == &"column"
	var ships: Array = summary.get("ships", [])
	var hidden: int = HdEncounterCard.hidden_ships(ships.size(), column)
	var texts: Dictionary = {
		"heading": label.call(TextRef.ui("sea.encounter.title")),
		"ship_head": label.call(TextRef.ui("sea.encounter.ships")),
		"more": label.call(TextRef.ui("sea.encounter.more", [hidden])) if hidden > 0 else "",
	}
	card.show_card(summary, HdMenuLayout.art, _k(), column, texts)
	_place()


func close_card() -> void:
	if card.visible:
		card.hide()
		target_hidden.emit()
	_summary = {}


func present(menu: MenuSpec) -> bool:
	if not _hd() or not card.visible:
		return false
	if menu.id == ENCOUNTER:
		_menu = menu
		_build_choices(menu)
	elif menu.id == SCOUT and menu is InfoPanelSpec:
		_menu = menu
		_scout_lines(menu as InfoPanelSpec)
		_row.hide()
		prompt.hide()
	else:
		return false
	show()
	_place()
	# 对白框这一帧才排好高度：下一帧再按它对一次位。
	_place.call_deferred()
	return true


func handle_input(event: InputEvent) -> bool:
	if _menu == null:
		return false
	if _menu.id == SCOUT:
		return _scout_input(event)
	for action: StringName in [&"app_left", &"app_right", &"app_up", &"app_down"]:
		if GameInputActions.pressed(event, action, true):
			_step(1 if action in [&"app_right", &"app_down"] else -1)
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		var focused: Button = get_viewport().gui_get_focus_owner() as Button
		if focused in buttons and not focused.disabled:
			focused.pressed.emit()
		return true
	return false


## 本视图铺满全屏接鼠标：真实点击先到这里（不经 handle_input），情报卡点任意处收起。
func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if _menu != null and _menu.id == SCOUT and click != null and click.pressed:
		accept_event()
		host.submit(Choice.answer(0))


## 情报卡：确认、取消或点任意处收起（回到选格）。
func _scout_input(event: InputEvent) -> bool:
	var click: InputEventMouseButton = event as InputEventMouseButton
	var closing: bool = click != null and click.pressed
	for action: StringName in [&"app_confirm", &"app_cancel"]:
		closing = closing or GameInputActions.pressed(event, action)
	if closing:
		host.submit(Choice.answer(0))
	return closing


func _step(delta: int) -> void:
	var live: Array[Button] = buttons.filter(func(b: Button) -> bool: return not b.disabled)
	if live.is_empty():
		return
	var at: int = live.find(get_viewport().gui_get_focus_owner() as Button)
	live[posmod(maxi(at, 0) + (delta if at >= 0 else 0), live.size())].grab_focus()


func _build_choices(menu: MenuSpec) -> void:
	for old: Button in buttons:
		_row.remove_child(old)
		old.queue_free()
	buttons.clear()
	var art: ArtResolver = HdMenuLayout.art
	var k: float = _k()
	_row.add_theme_constant_override(&"separation", roundi(CHOICE_GAP * k))
	_row.show()
	for index: int in menu.options.size():
		var option: MenuOption = menu.options[index]
		var button: Button = Button.new()
		button.name = "Choice%d" % index
		button.text = UiSkinHd.tighten(host.label(option.label))
		button.disabled = not option.enabled
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_dress(button, art, k)
		var icon: Texture2D = (
			UiSkinHd.icon_or_blank(art, CHOICE_ICONS[index])
			if index < CHOICE_ICONS.size()
			else null
		)
		var note: String = (
			host.label(TextRef.ui(CHOICE_NOTES[index])) if index < CHOICE_NOTES.size() else ""
		)
		_inner(button, icon, note, k)
		button.pressed.connect(host.submit.bind(Choice.answer(option.value)))
		button.mouse_entered.connect(button.grab_focus)
		_row.add_child(button)
		buttons.append(button)
		# 取消＝交战（原版默认）：第一项标“默认”。
		if index == 0 and menu.cancellable:
			_default_tag(button, art, k)
	prompt.text = host.label(menu.title) if menu.title != null else ""
	prompt.visible = not prompt.text.is_empty()
	ParchmentSkin.text(prompt, ParchmentSkin.INK, TextFit.font_size(PROMPT_SIZE, k))
	if HdWidgets.has_cut(art, "panel.s"):
		prompt.add_theme_stylebox_override(&"normal", HdPaper.panel(art, k, Vector2(20, 8)))
	if not buttons.is_empty():
		buttons[0].grab_focus.call_deferred()


## 定稿帧 12：只有焦点那枚是金框（sea.choice.focus 深一档）带左侧大金三角、内容右移；
## 其余是素面细框（_plain_box）。
## 按钮自身文字留着（走查与无障碍按它找按钮）但透明，主字、说明、图标由子节点画。
func _dress(button: Button, art: ArtResolver, k: float) -> void:
	var plain: StyleBox = _plain_box(art, k)
	var chosen: StyleBox = _choice_box(art, "sea.choice.focus", k)
	if chosen is StyleBoxTexture:
		chosen = chosen.duplicate()
		(chosen as StyleBoxTexture).modulate_color = FOCUS_TINT
	for state: StringName in [&"normal", &"disabled"]:
		button.add_theme_stylebox_override(state, plain)
	for state: StringName in [&"hover", &"pressed", &"hover_pressed", &"focus"]:
		button.add_theme_stylebox_override(state, chosen)
	for ink: StringName in SeaMenu.INKS + [&"font_disabled_color"]:
		button.add_theme_color_override(ink, Color.TRANSPARENT)
	button.add_theme_font_override(&"font", UiSkinHd.font(true))
	button.add_theme_font_size_override(&"font_size", TextFit.font_size(CHOICE_FONT, k))
	button.clip_text = true


func _inner(button: Button, icon: Texture2D, note_text: String, k: float) -> void:
	var off: bool = button.disabled
	var picture: TextureRect = TextureRect.new()
	picture.name = "Icon"
	picture.texture = icon
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.modulate = Color(1, 1, 1, 0.5) if off else Color.WHITE
	button.add_child(picture)
	var title: Label = Label.new()
	title.name = "Title"
	title.text = button.text
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ink: Color = ParchmentSkin.OFF if off else ParchmentSkin.INK
	ParchmentSkin.text(title, ink, TextFit.font_size(CHOICE_FONT, k), true)
	button.add_child(title)
	if not note_text.is_empty():
		var note: Label = Label.new()
		note.name = "Note"
		note.text = UiSkinHd.tighten(note_text)
		note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var shade: Color = ParchmentSkin.OFF if off else NOTE_INK
		var size: int = ceili(NOTE_FONT * k)
		ParchmentSkin.text(note, shade, size)
		button.add_child(note)
	_caret(button)
	for moment: Signal in [
		button.focus_entered, button.focus_exited, button.mouse_entered, button.mouse_exited
	]:
		moment.connect(_place_inner.bind(button, k))
	_place_inner(button, k)


func _place_inner(button: Button, k: float) -> void:
	var lit: bool = not button.disabled and (button.has_focus() or button.is_hovered())
	var shift: float = _focus_shift(button, k) if lit else 0.0
	var caret: Control = button.get_node_or_null(^"Caret") as Control
	if caret != null:
		caret.visible = lit
		caret.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
		caret.offset_left = CARET_LEFT * k
		caret.offset_right = (CARET_LEFT + CARET_SIZE.x) * k
		caret.offset_top = -CARET_SIZE.y * 0.5 * k
		caret.offset_bottom = CARET_SIZE.y * 0.5 * k
	var picture: Control = button.get_node_or_null(^"Icon") as Control
	if picture != null:
		picture.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
		picture.offset_left = ICON_LEFT * k + shift
		picture.offset_right = (ICON_LEFT + ICON_SIZE.x) * k + shift
		picture.offset_top = -ICON_SIZE.y * 0.5 * k
		picture.offset_bottom = ICON_SIZE.y * 0.5 * k
	for part: StringName in [&"Title", &"Note"]:
		var label: Label = button.get_node_or_null(NodePath(String(part))) as Label
		if label == null:
			continue
		label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		label.offset_left = TEXT_LEFT * k + shift
		label.offset_right = -TEXT_RIGHT * k
		label.offset_top = (TITLE_TOP if part == &"Title" else NOTE_TOP) * k
		label.offset_bottom = label.offset_top + label.get_combined_minimum_size().y


## 焦点右移量：照定稿右移 24 让出大三角（放不下时少移）。
func _focus_shift(button: Button, k: float) -> float:
	var room: float = button.size.x - (TEXT_LEFT + TEXT_RIGHT) * k
	var widest: float = 0.0
	for part: StringName in [&"Title", &"Note"]:
		var label: Label = button.get_node_or_null(NodePath(String(part))) as Label
		if label != null:
			widest = maxf(widest, label.get_combined_minimum_size().x)
	return clampf(room - widest, 0.0, FOCUS_SHIFT * k)


## 焦点金三角：浅金一整块、细描边（定稿帧 12）。
func _caret(button: Button) -> void:
	var caret: Control = Control.new()
	caret.name = "Caret"
	caret.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caret.visible = false
	caret.draw.connect(_draw_caret.bind(caret))
	button.add_child(caret)


func _draw_caret(caret: Control) -> void:
	var s: Vector2 = caret.size
	var top: Vector2 = Vector2.ZERO
	var tip: Vector2 = Vector2(s.x, s.y * 0.5)
	var bottom: Vector2 = Vector2(0, s.y)
	caret.draw_colored_polygon(PackedVector2Array([top, tip, bottom]), CARET_FILL)
	caret.draw_polyline(
		PackedVector2Array([top, tip, bottom, top]), CARET_EDGE, maxf(1.0, s.x / 20.0), true
	)


## 未选中：sea.choice.plain 切图（去三角的 normal）；缺图时浅米色素面细框（定稿帧 12）。
func _plain_box(art: ArtResolver, k: float) -> StyleBox:
	if HdWidgets.has_cut(art, "sea.choice.plain"):
		return HdPaper.nine(art, "sea.choice.plain", CHOICES.size.y / 120.0, k)
	var plain: StyleBoxFlat = StyleBoxFlat.new()
	plain.bg_color = PLAIN_FILL
	plain.border_color = PLAIN_EDGE
	plain.set_border_width_all(maxi(1, roundi(PLAIN_EDGE_WIDTH * k)))
	plain.set_corner_radius_all(roundi(2.0 * k))
	return plain


func _choice_box(art: ArtResolver, key: String, k: float) -> StyleBox:
	if not HdWidgets.has_cut(art, key):
		return HdPaper.row(art, "list.row.hover", k, 0.0)
	return HdPaper.nine(art, key, CHOICES.size.y / 120.0, k)


func _default_tag(button: Button, art: ArtResolver, k: float) -> void:
	var holder: HBoxContainer = HBoxContainer.new()
	holder.name = "DefaultTag"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.alignment = BoxContainer.ALIGNMENT_END
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.offset_right = -TAG_INSET * k
	holder.offset_top = TAG_INSET * k
	button.add_child(holder)
	var text: String = host.label(TextRef.ui("sea.choice.default"))
	var tag: PanelContainer = HdWidgets.tag(holder, art, text, &"paper", k)
	tag.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 定稿是小标签：字号与内边距比通用标签小一档。
	var frame: StyleBox = tag.get_theme_stylebox(&"panel")
	if frame is StyleBoxTexture:
		var small: StyleBoxTexture = (frame as StyleBoxTexture).duplicate() as StyleBoxTexture
		small.content_margin_left = 14 * k
		small.content_margin_right = 14 * k
		small.content_margin_top = 2 * k
		small.content_margin_bottom = 4 * k
		tag.add_theme_stylebox_override(&"panel", small)
	for child: Node in tag.get_children():
		if child is Label:
			(child as Label).add_theme_font_size_override(&"font_size", ceili(TAG_FONT * k))


## 侦察情报的速度、航向并到卡上一行。
func _scout_lines(panel: InfoPanelSpec) -> void:
	var parts: PackedStringArray = []
	for field: Dictionary in panel.fields:
		var key: StringName = field.get("key", &"")
		var value: TextRef = field.get("value")
		if key in [&"speed", &"heading"] and value != null:
			parts.append(UiSkinHd.tighten(host.label(value)))
	card.set_extra(" · ".join(parts), _k())


func _place() -> void:
	if not is_inside_tree():
		return
	var k: float = _k()
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	if card.visible:
		var rect: Rect2 = CARD_RECTS[_layout]
		card.custom_minimum_size = rect.size * k
		card.reset_size()
		# 右下角对齐设计矩形：内容多了向左、向上长，不出安全区。
		var corner: Vector2 = safe.position + rect.end * k
		if _layout == &"column":
			corner.y = safe.position.y + rect.position.y * k + card.size.y
		card.position = (corner - card.size).max(safe.position)
		if _layout == &"row":
			# 底边那张卡左边是舰队栏：内容撑宽时不向左压过设计左边线，改向右长。
			var left: float = safe.position.x + rect.position.x * k
			var room: float = safe.end.x - card.size.x
			card.position.x = minf(maxf(card.position.x, left), maxf(room, safe.position.x))
	if not visible or not _row.visible:
		return
	_row.position = safe.position + CHOICES.position * k
	_row.size = CHOICES.size * k
	var dialog: Rect2 = box.call() if box.is_valid() else Rect2()
	if dialog.has_area():
		_hug(dialog, k)
	for button: Button in buttons:
		button.custom_minimum_size.y = CHOICES.size.y * k
		_place_inner(button, k)
	if prompt.visible:
		prompt.reset_size()
		# 纸条有内边距，实际可能比设计高：按实际高度往上让，不压按钮上沿。
		var least: Vector2 = prompt.get_combined_minimum_size()
		var height: float = maxf(PROMPT_HEIGHT * k, least.y)
		prompt.size = Vector2(least.x, height)
		prompt.position = Vector2(
			_row.position.x + _row.size.x - prompt.size.x, _row.position.y - PROMPT_GAP * k - height
		)
		# 按钮让到对白框之上后，右上竖排遭遇卡可能压着纸条：改靠按钮排左端。
		if card.visible and prompt.get_global_rect().intersects(card.get_global_rect()):
			prompt.position.x = _row.position.x


## 定稿帧 12：底部有对白框时按钮整排保持定稿宽度、右缘对齐、贴在框上沿之上（BOX_GAP）。三选期间框左上
## 只挂缩一档的像章、不挂名牌（GameInteraction.ECHO_MEDAL）；万一像章仍压到按钮（窄屏），左端让过它。
func _hug(dialog: Rect2, k: float) -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var m: float = DialogPortraits.medal_scale(view) * GameInteraction.ECHO_MEDAL
	var row: Rect2 = Rect2(_row.position, _row.size)
	row.position.y = dialog.position.y - BOX_GAP * k - row.size.y
	var canvas: Rect2 = DialogMedallion.CANVAS
	var medal: Rect2 = Rect2(dialog.position + canvas.position * m, canvas.size * m)
	if row.intersects(medal):
		var left: float = medal.end.x + CHOICE_GAP * k
		row.size.x -= left - row.position.x
		row.position.x = left
	_row.position = row.position
	_row.size = row.size


func _notification(what: int) -> void:
	super._notification(what)
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible:
		_menu = null
	# 还没来得及挂到树上就退出时（挂载是延后的），卡片自己不会被释放。
	if what == NOTIFICATION_PREDELETE and is_instance_valid(card) and not card.is_inside_tree():
		card.free()


func _hd() -> bool:
	return HdMenuLayout.art != null


func _k() -> float:
	return UiScale.factor / 1.5
