# 验收：无（A2 城市 16 定稿帧；主导 2026-11-12 评审要求照原型重排）
# 港内羊皮纸存档列表的一行：左列“N 号档”，中间两行——上行人名＋港名，下行日期＋持金＋游玩时长，
# 右端缩略图位（有图放图，没有时留羊皮纸空框，行高不变）；空槽只写编号与“空”。
# 持金、缩略图取 #1260 的 SaveSlotInfo.gold / thumbnail（动态取值，旧版没有时不写、留空框）。
class_name HdSaveRowPaper
extends RefCounted

## 1920 设计值：行高、编号列宽、正文左缘、上下行顶边、字号、缩略图、右内边距。
const HEIGHT: float = 104.0
const NUMBER_X: float = 24.0
## RC-312：编号列要放得下“自动存档 1”（1280 下字号不能再缩），正文左缘随之右移。
const TEXT_X: float = 178.0
const LINE_TOP: Array[float] = [16.0, 56.0]
const SIZES: Array[int] = [26, 22]
const THUMB: Vector2 = Vector2(136, 76)
const RIGHT: float = 20.0
## 缩略图空框：纸色底、淡墨细边。
const FRAME_BACK: Color = Color8(232, 214, 176)


static func dress(
	button: Button,
	summary: TextRef,
	status: SaveSlotStatus,
	labeler: Callable,
	_art: ArtResolver,
	k: float
) -> void:
	var holder: Control = button.get_node_or_null(^"HdRow") as Control
	if holder != null:
		holder.free()
	if summary == null:
		return
	var number: String = ""
	var lines: Array[String] = []
	var valid: bool = (
		status.valid
		and status.info != null
		and summary.id == &"ui:save.summary"
		and summary.args.size() == 6
	)
	if valid:
		number = HdSaveRow._text(labeler, _short(HdSaveRow._number(summary)))
		# 主导 11-12：港内列表写全名“若昂·佛朗哥”（摘要里是短名）。
		var full: Variant = status.info.get(&"hero_full")
		var name: String = HdSaveRow._text(labeler, full if full is TextRef else summary.args[1])
		var port: String = HdSaveRow._text(labeler, summary.args[5])
		lines.append("%s　%s" % [name, port])
		lines.append(_second_line(status.info, labeler))
	elif summary.id == &"ui:save.empty_slot" and summary.args.size() == 1:
		number = HdSaveRow._text(labeler, _short(summary.args[0]))
		lines.append(HdSaveRow._text(labeler, TextRef.ui("save.empty")))
	else:
		return
	button.tooltip_text = ""
	button.text = ""
	# 与列表行距同一取整（SaveSlotList._pitch）：多出的小数像素会让末行算作“露出半行”被藏掉。
	button.custom_minimum_size.y = roundi(HEIGHT * k)
	holder = Control.new()
	holder.name = "HdRow"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(holder)
	var labels: Array[Label] = []
	var head: Label = _label(holder, number, 26, Vector2(NUMBER_X, 0), k)
	# 无锚定的标签宽度为 0，省略号裁切会把编号整个裁掉，所以给足编号列宽。
	head.size = Vector2(TEXT_X - NUMBER_X - 8.0, HEIGHT) * k
	labels.append(head)
	for index: int in lines.size():
		var top: float = LINE_TOP[index] if valid else (HEIGHT - 40.0) * 0.5
		var line: Label = _label(holder, lines[index], SIZES[index], Vector2(TEXT_X, top), k)
		line.size.y = 40.0 * k
		line.anchor_right = 1.0
		line.offset_right = -(THUMB.x + RIGHT * 2.0) * k
		labels.append(line)
	if valid:
		holder.add_child(_thumb(status, k))
	var recolor: Callable = func() -> void:
		for index: int in labels.size():
			var ink: Color = ParchmentSkin.INK if index < 2 and valid else ParchmentSkin.MUTED
			if button.disabled:
				ink = ParchmentSkin.OFF
			labels[index].add_theme_color_override(&"font_color", ink)
	button.focus_entered.connect(recolor)
	button.focus_exited.connect(recolor)
	recolor.call()


