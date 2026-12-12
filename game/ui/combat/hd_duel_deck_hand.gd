# 单挑甲板读招（docs/design/duel-deck.md §9，B 羊皮纸方案关键帧 05b–07b、12b、13b）的手牌区与出招状态机。
# 底部木托盘上手牌排成扇形，右侧圆形按钮（进步、退步、特技、奥义）。手牌与圆钮共用一套状态：
# - 悬停（鼠标移上、或键盘手柄左右移动）：牌抬起放大，界面另显详情卡；够不着的牌也能停下看详情，但选不中。
# - 单击选中：牌升起带金光，下方出“出招 / 取消”；再点一次选中的牌或点“出招”才出。
# - 快捷出牌（用户 2026-11-10 定）：双击一张牌，或按住确认键（手柄 A）不放约半秒，直接出。
# - 取消键（手柄 B）或右键：退掉选中；Y（app_stop）开关牌表。
class_name HdDuelDeckHand
extends Control

signal play(item: Control)
## 悬停或选中换了（null 为都没有），界面据此刷新详情卡。
signal focus_changed(item: Control)
signal table_toggled

const DESIGN: Vector2 = Vector2(1920, 1080)
## 按住确认键多久算快捷出牌。
const HOLD_SECONDS: float = 0.45
## 托盘里摆牌的区域（设计稿坐标）：木托盘左端到圆钮之前，手牌在里面居中铺开，牌高约占托盘八成五（主导 11-10 第 4 轮）。
const TRAY: Rect2 = Rect2(80, 782, 1560, 280)
## 相邻两张牌的最大间距（占牌宽的倍数）：小于 1，相互略有重叠（B 方案）。
const GAP_MAX: float = 1.08
const LIFT_HOVER: float = 36.0
const LIFT_SELECT: float = 96.0
## 每张牌离中间一张的转角（度）与下沉。
const FAN_DEGREES: float = 2.6
const FAN_DROP: float = 1.2
const FOLLOW: float = 18.0
## 圆钮在设计稿里的圆心与半径：上前、后退、特技、奥义，品字排在托盘右端内侧，下面是“牌表”钮。
const ROUND_SPOTS: Dictionary = {
	&"forward": Vector3(1704, 828, 50),
	&"back": Vector3(1816, 828, 50),
	&"skill": Vector3(1704, 938, 50),
	&"ultimate": Vector3(1816, 938, 56),
}
const MIN_DISC: float = 56.0
## 选中后“出牌／取消”两钮（相对抬起那张牌底下中点，设计像素），合起来不超过牌宽（±BUTTON_HALF）。
const CONFIRM_AT: Rect2 = Rect2(-98, 0, 108, 56)
const CANCEL_AT: Rect2 = Rect2(18, 0, 80, 48)
const BUTTON_HALF: float = 98.0
## 定稿 B 出牌木牌钮与取消小木牌（第二批 7，美术 11-21：play_* 211×90、cancel_* 119×62 九宫，按 PLANK 缩）。
## 有切图时两钮按下面摆（同样相对抬起那张牌底下中点、已含上提），邻牌照 PLANK_HALF 让开；没有切图照旧。
const PLANK_ART: String = "ui/duel_deck2/"
const PLANK: float = 0.76
const PLAY_AT: Rect2 = Rect2(-130, -28, 160, 68)
const PLAY_CANCEL_AT: Rect2 = Rect2(38, -20, 92, 52)
const PLANK_HALF: float = 130.0
const PLANK_INK: Color = Color("f3e6c8")
const DISC_BUTTONS: Vector2 = Vector2(1760, 746)
const TABLE_SPOT: Rect2 = Rect2(1662, 1008, 196, 46)

