# A2 海战子层帧 16（定稿 local/ui-spec/a2-battle/final/16_敌船详情.png，用户 11-11 选 B）：敌船详情卡。
# 全屏压暗、被查看的敌船聚光（V8），中间羊皮纸卡：卷轴标题、船名＋“敌方”签、船型、提督头像与名字、
# 耐久／舵／帆／水手四条“当前／上限”；关闭键写在底部提示条（按设备，主导 11-16）。用户 11-16 定（方案 A）：内容照原版
# （InformationPanelRules.enemy_ship），不加原版没有的炮门与能力表，写“提督”不写“船长”。只是画面。
class_name HdBattleShipCard
extends Control

signal closed

## 版式（1920 像素）：卡宽、头像边长、条宽。
const WIDTH: float = 416.0
const FACE: float = 104.0
## 卡顶给卷轴标题让出的空（约半行）。
const HEAD_GAP: float = 22.0
const BAR: float = 210.0
## 压暗与聚光：暗幕不透明度、聚光半径与羽化（1920 像素）。
const DIM: float = 0.62
const SPOT: float = 110.0
const FEATHER: float = 60.0
const BAR_COLORS: Array[String] = ["green", "gold", "gold", "gold"]
const SPOT_SHADER: String = """
shader_type canvas_item;
uniform vec2 center;
uniform float radius;
uniform float feather;
uniform float dim;
void fragment() {
	float d = distance(FRAGCOORD.xy, center);
	COLOR = vec4(0.0, 0.0, 0.0, dim * smoothstep(radius, radius + feather, d));
}
"""

## 宿主面板：偏好打开时（paused）不接键。
var host: HdCombatHud
var shade: ColorRect
var card: PanelContainer
var title: PanelContainer
var name_label: Label
var bars: Array[HdProgressBar] = []
var open: bool = false
var _art: ArtResolver
var _k: float = 1.0


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade = ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	var material: ShaderMaterial = ShaderMaterial.new()
	var shader: Shader = Shader.new()
	shader.code = SPOT_SHADER
	material.shader = shader
	shade.material = material
	shade.gui_input.connect(_on_click)
	add_child(shade)
	hide()


func set_art(art: ArtResolver, k: float) -> void:
	_art = art
	_k = k


## spot：被查看的船在屏幕上的位置（聚光中心）；data 见 Hd2dBattleShipDetail.card_data。
func show_card(spot: Vector2, data: Dictionary) -> void:
	open = true
	var material: ShaderMaterial = shade.material as ShaderMaterial
	material.set_shader_parameter("center", spot)
	material.set_shader_parameter("radius", SPOT * _k)
	material.set_shader_parameter("feather", FEATHER * _k)
	material.set_shader_parameter("dim", DIM)
	_build(data)
	show()
	_layout()


func close() -> void:
	open = false
	hide()
	if card != null:
		card.queue_free()
		card = null
	if title != null:
		title.queue_free()
		title = null


