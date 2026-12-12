# RC-401 道具店买卖居中大卡（用户 11-26：要醒目，放在中间压住交易区）：行首道具图＋文字，整组在卡内水平居中；
# 卡宽按内容自适应（左右各留不少于一个字宽），设上限。用户 11-26 再定：两行，第一行只写得到什么（“获得 ××”），
# 第二行只写金币增减（“−540 金币”，小一档、与第一行左对齐，进账绿、花钱深褐）；金额为 0 不出第二行，回到单行高。
# 底纸用短讯短笺 notice.slip；切图右下有一处焦斑（约 575,175），画时用同一行左边的纸纹盖掉。
# 坐标按 1920 设计像素，随卡高等比缩放。只画，不改状态。
class_name TradeSlipPainter
extends ItemSlipPainter

## 1920 像素：卡高、道具图边长、图与字间距、字号与最小字号、左右内边距（不少于一个字宽）、卡宽上下限。
const HEIGHT: float = 200.0
## 两行时的卡高、第二行字号与两行间距。
const HEIGHT_TWO: float = 250.0
const SUB_SIZE: float = 34.0
const LINE_GAP: float = 12.0
## 进账用交易柜台的“便宜”绿（禁用白字），花钱用正文深褐。
const GAIN: Color = Color8(62, 104, 58)
const ICON_SIDE: float = 96.0
const GAP: float = 22.0
const FONT_SIZE: float = 44.0
const MIN_FONT: float = 30.0
const PAD: float = 48.0
const MIN_WIDTH: float = 520.0
## 上限：交易区两块面板合宽约 1280，留出两侧。
const MAX_WIDTH: float = 1120.0

## notice.slip 原图尺寸、右下焦斑范围与拿来盖它的纸纹起点（原图像素）。
const SLIP_SIZE: Vector2 = Vector2(640, 187)
const SPECK: Rect2 = Rect2(569, 171, 16, 10)
const SPECK_COVER: Vector2 = Vector2(538, 171)

var line: String = ""
## 第二行（金币增减）；空则单行。
var sub: String = ""
## 第二行是进账（绿）还是花钱（深褐）。
var gain: bool = false


func _init(text_line: String = "", money_line: String = "", money_in: bool = false) -> void:
	super._init()
	line = text_line
	sub = money_line
	gain = money_in
	paper = "notice.slip"
	width = clampf(content_width(), MIN_WIDTH, MAX_WIDTH)
	aspect = _height() / width


func _height() -> float:
	return HEIGHT if sub.is_empty() else HEIGHT_TWO


## 内容所需宽（1920 像素）：左右内边距＋道具图＋间距＋两行里较宽的一行（按设计字号量）。
func content_width() -> float:
	var font: Font = _font()
	var used: float = font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, int(FONT_SIZE)).x
	if not sub.is_empty():
		var second: float = (
			font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, int(SUB_SIZE)).x
		)
		used = maxf(used, second)
	return PAD * 2.0 + ICON_SIDE + GAP + used


func paint(card: Control, showing: Dictionary, art: ArtResolver, _settle: float) -> void:
	if card.size.y < 1.0:
		return
	var s: float = card.size.y / _height()
	var area: Rect2 = Rect2(Vector2.ZERO, card.size)
	var sheet: Texture2D = UiSkinHd.texture(art, paper) if art != null else null
	if sheet != null:
		shadow(card, sheet, area, SHADOW_OFFSET * s, SHADOW_BLUR * s, SHADOW_ALPHA)
		_patched_paper(card, sheet, area)
	else:
		card.draw_rect(area, PAPER)
		card.draw_rect(area.grow(-1.0), EDGE, false, 1.5)
	var icons: Array = showing.get("icons", [])
	var picture: Texture2D = _icon(art, icons)
	var side: float = ICON_SIDE * s if picture != null else 0.0
	var gap: float = GAP * s if picture != null else 0.0
	var font: Font = _font()
	var shown: String = showing.get("title", line)
	var room: float = card.size.x - PAD * 2.0 * s - side - gap
	var size: float = fit(font, shown, FONT_SIZE * s, MIN_FONT * s, room)
	var used: float = (
		font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(1, roundi(size))).x
	)
	var money: String = showing.get("sub", sub)
	var small: float = size * SUB_SIZE / FONT_SIZE
	if not money.is_empty():
		var second: float = (
			font.get_string_size(money, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(1, roundi(small))).x
		)
		used = maxf(used, second)
	var x: float = (card.size.x - (side + gap + used)) * 0.5
	if picture != null:
		var box: Rect2 = Rect2(Vector2(x, (card.size.y - side) * 0.5), Vector2.ONE * side)
		card.draw_texture_rect(picture, box, false)
	var middle: float = card.size.y * 0.5
	if money.is_empty():
		text(card, font, shown, Vector2(x + side + gap, middle), size, DARK)
		return
	# 两行整体在卡内垂直居中，左对齐在行首图右侧。
	var spacing: float = LINE_GAP * s
	var top: float = middle - (size + spacing + small) * 0.5
	text(card, font, shown, Vector2(x + side + gap, top + size * 0.5), size, DARK)
	var tint: Color = GAIN if showing.get("gain", gain) else DARK
	var lower: float = top + size + spacing + small * 0.5
	text(card, font, money, Vector2(x + side + gap, lower), small, tint)


## 底纸：整张照画，只把切图右下焦斑那一小块用同一行左边的纸纹盖掉（切图像素坐标，按卡尺寸换算）。
static func _patched_paper(card: Control, sheet: Texture2D, area: Rect2) -> void:
	card.draw_texture_rect(sheet, area, false)
	# 切图按界面倍率缩放过（UiSkinHd.texture），按比例换算；长宽比不符（换过切图）时不补。
	var k: Vector2 = sheet.get_size() / SLIP_SIZE
	if absf(k.x - k.y) > 0.02 * k.x:
		return
	var scale: Vector2 = area.size / SLIP_SIZE
	var target: Rect2 = Rect2(area.position + SPECK.position * scale, SPECK.size * scale)
	card.draw_texture_rect_region(sheet, target, Rect2(SPECK_COVER * k, SPECK.size * k))


static func _font() -> Font:
	return UiSkinHd.serif(true)
