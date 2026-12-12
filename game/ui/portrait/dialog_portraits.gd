# ART-12 契约 29：对话说话人立绘的两个框（原版 7ED8/7DF5 左上，其余右下），叠在文字框之上。
# 右下框画在文字框里的右上角，正文让出同宽，避开各视图右侧的侧栏；左上框在顶栏之下，
# 垫一块与对白框同样式的底板（界面元素与框体一体，不裸贴在场景上）。
# 立绘留到同一位置收到空 ID（原版关窗）为止；与文字框显隐无关，所以菜单、数字输入期间仍在。
# 套 portrait.slot 头像框；缺图时不留空框。
# RC-165（用户选方案 B，docs/art/ui-hd2d.md §6.1.1）：不再画两个框，改在对白框左上挂像章
# （说话人的 face_156）加名牌。设施对白由设施视图自己挂（muted 时这里全收起，只记说话人并发信号）；
# 设施外的文字框由这里挂。地区图不是人，照旧画在右下框。
class_name DialogPortraits
extends CanvasLayer
## 当前说话人变化：active 为假表示没有立绘说话人（设施回到店员称呼）；stable_id 是说话人立绘 ID。
signal speaker_changed(active: bool, display_name: String, stable_id: StringName)
## RC-165：当前这句是不是旁白或结算提示（是就不挂名牌与像章，设施里也不显示店员）。
signal narrating_changed(narrating: bool)

## 1280 设计单位：边长 128（1920 下 192，与剧情头像同大），离安全区边 24。
const SIDE: float = 128.0
const MARGIN: float = 24.0
## 左上底板比立绘四周各宽 14（容下对白框边饰）。
const PLATE_PAD: float = 14.0
## 左上框让开顶栏（设施名、日期、金钱栏高 64 设计单位）。
const TOP_BAR: float = 64.0
## 右下框在文字框内离框边 16，并给下方“继续”标记留 28。
const INSET: float = 16.0
const CONTINUE: float = 28.0
## 没有文字框时右下框底边落在视口 64% 高处（经典版式文字框上沿）。
const TEXT_TOP: float = 0.64
## HD 头像框外饰每边宽出头像边长的 14/148（176 源图内框 (14,14,148,148)）。
const RING: float = 14.0 / 148.0
## HD 头像框离对白框上下右边 6 设计单位。
const FRAME_GAP: float = 6.0

var resolver: ArtResolver:
	set(value):
		resolver = value
		for slot: PortraitSlot in _slots:
			slot.resolver = value
		_medal.set_art(value)
		_plate_box = null
var text_box: GameTextBox:
	set(value):
		text_box = value
		if text_box != null and text_box.is_node_ready():
			text_box.panel_changed().connect(_layout)
## 像章整体缩放系数（1 为常规）：被袭三选期间缩一档，让定稿宽度的三枚按钮（A2 海上帧 12）。
## 改了之后由下一次 set_recast / show_portrait 重排。
var medal_factor: float = 1.0
## 右下框所贴对白框的矩形；组合根注入（设施里取设施对白框）。为空时取文字框外框。
var anchor: Callable
## 左上底板的框样式；组合根注入（设施里取设施对白框样式）。为空时取文字框外框样式。
var plate_style: Callable
## 为真时不画立绘框（设施对白挂像章，RC-165）；组合根注入。
var muted: Callable
## 左上立绘的底板。
var _plate: Panel
## 上次布局时右下框所贴的对白框矩形。
var _last_box: Rect2 = Rect2()
var _slots: Array[PortraitSlot] = []
## 每个位置的说话人名字；空串表示该位置没人（与有没有立绘图无关）。
var _names: Array[String] = []
## 每个位置说话人的立绘 ID（查不到图也照记）。
var _ids: Array[StringName] = []
## 每个位置有没有可画的图（不管 muted）。
var _drawn: Array[bool] = []
var _was_muted: bool = false
## 设施外文字框的像章与名牌。
var _medal: DialogMedallion
var _nameplate: Label
var _plate_box: StyleBox
var _medal_id: StringName = &""
var _was_panel: bool = false
var _narrating: bool = false
## RC-175：这句换成真正说话的人（逐句换人表，核心 StageResolver 解析）；为假时照各位置的立绘说话人。
var _recast: bool = false
var _recast_id: StringName = &""
var _recast_name: String = ""
var _present: Array[bool] = []
## 位置按最近画出的先后排；最后一个仍在场的就是正在说话的人（原版先画头像再印文字）。
var _recent: Array[int] = []


