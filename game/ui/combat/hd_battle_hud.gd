# HD-2D 海战界面（docs/art/ui-hd2d.md §6.8）：顶栏（回合、风向风力、双方船数）、右上指令面板
# （第 1 款深底金线，窄竖排，行距 73，高度随行数变，子菜单同一面板）、左下我方舰栏、右下敌舰栏、顶部战斗记录条。
# 画面（海面、船只、目标光标）在视图的场景层，不在本层。
class_name HdBattleHud
extends HdCombatHud

## 界面短音（reject 等），由宿主接到 GameUi.ui_sound。
signal ui_sound(kind: StringName)

const TOP_BAR: Rect2 = Rect2(0, 0, 1920, 56)
const COMMAND: Rect2 = Rect2(1662, 96, 250, 672)
const OWN: Rect2 = Rect2(16, 784, 584, 208)
const ENEMY: Rect2 = Rect2(1392, 784, 512, 208)
const MESSAGE: Rect2 = Rect2(480, 72, 960, 48)
## A2 第 2、3 帧：羊皮纸目标卡宽（右下，底边与敌舰栏对齐）、钩索标记边长与上抬。
const TARGET_WIDTH: float = 520.0
const HOOK: float = 84.0
const HOOK_LIFT: float = 70.0
## 指令面板版式（1920 像素，ui-hd2d.md §4）：面板高 = LIST_TOP + 行数 × 行距 + LIST_BOTTOM。
const ROW: float = 73.0
## 行距下限：选项多时缩行距，不低于此值（移动九行时是 65）。
const MIN_ROW: float = 52.0
## 指令框与下方敌舰框的间隙，同左下舰队框到屏幕边的距离（用户 2026-10-22 看 #453）。
const GAP: float = 16.0
## 风向标（罗盘）边长：贴在我方舰栏上方、左缘对齐、间隙 GAP（BattleWindVane 与信号面板避让共用）。
const COMPASS: float = 160.0
const LIST_TOP: float = 86.0
const LIST_BOTTOM: float = 22.0
const ROW_INSET: float = 15.0
const ROW_GAP: float = 2.0
const TITLE_TOP: float = 12.0
const TITLE_HEIGHT: float = 54.0
const TITLE_WIDTH: float = 168.0
const TITLE_PAD: float = 64.0
const TITLE_TEXT: float = 30.0
const TEXT: float = 38.0
## 两字项的字距（用户 2026-11-06 要求去掉图标，字在按钮里放舒服）。
const WIDE_GAP: float = 10.0
## 长名字先缩到此字号，还放不下才截断，面板宽度不变。
const MIN_TEXT: float = 24.0
## 文字到行两端的最小距离。
const ROW_EDGE: float = 12.0
const TEXT_COLOR: Color = Color("e8c478")
const TEXT_DISABLED: Color = Color("94733f")
const TEXT_SELECTED: Color = Color("3b2416")
## 菜单 id → 标题文案；其余用“指令”。
const MENU_TITLES: Dictionary[StringName, String] = {
	&"combat.move": "battle.hud.action.move",
	&"combat.turn": "battle.hud.turn",
	&"combat.pick": "battle.hud.pick",
}
## RC-262：战利品分配阶段俘船选格的标题（选装货的船、选货走通用菜单，标题由分配流程给）。
const SPOILS_TITLES: Dictionary[StringName, String] = {
	&"combat.pick": "battle.hud.spoils.capture",
}
## 与视图的六向标签同序（BattleHudState.wind_direction）。风向罗盘到图前用箭头字。
const WIND_LABELS: Array[String] = ["↑", "↗", "↘", "↓", "↙", "↖"]

