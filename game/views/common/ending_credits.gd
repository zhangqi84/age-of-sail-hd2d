# A4 片尾滚动区（结-08 历史尾声、结-10 制作名单）：夹在上下遮幅之间，字幕列再压一道暗底，上下各一道渐隐。
# 只管排版与内容；滚动的快慢、跳过由结局视图驱动（移动 body.position.y）。
class_name EndingCredits
extends Control

const GOLD: Color = Color("e6cf94")
const INK: Color = Color("f3e8cf")
## 1920 设计值：字幕列宽、正文宽、段间空白、渐隐高度。
const COLUMN: float = 1320.0
const TEXT_WIDTH: float = 1240.0
const GAP: float = 72.0
const FADE: float = 160.0
## 字幕列暗底两侧的羽化宽度（1920 设计值）与中段不透明度。门槛实拍（11-23）：原来是硬边矩形，
## 插画上看得出一条比两侧暗的竖条；定稿是整幅均匀压暗、看不出字幕列，改成两侧渐隐。
const FEATHER: float = 300.0
const COLUMN_ALPHA: float = 0.35

var body: VBoxContainer
var _column: TextureRect
var _fades: Array[TextureRect] = []


func _init() -> void:
	name = "CreditsScroll"
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column = TextureRect.new()
	_column.name = "Column"
	_column.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_column.stretch_mode = TextureRect.STRETCH_SCALE
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_column)
	body = VBoxContainer.new()
	body.name = "Body"
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(body)
	for bottom: bool in [false, true]:
		var fade: TextureRect = TextureRect.new()
		fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fade.texture = _edge(bottom)
		add_child(fade)
		_fades.append(fade)
	hide()


## band 为插画区（像素），k 为 1920 设计倍率，unit 为画面高 / 1080。
func place(band: Rect2, k: float, unit: float) -> void:
	position = band.position
	size = band.size
	var width: float = minf(band.size.x, (COLUMN + FEATHER * 2.0) * k)
	_column.size = Vector2(width, band.size.y)
	_column.position = Vector2((band.size.x - width) * 0.5, 0)
	_column.texture = column_texture(FEATHER * k / maxf(1.0, width))
	body.size.x = band.size.x
	body.add_theme_constant_override(&"separation", roundi(18 * k))
	for index: int in _fades.size():
		var fade: TextureRect = _fades[index]
		fade.size = Vector2(band.size.x, FADE * unit)
		fade.position = Vector2(0.0, 0.0 if index == 0 else band.size.y - fade.size.y)


## 内容块：kind 取 body（正文）、heading（栏目名）、name（署名）、small（许可小字）、dedication（致敬语）、gap。
func fill(blocks: Array[Dictionary], k: float) -> void:
	for child: Node in body.get_children():
		body.remove_child(child)
		child.queue_free()
	for block: Dictionary in blocks:
		var kind: StringName = block["kind"]
		if kind == &"gap":
			var gap: Control = Control.new()
			gap.custom_minimum_size.y = GAP * k
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			body.add_child(gap)
			continue
		var text: String = block.get("text", "")
		if kind == &"heading":
			body.add_child(heading_row(text, k, 30))
			continue
		body.add_child(_line(kind, text, k))


func content_height() -> float:
	# 只收高度：宽度保持整条插画区，字幕列才居中（reset_size 会把宽度也缩到最小）。
	var width: float = size.x
	body.reset_size()
	body.size.x = width
	return body.get_combined_minimum_size().y


## 历史尾声（结-08）：原版按固定宽度断行、段首缩进；每组按段首缩进连成段落，组与组之间空一段。
static func history_blocks(
	segment: EndingCutscenePlan.Segment, labels: Callable
) -> Array[Dictionary]:
	var blocks: Array[Dictionary] = []
	var offset: int = 0
	for group: int in segment.groups.size():
		var size: int = segment.groups[group]
		var text: String = ""
		for line: EndingCutscenePlan.Line in segment.lines.slice(offset, offset + size):
			var raw: String = _ref(labels, line.text)
			if not text.is_empty() and raw != raw.lstrip(" 　\t"):
				text += "\n"
			text += raw.strip_edges()
		offset += size
		blocks.append({"kind": &"body", "text": text})
		blocks.append({"kind": &"gap"})
	return blocks


