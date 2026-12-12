# HD-2D 进度条（docs/art/ui-hd2d.md §4、§4.1）：progress.track 底槽，progress.fill.<色> 填充放在
# 底槽内缩 3 源像素处，宽度按比例，不足左右边距之和时不画；数值写在条右侧，
# 或居中写在条内（单挑体力条，§6.9）。
class_name HdProgressBar
extends HBoxContainer

## 拟投部分：同一张 fill.gold 上再盖一层奶油色，成明显的浅金（主导 11-21：已投实金、拟投浅金、槽深色一眼能分）。
const PENDING_TINT: Color = Color(1.0, 0.95, 0.78, 0.55)

var value_label: Label
## 低于 25% 时数值标红（耐久、水手等，§2）；补给条按货舱占比画，不适用。
var warn_low: bool = true
## 只写当前值（海上粮食、水：用户 2026-10-21 定“进度条加存量数字”），否则写“当前/上限”。
var stock_only: bool = false
## 数值常态颜色；顶栏的存量数字用奶油色。
var ink: Color = UiSkinHd.SECONDARY
## 数值前的说明字（如“体力”），空串不加。
var caption: String = ""
var _track: StyleBoxTexture
var _fill: StyleBoxTexture
var _bar: Control
var _ratio: float = 0.0
## A3 船-15 投资进度：拟投部分（已投＋这次）用同一张填充图降不透明度画在实色后面；没设过时不画。
var _pending_ratio: float = -1.0
var _pending: Control


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar = Control.new()
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bar.draw.connect(_draw_bar)
	add_child(_bar)
	value_label = Label.new()
	value_label.add_theme_color_override(&"font_color", UiSkinHd.SECONDARY)
	add_child(value_label)


func set_art(art: ArtResolver, color: String) -> void:
	_track = UiSkin.box(art, &"hd2d.progress.track")
	_fill = UiSkin.box(art, StringName("hd2d.progress.fill." + color))
	_bar.queue_redraw()


## 数值改为写在条内：居中（单挑名牌“体力 86/100”，§6.9）或贴右端（海战舰栏，§6.8）。
## inset：贴右端时与条右缘的距离。
func write_inside(
	alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER, inset: float = 0.0
) -> void:
	if value_label.get_parent() != _bar:
		value_label.reparent(_bar)
	value_label.horizontal_alignment = alignment
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	value_label.offset_right = -inset


func fit(k: float) -> void:
	_bar.custom_minimum_size = Vector2(240, 20) * k
	add_theme_constant_override(&"separation", roundi(12 * k))
	value_label.add_theme_font_override(&"font", UiSkinHd.font())
	value_label.add_theme_font_size_override(&"font_size", ceili(UiSkinHd.SECONDARY_SIZE * 1.5 * k))
	_bar.queue_redraw()


func bar_width(width: float) -> void:
	_bar.custom_minimum_size.x = width


func bar_height(height: float) -> void:
	_bar.custom_minimum_size.y = height


func set_value(current: int, maximum: int) -> void:
	_ratio = clampf(float(current) / maxf(1.0, float(maximum)), 0.0, 1.0)
	# 上限未知（0）时只写当前值，条留空槽。
	var text: String = str(current) if stock_only or maximum <= 0 else "%d/%d" % [current, maximum]
	value_label.text = text if caption.is_empty() else caption + "　" + text
	value_label.add_theme_color_override(
		&"font_color", UiSkinHd.WARNING if warn_low and maximum > 0 and _ratio < 0.25 else ink
	)
	_bar.queue_redraw()
	for layer: Node in _bar.get_children():
		(layer as CanvasItem).queue_redraw()


## 拟投预览：total 为已投加这次的金额（不改数值文字）。
func set_pending(total: int, maximum: int) -> void:
	_pending_ratio = clampf(float(total) / maxf(1.0, float(maximum)), 0.0, 1.0)
	if _pending == null:
		_pending = Control.new()
		_pending.name = "Pending"
		_pending.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pending.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		# 画在底槽之上、实色填充之下：底槽由 _bar 画，实色填充交给 _bar 的另一层。
		_pending.draw.connect(func() -> void: _draw_fill(_pending, _pending_ratio, PENDING_TINT))
		_bar.add_child(_pending)
		var solid: Control = Control.new()
		solid.name = "Solid"
		solid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		solid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		solid.draw.connect(func() -> void: _draw_fill(solid, _ratio))
		_bar.add_child(solid)
	for layer: Node in _bar.get_children():
		(layer as CanvasItem).queue_redraw()


func _draw_bar() -> void:
	if _track == null or _fill == null:
		return
	var area: Rect2 = Rect2(Vector2.ZERO, _bar.size)
	_track.draw(_bar.get_canvas_item(), area)
	if _pending == null:
		_draw_fill(_bar, _ratio)


func _draw_fill(on: Control, ratio: float, tint: Color = Color.TRANSPARENT) -> void:
	if _fill == null or ratio <= 0.0:
		return
	var inner: Rect2 = Rect2(Vector2.ZERO, _bar.size).grow(-UiScale.px(1.5))
	var ends: float = _fill.get_margin(SIDE_LEFT) + _fill.get_margin(SIDE_RIGHT)
	# 比例很低时九宫两端放不下：仍画出两端宽的一截（原来整段不画，重伤的船看起来是空条）。
	var width: float = maxf(inner.size.x * ratio, ends)
	var rect: Rect2 = Rect2(inner.position, Vector2(width, inner.size.y))
	_fill.draw(on.get_canvas_item(), rect)
	if tint.a > 0.0:
		on.draw_rect(rect.grow(-UiScale.px(1.0)), tint)
