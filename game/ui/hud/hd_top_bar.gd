# HD-2D 顶栏（docs/art/ui-hd2d.md §4.1）：港内、设施、海战顶栏与海上资源条共用。
# 细金线框（方案乙，用户 2026-11-02）加 1 像素竖分隔线，不再拼木纹端饰。
# 左侧一个场景字段（港名或日期），右侧若干字段从右往左排（日期、资金；海上为补给与仪表）。
# 图标是下一批交付：每个字段前留 24 设计单位的空位，缺图不用文字代替（§4.2）。
# 字段可带进度条（海上粮食、淡水，用户 2026-10-21 定“进度条加数值”）：条放在字段文字右侧，
# 存量数字写在条右端。
# A2（用户 2026-11-11 批准城市 A、海上 B 定稿）：城市与海上改用一条羊皮纸细条（topbar.parchment），
# 深墨字、切图分隔线（topbar.sep）；设施与海战顶栏仍是细金线框，等 A3、A4 重做。
class_name HdTopBar
extends Control

const ICON: float = 24.0
const ICON_GAP: float = 8.0
const FIELD_GAP: float = 20.0
## 两端内边距：字段从这里开始排，数字不贴框（方案乙 10+18 像素 / 1920）。
const CAP_PADDING: float = 20.0
## 竖分隔线：1 像素，高为栏高的 5/8（方案乙 40/64）。
const SEP_COLOR: Color = Color("6e5028")
const SEP_RATIO: float = 0.625
## 补给告警（用户 11-24：改回定稿帧 04）：字段末尾的数字变红，背后一团柔边红光按 BREATH 秒一呼一吸，不画框。
const ALERT_INK: Color = Color("a80f0c")
const ALERT_GLOW: Color = Color("e8482c")
## 红光左右伸出整格文字的宽度（字号倍数，各档字大光也大）；数字加粗的描边（1920 设计值，同色）；红光高占栏高的比例，四周淡到全透明。
const ALERT_GLOW_PAD: float = 1.2
const ALERT_BOLD: float = 1.5
const ALERT_GLOW_HEIGHT: float = 1.0
## 红光最浓处的不透明度：一呼一吸的两端。
const ALERT_GLOW_ALPHA: Vector2 = Vector2(0.6, 0.9)
const BREATH: float = 1.6
## 内容放不下时字号最多缩到这个比例（11-02：长港名、年末日期、大额金钱）。
const MIN_FONT_RATIO: float = 0.75

## 羊皮纸分隔线：高为栏高的 1/2，宽 4 设计单位（切图 8×56 源像素）。
const PAPER_SEP_RATIO: float = 0.5
const PAPER_SEP_WIDTH: float = 4.0
## A2 城市 15（主导 11-20 定）：右侧数值变了（资金、日期）那一格闪一次金色，约 0.4 秒。
const FLASH_SECONDS: float = 0.4
## 字保持墨色，那一格底下亮一片淡金再渐隐（主导 11-20：金字压羊皮纸反而更淡；光斑只在这一格、顶栏内框以内、
## 四边羽化，不盖边框与角件）。
## 11-20 实拍：#f6dc98 与羊皮纸几乎同色看不出，改成更亮更暖的淡金；FLASH_ALPHA 为中心的合计遮盖率。
const FLASH_COLOR: Color = Color("ffe278")
const FLASH_ALPHA: float = 0.8
## 羽化层数与羽化宽度（占格高的比例）。
const FLASH_FEATHER_STEPS: int = 8
const FLASH_FEATHER: float = 0.45
## 内框：上下各让出格高的比例，右端再让出格高的比例（躲开边框与右端角件）。不用纸条切图的九宫边距：
## topbar.parchment 上下各 24 像素拉伸边距放大后上下沿重合，光斑高度为零画不出来（11-20 实拍）。
const FLASH_INSET: float = 0.2
const FLASH_RIGHT: float = 0.4

## 红光贴图只建一次。
static var _glow_texture: GradientTexture2D = null

## 字号（1280 设计单位）；海上资源条用小一号（方案乙 22/25 像素 / 1920）。
var font_design: float = UiSkinHd.TOPBAR_SIZE

## 城市、海上为真：画羊皮纸细条、深墨字；缺切图时退回细金线框。
var parchment: bool = false:
	set(value):
		if value == parchment:
			return
		parchment = value
		_restyle()

