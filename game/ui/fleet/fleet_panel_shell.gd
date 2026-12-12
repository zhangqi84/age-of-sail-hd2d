# A3 ⑩ 舰队人事四帧共用的面板外壳（用户 11-20 批准定稿帧 17～20）：同一块细边羊皮纸面板（外框、四角花饰）、
# 左上标题与标题下细线、页脚细线、页脚左侧说明、右下金色主钮，四帧同位同款；顶栏改写“港名－根菜单”。
# 各帧的内容画在 body() 里（坐标相对面板左上角，1920 设计值乘倍率 k）。另给几样各帧共用的部件：
# 船卡与名单卡的底（选中只用金底、不画三角）、人数条、内框、羊皮纸滑条与刻度、金色圆钮。
class_name FleetPanelShell
extends Control

signal done_pressed

## 1920 设计值（定稿帧 18，相对安全区左上角）。
const PANEL: Rect2 = Rect2(236, 128, 1440, 812)
const TITLE: Vector2 = Vector2(44, 22)
const TITLE_SIZE: int = 36
const TITLE_RULE: float = 80.0
const FOOT_RULE: float = 724.0
const NOTE: Rect2 = Rect2(34, 738, 900, 60)
const DONE: Rect2 = Rect2(1196, 738, 218, 60)
const RULE_INSET: float = 22.0
const BODY_SIZE: int = 30
## 卡片底：常态浅纸面细边，悬停略深，选中金底深金边。
## 卡面与内栏：定稿 18、20 实测未选中船卡、名单行、右栏内栏约 #E3CFAC～#E5D3B1，只比面板纸面（#E0C59B）略浅、
## 同一暖米黄色相（主导 11-20：之前偏白的奶油色对比过强）；同一外壳的子部件用同一组色。
const CARD_FILL: Color = Color("e4d1af")
const CARD_HOVER: Color = Color("dcc7a2")
const CARD_EDGE: Color = Color("b89a64")
const PICKED_FILL: Color = Color("ddb052")
const PICKED_EDGE: Color = Color("8a6420")
const BAR_BACK: Color = Color("e7dcc2")
const BAR_FILL: Color = Color("c79a3e")
const BAR_EDGE: Color = Color("9a7a48")
const COIN_FILL: Color = Color("d9a83c")
const COIN_HOVER: Color = Color("e8bd55")
const COIN_EDGE: Color = Color("7d5a1c")
## 分隔线（标题下、页脚上、两栏之间）：定稿帧 18 是深棕细线。
const RULE_COLOR: Color = Color("7a5a32")
const RULE_WIDTH: float = 2.0
## 右栏内栏：浅纸面、深棕细边。
const INSET_FILL: Color = CARD_FILL
const INSET_EDGE: Color = Color("8f6c3c")
## 人数条：浅槽、细深边，金色填充内缩一圈。
const TRACK_FILL: Color = Color("efe4c8")
const TRACK_EDGE: Color = Color("8f6c3c")
## 滑条：定稿帧 18 是带边框的浅槽（约 18 高、2 像素深边）、金色填充（不用数量框 A 那条深木槽）。
const GROOVE: float = 18.0
const GROOVE_EDGE: float = 2.0
## 面板底：美术从定稿 19 抠的九宫面板（均匀浅纸面、深木细边、四角回纹角件，1920 档 1446×822；主导 11-20）。
## 四帧默认用带标题与页脚分隔线那张；九宫边距（1920 像素）左 32 上 96 右 32 下 96。没入库时退回 parchment.panel。
const PANEL_CUT: String = "fleet.panel.title_footer"
const PANEL_MARGINS: Array[float] = [32.0, 96.0, 32.0, 96.0]
## 正文字重：定稿帧 18 比随包的 Medium 细一档；随包没有 Regular，用字形变细（负的 embolden）贴近。
const TEXT_EMBOLDEN: float = -0.3
## 数字之间的空格加宽（定稿“水手  42  /  60”），1920 设计值。
const TEXT_SPACE: float = 4.0
## 页脚说明前的小图标（定稿帧 18 水手池前的水手像）。
const NOTE_ICON: float = 34.0
const NOTE_ICON_GAP: float = 12.0

