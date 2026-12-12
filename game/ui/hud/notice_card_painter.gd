# 短讯卡画法的基类（B1 委托卡起，用户 2026-11-03 定做整套通知卡片；主导：队列做成通用组件）。
# NoticeCards 只管排队、滑入、停留、悬停与收起；每种卡片的样子由子类画：尺寸、落定后的演出时长与绘制。
# 卡片内容（content 字典）由各卡自己的工厂拼好，content["painter"] 指向画它的对象。
class_name NoticeCardPainter
extends RefCounted

## 没有切图时的纸色、边色与深字色（取自效果图）。
const PAPER: Color = Color("ecdcb4")
const EDGE: Color = Color("8a6a3a")
const DARK: Color = Color("3b2416")

## 卡宽（1920 像素）；子类可改。
var width: float = 540.0
## 卡底切图的宽高比（高 / 宽）。
var aspect: float = 0.7


## 当前倍率 k（1920 像素 → 当前像素）下的卡片尺寸。
func card_size(k: float) -> Vector2:
	return Vector2(width, width * aspect) * k


## 停稳后停留的秒数（悬停时暂停）；短讯 3 秒（用户 2026-11-03 定稿）。
func hold_seconds(_content: Dictionary) -> float:
	return 3.0


## 滑入停稳后的落定演出秒数（例如完成卡落朱印）；0 表示没有。
func settle_seconds(_content: Dictionary) -> float:
	return 0.0


## 画一张卡。settle：落定演出进度 0..1，没有演出时恒为 1。
func paint(_card: Control, _content: Dictionary, _art: ArtResolver, _settle: float) -> void:
	pass


## 写一行：at.x 为左沿，at.y 为字身竖直中线（同效果图 PIL 的 anchor="lm"），size 为像素字号。
static func text(
	card: Control, font: Font, line: String, at: Vector2, size: float, color: Color
) -> void:
	var px: int = maxi(1, roundi(size))
	var middle: float = (font.get_ascent(px) - font.get_descent(px)) * 0.5
	var baseline: Vector2 = at + Vector2(0, middle)
	card.draw_string(font, baseline, line, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


## 字号从 start 逐级缩小到放得进 room，最小 smallest。
static func fit(font: Font, line: String, start: float, smallest: float, room: float) -> float:
	var size: float = start
	while size > smallest:
		if font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(1, int(size))).x <= room:
			break
		size -= 1.0
	return maxf(size, smallest)


## 投影：卡底剪影偏 offset、按 blur 错位叠几圈出柔边，整体 alpha 不透明度（均为当前像素）。
static func shadow(
	card: Control, paper: Texture2D, area: Rect2, offset: Vector2, blur: float, alpha: float
) -> void:
	var rings: Array[Vector2] = [Vector2.ZERO]
	for step: int in 8:
		rings.append(Vector2.from_angle(TAU * step / 8.0) * blur * 0.5)
	var tint: Color = Color(0, 0, 0, alpha / rings.size())
	for ring: Vector2 in rings:
		card.draw_texture_rect(paper, Rect2(area.position + offset + ring, area.size), false, tint)


## “另有 N 条”小签：羊皮纸小条居中写宋体墨字（切图 notice.more；没有切图时画纸色底和细边）。
static func tag(card: Control, art: ArtResolver, line: String, size: float) -> void:
	var area: Rect2 = Rect2(Vector2.ZERO, card.size)
	var paper: Texture2D = UiSkinHd.texture(art, "notice.more") if art != null else null
	if paper != null:
		card.draw_texture_rect(paper, area, false)
	else:
		card.draw_rect(area, PAPER)
		card.draw_rect(area.grow(-1), EDGE, false, 2.0)
	var font: Font = UiSkinHd.serif()
	var px: int = maxi(1, roundi(size))
	var wide: float = font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	text(card, font, line, Vector2((area.size.x - wide) * 0.5, area.size.y * 0.5), size, DARK)