var left_label: Label
var right_labels: Array[Label] = []
## 字段图标（§4.2）：下标 0 为左侧场景字段，1 起依次为右侧字段；缺图为 null，只留空位。
var icons: Array[Texture2D] = []
## 右侧字段下标 → 进度条。
var meters: Dictionary[int, HdProgressBar] = {}
## 补给不足、数字要变红的字段下标（0 为场景字段，1 起为右侧字段）。
var alerts: Array[int] = []
## 数值变化时闪金：港内顶栏开，海上（每天都在变）与设施顶栏不开。
var flash_changes: bool = false
## 正在闪的格（右侧序号），供用例与截图核对。
var flashing: Array[int] = []
## 各格光斑强度（1 → 0）。
var _flash_level: Dictionary[int, float] = {}
var _art: ArtResolver
var _icon_keys: Array[String] = []
## 上次 set_fields 的参数；没变就不重排（RC-180：协调器每个游戏事件都调一次，海上每步十几次）。
var _fields: Array = []
var _frame: HdPanelStyle
## 羊皮纸底（缓存，界面倍率变了重取）。
var _paper: StyleBoxTexture
var _paper_k: float = -1.0
var _breath: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_label = _make_label()
	set_process(false)


func set_art(art: ArtResolver) -> void:
	_frame = null
	_paper = null
	_art = art
	for meter: HdProgressBar in meters.values():
		meter.set_art(art, "gold")
	_restyle()


## right 从左到右书写（如 [日期, 资金]），排版时贴右端。values：字段下标 → (当前, 上限) 的进度条。
## icon_keys：图标键（“组.键”，如 status.gold），场景字段在前、右侧字段依次在后；空串不配图标。
func set_fields(
	left: String, right: Array[String], values: Dictionary = {}, icon_keys: Array[String] = []
) -> void:
	var fields: Array = [left, right, values, icon_keys]
	if fields == _fields:
		return
	var changed: Array[int] = _changed_fields(right, icon_keys)
	_fields = fields.duplicate(true)
	_icon_keys = icon_keys
	left_label.text = left
	while right_labels.size() < right.size():
		right_labels.append(_make_label())
	for index: int in right_labels.size():
		right_labels[index].visible = index < right.size()
		if index < right.size():
			right_labels[index].text = right[index]
	for index: int in values:
		if not meters.has(index):
			var meter: HdProgressBar = HdProgressBar.new()
			meter.warn_low = false
			meter.stock_only = true
			meter.ink = ink()
			add_child(meter)
			if _art != null:
				meter.set_art(_art, "gold")
			meters[index] = meter
		var pair: Vector2i = values[index]
		meters[index].set_value(pair.x, pair.y)
	for index: int in meters:
		meters[index].visible = values.has(index)
	_arrange()
	for index: int in changed:
		_flash(index)


## 右侧哪些格的文字变了：同一套图标（同一组字段）下、原先有字的格才算，刚出现的不闪。
func _changed_fields(right: Array[String], icon_keys: Array[String]) -> Array[int]:
	var result: Array[int] = []
	if not flash_changes or _fields.is_empty() or icon_keys != _icon_keys:
		return result
	var before: Array = _fields[1]
	for index: int in mini(before.size(), right.size()):
		var old_text: String = before[index]
		if not old_text.is_empty() and old_text != right[index]:
			result.append(index)
	return result


func _flash(index: int) -> void:
	if not flashing.has(index):
		flashing.append(index)
	var tween: Tween = create_tween()
	tween.tween_method(
		func(level: float) -> void: _set_flash(index, level), 1.0, 0.0, FLASH_SECONDS
	)
	tween.finished.connect(
		func() -> void:
			_flash_level.erase(index)
			flashing.erase(index)
			queue_redraw()
	)


func _set_flash(index: int, level: float) -> void:
	_flash_level[index] = level
	queue_redraw()


