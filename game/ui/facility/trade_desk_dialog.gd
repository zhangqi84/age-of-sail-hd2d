# 玩家反馈 #4（DEC-MARKET-DIALOG-FIXED）：单货柜台（交易所买卖／讲价、道具店买卖）右侧店员立绘下方的
# 独立固定羊皮纸对话框；固定位置与 30 号字号（同通用设施对白），跨选货、成交、拒购与讲价始终原地更新、不跳位。
class_name TradeDeskDialog
extends RefCounted

## 1920×1080 设计坐标：位于成交卡（568..1306）右侧、店员半身像胸腹下方，底边与左右两卡对齐（1020）。
const BOX: Rect2 = Rect2(1322, 740, 582, 280)
const NAMEPLATE: Rect2 = Rect2(1344, 712, 240, 48)
const NAME_TEXT: Rect2 = Rect2(1356, 712, 216, 48)
const SPEECH_LOCAL: Rect2 = Rect2(32, 34, 518, 224)
const NAME_SIZE: int = 26
const SPEECH_SIZE: int = 30
const SCROLL_STEP: float = 36.0


static func build(
	host: GameUi,
	board: Control,
	spec: TradeDeskSpec,
	line: TradeDeskRow,
	art: ArtResolver,
	k: float
) -> void:
	if host == null or board == null or spec == null or art == null:
		return
	var panel: Panel = Panel.new()
	panel.name = "ClerkDialogue"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.clip_contents = true
	panel.add_theme_stylebox_override(&"panel", ParchmentSkin.panel(art, k * 1.5))
	_put(panel, BOX, k)
	board.add_child(panel)

	# 名牌底图与文本分层，避免 UiSkin.box 按全局 UiScale 放大的上下边距把名牌撑高压入正文首行。
	var plate_bg: Panel = Panel.new()
	plate_bg.name = "ClerkNameplateBg"
	plate_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var plate_style: StyleBoxTexture = (
		UiSkin.box(art, &"hd2d.nameplate").duplicate() as StyleBoxTexture
	)
	if plate_style != null:
		for side: int in 4:
			plate_style.set_content_margin(side, 0)
		plate_bg.add_theme_stylebox_override(&"panel", plate_style)
	_put(plate_bg, NAMEPLATE, k)
	board.add_child(plate_bg)

	var plate: Label = Label.new()
	plate.name = "ClerkNameplate"
	plate.mouse_filter = Control.MOUSE_FILTER_PASS
	plate.clip_text = true
	plate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	plate.text = _speaker_name(host, spec)
	var name_px: int = ceili(NAME_SIZE * k)
	ParchmentSkin.text(plate, UiSkinHd.CREAM, name_px, true)
	plate.set_meta(&"ui_logical_font", name_px / UiScale.factor)
	_put(plate, NAME_TEXT, k)
	board.add_child(plate)
	_put(plate, NAME_TEXT, k)
	TextFit.apply(plate, TextFit.Mode.SHRINK, TextFit.shrink_floor(name_px), name_px)

	# 正文放在纸面内固定滚动容器，短文完整无滚动条，超长文本不越过纸面与视口且可滚轮／触屏／右摇杆阅读。
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "TradeSayScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = false
	scroll.focus_mode = Control.FOCUS_NONE
	scroll.clip_contents = true
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_put(scroll, SPEECH_LOCAL, k)
	panel.add_child(scroll)

	var content: Dictionary = _speech_content(host, spec, line)
	var speech: Label = Label.new()
	speech.name = "TradeSay"
	speech.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speech.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speech.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	speech.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	var color: Color = content["color"]
	var bold: bool = content["bold"]
	var speech_px: int = ceili(SPEECH_SIZE * k)
	ParchmentSkin.text(speech, color, speech_px, bold)
	speech.set_meta(&"ui_logical_font", speech_px / UiScale.factor)
	speech.size = SPEECH_LOCAL.size * k
	TextFit.apply(speech, TextFit.Mode.WRAP)
	speech.text = str(content["text"])
	scroll.add_child(speech)
	scroll.add_child(_TouchScroll.new(scroll))