var top_bar: HdTopBar
var command_panel: PanelContainer
var command_title: Label
var command_list: VBoxContainer
var own_panel: HdCombatUnitPanel
var enemy_panel: HdCombatUnitPanel
var target_card: HdBattleTargetCard
var hint_strip: HdBattleHintStrip
var hook_icon: TextureRect
var hook_badge: PanelContainer
var message: Label
## A2 帧 11、12：撤退气泡、箭头与撤出横幅。
var locked: DisabledHint = DisabledHint.new()
var retreat: HdBattleRetreat
## A2 帧 06：信号面板与“已下达信号”短讯。
var signals: HdBattleSignals
## A2 帧 08：个别下令面板（打开时顶替指令面板）。
var orders: HdBattleOrders
## A2 帧 09：道具面板（打开时顶替指令面板）。
var items: HdBattleItems
## A2 帧 16：敌船详情卡（全屏压暗、聚光）。
var ship_card: HdBattleShipCard
## A2 帧 17：底部敌舰队名单。
var fleet_list: HdBattleFleetList
var state: BattleHudState
## RC-446：视图给的“交付本帧待交内容”（Hd2dBattleView.flush_hud）；处理输入前先调，点到的是最新菜单。
var flush_pending: Callable = Callable()
var _row_box: StyleBox
var _select_box: StyleBox


func _init() -> void:
	super()
	top_bar = HdTopBar.new()
	root.add_child(top_bar)
	message = HdCombatHud.message_strip()
	root.add_child(message)
	command_panel = PanelContainer.new()
	command_panel.hide()
	root.add_child(command_panel)
	var column: VBoxContainer = VBoxContainer.new()
	command_panel.add_child(column)
	command_title = Label.new()
	command_title.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(command_title)
	command_list = VBoxContainer.new()
	command_list.add_theme_constant_override(&"separation", 0)
	column.add_child(command_list)
	own_panel = HdCombatUnitPanel.new()
	own_panel.hide()
	root.add_child(own_panel)
	enemy_panel = HdCombatUnitPanel.new(true)
	enemy_panel.hide()
	root.add_child(enemy_panel)
	target_card = HdBattleTargetCard.new()
	root.add_child(target_card)
	hint_strip = HdBattleHintStrip.new()
	hint_strip.mouse_filter = Control.MOUSE_FILTER_STOP
	hint_strip.set_texts(label)
	root.add_child(hint_strip)
	# 钩索标记：深底金边圆章托着图标，海面上看得清（主导 11-13）。
	hook_badge = PanelContainer.new()
	hook_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hook_badge.hide()
	root.add_child(hook_badge)
	hook_icon = TextureRect.new()
	hook_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hook_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hook_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hook_badge.add_child(hook_icon)
	retreat = HdBattleRetreat.new()
	retreat.host = self
	root.add_child(retreat)
	retreat.arrow_layer.reparent(root, false)
	root.move_child(retreat.arrow_layer, 0)
	root.add_child(locked)
	signals = HdBattleSignals.new()
	signals.host = self
	root.add_child(signals)
	orders = HdBattleOrders.new()
	orders.host = self
	root.add_child(orders)
	items = HdBattleItems.new()
	items.host = self
	root.add_child(items)
	fleet_list = HdBattleFleetList.new()
	fleet_list.host = self
	fleet_list.visibility_changed.connect(_sync_enemy_panel)
	root.add_child(fleet_list)
	ship_card = HdBattleShipCard.new()
	ship_card.host = self
	root.add_child(ship_card)


## 视图整份发来状态；null 表示收起全部面板（离开海战）。
func show_state(next: BattleHudState) -> void:
	state = next
	root.visible = next != null
	if next == null:
		_set_menu(null, command_list, false)
		return
	var wind: String = (
		WIND_LABELS[next.wind_direction]
		if next.wind_direction >= 0 and next.wind_direction < WIND_LABELS.size()
		else "—"
	)
	var right: Array[String] = [
		label(TextRef.ui("battle.hud.wind", [wind, next.wind_strength])),
		label(_ships_text(next)),
	]
	if next.spoils:
		# RC-262：分配阶段顶栏只写阶段标题，不再写回合、风与舰数。
		var none: Array[String] = []
		top_bar.set_fields(label(TextRef.ui("battle.hud.spoils")), none, {}, ["sea.battle"])
	else:
		top_bar.set_fields(
			label(TextRef.ui("battle.hud.round", [next.round])), right, {}, ["sea.battle", "", ""]
		)
	_show_unit(own_panel, next.own, false)
	_show_unit(enemy_panel, next.enemy, true)
	_show_pick(next)
	_sync_enemy_panel()
	message.text = next.message
	message.visible = not next.message.is_empty()
	_set_menu(next.menu, command_list, false)
	for index: int in buttons.size():
		var option: CombatHudOption = next.menu.options[index]
		if not option.enabled and not option.hint.is_empty() and not next.menu.held:
			locked.watch_combat(buttons[index], option.hint, self)
	command_panel.visible = next.menu != null and not orders.open and not items.open
	_layout()


