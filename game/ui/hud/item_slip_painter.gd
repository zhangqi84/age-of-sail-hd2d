# A3 ⑥ 王-10 获得短讯（定稿帧 04，主导 11-16）：一行“获得 ××”，行首道具小图，深墨字，
# 羊皮纸短笺（notice.more 小签切图）横铺；位置同其他短讯（用户 11-16 定统一左下，叠在左下提示条上方，见 NoticeCards）。
# 坐标按 1920 设计像素，随卡宽等比缩放。只画，不改状态。
class_name ItemSlipPainter
extends NoticeCardPainter

## 1920 像素：卡宽高、道具小图边长与左距、字左缘（相对图右）、字号与最小字号、右留白。
const CARD: Vector2 = Vector2(400, 64)
const ICON: float = 46.0
const ICON_LEFT: float = 16.0
const TEXT_GAP: float = 12.0
const FONT: Vector2 = Vector2(26, 18)
const TEXT_RIGHT: float = 20.0
const SHADOW_OFFSET: Vector2 = Vector2(0, 5)
const SHADOW_BLUR: float = 8.0
const SHADOW_ALPHA: float = 0.35

## 底纸切图：常规短讯用 notice.more 小签；道具店买卖居中大卡用 notice.slip 短笺（640 宽，放大不发虚）。
var paper: String = "notice.more"


func _init() -> void:
	width = CARD.x
	aspect = CARD.y / CARD.x


## 拼一张：line 是整行文字（“获得 免税证”），icons 为道具小图候选资源 id（先专属图后共用图），取第一张已交付的。
static func make(line: String, icons: Array[StringName], fit_line: bool = false) -> Dictionary:
	var painter: ItemSlipPainter = ItemSlipPainter.new()
	if fit_line:
		# UX-046：酒馆请客写全名，长姓名按最小字号放宽短笺，保持图标和纸高不变。
		var font: Font = UiSkinHd.serif(true)
		var length: float = (
			font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, ceili(FONT.y) + 2).x
		)
		painter.width = maxf(CARD.x, ICON_LEFT + ICON + TEXT_GAP + length + TEXT_RIGHT)
		painter.aspect = CARD.y / painter.width
	return {
		"title": line,
		"icons": icons,
		"merge": "item",
		"painter": painter,
	}


## 停留秒数：内容带 hold 时按它（道具店买卖 1.5 秒），否则同其他短讯。
func hold_seconds(content: Dictionary) -> float:
	var hold: float = content.get("hold", super.hold_seconds(content))
	return hold


func paint(card: Control, showing: Dictionary, art: ArtResolver, _settle: float) -> void:
	if card.size.x < 1.0:
		return
	var s: float = card.size.x / width
	var area: Rect2 = Rect2(Vector2.ZERO, card.size)
	var sheet: Texture2D = UiSkinHd.texture(art, paper) if art != null else null
	if sheet != null:
		shadow(card, sheet, area, SHADOW_OFFSET * s, SHADOW_BLUR * s, SHADOW_ALPHA)
		card.draw_texture_rect(sheet, area, false)
	else:
		card.draw_rect(area, PAPER)
		card.draw_rect(area.grow(-1.0), EDGE, false, 1.5)
	var side: float = ICON * s
	var left: float = ICON_LEFT * s
	var icons: Array = showing.get("icons", [])
	var picture: Texture2D = _icon(art, icons)
	if picture != null:
		var box: Rect2 = Rect2(Vector2(left, (card.size.y - side) * 0.5), Vector2.ONE * side)
		card.draw_texture_rect(picture, box, false)
	var x: float = left + side + TEXT_GAP * s
	var font: Font = UiSkinHd.serif(true)
	var line: String = showing.get("title", "")
	var size: float = fit(font, line, FONT.x * s, FONT.y * s, card.size.x - x - TEXT_RIGHT * s)
	text(card, font, line, Vector2(x, card.size.y * 0.5), size, DARK)


## 道具名去掉末尾国别标记“(P)”等（免税证、私掠许可证按国分件；国别由证书落款表达，主导 11-16）。
static func plain_name(name: String) -> String:
	var marker: RegEx = RegEx.create_from_string("\\s*[(（][A-Z][)）]$")
	return marker.sub(name, "").strip_edges()


static func _icon(art: ArtResolver, icons: Array) -> Texture2D:
	if art == null:
		return null
	for id: Variant in icons:
		var key: StringName = id
		if FacilityView.indexed(art, key):
			return art.resolve(key, &"shared") as Texture2D
	return null
