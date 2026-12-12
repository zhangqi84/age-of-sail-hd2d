# 验收：无（A4 按键设置页的键位格，定稿帧 键-02、03、04、08b；用户 2026-11-18 选 键-1 A）
# 一个可点的羊皮纸细框格，里面排这个动作在该设备上的全部键帽（放不下折行、格子加高），没有就写淡墨“未分配”。
# 焦点是金框；等待按键时换成“请按新键……”加缓慢呼吸的金框；改成功或被别的动作占用时金框闪一下。
class_name HdKeyCell
extends Button

## 1920 设计值：格内左边距、键帽间距、折行行距、键帽高、最矮格高、金框外扩。
const PAD_X: float = 14.0
const GAP: float = 6.0
const LINE_GAP: float = 8.0
const CAP: float = 40.0
const MIN_HEIGHT: float = 50.0
const GROW: float = 6.0
const GOLD: Color = Color8(226, 186, 92)
const GOLD_LIGHT: Color = Color8(246, 214, 130, 150)
const FLASH: float = 0.5
const BREATH: float = 0.9

var action: StringName = &""
var device: String = ""
var waiting: bool = false
var _k: float = 1.0
var _block: Control
var _block_size: Vector2 = Vector2.ZERO
var _prompt: Label
var _glow: Panel
var _tween: Tween


## caps 每项为 [图形键名, 键帽文字]；width 为格宽（像素）。
static func make(
	art: ArtResolver,
	k: float,
	width: float,
	caps: Array[PackedStringArray],
	unassigned: String,
	prompt: String
) -> HdKeyCell:
	var cell: HdKeyCell = HdKeyCell.new()
	cell._k = k
	cell.focus_mode = Control.FOCUS_ALL
	cell.clip_contents = false
	for pair: Array in ParchmentSkin.STATES:
		var state: StringName = pair[0]
		var style: StyleBoxTexture = HdPaper.nine(art, "parchment.quiet." + str(pair[1]), 1.0, k)
		style.set_content_margin_all(0)
		cell.add_theme_stylebox_override(state, style)
	# 禁用（别的格在等待按键）时格子不换灰底，整行由页面压淡。
	cell.add_theme_stylebox_override(&"disabled", cell.get_theme_stylebox(&"normal"))
	cell.add_theme_stylebox_override(&"focus", frame(k, 4.0))
	cell._block = Control.new()
	cell._block.name = "Caps"
	cell._block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(cell._block)
	cell._fill(art, width, caps, unassigned)
	cell._prompt = HdWidgets.line(cell, prompt, 24, ParchmentSkin.INK, k, true)
	cell._prompt.name = "Prompt"
	cell._prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell._prompt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cell._prompt.hide()
	cell._glow = Panel.new()
	cell._glow.name = "Glow"
	cell._glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell._glow.add_theme_stylebox_override(&"panel", _capture_frame(art, k))
	cell._glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cell._glow.modulate.a = 0.0
	cell.add_child(cell._glow)
	cell.custom_minimum_size = Vector2(width, maxf(MIN_HEIGHT * k, cell._block_size.y + 10.0 * k))
	cell.resized.connect(cell._place)
	cell._place()
	return cell


## 金框（焦点、等待、闪动共用）：只画边，外扩 GROW，不占格内位置。
static func frame(k: float, line: float, inner: bool = false) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = GOLD
	style.set_border_width_all(maxi(2, roundi(line * k)))
	style.set_corner_radius_all(roundi(10 * k))
	style.set_expand_margin_all(GROW * k)
	if inner:
		style.shadow_color = GOLD_LIGHT
		style.shadow_size = maxi(1, roundi(2 * k))
	return style


## 等待按键的金框：有切图 a0.capture_frame（按 1920 档 1:1 画，九宫四边 14）就用切图，没有就程序画。
static func _capture_frame(art: ArtResolver, k: float) -> StyleBox:
	var cut: Texture2D = HdWidgets._texture(art, "a0.capture_frame")
	if cut == null:
		return frame(k, 5.0, true)
	var style: StyleBoxTexture = StyleBoxTexture.new()
	style.texture = UiSkin._scaled_texture(cut, k, true)
	style.draw_center = false
	for side: int in 4:
		style.set_texture_margin(side, roundi(14.0 * k))
	style.set_expand_margin_all(GROW * k)
	return style


## 格子定了尺寸后调用：键帽块在格内竖直居中（不在场景树里时 resized 不发）。
func fit() -> void:
	_place()


## 键帽上的字（图形键帽不计），供用例核对“全部键位都列出”。
func cap_labels() -> PackedStringArray:
	var result: PackedStringArray = []
	for child: Node in _block.get_children():
		if child is HdKeycap:
			result.append((child as HdKeycap).label())
	return result


func cap_count() -> int:
	var count: int = 0
	for child: Node in _block.get_children():
		if child is HdKeycap:
			count += 1
	return count


## 进入、退出等待按键：换成提示字和呼吸金框。
func set_waiting(on: bool) -> void:
	waiting = on
	_block.visible = not on
	_prompt.visible = on
	_stop()
	_glow.modulate.a = 1.0 if on else 0.0
	if on and is_inside_tree():
		_tween = create_tween().set_loops()
		_tween.tween_property(_glow, ^"modulate:a", 0.45, BREATH).set_trans(Tween.TRANS_SINE)
		_tween.tween_property(_glow, ^"modulate:a", 1.0, BREATH).set_trans(Tween.TRANS_SINE)


## 金框闪一下（改成功、恢复默认、被占用的那一格）。
func flash() -> void:
	if waiting:
		return
	_stop()
	_glow.modulate.a = 1.0
	if is_inside_tree():
		_tween = create_tween()
		_tween.tween_property(_glow, ^"modulate:a", 0.0, FLASH)
	else:
		_glow.modulate.a = 0.0


func _stop() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


func _fill(
	art: ArtResolver, width: float, caps: Array[PackedStringArray], unassigned: String
) -> void:
	if caps.is_empty():
		var none: Label = HdWidgets.line(_block, unassigned, 24, ParchmentSkin.OFF, _k)
		none.name = "Unassigned"
		_block_size = none.get_combined_minimum_size()
		none.size = _block_size
		return
	var limit: float = width - PAD_X * 2 * _k
	var x: float = 0.0
	var y: float = 0.0
	var line_height: float = 0.0
	var widest: float = 0.0
	for pair: PackedStringArray in caps:
		var cap: HdKeycap = HdKeycap.make(art, pair[0], pair[1], CAP * _k)
		var extent: Vector2 = cap.custom_minimum_size
		if x > 0.0 and x + extent.x > limit:
			x = 0.0
			y += line_height + LINE_GAP * _k
		cap.position = Vector2(x, y)
		_block.add_child(cap)
		x += extent.x + GAP * _k
		line_height = extent.y
		widest = maxf(widest, x - GAP * _k)
	_block_size = Vector2(widest, y + line_height)


func _place() -> void:
	_block.position = Vector2(roundf(PAD_X * _k), roundf((size.y - _block_size.y) * 0.5))
	_block.size = _block_size
