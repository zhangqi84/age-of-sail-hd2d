# 甲级大事卡画法（用户 2026-11-03 定稿“甲 羊皮纸文书”；切图与规格 art_source/ui/hd2d/notice_card/README.md 第〇节）：
# 任命状（decree，授爵）、战报（report，海战胜利）、插画卡（frame，伙伴加入、俘获敌船）三种卡底，
# 字都写在纸上，一律宋体：墨色 #3B2416，次要字 #6E5034，关键数字和名称朱红 #A02416。
# 排字比例照 notice/major_layout.json：y 与字号相对卡高，x 相对卡宽。卡片内容由 MajorFeed 拼好。
class_name MajorCardPainter
extends RefCounted

const INK: Color = Color("3b2416")
const SECONDARY: Color = Color("6e5034")
const RED: Color = Color("a02416")
const BRASS: Color = Color("b8893c")
## 插画窗里伙伴半身像的底色。
const BUST_BACK: Color = Color("463424")
## 各卡底切图键与源尺寸、1920 设计高度（插画卡分段画，高度另算，见 _frame_height）、卡中心 y、大标题 y。
const KINDS: Dictionary = {
	"decree":
	{
		"key": "notice.major.decree",
		"source": Vector2(784, 1120),
		"height": 820.0,
		"center": 590.0,
		"headline": 90.0
	},
	"report":
	{
		"key": "notice.major.report",
		"source": Vector2(1679, 704),
		"height": 520.0,
		"center": 600.0,
		"headline": 150.0
	},
	"frame":
	{
		"key": "notice.major.frame",
		"source": Vector2(709, 1080),
		"height": 0.0,
		"center": 575.0,
		"headline": 86.0
	},
}
## major_layout.json（#976）。
const DECREE: Dictionary = {
	"title_y": 0.17,
	"rule_y": 0.22,
	"body_y": 0.29,
	"title_size": 0.0561,
	"rule_half_w": 0.1829,
	"line_gap": 1.7,
}
const DECREE_SIZES: Dictionary = {
	"issuer": 0.0366,
	"verb": 0.0366,
	"name": 0.061,
	"rank": 0.0439,
	"detail": 0.0341,
	"date": 0.0317,
	"gap": 0.0122,
}
const REPORT: Dictionary = {
	"title_y": 0.3,
	"rows_y": 0.44,
	"row_step": 0.095,
	"key_x": 0.2,
	"value_x": 0.34,
	"title_size": 0.0769,
	"key_size": 0.05,
	"value_size": 0.0538,
}
## 插画卡（用户 2026-11-03 两次看 #988 截图后定：保持竖长卡约 525×800，插画窗往下加高，
## 文字区正好放下名字、铜线与两行说明，最后一行下面直接接撕边）。卡底按源图分段画：
## 插画窗上方、窗下沿、右下火漆与撕边都按卡宽等比；窗身竖向拉高；窗下与火漆之间的空纸压到正好放下文字。
## 尺寸为 1920 设计像素；源图坐标按 709×1080 卡底。
const FRAME_WIDTH: float = 525.0
const FRAME_SOURCE_WIDTH: float = 709.0
## 插画窗（源图像素）与拉高后的窗高（设计像素）。
const FRAME_WINDOW: Rect2 = Rect2(50, 56, 605, 442)
const FRAME_WINDOW_HEIGHT: float = 500.0
## 窗身拉高的源图段（留出窗框上下边线不拉）、窗下到 530 的一段、中段空纸、下段起点。
const FRAME_STRETCH: Vector2 = Vector2(60, 494)
const FRAME_TOP_END: float = 530.0
const FRAME_MIDDLE: Vector2 = Vector2(560, 900)
const FRAME_BOTTOM_START: float = 930.0
const FRAME_SOURCE_HEIGHT: float = 1080.0
## 文字最后一行的下沿对齐源图下段的这一高度（火漆在右，文字居中不相碰）。
const FRAME_TEXT_END: float = 1005.0
## 窗下文字（设计像素，相对插画窗下沿）：名字、铜线、两行说明。
const FRAME: Dictionary = {
	"name_dy": 60.0,
	"name_size": 46.0,
	"rule_dy": 98.0,
	"rule_half_w": 140.0,
	"lines_dy": 140.0,
	"line_step": 44.0,
	"line_size": 26.0,
}
const FRAME_LINES: int = 2
## 船图上下补边：先缩到 16×9 再放大成模糊底，压暗一点让清晰的原图跳出来。
const BLUR_SAMPLE: Vector2i = Vector2i(16, 9)
const BLUR_SHADE: Color = Color(0, 0, 0, 0.18)