## 敌舰栏什么时候在场：选目标阶段只用羊皮纸目标卡，不回落到深底敌舰栏（主导 11-13）；
## RC-373（定稿帧 17）：敌舰队名单打开期间没有敌舰栏，关闭后恢复。
func _sync_enemy_panel() -> void:
	if state == null:
		return
	enemy_panel.visible = (
		state.enemy != null and not state.pick_attacking and not fleet_list.visible
	)


func _show_unit(panel: HdCombatUnitPanel, unit: CombatHudUnit, enemy: bool) -> void:
	if unit == null:
		panel.show_unit(null, "", null)
		return
	var title: String = (
		label(TextRef.ui("battle.hud.enemy", [unit.display_name])) if enemy else unit.display_name
	)
	var face: Texture2D = face(unit.captain_id)
	panel.show_unit(unit, title, face)


## A2 第 1～4 帧：悬停可选目标时敌舰栏换成目标卡；底部提示条；接舷时两船之间的钩索标记。
func _show_pick(next: BattleHudState) -> void:
	target_card.show_target(next.enemy, _face_of(next.enemy), next.pick_action, label)
	var verb: String = ""
	if next.pick_attacking:
		var key: String = (
			"battle.pick.verb.board" if next.pick_action == 2 else "battle.pick.verb.fire"
		)
		verb = label(TextRef.ui(key))
	hint_strip.show_hint(verb, next.pick_reason)
	hook_badge.visible = next.pick_hook.x >= 0.0 and hook_icon.texture != null
	if hook_badge.visible:
		var k: float = _k()
		var disc: StyleBoxFlat = StyleBoxFlat.new()
		disc.bg_color = Color(0.09, 0.07, 0.05, 0.88)
		disc.border_color = Color("f0c446")
		disc.set_border_width_all(maxi(2, roundi(3 * k)))
		disc.set_corner_radius_all(roundi(HOOK * k))
		disc.set_content_margin_all(14 * k)
		disc.shadow_color = Color(0, 0, 0, 0.45)
		disc.shadow_size = roundi(6 * k)
		hook_badge.add_theme_stylebox_override(&"panel", disc)
		hook_badge.size = Vector2.ONE * HOOK * k
		hook_badge.position = next.pick_hook - Vector2(HOOK * 0.5, HOOK * 0.5 + HOOK_LIFT) * k


func _face_of(unit: CombatHudUnit) -> Texture2D:
	return face(unit.captain_id) if unit != null else null


## A2 帧 11：问撤退时指令菜单仍在（CombatHudMenu.held，不接键），停在“撤退”行（选中铭牌）；index 为行号。
func hold_row(index: int) -> void:
	for row: int in buttons.size():
		var button: Button = buttons[row]
		if row == index:
			# RC-354：再点停住的这一行收起它打开的信号面板、敌舰队名单（不加返回钮，画面不变）。
			if not button.pressed.is_connected(_close_held):
				button.pressed.connect(_close_held)
			var chosen: StyleBox = button.get_theme_stylebox(&"focus")
			button.add_theme_stylebox_override(&"normal", chosen)
			button.add_theme_stylebox_override(&"disabled", chosen)
			button.add_theme_color_override(&"font_color", TEXT_SELECTED)
			button.add_theme_color_override(&"font_disabled_color", TEXT_SELECTED)


