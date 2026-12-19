# A3 ⑤ 银行金额输入区（定稿帧 08 银-03，T3 小卡）：数量框 A 的紧凑排版，贴在账本卡下、与账本卡同宽。
# 标题（命令名）与问句、减 数字 加一行、滑条与 0／上限刻度、借后欠款与每月利息一行、确认与取消靠右。
# 只改尺寸与显隐，不换部件：数值仍由 GameUi 的 SpinBox 持有，滑条、加减、键入、手柄肩键与 X/Y 照旧；
# 四个步进小钮不画（定稿帧没有，手柄提示条已写 LB/RB 一档、X 最大）。HdNumberInput.fit 在账本卡在场时调用。
class_name BankAmountCard
extends RefCounted

## 卡内边距（1920 设计单位，比通用数量卡的 48×36 窄，内容宽 556 才放得下）。
const PAD: Vector2 = Vector2(40, 18)
const GAP: int = 8
## 标题（命令名）字号：比通用数量卡的 40 号小一档，与账本卡标题同号。
const HEAD_SIZE: int = 34
const STEP_SIDE: float = 56.0
const FIELD: Vector2 = Vector2(420, 56)
const DIGIT_SIZE: int = 36
## 数字框上下内边距（通用数量框 A 的框高按 76 号大字留，这里只放 40 号）。
const FIELD_INSET: float = 4.0
const SLIDER_HEIGHT: float = 28.0
const KNOB_SIDE: float = 30.0
const BUTTON: Vector2 = Vector2(160, 48)
## 两钮字号（1920 设计值，比正文 24 号大一号，与金额卡按钮同档）。
const BUTTON_TEXT: int = 26


## width：卡宽（1920 设计单位）；银行与账本卡同宽，酒馆招募卡（样板 Q12）用 Q12_WIDTH。
static func compact(
	ui: GameUi, art: ArtResolver, k: float, width: float = BankLedger.RECT.size.x
) -> void:
	var style: StyleBoxTexture = ParchmentSkin.panel(art, k)
	style.content_margin_left = PAD.x * k
	style.content_margin_right = PAD.x * k
	style.content_margin_top = PAD.y * k
	style.content_margin_bottom = PAD.y * k
	ui._panel.add_theme_stylebox_override(&"panel", style)
	ui._list.add_theme_constant_override(&"separation", roundi(GAP * k))
	ui._menu_column.add_theme_constant_override(&"separation", roundi(GAP * 0.5 * k))
	# 定稿帧的输入区标题下不画细线。
	var rule: Control = ui._menu_column.get_node_or_null(^"ParchmentRule") as Control
	if rule != null:
		rule.hide()
	var list: VBoxContainer = ui._list
	# 问句已由银行流程写在标题行右侧（HdNumberInput.status），列表里不再重复一行。
	var head: HBoxContainer = ui._menu_column.get_node_or_null(^"ParchmentHead") as HBoxContainer
	if head != null and is_instance_valid(ui._title):
		var asked: Label = head.get_child(head.get_child_count() - 1) as Label
		if asked != null and not asked.text.is_empty():
			ui._title.hide()
		var command: Label = head.get_child(0) as Label
		if command != null:
			_font(command, TextFit.font_size(HEAD_SIZE, k), k)
	var row: HBoxContainer = list.get_node_or_null(^"NumberRow") as HBoxContainer
	if row != null:
		row.add_theme_constant_override(&"separation", roundi(12 * k))
		for child: Node in row.get_children():
			var step: Button = child as Button
			if step != null:
				_minimum(step, Vector2.ONE * STEP_SIDE * k, k)
				_inset(step, 14 * k)
		if is_instance_valid(ui._number):
			_minimum(ui._number, FIELD * k, k)
			var size: int = ceili(DIGIT_SIZE * k)
			var edit: LineEdit = ui._number.get_line_edit()
			_font(edit, size, k)
			var field: StyleBox = edit.get_theme_stylebox(&"normal").duplicate() as StyleBox
			field.content_margin_top = FIELD_INSET * k
			field.content_margin_bottom = FIELD_INSET * k
			edit.add_theme_stylebox_override(&"normal", field)
			var shown: Label = ui._number.get_node_or_null(^"Shown") as Label
			if shown != null:
				_font(shown, size, k)
	var content: float = width * k - 2.0 * PAD.x * k
	for child: Node in list.get_children():
		var slider: HSlider = child as HSlider
		if slider != null:
			_minimum(slider, Vector2(content, SLIDER_HEIGHT * k), k)
			var knob: Texture2D = ParchmentSkin.icon(art, "slider.knob", KNOB_SIDE * k)
			slider.add_theme_icon_override(&"grabber", knob)
			var hover: Texture2D = ParchmentSkin.icon(art, "slider.knob.hover", KNOB_SIDE * k)
			slider.add_theme_icon_override(&"grabber_highlight", hover)
	var bounds: Control = list.get_node_or_null(^"NumberBounds") as Control
	if bounds != null:
		_minimum(bounds, Vector2(content, bounds.custom_minimum_size.y), k)
		if BankLedger.below(ui.facility_view).size.x > 0 and not bounds.has_node(^"Maximum"):
			var maximum: Button = Button.new()
			maximum.name = "Maximum"
			maximum.text = ui.label(TextRef.ui("harbor.quick.max"))
			maximum.focus_mode = Control.FOCUS_NONE
			maximum.disabled = not ui._number.editable
			maximum.custom_minimum_size.x = 100 * k
			ParchmentSkin.button(maximum, art, "step", TextFit.font_size(24, k))
			maximum.pressed.connect(
				func() -> void: HdNumberInput.adjust(ui._number, ui._number.max_value)
			)
			bounds.add_child(maximum)
			bounds.move_child(maximum, 1)
	for key: NodePath in [^"NumberSteps", ^"PadHint"]:
		var hidden: Control = list.get_node_or_null(key) as Control
		if hidden != null:
			hidden.hide()
	# A3 船-14：换型红字警示行与“改装后”同左沿。
	for key: NodePath in [^"Result", ^"Warn"]:
		var line: Label = list.get_node_or_null(key) as Label
		if line != null:
			line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var buttons: HBoxContainer = _buttons(ui)
	if buttons != null:
		buttons.alignment = BoxContainer.ALIGNMENT_END
		for child: Node in buttons.get_children():
			var button: Button = child as Button
			if button != null:
				_minimum(button, BUTTON * k, k)
				# 主导 11-20：两钮字号与卡上正文同一规则（TextFit 下限），各档比例一致，不比正文大一截。
				_font(button, TextFit.font_size(BUTTON_TEXT, k), k)


