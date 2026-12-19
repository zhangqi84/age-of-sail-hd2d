# RC-099（用户亲报）：数量框超限时保留输入原文并提示，首次确认只纠偏。
# 丙级系统框（用户 2026-11-03“甲 金线深底”）：HD 皮肤写成贴在框下的小签，深底金细边，前面一个橙点。
# 所有带上限的数量输入（存取款、借还款、买卖、补给、舰队分配）都经 GameUi.input_number。
class_name NumberCap
extends RefCounted

## 小签左侧橙点：留出的宽度与半径（1920 像素）。
const DOT_ROOM: float = 18.0
const DOT_RADIUS: float = 5.0


## 给数量框接上键入夹值与说明行；说明行放在框所在行之后，键入回到上限以内时收起。
## RC-119：超限说明与手柄说明（PadHint）出现或收起时调 relayout，宿主按新内容重算窗高，
## 否则多出一行后窗口出滚动条、底部“确认/返回”被裁。
static func attach(
	list: VBoxContainer, number: SpinBox, labeler: Callable, relayout: Callable = Callable()
) -> Label:
	var note: Label = Label.new()
	note.name = "OverMax"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dress(note)
	note.hide()
	list.add_child(note)
	var holder: Node = number.get_parent()
	if holder != list and holder.get_parent() == list:
		list.move_child(note, holder.get_index() + 1)
	elif holder == list:
		list.move_child(note, number.get_index() + 1)
	if relayout.is_valid():
		for line: Node in [note, list.find_child("PadHint", true, false)]:
			if line is CanvasItem:
				(line as CanvasItem).visibility_changed.connect(relayout, CONNECT_DEFERRED)
	if not number.has_meta(&"normal_ink"):
		HdNumberInput.bind_editor(number)
	number.value_changed.connect(
		func(value: float) -> void:
			if number.get_meta(&"invalid_text", false):
				note.text = labeler.call(TextRef.ui("world.number.prompt"))
				note.show()
				return
			note.visible = number.get_meta(&"outside", false)
			if note.visible:
				var raw: String = number.get_meta(&"dirty_text", "")
				var parsed: Dictionary = HdEditableNumber.parse_text(raw.trim_suffix(number.suffix))
				var typed: int = parsed["value"]
				var key: String = "number.over_max" if typed > value else "number.below_min"
				note.text = labeler.call(TextRef.ui(key, [roundi(value)]))
	)
	return note


## 小签样式：按文字收宽、居中，左边距里画橙点。
static func _dress(note: Label) -> void:
	var k: float = UiScale.factor / 1.5
	var box: StyleBoxFlat = UiSkinHd.tag_box(k)
	box.content_margin_left += DOT_ROOM * k
	note.add_theme_stylebox_override(&"normal", box)
	note.add_theme_color_override(&"font_color", UiSkinHd.CREAM)
	note.add_theme_font_override(&"font", UiSkinHd.font())
	note.autowrap_mode = TextServer.AUTOWRAP_OFF
	note.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	note.draw.connect(
		func() -> void:
			var radius: float = DOT_RADIUS * k
			var center: Vector2 = Vector2(
				box.content_margin_left - DOT_ROOM * k * 0.6, note.size.y * 0.5
			)
			note.draw_circle(center, radius, UiSkinHd.ALERT)
	)