## 临时提示（到不了的原因）占用战况条；空串时回到最近一条战斗记录。
func show_hint(text: String) -> void:
	var shown: String = text
	if shown.is_empty() and state != null:
		shown = state.message
	message.text = shown
	message.visible = not shown.is_empty()
	TextFit.refresh(message)


## 常驻位置不随行数、消息显隐变化；原位子面板只在展开时另占空间。
func focus_keepouts(targeting: bool = false) -> Array[Rect2]:
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var k: float = _k()
	var right: float = safe.end.x - (1920.0 - COMMAND.position.x) * k
	for panel: Control in [orders.panel, items.panel]:
		if panel.is_visible_in_tree():
			right = minf(right, panel.get_global_rect().position.x)
	var top: float = maxf(top_bar.get_global_rect().end.y, message.get_global_rect().end.y)
	var own: Rect2 = own_panel.get_global_rect()
	var result: Array[Rect2] = [
		Rect2(safe.position, Vector2(safe.size.x, top - safe.position.y)),
		Rect2(right, safe.position.y, safe.end.x - right, safe.size.y),
		own,
		compass_box(own, k),
		enemy_panel.get_global_rect()
	]
	if targeting or hint_strip.visible:
		result.append(hint_strip.get_global_rect())
	return result


## 两船相距很远时，只让出当下实际显示的区域。
func visible_keepouts(include_target: bool = true) -> Array[Rect2]:
	var result: Array[Rect2] = []
	for panel: Control in _panels():
		if panel.is_visible_in_tree() and (include_target or panel != target_card):
			result.append(panel.get_global_rect())
	result.append(compass_box(own_panel.get_global_rect(), _k()))
	for strip: Control in [message, hint_strip]:
		if strip.visible:
			result.append(strip.get_global_rect())
	return result


## 目标卡跟着选船避让。布局给出的右下原位优先，其次试指令栏左侧、己方舰栏上方。
func place_target(ships: Array[Rect2]) -> void:
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var obstacles: Array[Rect2] = visible_keepouts(false)
	obstacles.append_array(ships)
	# 两船相距远、放大后的整卡放不下时，逐档收紧卡内排版，最多退回标准尺寸。
	var k: float = _k()
	var minimum: float = k / maxf(UiScale.user_factor, 1.0)
	while not target_card.place_clear(safe, obstacles, GAP * k):
		if k <= minimum:
			break
		k = maxf(minimum, k - minimum / 8.0)
		_fit_target(k)


## 方位箭头要避开的区域：舰栏和指令框没显示时也留出来；指令框按行数变高，留到敌舰框上方。箭头不随菜单开合跳动。
func arrow_keepouts() -> Array[Rect2]:
	var result: Array[Rect2] = []
	for control: Control in _panels():
		result.append(control.get_global_rect())
	var column: Rect2 = command_panel.get_global_rect()
	column.end.y = enemy_panel.get_global_rect().position.y
	result.append(column)
	if message.visible:
		result.append(message.get_global_rect())
	return result


func _panels() -> Array[Control]:
	return [
		top_bar,
		command_panel,
		own_panel,
		enemy_panel,
		target_card,
		signals.panel,
		orders.panel,
		items.panel,
	]