## 闪金光斑：从这一格左边那道分隔线到下一道分隔线（最后一格到内框右沿），上下收在内框里；
## 一层层往里叠半透明淡金，边缘羽化、中间最亮，字仍是墨色画在上面。
func _draw_flash(index: int, level: float) -> void:
	if index >= right_labels.size() or not right_labels[index].visible:
		return
	var area: Rect2 = flash_area(index)
	if area.size.x <= 0.0 or area.size.y <= 0.0:
		return
	var feather: float = area.size.y * FLASH_FEATHER
	var step: float = feather / FLASH_FEATHER_STEPS
	# 每层透明度取 1-(1-合计)^(1/层数)，叠满时中心正好是 FLASH_ALPHA×level。
	var alpha: float = 1.0 - pow(1.0 - FLASH_ALPHA * level, 1.0 / FLASH_FEATHER_STEPS)
	for layer: int in FLASH_FEATHER_STEPS:
		var inner: Rect2 = area.grow(-step * layer)
		if inner.size.x <= 0.0 or inner.size.y <= 0.0:
			break
		draw_rect(inner, Color(FLASH_COLOR, alpha))


## 光斑范围（顶栏本地坐标）：横向夹在这一格两侧分隔线之间，纵向收在纸条（或金线框）内框里。
func flash_area(index: int) -> Rect2:
	var cuts: Array[float] = separators()
	var label: Label = right_labels[index]
	var left: float = 0.0
	var right: float = size.x
	for x: float in cuts:
		if x < label.position.x:
			left = maxf(left, x)
		elif x > label.position.x:
			right = minf(right, x)
	var top: float = size.y * FLASH_INSET
	var bottom: float = size.y * (1.0 - FLASH_INSET)
	right = minf(right, size.x - size.y * FLASH_RIGHT)
	var line: float = maxf(2.0, roundf(UiScale.px(PAPER_SEP_WIDTH)))
	return Rect2(left + line, top, right - left - line * 2.0, bottom - top)


## 设置变红的字段；字段文字由 _draw 分两段重画（名称照旧奶油色，末尾数字变红）。
func set_alerts(fields: Array[int]) -> void:
	if fields == alerts:
		return
	alerts = fields.duplicate()
	var labels: Array[Label] = _labels()
	for index: int in labels.size():
		labels[index].self_modulate.a = 0.0 if alerts.has(index) else 1.0
	set_process(not alerts.is_empty())
	queue_redraw()


func _process(delta: float) -> void:
	_breath = fmod(_breath + delta, BREATH)
	queue_redraw()


func _labels() -> Array[Label]:
	var labels: Array[Label] = [left_label]
	labels.append_array(right_labels)
	return labels


## 变红字段：末尾数字（最后一个空格之后）红字，背后垫一团柔边红光；光先画、字后画，字段名照旧是墨色。
func _draw_alert(label: Label) -> void:
	var font: Font = label.get_theme_font(&"font")
	var px: int = label.get_theme_font_size(&"font_size")
	if font == null or label.text.is_empty():
		return
	var k: float = UiScale.factor / 1.5
	var cut: int = _alert_cut(label.text)
	var head: String = label.text.substr(0, cut)
	var tail: String = label.text.substr(cut)
	var head_width: float = font.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var tail_width: float = font.get_string_size(tail, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var baseline: float = (size.y + font.get_ascent(px) - font.get_descent(px)) * 0.5
	var origin: Vector2 = Vector2(label.position.x, baseline)
	var glow: float = 0.5 - 0.5 * cos(TAU * _breath / BREATH)
	var light: Color = ALERT_GLOW
	light.a = lerpf(ALERT_GLOW_ALPHA.x, ALERT_GLOW_ALPHA.y, glow)
	var box: Rect2 = alert_glow_rect(origin.x, head_width + tail_width, size.y, px)
	draw_texture_rect(_alert_glow(), box, false, light)
	draw_string(font, origin, head, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink())
	var at: Vector2 = origin + Vector2(head_width, 0)
	var bold: int = maxi(1, roundi(ALERT_BOLD * k))
	draw_string_outline(font, at, tail, HORIZONTAL_ALIGNMENT_LEFT, -1, px, bold, ALERT_INK)
	draw_string(font, at, tail, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ALERT_INK)


## 红光的范围：以“字段名＋数字”整体为中心，左右各伸出 ALERT_GLOW_PAD 个字号，上下在顶栏内居中。
static func alert_glow_rect(left: float, width: float, bar_height: float, px: int) -> Rect2:
	var pad: float = ALERT_GLOW_PAD * px
	var tall: float = bar_height * ALERT_GLOW_HEIGHT
	return Rect2(left - pad, (bar_height - tall) * 0.5, width + pad * 2.0, tall)


## 柔边圆光：中心不透明、边缘全透明的白色径向渐变，画时染色并拉成椭圆。
static func _alert_glow() -> Texture2D:
	if _glow_texture == null:
		var ramp: Gradient = Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.4, 0.75, 1.0])
		ramp.colors = PackedColorArray(
			[Color.WHITE, Color(1, 1, 1, 0.82), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0)]
		)
		_glow_texture = GradientTexture2D.new()
		_glow_texture.gradient = ramp
		_glow_texture.fill = GradientTexture2D.FILL_RADIAL
		_glow_texture.fill_from = Vector2(0.5, 0.5)
		_glow_texture.fill_to = Vector2(1.0, 0.5)
		_glow_texture.width = 128
		_glow_texture.height = 128
	return _glow_texture


