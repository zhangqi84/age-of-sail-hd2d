# 单挑终局结果牌（定稿 B/17，用户 11-20：照定稿样式，只去掉原因小字；胜负统一用这一套）：
# 深色木托盘（ui:hd2d.duel_end.tray）上立一块绳边铜钉的横幅羊皮纸牌（.plaque），右下压火漆（.seal），
# “继续”是嵌在托盘上的花边金牌钮（.button.normal/hover/pressed/disabled）。切图是 1920 尺度、1:1 从定稿抠。
# 大字“你赢了／你输了”在牌面可用区（四颗铜钉内、火漆左侧）居中，深墨衬线字；钮在托盘上按定稿位置不动。
# 这几件切图不在时（索引里没有牌面）结果框照旧用卷轴（主导 11-20：有新键就用，没有走现状）。
class_name HdDuelDeckEndArt
extends StyleBox

const PLAQUE_ART: String = "ui/duel_end/plaque"
const TRAY_ART: String = "ui/duel_end/tray"
const SEAL_ART: String = "ui/duel_end/seal"
const BUTTON_ART: String = "ui/duel_end/button_%s"
## 整组（托盘＋牌）在 1920×1080 设计稿上的位置：大小与高度照美术按 B/17 给的坐标，水平居中
## （定稿抠图左缘 478 使整组偏左 6 像素，主导 11-21 定按居中修，左缘取 (1920 − 952) / 2）。
const GROUP: Rect2 = Rect2(484, 655, 952, 353)
## 组内各件（相对组左上，设计像素）。
const TRAY: Rect2 = Rect2(0, 137, 952, 216)
const PLAQUE: Rect2 = Rect2(75, 0, 805, 241)
const SEAL: Rect2 = Rect2(781, 155, 103, 105)
## 继续钮在托盘上左右居中（定稿钮心 481.5 比托盘中线偏右 5.5，整组居中后随之对中，主导 11-21）。
const BUTTON: Rect2 = Rect2(320.5, 243, 311, 74)
## 牌面可用区（相对牌面左上）：四颗铜钉以内、火漆左侧。
const WRITE: Rect2 = Rect2(84, 52, 622, 137)
const INK: Color = Color("3b2416")
## 卷轴（切图不在时的现状）：大字与继续钮间距、卷轴宽与下沿（托盘收起后落在原托盘处）。
const SCROLL_GAP: float = 22.0
const SCROLL_WIDTH: float = 520.0
const SCROLL_BOTTOM: float = 1064.0
## 钮字字号（设计像素）。
const BUTTON_PT: float = 34.0

## 界面缩放（设计 1920 下为 1）。
var k: float = 1.0


## 这批切图在不在（以牌面为准）。
static func ready() -> bool:
	return HdDuelDeckArt.has(PLAQUE_ART)


## 给结果框套上定稿样式，返回整组下沿（设计坐标）。
## 内容区左右以钮的中线为轴，钮在托盘上按定稿位置；大字靠标签右侧留白挪到牌面可用区中线。
## 切图不在时照旧用卷轴：高度照删原因句之前那一版，组在纸面可用区居中。
static func dress(result: PanelContainer, title: Label, button: Button, scale: float) -> float:
	var column: Control = result.get_child(0)
	if not ready():
		var tall: float = button.get_combined_minimum_size().y
		result.custom_minimum_size = Vector2(
			SCROLL_WIDTH * scale, HdDuelDeckFrame.old_result_height(title, tall, scale)
		)
		column.add_theme_constant_override(&"separation", roundi(SCROLL_GAP * scale))
		return SCROLL_BOTTOM
	var art: HdDuelDeckEndArt = HdDuelDeckEndArt.new()
	art.k = scale
	var axis: float = BUTTON.get_center().x
	var half: float = GROUP.size.x - axis
	art.content_margin_left = maxf(axis - half, 0.0) * scale
	art.content_margin_right = maxf(half - axis, 0.0) * scale
	art.content_margin_top = (PLAQUE.position.y + WRITE.position.y) * scale
	art.content_margin_bottom = (GROUP.size.y - BUTTON.end.y) * scale
	result.add_theme_stylebox_override(&"panel", art)
	result.custom_minimum_size = GROUP.size * scale
	var write_end: float = PLAQUE.position.y + WRITE.end.y
	column.add_theme_constant_override(
		&"separation", roundi((BUTTON.position.y - write_end) * scale)
	)
	title.custom_minimum_size.y = WRITE.size.y * scale
	# 标签以钮中线居中；字要在牌面可用区中线上：往哪边挪，就在另一边多留两倍挪动量。
	var shift: float = axis - (PLAQUE.position.x + WRITE.get_center().x)
	var pad: StyleBoxEmpty = StyleBoxEmpty.new()
	pad.content_margin_right = maxf(shift, 0.0) * 2.0 * scale
	pad.content_margin_left = maxf(-shift, 0.0) * 2.0 * scale
	title.add_theme_stylebox_override(&"normal", pad)
	_dress_button(button, scale)
	return GROUP.end.y


static func _dress_button(button: Button, scale: float) -> void:
	button.set_meta(&"pt", BUTTON_PT)
	button.custom_minimum_size = BUTTON.size * scale
	button.add_theme_font_size_override(
		&"font_size", maxi(HdDuelDeckBoard.MIN_FONT, roundi(BUTTON_PT * scale))
	)
	for item: StringName in [
		&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"
	]:
		button.add_theme_color_override(item, INK)
	var states: Dictionary = {
		&"normal": "normal",
		&"hover": "hover",
		&"pressed": "pressed",
		&"focus": "hover",
		&"disabled": "disabled",
	}
	for state: StringName in states:
		var name: String = BUTTON_ART % str(states[state])
		var style: HdDuelDeckNine = HdDuelDeckArt.nine(
			name if HdDuelDeckArt.has(name) else BUTTON_ART % "normal", scale, 1.0
		)
		if style != null:
			button.add_theme_stylebox_override(state, style)


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	var unit: float = rect.size.x / GROUP.size.x
	for part: Array in [[TRAY_ART, TRAY], [PLAQUE_ART, PLAQUE]]:
		var name: String = part[0]
		var spot: Rect2 = part[1]
		var style: HdDuelDeckNine = HdDuelDeckArt.nine(name, k, 1.0)
		if style != null:
			style.draw(
				to_canvas_item, Rect2(rect.position + spot.position * unit, spot.size * unit)
			)
	var seal: Texture2D = HdDuelDeckArt.tex(SEAL_ART)
	if seal != null:
		var where: Rect2 = Rect2(rect.position + SEAL.position * unit, SEAL.size * unit)
		RenderingServer.canvas_item_add_texture_rect(to_canvas_item, where, seal.get_rid())