func _apply_art() -> void:
	if art == null:
		retreat.set_art(null, _k())
		return
	top_bar.set_art(art)
	var k: float = _k()
	var frame: StyleBox = UiSkin.box(art, &"hd2d.battle_menu.frame")
	frame.set_content_margin(SIDE_LEFT, ROW_INSET * k)
	frame.set_content_margin(SIDE_RIGHT, ROW_INSET * k)
	frame.set_content_margin(SIDE_TOP, TITLE_TOP * k)
	frame.set_content_margin(SIDE_BOTTOM, (LIST_BOTTOM + ROW_GAP) * k)
	command_panel.add_theme_stylebox_override(&"panel", frame)
	var column: Control = command_title.get_parent()
	var title_gap: float = LIST_TOP - TITLE_TOP - TITLE_HEIGHT
	column.add_theme_constant_override(&"separation", roundi(title_gap * k))
	var plaque: StyleBox = UiSkin.box(art, &"hd2d.battle_menu.title")
	for side: int in 4:
		plaque.set_content_margin(side, 0.0)
	command_title.add_theme_stylebox_override(&"normal", plaque)
	command_title.add_theme_font_override(&"font", UiSkinHd.font(true))
	command_title.add_theme_font_size_override(&"font_size", ceili(TITLE_TEXT * k))
	command_title.add_theme_color_override(&"font_color", TEXT_SELECTED)
	command_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	command_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_row_box = UiSkin.box(art, &"hd2d.battle_menu.row")
	_select_box = UiSkin.box(art, &"hd2d.battle_menu.select")
	var captions: Array[String] = []
	for key: String in HdCombatUnitPanel.ROWS:
		captions.append(label(TextRef.ui(key)))
	for panel: HdCombatUnitPanel in [own_panel, enemy_panel]:
		panel.set_art(art)
		panel.set_captions(captions)
	target_card.set_art(art)
	target_card.set_captions(captions)
	hint_strip.set_art(art)
	hook_icon.texture = UiSkinHd.icon(art, "battle.board")
	retreat.set_art(art, k)
	signals.set_art(art, k)
	orders.set_art(art, k)
	items.set_art(art, k)
	ship_card.set_art(art, k)
	fleet_list.set_art(art, k)


func _layout() -> void:
	if not is_inside_tree():
		return
	var k: float = _k()
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	top_bar.position = safe.position
	# 右上角留给偏好齿轮（与其他画面同一位置）。
	top_bar.size = Vector2(safe.size.x - PreferenceGear.slot_width(), TOP_BAR.size.y * k)
	_place(message, MESSAGE)
	message.begin_bulk_theme_override()
	message.add_theme_font_override(&"font", UiSkinHd.serif(true))
	message.add_theme_stylebox_override(&"normal", UiSkinHd.parchment_strip(k))
	var message_size: int = ceili(UiSkinHd.MENU_SIZE * 1.5 * k)
	message.add_theme_font_size_override(&"font_size", message_size)
	message.end_bulk_theme_override()
	_fit_message(safe, k, message_size)
	_place(command_panel, COMMAND)
	command_panel.position.y = right_top(safe, k)
	_place(enemy_panel, ENEMY)
	# 指令框底边要停在敌舰框上方 GAP 处：放不下时先缩行距（不低于 MIN_ROW）。
	var limit: float = enemy_panel.position.y - GAP * k
	var chrome: float = (LIST_TOP + LIST_BOTTOM) * k
	var pitch: float = ROW * k
	if not buttons.is_empty():
		# 向下取整：按钮最小高按整像素算，小数行距累计会多出 1 像素。
		var room: float = limit - command_panel.position.y - chrome
		pitch = floorf(clampf(room / buttons.size(), MIN_ROW * k, ROW * k))
	_fit_title(k)
	_fit_rows(pitch, k)
	# 行排好后再定宽：_place 时按钮的最小宽还含长名字，面板会被撑宽。
	var height: float = chrome + buttons.size() * pitch
	command_panel.size = Vector2(COMMAND.size.x * k, height)
	for panel: HdCombatUnitPanel in [own_panel, enemy_panel]:
		panel.fit(k)
	_place(own_panel, OWN)
	_place(enemy_panel, ENEMY)
	_fit_target(k)
	hint_strip.fit(safe, k)


func _fit_target(k: float) -> void:
	target_card.fit(k)
	target_card.size = Vector2(TARGET_WIDTH * k, 0)
	target_card.reset_size()
	target_card.size.x = TARGET_WIDTH * k
	target_card.position = Vector2(
		enemy_panel.get_rect().end.x - target_card.size.x,
		enemy_panel.get_rect().end.y - target_card.size.y
	)


