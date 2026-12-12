# A4 结-03 入场章题（用户 11-14 选 A）：纯黑底，上下两道长金线（正中菱形）夹着主角全名与一行副题。
class_name EndingChapter
extends Control

const NAME_SIZE: int = 64
const SUB_SIZE: int = 30
## 1920×1080 设计值：金线宽与上下两道的纵坐标，全名、副题的纵坐标与行高。
const RULE_WIDTH: float = 760.0
const RULE_Y: Array[float] = [427.0, 641.0]
const NAME_Y: float = 474.0
const NAME_HEIGHT: float = 92.0
const SUB_Y: float = 572.0
const SUB_HEIGHT: float = 46.0

var title: Label
var subtitle: Label
var _rules: Array[EndingOrnament] = []


func _init() -> void:
	name = "Chapter"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for index: int in 2:
		var rule: EndingOrnament = EndingOrnament.new(&"rule")
		add_child(rule)
		_rules.append(rule)
	title = Label.new()
	title.name = "ChapterName"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_color_override(&"font_color", EndingCredits.GOLD)
	add_child(title)
	subtitle = Label.new()
	subtitle.name = "ChapterSubtitle"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitle.add_theme_color_override(&"font_color", UiSkinHd.SECONDARY)
	add_child(subtitle)
	hide()


func set_texts(full_name: String, sub: String) -> void:
	title.text = full_name
	subtitle.text = sub
	subtitle.visible = not sub.is_empty()


func place(viewport: Vector2) -> void:
	var unit: float = viewport.y / 1080.0
	var left: float = (viewport.x - 1920.0 * unit) * 0.5
	position = Vector2.ZERO
	size = viewport
	for index: int in _rules.size():
		var rule: EndingOrnament = _rules[index]
		rule.k = unit
		rule.size = Vector2(RULE_WIDTH * unit, 20.0 * unit)
		rule.position = Vector2((viewport.x - rule.size.x) * 0.5, RULE_Y[index] * unit)
		rule.queue_redraw()
	title.add_theme_font_override(&"font", UiSkinHd.font(true))
	title.add_theme_font_size_override(&"font_size", TextFit.font_size(NAME_SIZE, unit))
	title.position = Vector2(left, NAME_Y * unit)
	title.size = Vector2(1920.0 * unit, NAME_HEIGHT * unit)
	subtitle.add_theme_font_override(&"font", UiSkinHd.font())
	subtitle.add_theme_font_size_override(&"font_size", TextFit.font_size(SUB_SIZE, unit))
	subtitle.position = Vector2(left, SUB_Y * unit)
	subtitle.size = Vector2(1920.0 * unit, SUB_HEIGHT * unit)