func _build(data: Dictionary) -> void:
	if card != null:
		card.queue_free()
	if title != null:
		title.queue_free()
	bars.clear()
	# 没有美术（无头测试）时退回普通底板。
	card = HdWidgets.panel(_art, &"s", _k) if _art != null else PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.gui_input.connect(_on_click)
	add_child(card)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", roundi(10 * _k))
	card.add_child(column)
	# 卷轴标题压在卡顶：船名一行让出约半行（定稿帧 16）。
	var gap: Control = Control.new()
	gap.custom_minimum_size = Vector2(0, HEAD_GAP * _k)
	column.add_child(gap)
	var head: HBoxContainer = HBoxContainer.new()
	column.add_child(head)
	name_label = HdWidgets.line(head, _text(data, "name"), 32, ParchmentSkin.INK, _k, true)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var size_px: int = name_label.get_theme_font_size(&"font_size")
	name_label.custom_minimum_size.y = name_label.get_theme_font(&"font").get_height(size_px)
	TextFit.apply(name_label, TextFit.Mode.SHRINK, TextFit.shrink_floor(size_px), size_px)
	HdWidgets.tag(head, _art, _text(data, "side"), &"paper_warn", _k)
	HdWidgets.line(column, _text(data, "type"), 22, ParchmentSkin.MUTED, _k)
	var person: HBoxContainer = HBoxContainer.new()
	person.add_theme_constant_override(&"separation", roundi(18 * _k))
	column.add_child(person)
	person.add_child(_portrait(data.get("face")))
	var facts: VBoxContainer = VBoxContainer.new()
	facts.alignment = BoxContainer.ALIGNMENT_CENTER
	person.add_child(facts)
	HdWidgets.line(facts, _text(data, "role"), 20, ParchmentSkin.MUTED, _k)
	HdWidgets.line(facts, _text(data, "admiral"), 26, ParchmentSkin.INK, _k, true)
	var rows: Variant = data.get("rows", [])
	if rows is Array:
		var list: Array = rows
		for index: int in list.size():
			var row: Variant = list[index]
			if row is Dictionary:
				var fields: Dictionary = row
				_stat(column, fields, BAR_COLORS[mini(index, BAR_COLORS.size() - 1)])
	title = HdWidgets.title(self, _art, _text(data, "title"), _k, 30)


func _portrait(face: Variant) -> Control:
	var slot: Control = Control.new()
	slot.custom_minimum_size = Vector2.ONE * FACE * _k
	var picture: TextureRect = TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.clip_contents = true
	if face is Texture2D:
		picture.texture = face
	var inset: float = FACE * _k * 10.0 / 128.0
	picture.position = Vector2.ONE * inset
	picture.size = Vector2.ONE * (FACE * _k - inset * 2.0)
	slot.add_child(picture)
	var frame: TextureRect = TextureRect.new()
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.texture = UiSkinHd.texture(_art, "portrait.frame_square") if _art != null else null
	frame.size = Vector2.ONE * FACE * _k
	slot.add_child(frame)
	return slot


func _stat(parent: Control, row: Dictionary, color: String) -> void:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override(&"separation", roundi(10 * _k))
	parent.add_child(line)
	var caption: Label = HdWidgets.line(line, str(row.get("label", "")), 24, ParchmentSkin.INK, _k)
	caption.custom_minimum_size.x = 56 * _k
	var bar: HdProgressBar = HdProgressBar.new()
	bar.ink = ParchmentSkin.INK
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(bar)
	if _art != null:
		bar.set_art(_art, color)
	bar.fit(_k)
	bar.bar_width(BAR * _k)
	bar.bar_height(20 * _k)
	bar.value_label.custom_minimum_size.x = 90 * _k
	bar.value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var now: Variant = row.get("value", 0)
	var top: Variant = row.get("max", 0)
	if now is int and top is int:
		var current: int = now
		var limit: int = top
		bar.set_value(current, limit)
	bars.append(bar)


func _layout() -> void:
	if card == null:
		return
	var screen: Vector2 = get_viewport_rect().size
	card.reset_size()
	card.size.x = WIDTH * _k
	card.reset_size()
	card.size.x = maxf(card.size.x, WIDTH * _k)
	card.position = ((screen - card.size) * 0.5).round()
	title.reset_size()
	title.position = Vector2(
		card.position.x + (card.size.x - title.size.x) * 0.5, card.position.y - title.size.y * 0.45
	)


static func _text(data: Dictionary, key: String) -> String:
	return str(data.get(key, ""))


func _on_click(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var click: InputEventMouseButton = event
		if click.pressed and click.button_index == MOUSE_BUTTON_RIGHT:
			accept_event()
			_close()


func _close() -> void:
	if open:
		close()
		closed.emit()


func _input(event: InputEvent) -> void:
	if not open or (host != null and host.paused):
		return
	if (
		GameInputActions.pressed(event, &"app_cancel", false)
		or GameInputActions.pressed(event, &"app_confirm", false)
	):
		get_viewport().set_input_as_handled()
		_close()