## 战况条（规划 C3）：按设计位置摆；界面放大到超出窗口（如 150%）时改为在安全区内居中、宽度收到
## 安全区减两侧 GAP，设计位置放得下时不动（100% 画面不变）。文字放不下先缩字（不低于 16 像素），
## 再放不下才加省略号并挂完整提示，不再只裁不加省略号。
func _fit_message(safe: Rect2, k: float, base: int) -> void:
	HdCombatHud.center_if_spills(message, safe, GAP * k)
	TextFit.apply(message, TextFit.Mode.SHRINK, TextFit.shrink_floor(base), base)


## 风向标在屏幕上的矩形：我方舰栏 own 上方、左缘对齐（BattleWindVane.place_above 与信号面板避让同算）。
static func compass_box(own: Rect2, k: float) -> Rect2:
	return Rect2(own.position.x, own.position.y - (GAP + COMPASS) * k, COMPASS * k, COMPASS * k)


## 右侧面板（指令框及原位的命令、道具面板）的顶边：设计值 96，且在右上角齿轮下方至少留 GAP
## （用户 11-16：面板与铭牌不能压齿轮）。
static func right_top(safe: Rect2, k: float) -> float:
	return maxf(
		safe.position.y + COMMAND.position.y * k,
		safe.position.y + PreferenceGear.bottom() + GAP * k
	)


## 原位子面板（命令、道具）的版式：顶边让出铭牌探出的部分，底边停在敌舰框上方 GAP 处。
static func side_panel(safe: Rect2, k: float, design: Rect2, overhang: float) -> Rect2:
	var top: float = right_top(safe, k) + overhang
	# 规划 C3：界面放大（如 150%）后设计底边会落到窗口外，底边不低于安全区下缘上方 GAP（与指令框一样
	# 原位往下伸，敌舰框此时不显示）；放得下时不变。
	var bottom: float = minf(safe.position.y + (ENEMY.position.y - GAP) * k, safe.end.y - GAP * k)
	var x: float = safe.end.x - (1920.0 - design.position.x) * k
	return Rect2(x, top, design.size.x * k, minf(design.size.y * k, bottom - top))


func _fit_title(k: float) -> void:
	var id: StringName = _menu.id if _menu != null else &""
	var title: String = MENU_TITLES.get(id, "battle.hud.command")
	if state != null and state.spoils:
		title = SPOILS_TITLES.get(id, title)
	command_title.text = label(TextRef.ui(title))
	var size: int = command_title.get_theme_font_size(&"font_size")
	var width: float = UiSkinHd.font(true).get_string_size(command_title.text, 0, -1, size).x
	command_title.custom_minimum_size = Vector2(
		maxf(TITLE_WIDTH * k, width + TITLE_PAD * k), TITLE_HEIGHT * k
	)


## 指令行：文字水平垂直居中，两字项加字距。字不超过行高六成，长名字先缩字号再截断。
func _fit_rows(pitch: float, k: float) -> void:
	if buttons.is_empty():
		return
	var gap: int = roundi(ROW_GAP * k)
	var height: float = pitch - gap
	command_list.add_theme_constant_override(&"separation", gap)
	var least: int = ceili(MIN_TEXT * k)
	var font_size: int = maxi(mini(ceili(TEXT * k), floori(height * 0.6)), least)
	while font_size > least and not _rows_fit(font_size, k):
		font_size -= 1
	var wide: FontVariation = FontVariation.new()
	wide.base_font = UiSkinHd.font(true)
	wide.spacing_glyph = roundi(WIDE_GAP * k)
	var styles: Dictionary[StringName, StyleBox] = _row_styles(ROW_EDGE * k, ROW_EDGE * k)
	for button: Button in buttons:
		button.custom_minimum_size.y = height
		button.alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		# RC-412：按钮已在树里，十几项覆盖逐项设会各触发一次主题通知、重排文字；包成一次，取值不变。
		button.begin_bulk_theme_override()
		button.add_theme_font_override(
			&"font", wide if button.text.length() <= 2 else UiSkinHd.font(true)
		)
		button.add_theme_font_size_override(&"font_size", font_size)
		button.add_theme_color_override(&"font_color", TEXT_COLOR)
		button.add_theme_color_override(&"font_disabled_color", TEXT_DISABLED)
		for state_color: StringName in [
			&"font_focus_color",
			&"font_hover_color",
			&"font_pressed_color",
			&"font_hover_pressed_color"
		]:
			button.add_theme_color_override(state_color, TEXT_SELECTED)
		for part: StringName in styles:
			button.add_theme_stylebox_override(part, styles[part])
		button.end_bulk_theme_override()