var cards: Array[HdDuelDeckCard] = []
var discs: Array[HdDuelDeckRound] = []
## 导航顺序：手牌从左到右，再圆钮。
var items: Array[Control] = []
var hover: int = -1
var selected: int = -1
var active: bool = false
var paused: bool = false
## 焦点是不是玩家自己挪的（鼠标悬停、点击，键盘、手柄左右移）。询问开始时默认停在第一张牌不算，
## 说明卡只在为真时出（必修第一批：没悬停时说明卡不常驻）。
var announced: bool = false
## 手牌排布区与牌大小（设计坐标）：出牌时铺满托盘扇形排开；亮牌、结算时随托盘换摆法（定稿 B/09、B/10）。
var area: Rect2 = TRAY
var card_size: Vector2 = HdDuelDeckCard.BASE
var confirm_button: Button
var cancel_button: Button
var table_button: Button
var _hold: float = -1.0
var _origin: Vector2 = Vector2.ZERO
var _k: float = 1.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	confirm_button = _button(30)
	confirm_button.pressed.connect(func() -> void: _commit(selected))
	cancel_button = _button(24, "step")
	cancel_button.pressed.connect(deselect)
	table_button = _button(24, "step")
	table_button.pressed.connect(func() -> void: table_toggled.emit())
	add_child(table_button)
	for button: Button in [confirm_button, cancel_button]:
		button.hide()
		add_child(button)


## 换排布区与牌大小；不在出牌摆法时圆钮收起、牌不成扇形（定稿 B/09、B/10）。
func set_layout(rect: Rect2, card: Vector2) -> void:
	area = rect
	card_size = card
	var play: bool = rect == TRAY
	for disc: HdDuelDeckRound in discs:
		disc.visible = play
	table_button.modulate.a = 1.0 if play else 0.0
	table_button.disabled = not play
	# 亮牌、结算两拍（定稿 B/09、B/10）托盘里的牌不压暗；仍是 freeze 后的不可点状态。
	if not play:
		for item: Control in items:
			item.modulate = Color.WHITE
	_place_static()


## 设计稿到屏幕的换算：左上角与缩放倍数（界面按窗口等比缩放后传进来）。
func set_frame(origin: Vector2, k: float) -> void:
	_origin = origin
	_k = k
	_place_static()


## 换一手：清掉旧牌和圆钮，放进新的（牌按传进来的顺序从左到右）。
func fill(new_cards: Array[HdDuelDeckCard], new_discs: Array[HdDuelDeckRound]) -> void:
	clear()
	cards = new_cards
	discs = new_discs
	for card: HdDuelDeckCard in cards:
		card.size = card_size * _k
		card.pivot_offset = Vector2(card.size.x * 0.5, card.size.y)
		card.picked.connect(_on_picked)
		card.pointed.connect(_on_pointed)
		add_child(card)
		items.append(card)
	for disc: HdDuelDeckRound in discs:
		disc.picked.connect(_on_picked)
		disc.pointed.connect(_on_pointed)
		add_child(disc)
		items.append(disc)
	move_child(confirm_button, -1)
	# 出招 / 取消永远在最上层，不被升起或旁边的牌压住。
	confirm_button.z_index = 10
	cancel_button.z_index = 10
	move_child(cancel_button, -1)
	_place_static()
	_snap()
	active = true
	hover = -1
	selected = -1
	_hold = -1.0
	announced = false
	_refresh()


func clear() -> void:
	for item: Control in items:
		if item.get_parent() == self:
			remove_child(item)
			item.queue_free()
	items.clear()
	cards.clear()
	discs.clear()
	hover = -1
	selected = -1
	active = false
	confirm_button.hide()
	cancel_button.hide()


## 出了牌、等结算时：手牌留在托盘里压暗，不能点（主导 11-10：结算时不要空托盘）。
func freeze() -> void:
	hover = -1
	selected = -1
	active = false
	confirm_button.hide()
	cancel_button.hide()
	for item: Control in items:
		item.modulate = Color(0.55, 0.55, 0.55)
		if item.has_method(&"set_state"):
			item.call(&"set_state", false, false)
	_snap()


