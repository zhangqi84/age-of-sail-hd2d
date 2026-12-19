# A4 结-11 生涯统计卡（用户 11-14 选 B 居中横卡）：大羊皮纸面板加木框雕花角，卷轴标题“航海生涯”；
# 左栏方形头像框、全名、爵位；右栏日期句、“项目—数值”六行（项目淡墨、数值右对齐深墨，行间细分隔线）、
# 结语；卡底金色主钮“回到标题”。数据来自 core EndingFlow.career_card（只读），这里只排版。
class_name EndingCareerCard
extends RefCounted

signal chosen(action: StringName)

## 1920 设计值：卡片外框（定稿帧 240..1680 × 235..870）、头像边长、两栏间距、行高、钮大小。
const RECT: Rect2 = Rect2(240, 235, 1440, 635)
const FACE: float = 216.0
const COLUMN_GAP: float = 48.0
## 右栏宽（统计表与结语）。
const RIGHT_WIDTH: float = 900.0
const ROW_HEIGHT: float = 54.0
const BUTTON: Vector2 = Vector2(288, 56)
const NAME_SIZE: int = 34
const RANK_SIZE: int = 24
const BODY_SIZE: int = 26

## 搭出来的部件：panel 整张卡，back 回到标题钮，texts 卡上依次出现的文字（快照与测试用）。
var panel: PanelContainer
var back: Button
var load_latest: Button
var texts: Array[String] = []


## card 为 EndingFlow.career_card；closing 为末句（已格式化）；labels 为 TextRef → 文字。
func build(
	art: ArtResolver, labels: Callable, card: Dictionary, closing: String, k: float
) -> PanelContainer:
	texts.clear()
	panel = HdWidgets.panel(art, &"l", k, true) if art != null else PanelContainer.new()
	panel.name = "CareerCard"
	panel.custom_minimum_size = RECT.size * k
	var stack: VBoxContainer = VBoxContainer.new()
	stack.add_theme_constant_override(&"separation", roundi(12 * k))
	panel.add_child(stack)
	var title: String = _value(labels, card.get("title", TextRef.ui("ending.card.title")))
	texts.append(title)
	var heading: PanelContainer = HdWidgets.title(stack, art, title, k)
	heading.name = "CardTitle"
	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", roundi(COLUMN_GAP * k))
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(columns)
	columns.add_child(_hero_column(art, labels, card, k))
	var divider: VSeparator = VSeparator.new()
	divider.add_theme_stylebox_override(&"separator", _divider(k))
	columns.add_child(divider)
	var right: VBoxContainer = VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override(&"separation", 0)
	columns.add_child(right)
	if card.get("date") is TextRef:
		var date: TextRef = card["date"]
		var line: Label = HdWidgets.line(
			right, _text(labels, date), BODY_SIZE, ParchmentSkin.INK, k
		)
		line.name = "CardDate"
		line.custom_minimum_size.y = ROW_HEIGHT * k
		texts.append(line.text)
	if card.has("reason"):
		var reason: String = _value(labels, card["reason"])
		HdWidgets.line(right, reason, BODY_SIZE, Color("821c12"), k, true)
		texts.append(reason)
	var rows: Array = card.get("rows", [])
	for index: int in rows.size():
		var row: Dictionary = rows[index]
		right.add_child(_row(labels, row, k, index < rows.size() - 1))
	if not closing.is_empty():
		var tail: Label = HdWidgets.line(right, closing, BODY_SIZE - 2, ParchmentSkin.INK, k)
		tail.name = "CardClosing"
		tail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		# 折行要有宽度，否则一字一行把卡片撑高。
		tail.custom_minimum_size = Vector2(RIGHT_WIDTH * k, ROW_HEIGHT * k)
		texts.append(closing)
	var footer: HBoxContainer = HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override(&"separation", roundi(28 * k))
	stack.add_child(footer)
	var style: StringName = &"primary"
	if not str(card.get("load_slot", "")).is_empty():
		var load_text: String = _text(labels, TextRef.ui("ending.defeat.load"))
		load_latest = (
			HdWidgets.button(footer, art, load_text, &"primary", k, BUTTON)
			if art != null
			else _plain_button(footer, load_text, k)
		)
		load_latest.name = "LoadLatest"
		UiScale.touch_minimum(load_latest, Vector2(140, 44))
		style = &"secondary"
		var summary: String = _value(labels, card.get("summary"))
		var detail: Label = HdWidgets.line(stack, summary, 22, ParchmentSkin.MUTED, k)
		detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		texts.append(summary)
	var label: String = _text(labels, TextRef.ui("ending.card.back"))
	back = (
		HdWidgets.button(footer, art, label, style, k, BUTTON)
		if art != null
		else _plain_button(footer, label, k)
	)
	back.name = "BackToTitle"
	back.pressed.connect(func() -> void: chosen.emit(&"title"))
	if load_latest != null:
		load_latest.pressed.connect(func() -> void: chosen.emit(&"load_latest"))
	UiScale.touch_minimum(back, Vector2(140, 44))
	return panel