## 模糊底缓存（按贴图 RID；船型有限）。
static var _blurs: Dictionary = {}


## 当前倍率 k 下的卡片尺寸（按卡底宽高比）。
static func card_size(kind: String, k: float) -> Vector2:
	if kind == "frame":
		return Vector2(FRAME_WIDTH, _frame_height()) * k
	var spec: Dictionary = KINDS[kind]
	var source: Vector2 = spec["source"]
	var height: float = _f(spec, "height")
	return Vector2(height * source.x / source.y, height) * k


## 插画卡设计高度：下段起点由文字下沿倒推，再加下段。
static func _frame_height() -> float:
	var scale: float = FRAME_WIDTH / FRAME_SOURCE_WIDTH
	return _frame_bottom_start() + (FRAME_SOURCE_HEIGHT - FRAME_BOTTOM_START) * scale


## 拉高后的插画窗下沿（设计像素）。
static func _frame_window_end() -> float:
	return FRAME_WINDOW.position.y * FRAME_WIDTH / FRAME_SOURCE_WIDTH + FRAME_WINDOW_HEIGHT


## 下段在卡上的起点（设计像素）。
static func _frame_bottom_start() -> float:
	var scale: float = FRAME_WIDTH / FRAME_SOURCE_WIDTH
	var last: float = _f(FRAME, "lines_dy") + _f(FRAME, "line_step") * (FRAME_LINES - 1)
	var text_end: float = _frame_window_end() + last + _f(FRAME, "line_size") * 0.5
	return text_end - (FRAME_TEXT_END - FRAME_BOTTOM_START) * scale


static func paint(card: Control, content: Dictionary, art: ArtResolver) -> void:
	var kind: String = content.get("kind", "frame")
	var spec: Dictionary = KINDS[kind]
	var key: String = spec["key"]
	var area: Rect2 = Rect2(Vector2.ZERO, card.size)
	var paper: Texture2D = UiSkinHd.texture(art, key) if art != null else null
	if paper != null and kind == "frame":
		_frame_paper(card, paper)
	elif paper != null:
		card.draw_texture_rect(paper, area, false)
	else:
		card.draw_rect(area, NoticeCardPainter.PAPER)
	match kind:
		"decree":
			_decree(card, content)
		"report":
			_report(card, content)
		_:
			_picture(card, content, art)
			_frame(card, content)


static func _decree(card: Control, content: Dictionary) -> void:
	var h: float = card.size.y
	var w: float = card.size.x
	var heading: Font = UiSkinHd.serif(true)
	var font: Font = UiSkinHd.serif()
	var title: String = content.get("title", "")
	_centered(
		card,
		heading,
		[[title, false]],
		w * 0.5,
		h * _f(DECREE, "title_y"),
		h * _f(DECREE, "title_size"),
		INK
	)
	_rule(card, w * 0.5, h * _f(DECREE, "rule_y"), h * _f(DECREE, "rule_half_w"))
	var y: float = h * _f(DECREE, "body_y")
	var lines: Array = content.get("lines", [])
	for line: Array in lines:
		var size_key: String = line[0]
		var size: float = h * _f(DECREE_SIZES, size_key if DECREE_SIZES.has(size_key) else "detail")
		var segments: Array = line[1]
		var big: bool = size_key == "name"
		var color: Color = SECONDARY if size_key in ["issuer", "date"] else INK
		_centered(card, heading if big else font, segments, w * 0.5, y + size * 0.5, size, color)
		y += size * _f(DECREE, "line_gap")


static func _report(card: Control, content: Dictionary) -> void:
	var h: float = card.size.y
	var w: float = card.size.x
	var heading: Font = UiSkinHd.serif(true)
	var font: Font = UiSkinHd.serif()
	var title: String = content.get("title", "")
	_centered(
		card,
		heading,
		[[title, false]],
		w * 0.5,
		h * _f(REPORT, "title_y"),
		h * _f(REPORT, "title_size"),
		INK
	)
	var rows: Array = content.get("rows", [])
	for index: int in rows.size():
		var row: Array = rows[index]
		var y: float = h * (_f(REPORT, "rows_y") + _f(REPORT, "row_step") * index)
		var name: String = row[0]
		NoticeCardPainter.text(
			card,
			font,
			name,
			Vector2(w * _f(REPORT, "key_x"), y),
			h * _f(REPORT, "key_size"),
			SECONDARY
		)
		var segments: Array = row[1]
		_segments(
			card,
			font,
			segments,
			Vector2(w * _f(REPORT, "value_x"), y),
			h * _f(REPORT, "value_size"),
			INK
		)


