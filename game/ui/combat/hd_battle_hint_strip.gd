# A2 海战子层第 1～4 帧（用户 11-11 选 B）：选目标时底部居中的深底金线提示条（battle_menu.frame 小比例九宫），
# 写操作提示，按最近一次输入的设备换说法（鼠标、键盘、手柄）；点到不能打的格时临时写原因（红字）。
class_name HdBattleHintStrip
extends PanelContainer

## 最近一次输入换了设备（舰队名单等自带提示的子层跟着换说法）。
signal device_changed(device: StringName)

const MOUSE: StringName = &"mouse"
const KEYS: StringName = &"keys"
const PAD: StringName = &"pad"
const SIZE: Vector2 = Vector2(640, 64)
const BOTTOM: float = 26.0
const TEXT: float = 28.0
const REASON_COLOR: Color = Color("ff8a6a")

## 选目标提示的文案前缀；子层（敌船详情卡、舰队名单）换成自己的前缀，按设备取 .mouse／.keys／.pad。
const PICK: String = "battle.pick.strip"

var label: Label
var device: StringName = MOUSE
var prefix: String = PICK
## 动作词（“攻击”“接舷”）；空串时收起。
var verb: String = ""
var reason: String = ""
var _texts: Callable


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(label)
	hide()


## texts：TextRef → 字（宿主的 label）。没有切图时也照样写字（测试与缺图）。
func set_texts(texts: Callable) -> void:
	_texts = texts


func set_art(art: ArtResolver) -> void:
	var frame: StyleBox = UiSkin.box(art, &"hd2d.battle_menu.frame")
	for side: int in 4:
		frame.set_content_margin(side, 0.0)
	add_theme_stylebox_override(&"panel", frame)


## 子层的固定操作提示（帧 16、17）：next_prefix 为空时回到选目标提示。
func show_prompt(next_prefix: String) -> void:
	prefix = next_prefix if not next_prefix.is_empty() else PICK
	if prefix != PICK:
		move_to_front()
	_refresh()


func show_hint(next_verb: String, next_reason: String) -> void:
	verb = next_verb
	reason = next_reason
	_refresh()


func _input(event: InputEvent) -> void:
	var next: StringName = device
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		next = PAD
	elif event is InputEventKey:
		next = KEYS
	elif event is InputEventMouseButton or event is InputEventMouseMotion:
		next = MOUSE
	if next != device:
		device = next
		_refresh()
		device_changed.emit(device)


func fit(safe: Rect2, k: float) -> void:
	size = SIZE * k
	position = Vector2(safe.get_center().x - size.x * 0.5, safe.end.y - (SIZE.y + BOTTOM) * k)
	label.begin_bulk_theme_override()
	label.add_theme_font_override(&"font", UiSkinHd.font(true))
	label.add_theme_font_size_override(&"font_size", ceili(TEXT * k))
	label.end_bulk_theme_override()


func _refresh() -> void:
	visible = (prefix != PICK or not verb.is_empty()) and _texts.is_valid()
	if not visible:
		return
	if not reason.is_empty() and prefix == PICK:
		label.text = reason
		label.add_theme_color_override(&"font_color", REASON_COLOR)
		return
	label.add_theme_color_override(&"font_color", UiSkinHd.CREAM)
	label.text = _texts.call(TextRef.ui(prefix + "." + String(device), [verb]))