## 确认与取消所在的一行（HdNumberInput.pair 建的无名横排）。
static func _buttons(ui: GameUi) -> HBoxContainer:
	for child: Node in ui._list.get_children():
		var row: HBoxContainer = child as HBoxContainer
		if row == null or row.name in [&"NumberRow", &"NumberSteps", &"NumberBounds"]:
			continue
		if is_instance_valid(ui._facility_back) and ui._facility_back.get_parent() == row:
			return row
	return null


## 加减钮里的图形按新尺寸收边距。
static func _inset(step: Button, inset: float) -> void:
	for child: Node in step.get_children():
		var glyph: TextureRect = child as TextureRect
		if glyph != null:
			glyph.offset_left = inset
			glyph.offset_top = inset
			glyph.offset_right = -inset
			glyph.offset_bottom = -inset


## 尺寸与字号都登记逻辑值，免得宿主换倍率时被 UiScale.rescale_controls 再放大一次。
## 按设施版式倍率（k×1.5，1280 设计单位）折算，不读 UiScale.factor：宿主可能还没刷新倍率。
static func _minimum(control: Control, pixels: Vector2, k: float) -> void:
	control.custom_minimum_size = pixels
	control.set_meta(&"ui_logical_minimum", pixels / (k * 1.5))


static func _font(control: Control, pixels: int, k: float) -> void:
	control.add_theme_font_size_override(&"font_size", pixels)
	control.set_meta(&"ui_logical_font", pixels / (k * 1.5))


## 银-03 左下提示条（FacilityChrome.hints 在账本卡在场的数量输入时转到这里）。
## 手柄按 NumberPadInput：←→ ±1、LB/RB 一档、Y 直达上限；键盘直接键入数字（数量框不接上下键）。
static func hints(ui: GameUi) -> Dictionary:
	var word: Callable = func(id: String) -> String: return ui.label(TextRef.ui(id))
	var amount: String = word.call("number.hint.amount")
	var confirm: String = word.call("hud.hint.confirm")
	var back: String = word.call("common.back")
	return {
		&"mouse":
		[
			["mouse_wheel", word.call("number.hint.wheel"), amount],
			["mouse_left", word.call("hud.hint.left_click"), confirm],
			["mouse_right", word.call("preferences.hint.right_click"), back],
		],
		&"keyboard": [["", "0–9", amount], ["enter", "Enter", confirm], ["esc", "Esc", back]],
		&"controller":
		[
			["", "←→", amount],
			["", "LB/RB", ui.label(TextRef.ui("number.hint.step", [ui.number_big_step()]))],
			["y", "Y", word.call("number.hint.max")],
			["a", "A", confirm],
			["b", "B", back],
		],
	}