## 交出一张牌（扣牌动画要拿去飞到桌中间）：从手里摘下但不释放。
func take(item: Control) -> void:
	items.erase(item)
	var card: HdDuelDeckCard = item as HdDuelDeckCard
	if card != null:
		cards.erase(card)
	if item.get_parent() == self:
		remove_child(item)


## 键盘、手柄停到第一张能出的牌（询问一开始调用）；prefer 是引导点名的牌（RC-295），能出就先停在它上面。
func focus_first(prefer: StringName = &"") -> void:
	announced = false
	for index: int in items.size():
		var card: HdDuelDeckCard = items[index] as HdDuelDeckCard
		if not prefer.is_empty() and card != null and card.key == prefer and _playable(index):
			_point(index)
			return
	for index: int in items.size():
		if _playable(index):
			_point(index)
			return


func select(index: int) -> void:
	if not _playable(index):
		return
	selected = index
	hover = index
	announced = true
	_refresh()


func deselect() -> void:
	selected = -1
	_refresh()


func _input(event: InputEvent) -> void:
	if not active or paused or not is_visible_in_tree():
		return
	if event is InputEventMouseButton:
		var press: InputEventMouseButton = event
		if press.pressed and press.button_index == MOUSE_BUTTON_RIGHT and selected >= 0:
			deselect()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse or event is InputEventScreenTouch:
		return
	if GameInputActions.pressed(event, &"app_left", true):
		_step(-1)
	elif GameInputActions.pressed(event, &"app_right", true):
		_step(1)
	elif GameInputActions.pressed(event, &"app_confirm"):
		_hold = 0.0
	elif event.is_action_released(&"app_confirm", true) and _hold >= 0.0:
		_hold = -1.0
		_tap(hover)
	elif GameInputActions.pressed(event, &"app_cancel"):
		deselect()
	elif GameInputActions.pressed(event, &"app_stop"):
		table_toggled.emit()
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _hold >= 0.0 and active and not paused:
		_hold += delta
		if _hold >= HOLD_SECONDS:
			_hold = -1.0
			_commit(hover)
	_follow(1.0 - exp(-FOLLOW * delta))


## 确认键点一下：停在已选中的牌上就出，否则选中它。
func _tap(index: int) -> void:
	if index < 0:
		return
	if index == selected:
		_commit(index)
	else:
		select(index)


func _on_picked(item: Control, quick: bool) -> void:
	if not active or paused:
		return
	var index: int = items.find(item)
	if not _playable(index):
		_point(index)
		return
	if quick or index == selected:
		_commit(index)
	else:
		select(index)


func _on_pointed(item: Control, inside: bool) -> void:
	if not active or paused:
		return
	var index: int = items.find(item)
	# 鼠标只跟悬停：移进来就出说明卡，移出去就收（选中的牌也不留着说明卡）。
	if inside:
		announced = true
		_point(index)
	elif index == hover:
		announced = false
		_point(selected)


func _point(index: int) -> void:
	hover = index
	_refresh()


func _step(delta: int) -> void:
	if items.is_empty():
		return
	announced = true
	var start: int = hover if hover >= 0 else (selected if selected >= 0 else -1)
	if start < 0:
		_point(0 if delta > 0 else items.size() - 1)
		return
	_point(clampi(start + delta, 0, items.size() - 1))


func _commit(index: int) -> void:
	if not active or paused or not _playable(index):
		return
	active = false
	_hold = -1.0
	confirm_button.hide()
	cancel_button.hide()
	play.emit(items[index])


func _playable(index: int) -> bool:
	if index < 0 or index >= items.size():
		return false
	var card: HdDuelDeckCard = items[index] as HdDuelDeckCard
	if card != null:
		return not card.locked and card.action >= 0
	var disc: HdDuelDeckRound = items[index] as HdDuelDeckRound
	return disc == null or not disc.locked


func _refresh() -> void:
	var lit: int = _lit()
	for index: int in items.size():
		var item: Control = items[index]
		item.call(&"set_state", index == lit, index == selected)
		item.z_index = 2 if index == selected else (1 if index == lit else 0)
	_place_confirm()
	var focus: int = hover if hover >= 0 else selected
	focus_changed.emit(items[focus] if focus >= 0 and focus < items.size() else null)


