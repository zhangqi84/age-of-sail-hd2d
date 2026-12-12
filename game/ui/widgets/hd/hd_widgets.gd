# A0 界面规范（用户 2026-11-10 选 A，local/ui-spec/A0_样式总表_A.png）：共用皮肤组件的基础部件。
# 羊皮纸为主；深底金线只留海战指令菜单和系统确认框（HdConfirm 的 system 款）。
# 切图 id 见 local/ui-spec/A0-切图清单.md（#1185）。缺切图时各部件回落到现有切图，不出空白。
# 尺寸一律按 1920 设计值给，k 为界面倍率（画面 / 1920×1080 取小），与战利品清单、购买柜台同一口径。
# 现状到组件的对应见 local/line4-review/A0-现状到A版组件对应表.md；这一步只建组件和陈列夹具，不改现有界面。
class_name HdWidgets
extends RefCounted

## 面板三档：大、中共用 parchment.panel（中档按 0.75 缩，边距 128 → 96），小档 panel.s（边距 64）。
const PANEL_SIZES: Array[StringName] = [&"l", &"m", &"s"]
## 面板内边距（1920 设计值）：让开四角花饰。
const PANEL_PAD: Dictionary[StringName, Vector2] = {
	&"l": Vector2(48, 36), &"m": Vector2(36, 28), &"s": Vector2(24, 20)
}
## 木框外加的雕花黄铜角边长（1920 下 64，外角对齐面板外角）。
const CORNER: float = 64.0
## 按钮四款：主（金）、次（木）、圆钮、文字钮。
const BUTTON_KINDS: Array[StringName] = [&"primary", &"secondary", &"round", &"quiet"]
## 提示标签三款：小纸条、紫色效果、红色警示。
const TAG_KINDS: Array[StringName] = [&"paper", &"effect", &"warn"]
## paper_alert：小纸条底、红字（海上天气签，A2 定稿帧 22 N13；没有专用切图时用 tag.paper）。
const TAG_INK: Dictionary[StringName, Color] = {
	&"paper": ParchmentSkin.INK,
	&"effect": Color("f3e6ff"),
	&"warn": Color("fbe9dc"),
	&"paper_alert": Color8(170, 30, 24),
}
## 纸签前小图标的边长（1920 像素）。
const TAG_ICON: float = 26.0
## 紫色效果标签切图（单挑 trigger_tag）未入库时，用小纸条压紫色顶替。
const EFFECT_TINT: Color = Color(0.62, 0.42, 0.86)
const SECTION_SIZE: int = 26
const NOTE_SIZE: int = 24

## 陈列夹具用：次按钮（木）四态的替换纹理（例如美术“提亮一档”的样张）；空表示用正式切图。
## 只给夹具比较用，游戏里不设。
static var wood_override: Dictionary[String, Texture2D] = {}


## 面板：size 取 l / m / s；framed 时外加深棕木框和雕花黄铜角（战利品清单那款）。
static func panel(
	art: ArtResolver, size: StringName, k: float, framed: bool = false
) -> PanelContainer:
	var result: PanelContainer = PanelContainer.new()
	result.mouse_filter = Control.MOUSE_FILTER_STOP
	result.add_theme_stylebox_override(&"panel", panel_style(art, size, k))
	if framed:
		frame(result, art, k)
	return result


static func panel_style(art: ArtResolver, size: StringName, k: float) -> StyleBoxTexture:
	var style: StyleBoxTexture
	if size == &"s" and _has(art, "panel.s"):
		style = UiSkin.box(art, &"hd2d.panel.s")
	else:
		style = UiSkin.box(art, &"hd2d.parchment.panel")
		if size == &"m":
			style = UiSkin.facility_frame(style, UiScale.factor * 0.75)
	var pad: Vector2 = PANEL_PAD.get(size, PANEL_PAD[&"l"])
	style.content_margin_left = pad.x * k
	style.content_margin_right = pad.x * k
	style.content_margin_top = pad.y * k
	style.content_margin_bottom = pad.y * k
	return style


## 在控件上画木框（只画边，不盖纸面）和四个雕花角；尺寸变了自动重画。
static func frame(target: Control, art: ArtResolver, k: float) -> void:
	var border: StyleBoxTexture = UiSkin.box(art, &"hd2d.panel.frame")
	border.draw_center = false
	var corners: Array[Texture2D] = []
	for key: String in ["tl", "tr", "bl", "br"]:
		corners.append(_texture(art, "panel.corner_carved." + key))
	target.draw.connect(
		func() -> void:
			var area: Rect2 = Rect2(Vector2.ZERO, target.size)
			border.draw(target.get_canvas_item(), area)
			var side: float = CORNER * k
			var spots: Array[Vector2] = [
				Vector2.ZERO,
				Vector2(area.size.x - side, 0),
				Vector2(0, area.size.y - side),
				Vector2(area.size.x - side, area.size.y - side),
			]
			for index: int in corners.size():
				if corners[index] != null:
					target.draw_texture_rect(
						corners[index], Rect2(spots[index], Vector2(side, side)), false
					)
	)