## 原型 16：手动槽写“1 号档”（save.slot → save.slot_short）；自动槽等其他槽名照旧。
static func _short(label: Variant) -> Variant:
	if label is TextRef:
		var ref: TextRef = label
		if ref.id == &"ui:save.slot":
			return TextRef.ui("save.slot_short", ref.args)
	return label


## 下行：日期、持金（有就写）、游玩时长 hh:mm。
static func _second_line(info: SaveSlotInfo, labeler: Callable) -> String:
	var date: GameDate = info.date
	var parts: Array[String] = [
		HdSaveRow._text(labeler, TextRef.ui("save.date", [date.year, date.month, date.day]))
	]
	var gold: Variant = info.get(&"gold")
	if gold is int:
		var amount: int = gold
		parts.append(HdSaveRow._text(labeler, DisplayFormat.purse(amount)))
	var minutes: int = floori(maxi(0, info.game_time_seconds) / 60.0)
	parts.append("%02d:%02d" % [floori(minutes / 60.0), minutes % 60])
	return "　".join(parts)


## 右端缩略图位：有图放图，没有留空框（行高、列位不变）。
static func _thumb(status: SaveSlotStatus, k: float) -> Control:
	var frame: Panel = Panel.new()
	frame.name = "ThumbFrame"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back: StyleBoxFlat = StyleBoxFlat.new()
	back.bg_color = FRAME_BACK
	back.border_color = Color(ParchmentSkin.MUTED, 0.6)
	back.set_border_width_all(maxi(1, roundi(2.0 * k)))
	frame.add_theme_stylebox_override(&"panel", back)
	frame.anchor_left = 1.0
	frame.anchor_right = 1.0
	frame.offset_right = -RIGHT * k
	frame.offset_left = frame.offset_right - THUMB.x * k
	frame.offset_top = (HEIGHT - THUMB.y) * 0.5 * k
	frame.offset_bottom = frame.offset_top + THUMB.y * k
	var bytes: Variant = status.info.get(&"thumbnail")
	if bytes is PackedByteArray:
		var raw: PackedByteArray = bytes
		var texture: Texture2D = SaveThumbnail.texture_of(raw)
		if texture != null:
			var picture: TextureRect = TextureRect.new()
			picture.name = "Thumbnail"
			picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
			picture.texture = texture
			picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			picture.clip_contents = true
			picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			var inset: float = maxf(1.0, 2.0 * k)
			picture.offset_left = inset
			picture.offset_top = inset
			picture.offset_right = -inset
			picture.offset_bottom = -inset
			frame.add_child(picture)
	return frame


static func _label(parent: Control, text: String, size: int, at: Vector2, k: float) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.position = at * k
	label.add_theme_font_override(&"font", UiSkinHd.font(size >= 26))
	label.add_theme_font_size_override(&"font_size", TextFit.font_size(size, k))
	parent.add_child(label)
	return label


## 面板底边一行说明：“左键 确认　右键 返回”（取代深色确认／返回钮）。
static func footer(ui: GameUi, k: float) -> void:
	var line: Label = ui._menu_column.get_node_or_null(^"HdSaveFooter") as Label
	if line == null:
		line = Label.new()
		line.name = "HdSaveFooter"
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui._menu_column.add_child(line)
	ui._menu_column.move_child(line, ui._menu_column.get_child_count() - 1)
	line.text = (
		"%s %s　%s %s"
		% [
			ui.label(TextRef.ui("hud.hint.left_click")),
			ui.label(TextRef.ui("hud.hint.confirm")),
			ui.label(TextRef.ui("preferences.hint.right_click")),
			ui.label(TextRef.ui("common.back")),
		]
	)
	ParchmentSkin.text(line, ParchmentSkin.MUTED, TextFit.font_size(20, k))
	line.show()
