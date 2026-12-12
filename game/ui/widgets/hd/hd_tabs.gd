# A0 页签（用户 2026-11-10 选 A）：选中页黄铜（tab.selected）、未选页纸面（tab.idle），两张同高（#1185 统一 109）。
# 文字都用深墨色；左右键与鼠标都能切，切换发 changed。没有切图时退回木钮主次两款。
class_name HdTabs
extends HBoxContainer

signal changed(index: int)

const TAB: Vector2 = Vector2(200, 72)
const SIZE: int = 26

var current: int = 0
var tabs: Array[Button] = []
var _art: ArtResolver
var _k: float = 1.0


static func make(art: ArtResolver, labels: PackedStringArray, k: float, start: int = 0) -> HdTabs:
	var bar: HdTabs = HdTabs.new()
	bar._art = art
	bar._k = k
	bar.add_theme_constant_override(&"separation", roundi(6 * k))
	for index: int in labels.size():
		var tab: Button = Button.new()
		tab.text = labels[index]
		tab.focus_mode = Control.FOCUS_ALL
		tab.custom_minimum_size = TAB * k
		tab.add_theme_font_override(&"font", UiSkinHd.font(true))
		tab.add_theme_font_size_override(&"font_size", TextFit.font_size(SIZE, k))
		tab.pressed.connect(bar.select.bind(index))
		bar.add_child(tab)
		bar.tabs.append(tab)
	bar.current = clampi(start, 0, maxi(0, labels.size() - 1))
	bar._restyle()
	return bar


func select(index: int) -> void:
	if index < 0 or index >= tabs.size() or index == current:
		return
	current = index
	_restyle()
	changed.emit(current)


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_left"):
		select(current - 1)
		accept_event()
	elif event.is_action_pressed(&"ui_right"):
		select(current + 1)
		accept_event()


func _restyle() -> void:
	var has_art: bool = (
		HdWidgets.has_cut(_art, "tab.selected") and HdWidgets.has_cut(_art, "tab.idle")
	)
	for index: int in tabs.size():
		var tab: Button = tabs[index]
		var chosen: bool = index == current
		if not has_art:
			HdWidgets.style_button(tab, _art, &"primary" if chosen else &"secondary", _k)
			continue
		var key: String = "tab.selected" if chosen else "tab.idle"
		var style: StyleBoxTexture = UiSkin.box(_art, StringName("hd2d." + key))
		style.set_content_margin_all(0)
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
			tab.add_theme_stylebox_override(state, style)
		for color: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color"]:
			tab.add_theme_color_override(color, ParchmentSkin.INK)
		tab.add_theme_color_override(&"font_focus_color", ParchmentSkin.INK)