func _init() -> void:
	layer = 12
	_plate = Panel.new()
	_plate.name = "UpperLeftPlate"
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.hide()
	add_child(_plate)
	for index: int in DialogPortrait.Slot.size():
		var slot: PortraitSlot = PortraitSlot.new()
		var key: String = DialogPortrait.Slot.keys()[index]
		slot.name = key.to_pascal_case()
		slot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		slot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.hide()
		add_child(slot)
		_slots.append(slot)
		_names.append("")
		_ids.append(&"")
		_drawn.append(false)
		_present.append(false)
	_nameplate = Label.new()
	_nameplate.name = "Nameplate"
	_nameplate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nameplate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nameplate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_nameplate.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_nameplate.hide()
	add_child(_nameplate)
	_medal = DialogMedallion.new()
	add_child(_medal)


func _ready() -> void:
	UiScale.listen(_layout)


## D3/F4：对话框会随设施布局移动、缩放（显示后才定位），右下头像跟着框走，不留在旧位置露到框外。
func _process(_delta: float) -> void:
	if _is_muted() != _was_muted or _panel_shown() != _was_panel:
		_layout()
	elif (
		(_slots[DialogPortrait.Slot.LOWER_RIGHT].visible or _medal.visible)
		and _anchor_box() != _last_box
	):
		_layout()


func _is_muted() -> bool:
	if not muted.is_valid():
		return false
	var value: bool = muted.call()
	return value


func _anchor_box() -> Rect2:
	if anchor.is_valid():
		return anchor.call()
	return text_box.panel_rect() if text_box != null else Rect2()


## present 为假收起该位置；ID 查不到图时不画图，但说话人照样记下（名签仍跟着他）。
func show_portrait(
	slot: DialogPortrait.Slot,
	stable_id: StringName,
	display_name: String = "",
	present: bool = true
) -> void:
	var target: PortraitSlot = _slots[slot]
	target.show_speaker(stable_id if present else &"")
	_drawn[slot] = target.visible
	if target.visible and slot == DialogPortrait.Slot.LOWER_RIGHT:
		_frame(target)
	_present[slot] = present
	_names[slot] = display_name if present else ""
	_ids[slot] = stable_id if present else &""
	_recent.erase(slot)
	if present:
		_recent.append(slot)
	_layout()
	_emit_speaker()


## RC-165：旁白期间说话人照记，只是不挂名牌与像章；下一句开口时回来。
func set_narrating(value: bool) -> void:
	if value == _narrating:
		return
	_narrating = value
	narrating_changed.emit(value)
	_layout()


func is_narrating() -> bool:
	return _narrating


## RC-175：这一句的说话人换成 stable_id / display_name（立绘照原版留着）；active 为假时恢复。
func set_recast(active: bool, stable_id: StringName = &"", display_name: String = "") -> void:
	if active == _recast and stable_id == _recast_id and display_name == _recast_name:
		return
	_recast = active
	_recast_id = stable_id if active else &""
	_recast_name = display_name if active else ""
	_layout()
	_emit_speaker()


func clear() -> void:
	for slot: PortraitSlot in _slots:
		slot.show_speaker(&"")
	_plate.hide()
	_present.fill(false)
	_drawn.fill(false)
	_names.fill("")
	_ids.fill(&"")
	_recent.clear()
	if text_box != null:
		text_box.reserve_right(0.0)
	_emit_speaker()