## 舰队人事面板在场（港内压暗街景、收起门牌提示与指引签，同确认卡；主导 11-20）。
static var open: bool = false

var _art: ArtResolver
var _panel: PanelContainer
var _body: Control
var _done: Button
var _note: Label
var _note_icon: TextureRect


## 重画外壳，返回空的内容层（旧内容整层丢掉）。
func build(art: ArtResolver, title: String, k: float) -> Control:
	_art = art
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	_panel = PanelContainer.new()
	_panel.name = "FleetPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override(&"panel", _paper(art, k))
	_panel.position = safe.position + PANEL.position * k
	_panel.size = PANEL.size * k
	_panel.custom_minimum_size = PANEL.size * k
	add_child(_panel)
	_body = Control.new()
	_body.name = "Body"
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_body)
	var heading: Label = HdWidgets.line(_body, title, TITLE_SIZE, ParchmentSkin.INK, k)
	heading.name = "Heading"
	heading.position = TITLE * k
	heading.size = Vector2(PANEL.size.x - TITLE.x * 2, TITLE_RULE - TITLE.y) * k
	# 面板切图自带标题、页脚分隔线，不再画第二遍。
	if not has_panel_cut(art):
		var title_rule: ColorRect = _rule(TITLE_RULE, k)
		title_rule.name = "TitleRule"
		_body.add_child(title_rule)
		var foot_rule: ColorRect = _rule(FOOT_RULE, k)
		foot_rule.name = "FootRule"
		_body.add_child(foot_rule)
	_note = HdWidgets.line(_body, "", BODY_SIZE, ParchmentSkin.INK, k)
	_note.name = "Note"
	_note.position = NOTE.position * k
	_note.size = NOTE.size * k
	_note_icon = TextureRect.new()
	_note_icon.name = "NoteIcon"
	_note_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_note_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_note_icon.position = (
		Vector2(NOTE.position.x, NOTE.position.y + (NOTE.size.y - NOTE_ICON) * 0.5) * k
	)
	_note_icon.size = Vector2.ONE * NOTE_ICON * k
	_note_icon.visible = false
	_body.add_child(_note_icon)
	_done = Button.new()
	_done.name = "Done"
	_done.position = DONE.position * k
	_done.size = DONE.size * k
	_done.custom_minimum_size = DONE.size * k
	ParchmentSkin.button(_done, art, "primary", TextFit.font_size(BODY_SIZE, k))
	_fleet_plate(_done, art)
	_done.pressed.connect(func() -> void: done_pressed.emit())
	_body.add_child(_done)
	return _body


## 面板底：羊皮纸面板切图（细边框、四角花饰，同购买类界面）；缺图时退回 HdPaper。内容层自己定位，不留内边距。
## panel_cut：定稿帧 17 页脚按钮更高，用只带标题线的 fleet.panel.title、页脚线由该屏自己画。
static func _paper(art: ArtResolver, k: float, panel_cut: String = PANEL_CUT) -> StyleBox:
	var source: Texture2D = (
		HdWidgets._texture(art, panel_cut) if HdWidgets.has_cut(art, panel_cut) else null
	)
	if source != null:
		# 切图按 1920 档画：先按倍率缩放，九宫边距同比，角件在两档都不变形；中间纸面均匀，拉伸即可。
		var cut: StyleBoxTexture = StyleBoxTexture.new()
		cut.texture = UiSkin._scaled_texture(source, k, true)
		for side: int in 4:
			cut.set_texture_margin(side, roundf(PANEL_MARGINS[side] * k))
		cut.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		cut.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		cut.set_content_margin_all(0)
		return cut
	if not HdWidgets.has_cut(art, "parchment.panel"):
		return HdPaper.panel(art, k, Vector2.ZERO)
	var style: StyleBoxTexture = ParchmentSkin.box(art, "panel")
	style.set_content_margin_all(0)
	return style