## 面板标题（卷轴式标题栏，两端卷轴不拉伸）；切图未入库时只写字。
static func title(
	parent: Control, art: ArtResolver, text: String, k: float, size: int = 34
) -> PanelContainer:
	var bar: PanelContainer = PanelContainer.new()
	bar.name = "HdTitle"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if _has(art, "panel.title_scroll"):
		var style: StyleBoxTexture = UiSkin.box(art, &"hd2d.panel.title_scroll")
		style.content_margin_left = 96 * k
		style.content_margin_right = 96 * k
		style.content_margin_top = 10 * k
		style.content_margin_bottom = 14 * k
		bar.add_theme_stylebox_override(&"panel", style)
	else:
		bar.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	var label: Label = line(bar, text, size, ParchmentSkin.INK, k, true)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(bar)
	return bar


## 分区小标题：淡墨粗体，下接一条细分隔线。
static func section(parent: Control, art: ArtResolver, text: String, k: float) -> Label:
	var label: Label = line(parent, text, SECTION_SIZE, ParchmentSkin.MUTED, k, true)
	rule(parent, art, k)
	return label


## 细分隔线（parchment.rule）。
static func rule(parent: Control, art: ArtResolver, k: float) -> Control:
	var bar: TextureRect = TextureRect.new()
	bar.name = "HdRule"
	bar.texture = UiSkinHd.texture(art, "parchment.rule")
	bar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bar.stretch_mode = TextureRect.STRETCH_SCALE
	bar.custom_minimum_size = Vector2(0, maxf(2.0, 4 * k))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bar)
	return bar


## 按钮：kind 取 primary（金）、secondary（木）、round（圆钮）、quiet（文字钮）。
## 木钮禁用态是去饱和木纹（#1185），不再是黑块；圆钮切图未入库时回落到木色小方钮。
static func button(
	parent: Control, art: ArtResolver, text: String, kind: StringName, k: float, minimum: Vector2
) -> Button:
	var result: Button = Button.new()
	result.text = text
	result.focus_mode = Control.FOCUS_ALL
	result.custom_minimum_size = minimum * k
	result.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	style_button(result, art, kind, k)
	parent.add_child(result)
	return result


static func style_button(target: Button, art: ArtResolver, kind: StringName, k: float) -> void:
	var size: int = TextFit.font_size(30 if kind != &"quiet" else 26, k)
	var parchment: String = {&"primary": "primary", &"quiet": "quiet"}.get(kind, "step")
	if kind == &"round":
		parchment = "big"
	ParchmentSkin.button(target, art, parchment, size)
	if kind == &"quiet":
		_quiet(target, k)
	if kind == &"round" and _has(art, "button.round.normal"):
		for pair: Array in ParchmentSkin.STATES:
			var state: StringName = pair[0]
			var key: String = "button.round." + str(pair[1])
			if _has(art, key):
				var disc: StyleBoxTexture = UiSkin.box(art, StringName("hd2d." + key))
				disc.set_content_margin_all(0)
				target.add_theme_stylebox_override(state, disc)
	if kind == &"secondary" and not wood_override.is_empty():
		for pair: Array in ParchmentSkin.STATES:
			var state: StringName = pair[0]
			var replacement: Texture2D = wood_override.get(str(pair[1]))
			if replacement == null:
				continue
			var style: StyleBoxTexture = target.get_theme_stylebox(state).duplicate()
			var basis: float = style.get_meta(UiSkin.SOURCE_BASIS_META, 1.0)
			style.texture = UiSkin._scaled_texture(replacement, UiScale.factor / basis, true)
			target.add_theme_stylebox_override(state, style)