static func _frame(card: Control, content: Dictionary) -> void:
	var w: float = card.size.x
	var u: float = w / FRAME_WIDTH
	var heading: Font = UiSkinHd.serif(true)
	var font: Font = UiSkinHd.serif()
	var bottom: float = _frame_window(card).end.y
	var name: String = content.get("name", "")
	_centered(
		card,
		heading,
		[[name, false]],
		w * 0.5,
		bottom + _f(FRAME, "name_dy") * u,
		_f(FRAME, "name_size") * u,
		INK
	)
	_rule(card, w * 0.5, bottom + _f(FRAME, "rule_dy") * u, _f(FRAME, "rule_half_w") * u)
	var lines: Array = content.get("lines", [])
	for index: int in lines.size():
		var segments: Array = lines[index]
		var y: float = bottom + (_f(FRAME, "lines_dy") + _f(FRAME, "line_step") * index) * u
		_centered(card, font, segments, w * 0.5, y, _f(FRAME, "line_size") * u, SECONDARY)


## 卡底分段：窗上方、拉高的窗身、窗下沿、压短的空纸、火漆与撕边。
static func _frame_paper(card: Control, paper: Texture2D) -> void:
	var w: float = card.size.x
	var u: float = w / FRAME_WIDTH
	var scale: float = w / FRAME_SOURCE_WIDTH
	var window_end: float = _frame_window_end() * u
	var stretch_end: float = window_end - (FRAME_WINDOW.end.y - FRAME_STRETCH.y) * scale
	var top_end: float = window_end + (FRAME_TOP_END - FRAME_WINDOW.end.y) * scale
	var lower: float = _frame_bottom_start() * u
	var bands: Array = [
		[0.0, FRAME_STRETCH.x * scale, 0.0, FRAME_STRETCH.x],
		[FRAME_STRETCH.x * scale, stretch_end, FRAME_STRETCH.x, FRAME_STRETCH.y],
		[stretch_end, top_end, FRAME_STRETCH.y, FRAME_TOP_END],
		[top_end, lower, FRAME_MIDDLE.x, FRAME_MIDDLE.y],
		[lower, card.size.y, FRAME_BOTTOM_START, FRAME_SOURCE_HEIGHT],
	]
	var px: float = paper.get_width() / FRAME_SOURCE_WIDTH
	for band: Array in bands:
		var y0: float = band[0]
		var y1: float = band[1]
		var s0: float = band[2]
		var s1: float = band[3]
		card.draw_texture_rect_region(
			paper, Rect2(0, y0, w, y1 - y0), Rect2(0, s0 * px, paper.get_width(), (s1 - s0) * px)
		)


## 插画窗在卡上的位置（横向按卡宽等比，竖向拉高到 FRAME_WINDOW_HEIGHT）。
static func _frame_window(card: Control) -> Rect2:
	var scale: float = card.size.x / FRAME_SOURCE_WIDTH
	var u: float = card.size.x / FRAME_WIDTH
	return Rect2(
		FRAME_WINDOW.position * scale, Vector2(FRAME_WINDOW.size.x * scale, FRAME_WINDOW_HEIGHT * u)
	)


## 船图补边用的模糊底：缩到 16×9 再放大，按贴图缓存。
static func _blurred(picture: Texture2D) -> Texture2D:
	var key: RID = picture.get_rid()
	if _blurs.has(key):
		var cached: Texture2D = _blurs[key]
		return cached
	var image: Image = picture.get_image()
	if image == null:
		return null
	if image.is_compressed():
		image.decompress()
	image.resize(BLUR_SAMPLE.x, BLUR_SAMPLE.y, Image.INTERPOLATE_BILINEAR)
	image.resize(BLUR_SAMPLE.x * 16, BLUR_SAMPLE.y * 16, Image.INTERPOLATE_CUBIC)
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	_blurs[key] = texture
	return texture


