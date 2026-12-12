# 验收：无（A2 海上 18 定稿帧：发现物卡；只换表现）
# 横排羊皮纸卡：左边发现物方图，右边红字小标题、名称、细线、说明正文。数据来自 WorldText.discovery_card 的
# InfoPanelSpec（名称在 title，说明在 key 为 description 的字段）；缺图时只剩右栏。
class_name HdDiscoveryCard
extends PanelContainer

## 1920 设计值。
const SIZE: Vector2 = Vector2(1120, 520)
const PAD: float = 40.0
const PICTURE: float = 440.0
const GAP: float = 50.0
const KICKER_SIZE: int = 26
const NAME_SIZE: int = 48
const BODY_SIZE: int = 23
const KICKER_INK: Color = Color8(150, 30, 24)
## 说明末行至少这么多字（避免末行只剩一两个字）。
const WIDOW: int = 3

var picture: TextureRect = TextureRect.new()
var kicker: Label = Label.new()
var name_label: Label = Label.new()
var body: Label = Label.new()
var _row: HBoxContainer = HBoxContainer.new()
var _column: VBoxContainer = VBoxContainer.new()
var _rule: Control
## 右栏顶上的留白：小标题落在卡顶往下约 90（定稿帧）。
var _lead: Control = Control.new()


func _init() -> void:
	name = "DiscoveryCard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_row)
	picture.name = "Picture"
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_row.add_child(picture)
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row.add_child(_column)
	_lead.name = "Lead"
	_column.add_child(_lead)
	kicker.name = "Kicker"
	_column.add_child(kicker)
	name_label.name = "Name"
	_column.add_child(name_label)
	body.name = "Body"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.add_child(body)
	hide()


## texts：kicker 小标题、name 名称、body 说明（都已排好）；image 为空时不留图位。
func show_card(texts: Dictionary, image: Texture2D, art: ArtResolver, k: float) -> void:
	custom_minimum_size = Vector2(SIZE.x if image != null else SIZE.x - PICTURE - GAP, SIZE.y) * k
	var paper: StyleBoxTexture = ParchmentSkin.panel(art, k)
	paper.set_content_margin_all(PAD * k)
	add_theme_stylebox_override(&"panel", paper)
	_row.add_theme_constant_override(&"separation", roundi(GAP * k))
	_column.add_theme_constant_override(&"separation", roundi(18 * k))
	_lead.custom_minimum_size.y = 24 * k
	picture.texture = image
	picture.visible = image != null
	picture.custom_minimum_size = Vector2(PICTURE, PICTURE) * k
	kicker.text = texts.get("kicker", "")
	ParchmentSkin.text(kicker, KICKER_INK, TextFit.font_size(KICKER_SIZE, k), true)
	name_label.text = texts.get("name", "")
	ParchmentSkin.text(name_label, ParchmentSkin.INK, TextFit.font_size(NAME_SIZE, k), true)
	if _rule == null:
		_rule = HdWidgets.rule(_column, art, k)
		_column.move_child(_rule, body.get_index())
	# 折行的字要先有定宽，不然最小高度按极窄一列算，把卡撑得很高。
	body.custom_minimum_size.x = (SIZE.x - PAD * 2.0 - PICTURE - GAP) * k
	ParchmentSkin.text(body, ParchmentSkin.INK, TextFit.font_size(BODY_SIZE, k))
	body.add_theme_constant_override(&"line_spacing", roundi(10 * k))
	var raw: String = texts.get("body", "")
	body.text = reflow(
		raw,
		body.get_theme_font(&"font"),
		body.get_theme_font_size(&"font_size"),
		body.custom_minimum_size.x
	)
	reset_size()
	show()


## 主导 11-19（酒-11）：说明去掉原文硬换行后按卡宽重排；末行只剩一两个字时把上一行收窄，
## 让末行至少 WIDOW 个字。返回逐行用换行符接好的文字（每行都不超宽，Label 不会再折）。
static func reflow(text: String, font: Font, size: int, width: float) -> String:
	# 中文硬换行直接接上；两侧都是拉丁字母时补一个空格（扩展内容可能是西文）。
	var flat: String = ""
	for part: String in text.replace("\r", "").split("\n"):
		var piece: String = part.strip_edges()
		if piece.is_empty():
			continue
		if (
			not flat.is_empty()
			and flat.unicode_at(flat.length() - 1) < 0x2E80
			and piece.unicode_at(0) < 0x2E80
		):
			flat += " "
		flat += piece
	if flat.is_empty() or font == null or width <= 0.0:
		return flat
	var lines: PackedStringArray = _break(flat, font, size, width)
	var narrower: float = width
	var step: float = font.get_string_size("字", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	while lines.size() >= 2 and lines[lines.size() - 1].length() < WIDOW:
		narrower -= step
		if narrower < width * 0.6:
			break
		var tried: PackedStringArray = _break(flat, font, size, narrower)
		if tried.size() > lines.size():
			break
		lines = tried
	return "\n".join(lines)


static func _break(text: String, font: Font, size: int, width: float) -> PackedStringArray:
	var paragraph: TextParagraph = TextParagraph.new()
	paragraph.add_string(text, font, size)
	paragraph.width = width
	paragraph.break_flags = (
		TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	)
	var lines: PackedStringArray = []
	for index: int in paragraph.get_line_count():
		var span: Vector2i = paragraph.get_line_range(index)
		lines.append(text.substr(span.x, span.y - span.x).strip_edges(false, true))
	return lines