## 升起、描边的那张：焦点是玩家自己挪的才算（询问开始默认停第一张不升起，免得盖住状态条，定稿 B/05）。
func _lit() -> int:
	return hover if announced else -1


## 出招 / 取消：选中手牌时在牌下方居中，选中圆钮时在圆钮那一列上方。
func _place_confirm() -> void:
	var shown: bool = selected >= 0 and selected < items.size()
	confirm_button.visible = shown
	cancel_button.visible = shown
	if not shown:
		return
	var item: Control = items[selected]
	var center: Vector2
	if item is HdDuelDeckCard:
		var goal: Vector2 = (_card_goal(cards.find(item as HdDuelDeckCard)) - _origin) / _k
		center = Vector2(goal.x + HdDuelDeckCard.BASE.x * 0.5, 1012)
	else:
		# 圆钮：两钮放在圆钮那一列正上方（放左边会压到最右的手牌）。
		center = DISC_BUTTONS
	# 两钮收在抬起那张牌的牌宽之内（主导 11-21：出牌、取消与任何手牌不得相交），邻牌由 _card_goal 让开。
	var rects: Array[Rect2] = [
		Rect2(CONFIRM_AT.position - Vector2(0, 28), CONFIRM_AT.size),
		Rect2(CANCEL_AT.position - Vector2(0, 24), CANCEL_AT.size),
	]
	if planks():
		rects = [PLAY_AT, PLAY_CANCEL_AT]
	confirm_button.position = _origin + (center + rects[0].position) * _k
	confirm_button.size = rects[0].size * _k
	cancel_button.position = _origin + (center + rects[1].position) * _k
	cancel_button.size = rects[1].size * _k


## 有没有定稿 B 的出牌、取消木牌切图（第二批 7）。
static func planks() -> bool:
	var play: Texture2D = HdDuelDeckArt.tex(PLANK_ART + "play_normal")
	return play != null and HdDuelDeckArt.tex(PLANK_ART + "cancel_normal") != null


## 出牌、取消两钮换木牌九宫底（随界面缩放重设）、奶油字；没有切图时不动。
func _dress_planks() -> void:
	if not planks():
		return
	var states: Dictionary[StringName, String] = {
		&"normal": "normal",
		&"hover": "hover",
		&"focus": "hover",
		&"pressed": "pressed",
		&"disabled": "disabled",
	}
	for pair: Array in [[confirm_button, "play_"], [cancel_button, "cancel_"]]:
		var button: Button = pair[0]
		for state: StringName in states:
			var name: String = PLANK_ART + str(pair[1]) + states[state]
			var style: HdDuelDeckNine = HdDuelDeckArt.nine(name, _k * PLANK, 1.0)
			if style == null:
				style = HdDuelDeckArt.nine(PLANK_ART + str(pair[1]) + "normal", _k * PLANK, 1.0)
			button.add_theme_stylebox_override(state, style)
		for color: StringName in [
			&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"
		]:
			button.add_theme_color_override(color, PLANK_INK)


func _place_static() -> void:
	for disc: HdDuelDeckRound in discs:
		var spot: Vector3 = ROUND_SPOTS.get(disc.get_meta(&"spot", &"forward"), Vector3.ZERO)
		# 720 档直径不小于 56 像素（主导 11-10）。
		var side: float = maxf(spot.z * 2.0 * _k, MIN_DISC)
		disc.size = disc.fit(side)
		disc.position = _origin + Vector2(spot.x, spot.y) * _k - disc.size * 0.5
		disc.pivot_offset = disc.size * 0.5
	for card: HdDuelDeckCard in cards:
		card.size = card_size * _k
		card.pivot_offset = Vector2(card.size.x * 0.5, card.size.y)
	_dress_planks()
	table_button.position = _origin + TABLE_SPOT.position * _k
	table_button.size = TABLE_SPOT.size * _k
	for button: Button in [confirm_button, cancel_button, table_button]:
		var points: float = button.get_meta(&"pt", 24.0)
		button.add_theme_font_size_override(
			&"font_size", maxi(HdDuelDeckBoard.MIN_FONT, roundi(points * _k))
		)
	# 规划 C3：小窗口里字号到下限 16 后钮的最小高会超过设计高，往下撑出窗口；这时底边贴窗口下缘往上长。
	if is_inside_tree():
		var bottom: float = get_viewport_rect().size.y
		var tall: float = maxf(table_button.size.y, table_button.get_combined_minimum_size().y)
		if table_button.position.y + tall > bottom:
			table_button.position.y = bottom - tall
	_place_confirm()


