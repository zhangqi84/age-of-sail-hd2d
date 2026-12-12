# A0 列表行（用户 2026-11-10 选 A）：普通行用纸面不另画底；悬停行浅纸面加细金边（list.row.hover）；
# 选中行深一档金底、金框、左侧金三角（list.row.selected）；文字始终深墨色（10-18：选中态禁止白字），
# 禁用行只把文字降到淡墨。右侧可放一格附注（金额、数量），按 TextFit 省略，不挤名字。
class_name HdListRow
extends Button

## 1920 设计值：行高、左侧让出金三角的宽度、名字与附注的间距。
const HEIGHT: float = 72.0
const LEAD: float = 56.0
const GAP: float = 24.0
const SIZE: int = 28

var selected: bool = false:
	set(value):
		selected = value
		_restyle()
var _art: ArtResolver
var _k: float = 1.0
var _name: Label
var _trail: Label


static func make(art: ArtResolver, text: String, k: float, trail: String = "") -> HdListRow:
	var row: HdListRow = HdListRow.new()
	row._art = art
	row._k = k
	row.focus_mode = Control.FOCUS_ALL
	row.custom_minimum_size.y = HEIGHT * k
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box: HBoxContainer = HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = LEAD * k
	box.offset_right = -GAP * k
	box.add_theme_constant_override(&"separation", roundi(GAP * k))
	row.add_child(box)
	row._name = HdWidgets.line(box, text, SIZE, ParchmentSkin.INK, k)
	row._name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TextFit.apply(row._name, TextFit.Mode.ELLIPSIS)
	if not trail.is_empty():
		row._trail = HdWidgets.line(box, trail, SIZE, ParchmentSkin.INK, k)
		row._trail.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row._restyle()
	return row


## 改 disabled 时按钮会重画：在这里跟着换字色（BaseButton 没有“禁用改变”的信号）。
func _draw() -> void:
	_ink()


func _restyle() -> void:
	if _art == null:
		return
	var plain: StyleBox = StyleBoxEmpty.new()
	var hover: StyleBox = _box("list.row.hover", plain)
	var chosen: StyleBox = _box("list.row.selected", hover)
	add_theme_stylebox_override(&"normal", chosen if selected else plain)
	add_theme_stylebox_override(&"hover", chosen if selected else hover)
	add_theme_stylebox_override(&"pressed", chosen)
	add_theme_stylebox_override(&"hover_pressed", chosen)
	add_theme_stylebox_override(&"focus", hover)
	add_theme_stylebox_override(&"disabled", plain)
	_ink()


func _ink() -> void:
	var ink: Color = ParchmentSkin.OFF if disabled else ParchmentSkin.INK
	for label: Label in [_name, _trail]:
		if is_instance_valid(label) and label.get_theme_color(&"font_color") != ink:
			label.add_theme_color_override(&"font_color", ink)


func _box(key: String, fallback: StyleBox) -> StyleBox:
	if not HdWidgets.has_cut(_art, key):
		return fallback
	var style: StyleBoxTexture = UiSkin.box(_art, StringName("hd2d." + key))
	style.set_content_margin_all(0)
	return style