## 手柄右摇杆与触屏拖动滚动超长店员对白（鼠标滚轮由 ScrollContainer 原生处理）。
static func handle_scroll(board: Control, event: InputEvent) -> bool:
	if not is_instance_valid(board):
		return false
	var scroll: ScrollContainer = board.find_child("TradeSayScroll", true, false) as ScrollContainer
	if scroll == null or not scroll.is_visible_in_tree():
		return false
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	if bar == null or bar.max_value <= bar.page + 1.0:
		return false
	var limit: int = ceili(bar.max_value - bar.page)
	if event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
		if motion.axis != JOY_AXIS_RIGHT_Y or absf(motion.axis_value) < 0.35:
			return false
		scroll.scroll_vertical = clampi(
			scroll.scroll_vertical + roundi(motion.axis_value * SCROLL_STEP), 0, limit
		)
		return true
	if event is InputEventScreenDrag:
		return _scroll_by_drag(scroll, event as InputEventScreenDrag)
	return false


static func _scroll_by_drag(scroll: ScrollContainer, drag: InputEventScreenDrag) -> bool:
	if not scroll.is_visible_in_tree() or absf(drag.relative.y) < 0.5:
		return false
	if not scroll.get_global_rect().has_point(drag.position):
		return false
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	if bar == null or bar.max_value <= bar.page + 1.0:
		return false
	var limit: int = ceili(bar.max_value - bar.page)
	scroll.scroll_vertical = clampi(scroll.scroll_vertical - roundi(drag.relative.y), 0, limit)
	return true


## 讲价卡内店员姓名防越界（48 字压测名也不超出成交卡右沿，字号不低于 16 px 并保留悬停全文）。
static func fit_speaker_name(label: Label, rect: Rect2, k: float, design_size: int = 24) -> void:
	label.name = "HaggleSpeakerName"
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.clip_text = true
	_put(label, rect, k)
	var px: int = ceili(design_size * k)
	TextFit.apply(label, TextFit.Mode.SHRINK, TextFit.shrink_floor(px), px)


static func _speaker_name(host: GameUi, spec: TradeDeskSpec) -> String:
	if is_instance_valid(host.facility_view) and is_instance_valid(host.facility_view.nameplate):
		var shown: String = host.facility_view.nameplate.text.strip_edges()
		if not shown.is_empty():
			return shown
	return host.label(TextRef.ui("facility.merchant" if spec.market() else "facility.shopkeeper"))


static func _speech_content(host: GameUi, spec: TradeDeskSpec, line: TradeDeskRow) -> Dictionary:
	if spec.stage == &"haggle" and spec.say != null:
		return {"text": host.label(spec.say), "color": ParchmentSkin.INK, "bold": false}
	if line != null and line.reason != null and not spec.just_dealt:
		return {"text": host.label(line.reason), "color": TradeDeskView.BAD, "bold": true}
	if spec.say != null:
		return {"text": host.label(spec.say), "color": ParchmentSkin.INK, "bold": false}
	var key: String = "trade.clerk_buy"
	match spec.mode:
		&"market_sell":
			key = "trade.clerk_sell"
		&"shop_buy":
			key = "trade.clerk_shop_buy"
		&"shop_sell":
			key = "trade.clerk_shop_sell"
	return {"text": host.label(TextRef.ui(key)), "color": ParchmentSkin.INK, "bold": false}


static func _put(control: Control, rect: Rect2, k: float) -> void:
	control.position = rect.position * k
	control.size = rect.size * k


class _TouchScroll:
	extends Node
	var _scroll: ScrollContainer

	func _init(target: ScrollContainer) -> void:
		_scroll = target

	func _input(event: InputEvent) -> void:
		if not event is InputEventScreenDrag or not is_instance_valid(_scroll):
			return
		if TradeDeskDialog._scroll_by_drag(_scroll, event as InputEventScreenDrag):
			get_viewport().set_input_as_handled()