## 字段末尾数字的起点：最后一个空格之后。数字与汉字之间的空格已被文本服务换成 U+00A0（RC-171），两种都认。
func _alert_cut(text: String) -> int:
	return maxi(text.rfind(" "), text.rfind(String.chr(0xA0))) + 1


func _make_label() -> Label:
	var label: Label = Label.new()
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override(&"font_color", ink())
	label.add_theme_font_override(&"font", UiSkinHd.font())
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_arrange()


func _arrange() -> void:
	# 图标按当前倍率缩放并缓存，倍率变化时随排版重取。
	icons.clear()
	for key: String in _icon_keys:
		icons.append(UiSkinHd.icon(_art, key))
	var font_size: int = UiScale.font_size(font_design)
	if meters.is_empty():
		var smallest: int = floori(font_size * MIN_FONT_RATIO)
		while font_size > smallest and needed_width(font_size) > size.x:
			font_size -= 1
	var x: float = UiScale.px(CAP_PADDING) + _slot_width(0)
	left_label.add_theme_font_size_override(&"font_size", font_size)
	left_label.position = Vector2(x, 0)
	left_label.size = Vector2(_text_width(left_label, font_size), size.y)
	var right: float = size.x - UiScale.px(CAP_PADDING)
	for index: int in range(right_labels.size() - 1, -1, -1):
		var label: Label = right_labels[index]
		if not label.visible:
			continue
		label.add_theme_font_size_override(&"font_size", font_size)
		if meters.has(index) and meters[index].visible:
			var meter: HdProgressBar = meters[index]
			meter.fit(UiScale.factor / 1.5)
			# 存量数字与字段同字号、同色，不用条上次要字。
			meter.value_label.add_theme_font_size_override(&"font_size", font_size)
			meter.bar_width(160 * UiScale.factor / 1.5)
			var span: Vector2 = meter.get_combined_minimum_size()
			meter.position = Vector2(right - span.x, (size.y - span.y) * 0.5)
			meter.size = span
			right = meter.position.x - UiScale.px(ICON_GAP)
		var width: float = _text_width(label, font_size)
		label.position = Vector2(right - width, 0)
		label.size = Vector2(width, size.y)
		right = label.position.x - _slot_width(index + 1) - UiScale.px(FIELD_GAP)
	queue_redraw()


## 宽度随内容伸缩（设施顶栏）：按标准字号排下全部字段要多宽，夹在 minimum..maximum 之间；
## 夹到 maximum 还放不下时，_arrange 再把字号缩小（最多到 MIN_FONT_RATIO）。
func fit_width(minimum: float, maximum: float) -> void:
	size.x = clampf(needed_width(UiScale.font_size(font_design)), minimum, maximum)
	_arrange()


## 按给定字号排下场景字段与全部右侧字段（含图标位、间距、两端饰件）需要的宽度；不含进度条。
func needed_width(font_size: int) -> float:
	var total: float = (
		UiScale.px(CAP_PADDING) * 2.0 + _slot_width(0) + _text_width(left_label, font_size)
	)
	for index: int in right_labels.size():
		var label: Label = right_labels[index]
		if label.visible:
			total += UiScale.px(FIELD_GAP) + _slot_width(index + 1) + _text_width(label, font_size)
	return total


## 字段前的图标位宽度（含间隔）；图标键给了空串的字段（海上天数、航速、健康）不留位。
func _slot_width(field: int) -> float:
	if field < _icon_keys.size() and _icon_keys[field].is_empty():
		return 0.0
	return UiScale.px(ICON + ICON_GAP)