func _rows_fit(font_size: int, k: float) -> bool:
	var width: float = (COMMAND.size.x - ROW_INSET * 2.0 - ROW_EDGE * 2.0) * k
	for button: Button in buttons:
		if UiSkinHd.font(true).get_string_size(button.text, 0, -1, font_size).x > width:
			return false
	return true


## 未选中和禁用是行底，悬停、按下和焦点是选中铭牌；各状态内容边距相同，选中时字不跳。
func _row_styles(left: float, right: float) -> Dictionary[StringName, StyleBox]:
	var styles: Dictionary[StringName, StyleBox] = {}
	if _row_box == null or _select_box == null:
		return styles
	for part: StringName in [
		&"normal", &"disabled", &"hover", &"pressed", &"hover_pressed", &"focus"
	]:
		var source: StyleBox = _row_box if part in [&"normal", &"disabled"] else _select_box
		var box: StyleBox = source.duplicate() as StyleBox
		box.set_content_margin(SIDE_LEFT, left)
		box.set_content_margin(SIDE_RIGHT, right)
		box.set_content_margin(SIDE_TOP, 0.0)
		box.set_content_margin(SIDE_BOTTOM, 0.0)
		styles[part] = box
	return styles


## 海战指令不放图标（用户 2026-11-06：和其他地方的风格不一致），禁用靠字色区分。
func _option_icon(_option: CombatHudOption, _framed: bool) -> Texture2D:
	return null


## 顶栏舰数：有友军援军时写“我方 8（友军 7）/ 敌方 6”（RC-270），否则“我方 1 / 敌方 6”。
static func _ships_text(next: BattleHudState) -> TextRef:
	if next.friend_ships > 0:
		return TextRef.ui(
			"battle.hud.ships_allied", [next.own_ships, next.friend_ships, next.enemy_ships]
		)
	return TextRef.ui("battle.hud.ships", [next.own_ships, next.enemy_ships])


## 停住的指令行被再点一次：收起信号面板或敌舰队名单（与右键、取消键同一出口）。
func _close_held() -> void:
	if paused:
		return
	if signals.open:
		signals.picked.emit(-1)
	elif fleet_list.open:
		fleet_list.back()


## RC-354：指令根层不可取消（没有上一层），右键或取消键只发拒绝音，与标题画面一致。
func _unhandled_input(event: InputEvent) -> void:
	_flush_pending()
	if _refuses_cancel(event):
		get_viewport().set_input_as_handled()
		ui_sound.emit(&"reject")
		return
	super(event)


func _input(event: InputEvent) -> void:
	# RC-446：先交付视图本帧待交的内容；_input 早于按钮的 GUI 输入，点击、按键处理的都是最新菜单。
	_flush_pending()
	# 右键落在指令面板上会被面板吞掉、到不了 _unhandled_input，所以鼠标也在这里先拦。
	if event is InputEventMouseButton and _refuses_cancel(event):
		get_viewport().set_input_as_handled()
		ui_sound.emit(&"reject")
		return
	if not event is InputEventMouse and _refuses_cancel(event):
		ui_sound.emit(&"reject")
	super(event)


func _flush_pending() -> void:
	if flush_pending.is_valid():
		flush_pending.call()


func _refuses_cancel(event: InputEvent) -> bool:
	if not _waiting or paused or _menu == null or _menu.cancellable:
		return false
	return GameInputActions.pressed(event, &"app_cancel", false)