## 卡片放到画面中央（定稿帧的位置按 1920 设计值等比）。
func place(viewport: Vector2, k: float) -> void:
	if not is_instance_valid(panel):
		return
	panel.reset_size()
	panel.size = Vector2(maxf(panel.size.x, RECT.size.x * k), maxf(panel.size.y, RECT.size.y * k))
	panel.position = ((viewport - panel.size) * 0.5).round()


func _hero_column(art: ArtResolver, labels: Callable, card: Dictionary, k: float) -> Control:
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "CardHero"
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override(&"separation", roundi(14 * k))
	column.custom_minimum_size.x = 380 * k
	var slot: CenterContainer = CenterContainer.new()
	column.add_child(slot)
	var hero: int = card.get("hero", -1)
	var holder: Control = Control.new()
	holder.custom_minimum_size = Vector2.ONE * FACE * k
	slot.add_child(holder)
	var face: TextureRect = TextureRect.new()
	face.name = "CardFace"
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	face.clip_contents = true
	face.texture = UiSkinHd.hero_face(art, hero) if art != null and hero >= 0 else null
	var inset: float = FACE * k * 12.0 / 128.0
	face.position = Vector2.ONE * inset
	face.size = Vector2.ONE * (FACE * k - inset * 2.0)
	holder.add_child(face)
	var frame: TextureRect = TextureRect.new()
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.texture = UiSkinHd.texture(art, "portrait.frame_square") if art != null else null
	frame.size = Vector2.ONE * FACE * k
	holder.add_child(frame)
	var name_text: String = _value(labels, card.get("name"))
	var name_label: Label = HdWidgets.line(column, name_text, NAME_SIZE, ParchmentSkin.INK, k, true)
	name_label.name = "CardName"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if card.has("rank"):
		var rank: Label = HdWidgets.line(
			column, _value(labels, card["rank"]), RANK_SIZE, ParchmentSkin.MUTED, k
		)
		rank.name = "CardRank"
		rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return column


func _row(labels: Callable, row: Dictionary, k: float, rule: bool) -> Control:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 0)
	var line: HBoxContainer = HBoxContainer.new()
	line.name = "CardRow_" + str(row.get("key", ""))
	line.custom_minimum_size.y = ROW_HEIGHT * k
	box.add_child(line)
	var label_ref: TextRef = row["label"]
	var label: Label = HdWidgets.line(
		line, _text(labels, label_ref), BODY_SIZE, ParchmentSkin.MUTED, k
	)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value_ref: TextRef = row["value"]
	var value: Label = HdWidgets.line(
		line, _text(labels, value_ref), BODY_SIZE, ParchmentSkin.INK, k
	)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.custom_minimum_size.x = 80 * k
	line.add_child(Control.new())
	(line.get_child(2) as Control).custom_minimum_size.x = 48 * k
	texts.append(label.text)
	texts.append(value.text)
	if rule:
		var bar: ColorRect = ColorRect.new()
		bar.color = Color(ParchmentSkin.LINE, 0.35)
		bar.custom_minimum_size.y = maxf(1.0, 1.5 * k)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(bar)
	return box


func _divider(k: float) -> StyleBoxLine:
	var line: StyleBoxLine = StyleBoxLine.new()
	line.vertical = true
	line.color = Color(ParchmentSkin.LINE, 0.45)
	line.thickness = maxi(1, roundi(2 * k))
	return line


func _plain_button(parent: Control, text: String, k: float) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size = BUTTON * k
	parent.add_child(button)
	return button


func _value(labels: Callable, value: Variant) -> String:
	if value is TextRef:
		var ref: TextRef = value
		return _text(labels, ref)
	return "" if value == null else str(value)


func _text(labels: Callable, ref: TextRef) -> String:
	if labels.is_valid():
		var value: String = labels.call(ref)
		return value
	return String(ref.id)


func handle_action(event: InputEvent) -> bool:
	if GameInputActions.pressed(event, &"app_cancel"):
		back.grab_focus()
	elif GameInputActions.pressed(event, &"app_confirm"):
		chosen.emit(&"load_latest" if load_latest != null and load_latest.has_focus() else &"title")
	elif load_latest != null and GameInputActions.pressed(event, &"app_left"):
		load_latest.grab_focus()
	elif load_latest != null and GameInputActions.pressed(event, &"app_right"):
		back.grab_focus()
	else:
		return false
	return true