## 面板里的正文改细一档（定稿帧 18）；“完成”钮的字不动。
static func thin_text(root: Node, k: float) -> void:
	var font: FontVariation = FontVariation.new()
	font.base_font = UiSkinHd.font(false)
	font.variation_embolden = TEXT_EMBOLDEN
	font.spacing_space = roundi(TEXT_SPACE * k)
	for node: Node in root.find_children("*", "Label", true, false):
		(node as Label).add_theme_font_override(&"font", font)


## 主导 11-20 定 B：舰队面板的“完成”用亮金铆钉牌切图（fleet.primary.*，九宫格、不带字）；
## 索引里没有时保留 parchment.primary（字色、字号照 ParchmentSkin.button）。
## kind：primary 亮金铆钉牌（完成）、secondary 深棕木牌（定稿帧 17“撤销上一条”，美术 11-21 切自帧 17）。
static func _fleet_plate(target: Button, art: ArtResolver, kind: String = "primary") -> void:
	if not HdWidgets.has_cut(art, "fleet.%s.normal" % kind):
		return
	var states: Dictionary[StringName, String] = {
		&"normal": "normal",
		&"focus": "normal",
		&"hover": "hover",
		&"pressed": "pressed",
		&"hover_pressed": "pressed",
		&"disabled": "disabled",
	}
	for state: StringName in states:
		var key: String = "fleet.%s.%s" % [kind, states[state]]
		if not HdWidgets.has_cut(art, key):
			key = "fleet.%s.normal" % kind
		# 皮肤表里没有这组切图的九宫行，UiSkin.box 会按默认平铺、零边距，铆钉牌被铺成几块。
		# 按钮（218×60）与切图（220×63）比例几乎一致，整张拉伸即可，两档铆钉都等比缩放。
		var style: StyleBoxTexture = StyleBoxTexture.new()
		style.texture = HdWidgets._texture(art, key)
		style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		style.set_content_margin_all(0)
		target.add_theme_stylebox_override(state, style)


## 两栏之间的竖分隔线（x 为面板内 1920 设计值），上下夹在标题线与页脚线之间。
static func divider(x: float, k: float) -> ColorRect:
	var line: ColorRect = ColorRect.new()
	line.name = "Divider"
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.color = RULE_COLOR
	var width: float = maxf(1.0, roundf(RULE_WIDTH * k))
	line.position = Vector2(x * k - width * 0.5, (TITLE_RULE + RULE_INSET) * k)
	line.size = Vector2(width, (FOOT_RULE - TITLE_RULE - RULE_INSET * 2) * k)
	return line


## 舰队面板切图在库（带标题与页脚分隔线那张）。
static func has_panel_cut(art: ArtResolver) -> bool:
	return HdWidgets.has_cut(art, PANEL_CUT)


func body() -> Control:
	return _body if is_instance_valid(_body) else null


func done_button() -> Button:
	return _done


## 页脚左侧说明（水手池、每月工资合计）；icon 为图标键（如 personnel.crew），有图时文字右移让出图标位。
func footer_note(text: String, icon: String = "") -> Label:
	if not is_instance_valid(_note):
		return _note
	_note.text = text
	var texture: Texture2D = (
		HdWidgets._texture(_art, "icon." + icon) if not icon.is_empty() else null
	)
	_note_icon.texture = texture
	_note_icon.visible = texture != null
	var k: float = _note_icon.size.x / NOTE_ICON
	var shift: float = (NOTE_ICON + NOTE_ICON_GAP) if texture != null else 0.0
	_note.position.x = (NOTE.position.x + shift) * k
	_note.size.x = (NOTE.size.x - shift) * k
	return _note


