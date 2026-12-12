# 存读档图 13：场景缩略图、编号、日期、港名与姓名、主角像章。
# 文字全部取自原有存档摘要（SaveEntryFlow.slot_label 的参数），只拆开显示，选项值不变。
# RC-258：编号列按整张列表最宽的编号（“自动存档 1”）留宽，不压到
# 港名上。最新的自动档编号只写“自动存档 1”，头像下沿压一块金色“最新”小牌（用户 11-09），不折行。
# 行里已分列写全，不再挂原生悬停提示（无底框的浮字停在列表外面）。
class_name HdSaveRow
extends RefCounted

const SystemPage = preload("res://game/ui/system_page.gd")
const HEIGHT: float = 140.0
const THUMB: Vector2 = Vector2(170, 96)
const FACE: float = 108.0
## 编号文字与港名列之间至少留的空白（1920 像素）。
const NUMBER_GAP: float = 12.0
## 港名文字与日期列之间至少留的空白（1920 像素，RC-059）。
const PORT_GAP: float = 12.0
## “最新”小牌字号（相对行字号）与内边距（1920 像素）。
const BADGE_SCALE: float = 0.6
const BADGE_PAD: Vector2 = Vector2(6.0, 1.0)


## 列表行高（1920 像素）。
static func height() -> float:
	return HdSaveRowPaper.HEIGHT if HdSaveLayout.paper() else HEIGHT


## 行字号（1920 下 30，随界面倍率）。先扣掉浮点误差再向上取整：80% 时 30×0.8 算出 24.000001，
## 原先取成 25，比列宽放大得多，五字港名、六字姓名就放不下（RC-059 余差）。
static func font_size(k: float) -> int:
	return ceili(UiSkinHd.MENU_SIZE * 1.5 * k - 0.001)


## 有效存档与空槽分列，损坏槽保留整句。
static func dress(
	button: Button,
	option: MenuOption,
	status: SaveSlotStatus,
	labeler: Callable,
	art: ArtResolver,
	k: float,
	number_width: float = 0.0,
	port_width: float = 0.0
) -> void:
	var summary: TextRef = _summary(option)
	if HdSaveLayout.paper():
		HdSaveRowPaper.dress(button, summary, status, labeler, art, k)
		return
	if art != null:
		SystemPage.row(button, art, k, 48.0)
	button.custom_minimum_size.y = roundi(HEIGHT * k)
	var cells: Array[String] = []
	if (
		status.valid
		and status.info != null
		and summary != null
		and summary.id == &"ui:save.summary"
		and summary.args.size() == 6
	):
		var date: GameDate = status.info.date
		cells = [
			_text(labeler, _number(summary)),
			_text(labeler, summary.args[5]),
			_text(labeler, TextRef.ui("save.date", [date.year, date.month, date.day])),
			_text(labeler, summary.args[1]),
		]
	elif summary != null and summary.id == &"ui:save.empty_slot" and summary.args.size() == 1:
		cells = [_text(labeler, summary.args[0]), _text(labeler, TextRef.ui("save.empty"))]
	var holder: Control = button.get_node_or_null(^"HdRow") as Control
	if holder != null:
		holder.free()
	if cells.is_empty():
		# 异常档保留规则层的说明及原来的禁用状态。
		return
	button.tooltip_text = ""
	button.text = ""
	holder = Control.new()
	holder.name = "HdRow"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(holder)
	var labels: Array[Label] = []
	for index: int in cells.size():
		var ink: Color = ParchmentSkin.MUTED if index == 3 else ParchmentSkin.INK
		var label: Label = HdWidgets.line(
			holder, cells[index], 30, ParchmentSkin.OFF if button.disabled else ink, k, index == 0
		)
		label.add_theme_font_size_override(&"font_size", font_size(k))
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if index != 0:
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		labels.append(label)
	if cells.size() == 4:
		var thumb: Control = HdSaveRowPaper._thumb(status, k)
		thumb.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		thumb.position = Vector2(48, (HEIGHT - THUMB.y) * 0.5) * k
		thumb.size = THUMB * k
		holder.add_child(thumb)
		var medal: DialogMedallion = DialogMedallion.new()
		medal.set_art(art)
		medal.show_face(UiSkinHd.hero_face(art, status.info.hero_id))
		holder.add_child(medal)
		if _latest(summary):
			holder.add_child(_badge(_text(labeler, TextRef.ui("save.latest_badge")), Rect2(), k))
		labels[3].set_meta(&"full_text", cells[3])
		labels[3].resized.connect(_elide.bind(labels[3]))
	if art != null:
		var rule: Control = HdWidgets.rule(holder, art, k)
		rule.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		rule.offset_top = -4 * k
		rule.offset_bottom = 0
	var layout: Callable = _place.bind(holder, labels, k, number_width, port_width)
	holder.resized.connect(layout)
	layout.call()