## 第 index 张牌该在的左上角（屏幕坐标）：扇形排开；选中的牌原位升起，其余不动。
func _card_goal(index: int) -> Vector2:
	var count: int = cards.size()
	var width: float = card_size.x
	var gap: float = minf(width * GAP_MAX, (area.size.x - width) / maxf(count - 1, 1))
	var total: float = width + gap * (count - 1)
	var x: float = area.position.x + (area.size.x - total) * 0.5 + gap * index
	var offset: float = index - (count - 1) * 0.5
	var y: float = area.position.y + (offset * offset * FAN_DROP if area == TRAY else 0.0)
	# 选中的可能是圆钮：只拿牌去带类型数组里找（拿圆钮 find 会报类型错）。
	var picked: HdDuelDeckCard = (
		items[selected] as HdDuelDeckCard if selected >= 0 and selected < items.size() else null
	)
	var chosen: int = cards.find(picked) if picked != null else -1
	if area == TRAY and chosen >= 0 and index != chosen:
		# 牌挤得密时邻牌让出两钮的宽度（两钮外缘离邻牌留 8）。
		var half: float = PLANK_HALF if planks() else BUTTON_HALF
		x += signf(index - chosen) * maxf(0.0, half + 8.0 - (gap - width * 0.5))
	var item: Control = cards[index]
	var at: int = items.find(item)
	var lit: int = _lit()
	if at == selected:
		y -= LIFT_SELECT
	elif at == lit:
		y -= LIFT_HOVER
	return _origin + Vector2(x, y) * _k


## 悬停或选中时这张牌（或圆钮）最终停的位置（屏幕坐标，含升起与放大），详情卡据此摆在它正上方。
func goal_rect(item: Control) -> Rect2:
	var card: HdDuelDeckCard = item as HdDuelDeckCard
	if card == null or not card in cards:
		return item.get_global_rect()
	var at: int = items.find(card)
	var lit: int = _lit()
	var grow: float = 1.12 if at == selected else (1.08 if at == lit else 1.0)
	var base: Vector2 = card_size * _k
	var goal: Vector2 = _card_goal(cards.find(card))
	var wide: Vector2 = base * grow
	return Rect2(goal + Vector2((base.x - wide.x) * 0.5, base.y - wide.y), wide)


func _follow(weight: float) -> void:
	var count: int = cards.size()
	var lit: int = _lit()
	for index: int in count:
		var card: HdDuelDeckCard = cards[index]
		var at: int = items.find(card)
		var raised: bool = at == selected or at == lit
		var offset: float = index - (count - 1) * 0.5
		var fan: bool = not raised and area == TRAY
		var turn: float = deg_to_rad(offset * FAN_DEGREES) if fan else 0.0
		var grow: float = 1.12 if at == selected else (1.08 if at == lit else 1.0)
		card.position = card.position.lerp(_card_goal(index), weight)
		card.rotation = lerpf(card.rotation, turn, weight)
		card.scale = card.scale.lerp(Vector2(grow, grow), weight)


func _snap() -> void:
	_follow(1.0)


func _button(points: float, kind: String = "primary") -> Button:
	var button: Button = HdDuelDeckFrame.button(points, kind)
	button.focus_mode = Control.FOCUS_NONE
	return button