## 当前说话人所在位置；没人时为 -1。
func speaker_slot() -> int:
	return _recent[-1] if not _recent.is_empty() else -1


func speaker_name() -> String:
	if _recast:
		return _recast_name
	var slot: int = speaker_slot()
	return _names[slot] if slot >= 0 else ""


func speaker_id() -> StringName:
	if _recast:
		return _recast_id
	var slot: int = speaker_slot()
	return _ids[slot] if slot >= 0 else &""


## 有没有人在说话：立绘说话人，或这句换上的人。
func has_speaker() -> bool:
	return _recast or speaker_slot() >= 0


func _emit_speaker() -> void:
	speaker_changed.emit(has_speaker(), speaker_name(), speaker_id())


func is_showing(slot: DialogPortrait.Slot) -> bool:
	return _slots[slot].visible


func stable_texture(slot: DialogPortrait.Slot) -> Texture2D:
	return _slots[slot].texture if _slots[slot].visible else null


func slot_rect(slot: DialogPortrait.Slot) -> Rect2:
	return _slots[slot].get_global_rect()


func _layout() -> void:
	if not is_inside_tree():
		return
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	_was_muted = _is_muted()
	_was_panel = _panel_shown()
	var medal: bool = not _was_muted
	for index: int in _slots.size():
		_slots[index].visible = (
			_drawn[index] and not _was_muted and (not medal or _is_region(_ids[index]))
		)
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	var side: float = minf(UiScale.px(SIDE), viewport.y * 0.25)
	var margin: float = UiScale.px(MARGIN)
	var upper: PortraitSlot = _slots[DialogPortrait.Slot.UPPER_LEFT]
	var pad: float = UiScale.px(PLATE_PAD)
	upper.position = safe.position + Vector2(margin + pad, UiScale.px(TOP_BAR) + margin + pad)
	upper.size = Vector2.ONE * side
	_plate.visible = upper.visible
	if upper.visible:
		var style: StyleBox = null
		if plate_style.is_valid():
			style = plate_style.call()
		elif text_box != null:
			style = text_box.panel_style()
		if style != null:
			_plate.add_theme_stylebox_override(&"panel", style)
		_plate.position = upper.position - Vector2.ONE * pad
		_plate.size = upper.size + Vector2.ONE * pad * 2.0
	var lower: PortraitSlot = _slots[DialogPortrait.Slot.LOWER_RIGHT]
	var box: Rect2 = _anchor_box()
	_last_box = box
	if box.has_area() and _framed():
		# RC-010：HD 头像框连外饰（每边 14/148）整个收在对白框里、上下各留 FRAME_GAP；
		# 原先按整头像 192 外扩、头像却按框高缩到 94，框伸出画面右边与下边，头像显得很小。
		# “继续”标记在正文列里，正文已让出右侧，不必再在头像下留位。
		var gap: float = UiScale.px(FRAME_GAP)
		var lower_side: float = minf(side, (box.size.y - gap * 2.0) / (1.0 + RING * 2.0))
		var outer: float = lower_side * (1.0 + RING * 2.0)
		var ring: float = lower_side * RING
		lower.position = Vector2(
			box.end.x - gap - outer + ring, box.position.y + (box.size.y - outer) * 0.5 + ring
		)
		lower.size = Vector2.ONE * maxf(0.0, lower_side)
		if text_box != null:
			text_box.reserve_right(outer + gap if lower.visible else 0.0)
	elif box.has_area():
		var inset: float = UiScale.px(INSET)
		var lower_side: float = minf(side, box.size.y - inset * 2.0 - UiScale.px(CONTINUE))
		lower.position = Vector2(box.end.x - inset - lower_side, box.position.y + inset)
		lower.size = Vector2.ONE * maxf(0.0, lower_side)
		if text_box != null:
			text_box.reserve_right(lower_side + inset if lower.visible else 0.0)
	else:
		lower.position = Vector2(safe.end.x - margin - side, viewport.y * TEXT_TOP - margin - side)
		lower.size = Vector2.ONE * side
	_place_medal(medal)
	for slot: PortraitSlot in _slots:
		var frame: Control = slot.get_node_or_null(^"Frame") as Control
		if frame != null:
			# 按该位置实际边长外扩（右下框可能比 side 小）。
			var inset: float = slot.size.x * RING
			frame.position = -Vector2.ONE * inset
			frame.size = Vector2.ONE * (slot.size.x + inset * 2.0)


