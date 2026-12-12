# 验收：无（RC-319：名胜首次发现的全屏演出；docs/art/discoveries.md 第 7 节方案 C，用户 2026-10-22 确认名单）
# 15 处名胜有 16:9 全幅图（discovery:<id>:wide）：发现时全幅图铺满画面，名称与说明压在下方约 28% 的渐暗带上；
# 其余发现物照旧用横排羊皮纸卡（HdDiscoveryCard）。只换表现：数据仍是 WorldText.discovery_card 的面板，
# 确认、取消或点任意处收起，由 SeaLandingView 交回规则层。
class_name HdLandmarkReveal
extends Control

## 文字带占画面高度的比例（美术按下方 28% 留空）；渐暗从文字带上沿再往上延一段，免得亮图压字。
const BAND: float = 0.28
const FADE_ABOVE: float = 0.14
const SHADE: Color = Color(0.03, 0.03, 0.05)
const SHADE_ALPHA: float = 0.86
const FADE_IN: float = 0.6
## 1920 设计值。
const MARGIN: float = 120.0
const BOTTOM: float = 44.0
const KICKER_SIZE: int = 28
const NAME_SIZE: int = 60
const BODY_SIZE: int = 26
const KICKER_INK: Color = Color("d9b566")
const NAME_INK: Color = Color("f2dfae")
const BODY_INK: Color = Color("d8ccb0")

var picture: TextureRect = TextureRect.new()
var kicker: Label = Label.new()
var name_label: Label = Label.new()
var body: Label = Label.new()
var _shade: TextureRect = TextureRect.new()
var _column: VBoxContainer = VBoxContainer.new()
var _k: float = 1.0


func _init() -> void:
	name = "LandmarkReveal"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.name = "Picture"
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(picture)
	_shade.name = "Shade"
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.stretch_mode = TextureRect.STRETCH_SCALE
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.texture = _gradient()
	add_child(_shade)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_column)
	kicker.name = "Kicker"
	name_label.name = "Name"
	body.name = "Body"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for label: Label in [kicker, name_label, body]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.7))
		_column.add_child(label)
	hide()


func _ready() -> void:
	UiScale.listen(_layout)
	_column.minimum_size_changed.connect(_settle, CONNECT_DEFERRED)


## 这处发现物的全幅图；没有（普通发现物、切图没入库）返回 null，调用方照旧出卡。
static func picture_for(art: ArtResolver, identifier: int) -> Texture2D:
	if identifier < 0 or art == null:
		return null
	var key: StringName = StringName("discovery:%d:wide" % identifier)
	if not FacilityView.indexed(art, key):
		return null
	return art.resolve(key, &"shared") as Texture2D


## texts：kicker 小标题、name 名称、body 说明（都已排好）；instant 为真时不淡入（无界面运行、用例）。
func show_reveal(texts: Dictionary, image: Texture2D, k: float, instant: bool = false) -> void:
	_k = k
	picture.texture = image
	kicker.text = str(texts.get("kicker", ""))
	name_label.text = str(texts.get("name", ""))
	# 原文为对齐版面在句尾垫了一串空格（也可能带断行）：留着会把最后一两个字挤到下一行，去掉后按这里的宽度折行。
	body.text = str(texts.get("body", "")).replace("\n", "").strip_edges()
	body.visible = not body.text.is_empty()
	_dress(kicker, KICKER_SIZE, KICKER_INK, true)
	_dress(name_label, NAME_SIZE, NAME_INK, true)
	_dress(body, BODY_SIZE, BODY_INK, false)
	_column.add_theme_constant_override(&"separation", roundi(10 * k))
	show()
	_layout()
	modulate.a = 1.0
	if not instant:
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, FADE_IN)


func _layout() -> void:
	if not visible:
		return
	var view: Vector2 = get_viewport_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(view)
	var top: float = view.y * (1.0 - BAND - FADE_ABOVE)
	_shade.position = Vector2(0, top)
	_shade.size = Vector2(view.x, view.y - top)
	_settle()


## 文字贴着画面下沿往上排（自动换行的说明要等宽度定了才知道几行，行数变了再排一次）。
func _settle() -> void:
	if not visible:
		return
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport_rect().size)
	var margin: float = MARGIN * _k
	var width: float = safe.size.x - margin * 2.0
	body.custom_minimum_size.x = width
	_column.size = Vector2(width, 0)
	_column.position = Vector2(safe.position.x + margin, safe.end.y - BOTTOM * _k - _column.size.y)


func _dress(label: Label, design: int, color: Color, bold: bool) -> void:
	var pixels: int = TextFit.font_size(design, _k)
	label.add_theme_font_override(&"font", UiSkinHd.font(bold))
	label.add_theme_font_size_override(&"font_size", pixels)
	label.add_theme_color_override(&"font_color", color)
	label.set_meta(&"ui_logical_font", pixels / UiScale.factor)


## 自上而下由透明渐到深色：上段是渐暗过渡，下段（文字带）保持最深。
static func _gradient() -> GradientTexture2D:
	var gradient: Gradient = Gradient.new()
	var solid: float = FADE_ABOVE / (BAND + FADE_ABOVE)
	gradient.offsets = PackedFloat32Array([0.0, solid, 1.0])
	gradient.colors = PackedColorArray(
		[
			Color(SHADE, 0.0),
			Color(SHADE, SHADE_ALPHA * 0.8),
			Color(SHADE, SHADE_ALPHA),
		]
	)
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0, 0)
	texture.fill_to = Vector2(0, 1)
	texture.width = 4
	texture.height = 128
	return texture