## 文字钮（主导 11-11）：纸上不用浅色字。深墨字加细线框，悬停底色深一档，禁用时字和框都降为淡墨。
static func _quiet(target: Button, k: float) -> void:
	var width: int = maxi(1, roundi(2 * k))
	var idle: StyleBoxFlat = _quiet_box(Color(ParchmentSkin.INK, 0.0), ParchmentSkin.LINE, width, k)
	var hover: StyleBoxFlat = _quiet_box(
		Color(ParchmentSkin.INK, 0.12), ParchmentSkin.INK, width, k
	)
	var pressed: StyleBoxFlat = _quiet_box(
		Color(ParchmentSkin.INK, 0.2), ParchmentSkin.INK, width, k
	)
	var off: StyleBoxFlat = _quiet_box(Color(ParchmentSkin.INK, 0.0), ParchmentSkin.OFF, width, k)
	target.add_theme_stylebox_override(&"normal", idle)
	target.add_theme_stylebox_override(&"hover", hover)
	target.add_theme_stylebox_override(&"focus", hover)
	target.add_theme_stylebox_override(&"pressed", pressed)
	target.add_theme_stylebox_override(&"hover_pressed", pressed)
	target.add_theme_stylebox_override(&"disabled", off)
	for key: StringName in [
		&"font_color",
		&"font_hover_color",
		&"font_focus_color",
		&"font_pressed_color",
		&"font_hover_pressed_color",
	]:
		target.add_theme_color_override(key, ParchmentSkin.INK)
	target.add_theme_color_override(&"font_disabled_color", ParchmentSkin.OFF)


static func _quiet_box(fill: Color, edge: Color, width: int, k: float) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(width)
	style.set_corner_radius_all(roundi(6 * k))
	style.set_content_margin_all(roundi(8 * k))
	return style


## 说明栏：面板底部一行，上方细线、小字、淡色，按词折行（不裁字）。
static func note(parent: Control, art: ArtResolver, text: String, k: float) -> Label:
	rule(parent, art, k)
	var label: Label = line(parent, text, NOTE_SIZE, ParchmentSkin.MUTED, k)
	label.name = "HdNote"
	TextFit.apply(label, TextFit.Mode.WRAP)
	return label


## 提示标签：kind 取 paper（小纸条）、effect（紫色效果）、warn（红色警示）、paper_alert（纸条红字）；
## 宽度随文字。icon 非空时字前加一枚小图标。
static func tag(
	parent: Control,
	art: ArtResolver,
	text: String,
	kind: StringName,
	k: float,
	icon: Texture2D = null
) -> PanelContainer:
	var box: PanelContainer = PanelContainer.new()
	box.name = "HdTag"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var key: String = "tag." + String(kind)
	var tinted: bool = false
	if not _has(art, key):
		key = "tag.paper"
		tinted = kind == &"effect"
	var style: StyleBox = StyleBoxEmpty.new()
	if _has(art, key):
		var texture: StyleBoxTexture = UiSkin.box(art, StringName("hd2d." + key))
		texture.content_margin_left = 24 * k
		texture.content_margin_right = 24 * k
		texture.content_margin_top = 6 * k
		texture.content_margin_bottom = 8 * k
		if tinted:
			texture.modulate_color = EFFECT_TINT
		style = texture
	box.add_theme_stylebox_override(&"panel", style)
	var ink: Color = TAG_INK.get(kind, ParchmentSkin.INK)
	var holder: Control = box
	if icon != null:
		var row: HBoxContainer = HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override(&"separation", roundi(6 * k))
		box.add_child(row)
		var mark: TextureRect = TextureRect.new()
		mark.name = "HdTagIcon"
		mark.texture = icon
		mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mark.custom_minimum_size = Vector2.ONE * TAG_ICON * k
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(mark)
		holder = row
	line(holder, text, 24, ink, k, true).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(box)
	return box


## 一行字：字号按 TextFit 下限，羊皮纸字体。
static func line(
	parent: Control, text: String, size: int, color: Color, k: float, bold: bool = false
) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ParchmentSkin.text(label, color, TextFit.font_size(size, k), bold)
	parent.add_child(label)
	return label


## 清单里有这个 id 的切图。
## 只作存在判断：调用方查不到就退回别的切图或素面（可选专用切图、按状态的变体）。
static func has_cut(art: ArtResolver, key: String) -> bool:
	return _has(art, key)


## 严格模式（发布包）下先只查索引不载图：没有这张切图就直接返回 false，不记 ART_STRICT_MISSING，
## 缺图诊断只留给真正要取图的调用（RC-394：暴风雨签 tag.paper_alert 本就退回 tag.paper）。
static func _has(art: ArtResolver, key: String) -> bool:
	if art == null:
		return false
	if art.strict and art.asset_path(StringName("ui:hd2d." + key), &"shared").is_empty():
		return false
	return _texture(art, key) != null


static func _texture(art: ArtResolver, key: String) -> Texture2D:
	if art == null:
		return null
	return art.resolve(StringName("ui:hd2d." + key), &"shared") as Texture2D