## 港名和姓名同列分两行。窄行先收起缩略图，再按真实字宽为编号与日期留位。
static func _place(
	holder: Control, labels: Array[Label], k: float, number_width: float, port_width: float
) -> void:
	var width: float = holder.size.x / k
	var wide: bool = width >= 1040
	var left: float = 248 if wide else 54
	var number: float = maxf(number_width, _ink(labels[0]) / k)
	var date: float = left + maxf(226 if wide else 172, number + NUMBER_GAP)
	var right: float = width - (164 if wide else 122)
	var city: float = maxf(date + 272, right - maxf(198, port_width))
	labels[0].position = Vector2(left * k, 0)
	labels[0].size = Vector2((date - left) * k, holder.size.y)
	if labels.size() == 2:
		labels[1].position = Vector2(city * k, 0)
		labels[1].size = Vector2(maxf(0, width - city - 24) * k, holder.size.y)
		return
	city = maxf(city, date + _ink(labels[2]) / k + PORT_GAP)
	labels[2].position = Vector2(date * k, 0)
	labels[2].size = Vector2((city - date) * k, holder.size.y)
	for index: int in [1, 3]:
		labels[index].position = Vector2(city * k, holder.size.y * (0.12 if index == 1 else 0.5))
		labels[index].size = Vector2(maxf(0, right - city) * k, holder.size.y * 0.38)
	var thumb: Control = holder.get_node(^"ThumbFrame")
	thumb.visible = wide
	var medal: DialogMedallion = holder.get_node(^"DialogMedallion")
	var center: Vector2 = Vector2((width - (94 if wide else 60)) * k, holder.size.y * 0.5)
	var scale: float = FACE * k / DialogMedallion.CANVAS.size.x
	medal.place(center - DialogMedallion.CANVAS.get_center() * scale, scale)
	var badge: Label = holder.get_node_or_null(^"LatestBadge") as Label
	if badge != null:
		badge.position = center + Vector2(-badge.size.x * 0.5, 46 * k - badge.size.y * 0.5)


## 标签文字按字体字号量出的宽度（像素）。
static func _ink(label: Label) -> float:
	var font: Font = label.get_theme_font(&"font")
	var size: int = label.get_theme_font_size(&"font_size")
	return font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## 姓名放不下时自己截断并补“…”（RC-059：引擎的省略号截断在窄列里会不画省略号）；放得下写全名。
static func _elide(label: Label) -> void:
	if not is_instance_valid(label):
		return
	var full: String = label.get_meta(&"full_text", label.text)
	var font: Font = label.get_theme_font(&"font")
	var size: int = label.get_theme_font_size(&"font_size")
	var room: float = label.size.x
	if font.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= room:
		label.text = full
		return
	var cut: int = full.length() - 1
	while cut > 0:
		var trial: String = full.left(cut) + "…"
		if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= room:
			break
		cut -= 1
	label.text = full.left(cut) + "…"


## 这一行编号列的文字（有效档与空槽；结局档取里面的摘要）；不拆列的行为空。
static func number_text(option: MenuOption, labeler: Callable) -> String:
	var summary: TextRef = _summary(option)
	if summary == null or summary.args.is_empty():
		return ""
	if summary.id in [&"ui:save.summary", &"ui:save.empty_slot"]:
		return _text(labeler, _number(summary))
	return ""


## 这一行港名列的文字（有效档）；其他行为空。
static func port_text(option: MenuOption, status: SaveSlotStatus, labeler: Callable) -> String:
	var summary: TextRef = _summary(option)
	if (
		status == null
		or not status.valid
		or summary == null
		or summary.id != &"ui:save.summary"
		or summary.args.size() != 6
	):
		return ""
	return _text(labeler, summary.args[5])


## 一列文字的最大宽度（1920 像素），字体与字号同 dress（编号列、港名列共用）。
static func number_width(texts: Array[String], k: float) -> float:
	var font: Font = UiSkinHd.font()
	var size: int = font_size(k)
	var widest: float = 0.0
	for text: String in texts:
		widest = maxf(widest, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	return widest / k if k > 0.0 else widest


## 编号：最新的自动档换成不带“（最新）”的同一编号（save.auto_slot），“最新”另画小牌。
static func _number(summary: TextRef) -> Variant:
	if _latest(summary):
		var latest: TextRef = summary.args[0]
		return TextRef.ui("save.auto_slot", latest.args)
	return summary.args[0]


static func _latest(summary: TextRef) -> bool:
	if summary == null or summary.args.is_empty() or not summary.args[0] is TextRef:
		return false
	var number: TextRef = summary.args[0]
	return number.id == &"ui:save.auto_latest"


## 金底深字的“最新”小牌，压在头像下沿居中（与主按钮同一套金色）。
static func _badge(text: String, slot: Rect2, k: float) -> Label:
	var badge: Label = Label.new()
	badge.name = "LatestBadge"
	badge.text = text
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_theme_font_override(&"font", UiSkinHd.font(true))
	badge.add_theme_font_size_override(
		&"font_size", ceili(UiSkinHd.MENU_SIZE * 1.5 * BADGE_SCALE * k)
	)
	badge.add_theme_color_override(&"font_color", UiSkinHd.PRIMARY_INK)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = UiSkinHd.PRIMARY_FILL
	style.border_color = UiSkinHd.TRIANGLE_EDGE
	style.set_border_width_all(maxi(1, roundi(k)))
	style.set_corner_radius_all(roundi(4.0 * k))
	style.content_margin_left = BADGE_PAD.x * k
	style.content_margin_right = BADGE_PAD.x * k
	style.content_margin_top = BADGE_PAD.y * k
	style.content_margin_bottom = BADGE_PAD.y * k
	badge.add_theme_stylebox_override(&"normal", style)
	var size: Vector2 = badge.get_combined_minimum_size()
	badge.size = size
	badge.position = Vector2(slot.get_center().x - size.x * 0.5, slot.end.y - size.y * 0.6)
	return badge


static func _summary(option: MenuOption) -> TextRef:
	var summary: TextRef = option.label
	if summary != null and summary.id == &"ui:save.ending_slot" and summary.args.size() == 1:
		var nested: Variant = summary.args[0]
		if nested is TextRef:
			summary = nested
	return summary


static func _text(labeler: Callable, value: Variant) -> String:
	if value is TextRef:
		var text: String = labeler.call(value)
		return text
	return str(value)