func set_done_text(text: String, enabled: bool = true) -> void:
	if is_instance_valid(_done):
		_done.text = text
		_done.disabled = not enabled


## 顶栏写“港名－根菜单”（同定稿帧 16 船长变更）；section 为空时恢复。
func title_bar(section: TextRef) -> void:
	var hud: GameHud = _hud()
	if hud == null:
		return
	var host: GameUi = _host()
	if section == null or host == null or hud.is_sea():
		hud.set_overlay("")
		return
	var root: String = host.label(section)
	hud.set_overlay(host.label(TextRef.ui("facility.status.heading", [hud.port_scene(), root])))


func _host() -> GameUi:
	var node: Node = get_parent()
	while node != null:
		if node is UiScreen:
			return (node as UiScreen).host
		node = node.get_parent()
	return null


func _hud() -> GameHud:
	if not is_inside_tree():
		return null
	for node: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if node is GameHud:
			return node as GameHud
	return null


func _rule(y: float, k: float) -> ColorRect:
	var line: ColorRect = ColorRect.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.color = RULE_COLOR
	line.position = Vector2(RULE_INSET, y) * k
	line.size = Vector2((PANEL.size.x - RULE_INSET * 2) * k, maxf(1.0, roundf(RULE_WIDTH * k)))
	return line


## 船卡、名单卡的底：常态浅纸面细边、悬停略深、选中金底深金边（选中不画三角）。
static func card_style(card: Button, k: float, picked: bool) -> void:
	var edge: float = maxf(1.0, roundf(2 * k))
	var normal: StyleBoxFlat = _flat(
		PICKED_FILL if picked else CARD_FILL,
		PICKED_EDGE if picked else CARD_EDGE,
		edge * (2.0 if picked else 1.0),
		4 * k
	)
	var hover: StyleBoxFlat = _flat(
		PICKED_FILL if picked else CARD_HOVER,
		PICKED_EDGE if picked else CARD_EDGE,
		edge * (2.0 if picked else 1.0),
		4 * k
	)
	for state: StringName in [&"normal", &"focus", &"disabled"]:
		card.add_theme_stylebox_override(state, normal)
	card.add_theme_stylebox_override(&"hover", hover)
	card.add_theme_stylebox_override(&"pressed", hover)


static func _flat(fill: Color, edge: Color, width: float, radius: float) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(roundi(width))
	box.set_corner_radius_all(roundi(radius))
	return box


## 人数条：底色、填充按 value / total，细边。
static func bar(value: int, total: int, side: Vector2) -> Control:
	var back: Panel = Panel.new()
	back.name = "Bar"
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.custom_minimum_size = side
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.add_theme_stylebox_override(&"panel", _flat(TRACK_FILL, TRACK_EDGE, 1.0, side.y * 0.5))
	var fill: Panel = Panel.new()
	fill.name = "Fill"
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ratio: float = clampf(float(value) / float(total), 0.0, 1.0) if total > 0 else 0.0
	# 填充在槽里内缩一圈（定稿帧 18：有槽的短条）。
	var pad: float = maxf(2.0, roundf(side.y * 0.2))
	fill.position = Vector2(pad, pad)
	fill.size = Vector2(maxf(0.0, (side.x - pad * 2) * ratio), side.y - pad * 2)
	fill.add_theme_stylebox_override(&"panel", _flat(BAR_FILL, BAR_FILL, 0.0, side.y * 0.5))
	back.add_child(fill)
	return back


## 内框（右侧详情）：透明底、细边，内边距 24。
static func inset(area: Rect2, k: float) -> PanelContainer:
	var frame: PanelContainer = PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.position = area.position * k
	frame.size = area.size * k
	frame.custom_minimum_size = area.size * k
	var box: StyleBoxFlat = _flat(INSET_FILL, INSET_EDGE, maxf(1.0, roundf(2 * k)), 4 * k)
	box.set_content_margin_all(24 * k)
	frame.add_theme_stylebox_override(&"panel", box)
	return frame