## 制作名单（结-10，用户 11-14 定）：重制 ZQ；原作致敬；引擎、字库与音色库（帮助页致谢逐行）；末尾致敬语。
static func credit_blocks(labels: Callable) -> Array[Dictionary]:
	var blocks: Array[Dictionary] = []
	blocks.append({"kind": &"heading", "text": _text(labels, "ending.credits.remake")})
	blocks.append({"kind": &"name", "text": _text(labels, "ending.credits.remake_name")})
	blocks.append({"kind": &"gap"})
	blocks.append({"kind": &"heading", "text": _text(labels, "ending.credits.original")})
	blocks.append({"kind": &"name", "text": _text(labels, "ending.credits.original_body")})
	blocks.append({"kind": &"gap"})
	blocks.append({"kind": &"heading", "text": _text(labels, "ending.credits.assets")})
	var credits: PackedStringArray = _text(labels, "help.credits").split("\n")
	# 帮助页致谢首行是标题“致谢”、末行指向帮助的“下一页”；片尾没有下一页（主导 11-23 裁定），
	# 末行换成指向标题画面实际入口的一句。
	for index: int in range(1, credits.size() - 1):
		if not credits[index].strip_edges().is_empty():
			blocks.append({"kind": &"small", "text": credits[index].strip_edges()})
	blocks.append({"kind": &"small", "text": _text(labels, "ending.credits.licenses")})
	blocks.append({"kind": &"gap"})
	blocks.append({"kind": &"gap"})
	blocks.append({"kind": &"dedication", "text": _text(labels, "ending.credits.dedication")})
	return blocks


## 小标题：两侧“—◆—”金线，中间金色粗体（结-07 其后、结-10 栏目名）。
static func heading_row(text: String, k: float, size: int) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", roundi(28 * k))
	for index: int in 3:
		if index == 1:
			var label: Label = Label.new()
			label.name = "HeadingText"
			label.text = text
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.add_theme_font_override(&"font", UiSkinHd.font(true))
			label.add_theme_font_size_override(&"font_size", TextFit.font_size(size, k))
			label.add_theme_color_override(&"font_color", GOLD)
			row.add_child(label)
			continue
		var tick: EndingOrnament = EndingOrnament.new(&"tick")
		tick.k = k
		tick.custom_minimum_size = Vector2(80, 20) * k
		row.add_child(tick)
	return row


## 小标题按新倍率重排（窗口改变大小时）。
static func fit_heading(row: HBoxContainer, k: float, size: int) -> void:
	row.add_theme_constant_override(&"separation", roundi(28 * k))
	for child: Node in row.get_children():
		if child is EndingOrnament:
			var tick: EndingOrnament = child
			tick.k = k
			tick.custom_minimum_size = Vector2(80, 20) * k
			tick.queue_redraw()
		elif child is Label:
			(child as Label).add_theme_font_size_override(&"font_size", TextFit.font_size(size, k))
	row.reset_size()


func _line(kind: StringName, text: String, k: float) -> Label:
	var size: int = 30
	var color: Color = INK
	var bold: bool = false
	match kind:
		&"name":
			size = 34
		&"small":
			size = 22
			color = UiSkinHd.SECONDARY
		&"dedication":
			size = 32
			color = GOLD
			bold = true
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = TEXT_WIDTH * k
	label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override(&"font", UiSkinHd.font(bold))
	label.add_theme_font_size_override(&"font_size", TextFit.font_size(size, k))
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_constant_override(&"line_spacing", roundi(size * 0.9 * k))
	label.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.7))
	label.add_theme_constant_override(&"shadow_offset_y", maxi(1, roundi(2 * k)))
	return label


## 字幕列暗底：横向渐变，两侧 feather（占列宽的比例）内从透明过渡到 COLUMN_ALPHA，没有硬边。
static func column_texture(feather: float) -> Texture2D:
	var edge: float = clampf(feather, 0.0, 0.5)
	var gradient: Gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, edge, 1.0 - edge, 1.0])
	gradient.colors = PackedColorArray(
		[
			Color(0, 0, 0, 0),
			Color(0, 0, 0, COLUMN_ALPHA),
			Color(0, 0, 0, COLUMN_ALPHA),
			Color(0, 0, 0, 0),
		]
	)
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.0, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 256
	texture.height = 4
	return texture


static func _edge(bottom: bool) -> Texture2D:
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, Color(0, 0, 0, 0) if bottom else Color(0, 0, 0, 1))
	gradient.set_color(1, Color(0, 0, 0, 1) if bottom else Color(0, 0, 0, 0))
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.5, 0.0)
	texture.fill_to = Vector2(0.5, 1.0)
	texture.width = 4
	texture.height = 64
	return texture


static func _text(labels: Callable, key: String) -> String:
	var ref: TextRef = TextRef.ui(key)
	if labels.is_valid():
		var value: String = labels.call(ref)
		return value
	return String(ref.id)


static func _ref(labels: Callable, ref: TextRef) -> String:
	if labels.is_valid():
		var value: String = labels.call(ref)
		return value
	return String(ref.id)
