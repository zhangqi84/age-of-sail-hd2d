# 乙级短讯卡画法（用户 2026-11-03 定稿“甲 羊皮纸短笺”；切图与排版规格 art_source/ui/hd2d/notice_card/README.md 一节）：
# 羊皮纸短笺（notice.slip，640×187 等比缩放）按卡宽 470 铺开、上下居中；左端火漆直径 92，半出卡外 34；
# 标题宋体粗 30、细节宋体 21，细节里的数值、国名标朱红。补给耗尽换 notice.slip_alert、标题朱红；
# 自动存档用缩小到 82% 的一张（mini）。坐标按 1920 设计像素，随卡宽等比缩放。
class_name NoteCardPainter
extends NoticeCardPainter

## 1920 像素：卡（纸面）宽高；控件左侧另留火漆伸出的 SEAL_OUT。
const CARD: Vector2 = Vector2(470, 104)
const SEAL_OUT: float = 34.0
const SEAL_DIAMETER: float = 92.0
## 自动存档小卡相对整卡的比例。
const MINI: float = 0.82
## 切图源尺寸（宽高比用）。
const SLIP_SOURCE: Vector2 = Vector2(640, 187)
## 标题、细节：x 为相对纸面左沿的左缘，y 为字身竖直中线，z 为字号；w 为最小字号。
const TITLE: Vector4 = Vector4(86, 36, 30, 22)
const DETAIL: Vector4 = Vector4(86, 74, 21, 15)
const TEXT_RIGHT: float = 22.0
const SHADOW_OFFSET: Vector2 = Vector2(0, 6)
const SHADOW_BLUR: float = 10.0
const SHADOW_ALPHA: float = 0.43
const INK: Color = Color("6e5034")
const RED: Color = Color("a02416")
const SEAL_RED: Color = Color("8e1c14")
const SEAL_RIM: Color = Color("5e0f0a")


func _init(mini: bool = false) -> void:
	width = (CARD.x + SEAL_OUT) * (MINI if mini else 1.0)
	aspect = CARD.y / (CARD.x + SEAL_OUT)


## 拼一张短讯：title 标题，detail 为 [文字, 是否标红] 段落，seal 为火漆图案名，alert 为补给类警告。
## merge 为合并键：同一键 1 秒内再来一张时替换前一张的内容（例如连升两级只留最终值）。
static func make(
	title: String, detail: Array, seal: String, alert: bool = false, mini: bool = false
) -> Dictionary:
	return {
		"title": title,
		"detail": detail,
		"seal": "notice.seal." + seal,
		"alert": alert,
		"merge": seal,
		"painter": NoteCardPainter.new(mini),
	}


func paint(card: Control, showing: Dictionary, art: ArtResolver, _settle: float) -> void:
	# 还没排版（尺寸为 0）时不画，免得字号算成 0。
	if card.size.x < 1.0:
		return
	var s: float = card.size.x / (CARD.x + SEAL_OUT)
	var left: float = SEAL_OUT * s
	var alert: bool = showing.get("alert", false)
	var paper: Texture2D = UiSkinHd.texture(art, "notice.slip_alert" if alert else "notice.slip")
	var tall: float = CARD.x * s * SLIP_SOURCE.y / SLIP_SOURCE.x
	var paper_rect: Rect2 = Rect2(left, (card.size.y - tall) * 0.5, CARD.x * s, tall)
	if paper != null:
		shadow(card, paper, paper_rect, SHADOW_OFFSET * s, SHADOW_BLUR * s, SHADOW_ALPHA)
		card.draw_texture_rect(paper, paper_rect, false)
	else:
		var flat: Rect2 = Rect2(left, 0, CARD.x * s, card.size.y)
		card.draw_rect(Rect2(flat.position + SHADOW_OFFSET * s, flat.size), Color(0, 0, 0, 0.2))
		card.draw_rect(flat, PAPER)
		card.draw_rect(flat.grow(-1.0), RED if alert else EDGE, false, 3.0 if alert else 1.5)
	var seal_key: String = showing.get("seal", "")
	var seal: Texture2D = UiSkinHd.texture(art, seal_key)
	var d: float = SEAL_DIAMETER * s
	var center: Vector2 = Vector2(left - SEAL_OUT * s + d * 0.5, card.size.y * 0.5)
	if seal != null:
		card.draw_texture_rect(seal, Rect2(center - Vector2.ONE * d * 0.5, Vector2.ONE * d), false)
	else:
		card.draw_circle(center, d * 0.5, SEAL_RIM)
		card.draw_circle(center, d * 0.42, SEAL_RED)
	var room: float = CARD.x * s - TITLE.x * s - TEXT_RIGHT * s
	var heading: Font = UiSkinHd.serif(true)
	var title: String = showing.get("title", "")
	var title_size: float = fit(heading, title, TITLE.z * s, TITLE.w * s, room)
	var title_at: Vector2 = Vector2(left + TITLE.x * s, TITLE.y * s)
	text(card, heading, title, title_at, title_size, RED if alert else DARK)
	var font: Font = UiSkinHd.serif()
	var detail: Array = showing.get("detail", [])
	var whole: String = ""
	for part: Array in detail:
		var piece: String = part[0]
		whole += piece
	var size: float = fit(font, whole, DETAIL.z * s, DETAIL.w * s, room)
	var px: int = maxi(1, roundi(size))
	var x: float = left + DETAIL.x * s
	for part: Array in detail:
		var piece: String = part[0]
		var red: bool = part[1]
		text(card, font, piece, Vector2(x, DETAIL.y * s), size, RED if red else INK)
		x += font.get_string_size(piece, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