## 滑条：浅纸色细槽、金色填充、细边（定稿帧 18），滑块沿用羊皮纸切图。
static func slider(
	art: ArtResolver, low: int, high: int, start: int, width: float, k: float
) -> HSlider:
	var track: HSlider = HSlider.new()
	track.min_value = low
	track.max_value = maxi(low, high)
	track.step = 1
	track.value = clampi(start, low, maxi(low, high))
	track.focus_mode = Control.FOCUS_NONE
	track.custom_minimum_size = Vector2(width, 46 * k)
	track.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var groove: float = maxf(6.0, roundf(GROOVE * k))
	var edge: float = maxf(1.0, roundf(GROOVE_EDGE * k))
	var back: StyleBoxFlat = _flat(BAR_BACK, TRACK_EDGE, edge, groove * 0.5)
	back.content_margin_top = groove * 0.5
	back.content_margin_bottom = groove * 0.5
	track.add_theme_stylebox_override(&"slider", back)
	var fill: StyleBoxFlat = _flat(BAR_FILL, TRACK_EDGE, edge, groove * 0.5)
	fill.content_margin_top = groove * 0.5
	fill.content_margin_bottom = groove * 0.5
	track.add_theme_stylebox_override(&"grabber_area", fill)
	track.add_theme_stylebox_override(&"grabber_area_highlight", fill)
	track.add_theme_icon_override(&"grabber", ParchmentSkin.icon(art, "slider.knob", 44 * k))
	track.add_theme_icon_override(
		&"grabber_highlight", ParchmentSkin.icon(art, "slider.knob.hover", 44 * k)
	)
	return track


## 滑条下的两端刻度（左下限、右上限）。
static func scale_marks(low: int, high: int, width: float, k: float) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Marks"
	row.custom_minimum_size.x = width
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var left: Label = HdWidgets.line(row, DisplayFormat.money(low), BODY_SIZE, ParchmentSkin.INK, k)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var right: Label = HdWidgets.line(
		row, DisplayFormat.money(high), BODY_SIZE, ParchmentSkin.INK, k
	)
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return row


## 金色圆钮（“−10”“+1”……），深墨字。有美术金币钮切图（fleet.coin.*，美术 11-20 出图、12 月入库）就用，
## 缺图时程序画同色实心圆。
static func round_step(art: ArtResolver, delta: int, side: float, k: float) -> Button:
	var step: Button = Button.new()
	step.name = "Step%+d" % delta
	step.text = ("+%d" % delta) if delta > 0 else ("−%d" % -delta)
	step.focus_mode = Control.FOCUS_NONE
	step.custom_minimum_size = Vector2.ONE * side
	if HdWidgets.has_cut(art, "fleet.coin.normal"):
		var states: Dictionary[StringName, String] = {
			&"normal": "normal", &"hover": "hover", &"pressed": "pressed", &"disabled": "disabled"
		}
		for state: StringName in states:
			var cut: StyleBoxTexture = StyleBoxTexture.new()
			cut.texture = HdWidgets._texture(art, "fleet.coin." + states[state])
			step.add_theme_stylebox_override(state, cut)
	else:
		var edge: float = maxf(2.0, roundf(4 * k))
		var normal: StyleBoxFlat = _flat(COIN_FILL, COIN_EDGE, edge, side * 0.5)
		var hover: StyleBoxFlat = _flat(COIN_HOVER, COIN_EDGE, edge, side * 0.5)
		step.add_theme_stylebox_override(&"normal", normal)
		step.add_theme_stylebox_override(&"hover", hover)
		step.add_theme_stylebox_override(&"pressed", normal)
		step.add_theme_stylebox_override(&"disabled", normal)
	for key: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color"]:
		step.add_theme_color_override(key, ParchmentSkin.INK)
	step.add_theme_font_override(&"font", UiSkinHd.font(true))
	step.add_theme_font_size_override(&"font_size", TextFit.font_size(32, k))
	return step