## RC-165：设施外文字框的像章与名牌。说话人有 face_156 才挂像章；有名字才挂名牌（取不到名字只出像章）。
## 像章在场时正文左边让到像章右侧，框被移到上方时让出伸出框外的部分（GameTextBox.left_clear）。
func _place_medal(medal: bool) -> void:
	var shown: bool = (
		medal
		and has_speaker()
		and not _is_region(speaker_id())
		and text_box != null
		and text_box.layout == &"classic"
		and _panel_shown()
		and not _narrating
	)
	var id: StringName = speaker_id() if shown else &""
	if id != _medal_id or not shown:
		_medal_id = id
		_medal.show_face(DialogMedallion.face_for(resolver, id) if shown else null)
	var display_name: String = speaker_name() if shown else ""
	if shown and _plate_box == null and resolver != null:
		_plate_box = UiSkin.box(resolver, &"hd2d.nameplate")
	_nameplate.visible = shown and not display_name.is_empty() and _plate_box != null
	_nameplate.text = display_name
	var box: Rect2 = _anchor_box()
	var k: float = medal_scale(get_viewport().get_visible_rect().size) * medal_factor
	if _medal.visible:
		_medal.place(box.position, k)
	if _nameplate.visible:
		var style: StyleBox = _plate_box.duplicate()
		var plate: Rect2 = Rect2(box.position + Vector2(24, -40) * k, Vector2(240, 52) * k)
		if _medal.visible:
			plate = DialogMedallion.plate_rect(box.position, k)
			style.set_content_margin(SIDE_LEFT, DialogMedallion.PLATE_HIDDEN * k)
			style.set_content_margin(SIDE_RIGHT, 0.0)
		_nameplate.add_theme_stylebox_override(&"normal", style)
		_nameplate.add_theme_font_override(&"font", UiSkinHd.font(true))
		_nameplate.add_theme_font_size_override(&"font_size", ceili(UiSkinHd.MENU_SIZE * k * 1.5))
		_nameplate.add_theme_color_override(&"font_color", UiSkinHd.CREAM)
		_nameplate.position = plate.position
		_nameplate.size = plate.size
	if text_box != null and not _was_muted:
		var clear: float = DialogMedallion.TEXT_LEFT * k if _medal.visible else 0.0
		if not is_equal_approx(clear, text_box.left_clear):
			text_box.left_clear = clear
			text_box._layout()


## 1920 基准换算到当前像素的倍率，与设施视图同一设计区（FacilityView.layout_scale / 1.5）。
static func medal_scale(viewport: Vector2) -> float:
	var design: Vector2 = DisplayLayout.design_rect(viewport).size
	return design.x * minf(UiScale.user_factor, 1.0) / 1920.0


func _panel_shown() -> bool:
	return text_box != null and text_box.is_panel_visible()


static func _is_region(id: StringName) -> bool:
	return String(id).begins_with("original:region:")


func _framed() -> bool:
	return HdMenuLayout.art != null


## 头像框 portrait.slot 画在头像之后，按 176 源图内框 (14,14,148,148) 外扩（与 HdStoryBox 相同）。
func _frame(slot: PortraitSlot) -> void:
	if not _framed():
		return
	if slot.get_node_or_null(^"Frame") != null:
		return
	var frame: TextureRect = TextureRect.new()
	frame.name = "Frame"
	frame.show_behind_parent = true
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.texture = UiSkinHd.texture(HdMenuLayout.art, "portrait.slot")
	slot.add_child(frame)