## 插画窗（卡底上炭灰的那块，图贴在纸上面）。伙伴半身像先铺底色，按窗高减 6 等比缩放、水平居中、贴窗底，
## 超出窗宽的透明边裁掉。船图优先用竖版 `<船型键>:card_v`（3:4，铺满）；没有时横版（16:9）按窗宽
## 完整显示（船要画全），窗里上下多出的部分铺同一张图的模糊放大版并略压暗。
static func _picture(card: Control, content: Dictionary, art: ArtResolver) -> void:
	if art == null:
		return
	var window: Rect2 = _frame_window(card)
	var tall_key: StringName = StringName(str(content.get("picture_tall", "")))
	if tall_key != &"" and not art.asset_path(tall_key, &"shared").is_empty():
		var tall_picture: Texture2D = art.resolve(tall_key, &"shared") as Texture2D
		if tall_picture != null:
			_cover(card, tall_picture, window)
			return
	var key: String = content.get("picture", "")
	if key.is_empty():
		return
	var picture: Texture2D = art.resolve(StringName(key), &"shared") as Texture2D
	if picture == null:
		return
	var source: Vector2 = picture.get_size()
	if content.get("bust", false):
		card.draw_rect(window, BUST_BACK)
		var tall: float = window.size.y - 6.0 * card.size.x / FRAME_WIDTH
		var wide: float = tall * source.x / source.y
		var at: Vector2 = Vector2(window.get_center().x - wide * 0.5, window.end.y - tall)
		_clipped(card, picture, Rect2(at, Vector2(wide, tall)), window)
		return
	var scale: float = window.size.x / source.x
	var shown: float = source.y * scale
	var top: float = window.get_center().y - shown * 0.5
	var body: Rect2 = Rect2(window.position.x, top, window.size.x, shown)
	var blurred: Texture2D = _blurred(picture)
	if blurred != null and shown < window.size.y:
		var size: Vector2 = blurred.get_size()
		var cover: float = maxf(window.size.x / size.x, window.size.y / size.y)
		var part: Vector2 = window.size / cover
		card.draw_texture_rect_region(blurred, window, Rect2((size - part) * 0.5, part))
		card.draw_rect(window, BLUR_SHADE)
	_clipped(card, picture, body, window)


## 按“铺满”画进窗口，居中裁掉多出的部分（竖版船卡）。
static func _cover(card: Control, picture: Texture2D, window: Rect2) -> void:
	var source: Vector2 = picture.get_size()
	var scale: float = maxf(window.size.x / source.x, window.size.y / source.y)
	var shown: Vector2 = window.size / scale
	card.draw_texture_rect_region(picture, window, Rect2((source - shown) * 0.5, shown))


## 把图画进 dest，超出 clip 的部分按比例裁掉。
static func _clipped(card: Control, picture: Texture2D, dest: Rect2, clip: Rect2) -> void:
	var shown: Rect2 = dest.intersection(clip)
	if shown.size.x <= 0.0 or shown.size.y <= 0.0:
		return
	var ratio: Vector2 = picture.get_size() / dest.size
	var region: Rect2 = Rect2((shown.position - dest.position) * ratio, shown.size * ratio)
	card.draw_texture_rect_region(picture, shown, region)


static func _rule(card: Control, center_x: float, y: float, half: float) -> void:
	card.draw_rect(
		Rect2(center_x - half, roundf(y), half * 2.0, maxf(1.0, card.size.y / 800.0)), BRASS
	)


## 一行分段文字水平居中，y 为竖直中线；段为 [文字, 是否朱红]。
static func _centered(
	card: Control, font: Font, segments: Array, center_x: float, y: float, size: float, color: Color
) -> void:
	var px: int = maxi(1, roundi(size))
	var total: float = 0.0
	for part: Array in segments:
		var piece: String = part[0]
		total += font.get_string_size(piece, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	_segments(card, font, segments, Vector2(center_x - total * 0.5, y), size, color)


static func _segments(
	card: Control, font: Font, segments: Array, at: Vector2, size: float, color: Color
) -> void:
	var px: int = maxi(1, roundi(size))
	var x: float = at.x
	for part: Array in segments:
		var piece: String = part[0]
		var red: bool = part[1]
		NoticeCardPainter.text(card, font, piece, Vector2(x, at.y), size, RED if red else color)
		x += font.get_string_size(piece, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


static func _f(table: Dictionary, key: String) -> float:
	var value: float = table[key]
	return value