## 按字体直接量文字宽度：刚改过文字、字号时 Label 的最小尺寸要等下一帧才更新，
## 拿旧值排版会让日期与资金叠在一起（11-02 用户发现）。
func _text_width(label: Label, font_size: int) -> float:
	var font: Font = label.get_theme_font(&"font")
	if font == null or label.text.is_empty():
		return 0.0
	return ceilf(
		font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	)


## 图标位：每个可见字段文字左侧 ICON 见方、间隔 ICON_GAP，与栏的中线垂直居中。
## 顺序与 icons 相同（左侧字段在前）；左侧字段为空（海上）时不留图标位。
func icon_slots() -> Array[Rect2]:
	var result: Array[Rect2] = []
	for field: int in _slot_fields():
		result.append(_slot(field))
	return result


## 留图标位的字段下标（0 为场景字段）。
func _slot_fields() -> Array[int]:
	var result: Array[int] = []
	var labels: Array[Label] = [left_label]
	labels.append_array(right_labels)
	for index: int in labels.size():
		if labels[index].visible and not labels[index].text.is_empty() and _slot_width(index) > 0:
			result.append(index)
	return result


func _slot(field: int) -> Rect2:
	var label: Label = left_label if field == 0 else right_labels[field - 1]
	var side: float = UiScale.px(ICON)
	return Rect2(
		Vector2(label.position.x - UiScale.px(ICON_GAP) - side, (size.y - side) * 0.5),
		Vector2(side, side)
	)


## 分隔线位置：每个右侧字段（含图标空位）左边再让出半个字段间距。
func separators() -> Array[float]:
	var result: Array[float] = []
	for index: int in right_labels.size():
		var label: Label = right_labels[index]
		if label.visible:
			result.append(label.position.x - _slot_width(index + 1) - UiScale.px(FIELD_GAP * 0.5))
	return result


## 字色：羊皮纸上深墨，细金线框（深底）上奶油色。
func ink() -> Color:
	return ParchmentSkin.INK if _paper_ready() else UiSkinHd.CREAM


## 羊皮纸模式且切图在库。
func _paper_ready() -> bool:
	return parchment and HdWidgets._has(_art, "topbar.parchment")


## 换底后重设各字段与进度条的字色。
func _restyle() -> void:
	var color: Color = ink()
	for label: Label in _labels():
		label.add_theme_color_override(&"font_color", color)
	for meter: HdProgressBar in meters.values():
		meter.ink = color
		if meter.value_label != null:
			meter.value_label.add_theme_color_override(&"font_color", color)
	queue_redraw()


func _draw() -> void:
	if _art == null:
		return
	var height: float = size.y
	var k: float = UiScale.factor / 1.5
	var paper: bool = _paper_ready()
	if paper:
		if _paper == null or not is_equal_approx(_paper_k, k):
			_paper = UiSkin.box(_art, &"hd2d.topbar.parchment")
			_paper_k = k
		_paper.draw(get_canvas_item(), Rect2(Vector2.ZERO, size))
	else:
		# 界面倍率变了线宽要重取。
		if _frame == null or not is_equal_approx(_frame.k, k):
			_frame = UiSkinHd.panel(_art)
		_frame.draw(get_canvas_item(), Rect2(Vector2.ZERO, size))
	var sep: Texture2D = HdWidgets._texture(_art, "topbar.sep") if paper else null
	var tall: float = roundf(height * (PAPER_SEP_RATIO if paper else SEP_RATIO))
	for x: float in separators():
		var top: float = roundf((height - tall) * 0.5)
		if sep != null:
			var wide: float = maxf(2.0, roundf(UiScale.px(PAPER_SEP_WIDTH)))
			draw_texture_rect(
				sep, Rect2(Vector2(roundf(x - wide * 0.5), top), Vector2(wide, tall)), false
			)
		else:
			draw_rect(Rect2(Vector2(roundf(x), top), Vector2(1, tall)), SEP_COLOR)
	for index: int in _flash_level:
		_draw_flash(index, _flash_level[index])
	for field: int in _slot_fields():
		if field < icons.size() and icons[field] != null:
			draw_texture_rect(icons[field], _slot(field), false)
	var labels: Array[Label] = _labels()
	for field: int in alerts:
		if field < labels.size() and labels[field].visible:
			_draw_alert(labels[field])
