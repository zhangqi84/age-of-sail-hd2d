# 验收：无（A2 海上 01、05 定稿帧 B 版；用户 2026-11-11 选定“平时只留一个菜单钮”）
# 海上“菜单”钮：平时左上资源条下只有这一颗，点开才在它下面展开指令列（情报、人事、指令、航海、停船）；
# 再点一次、右键、Esc 或点海面收起。快捷键直接开子菜单时指令列跟着展开、对应项高亮，子菜单关掉后一起收起。
# 只管外观与位置；指令按钮本身和发命令仍归 GameHud。
class_name SeaMenu
extends RefCounted

## 战前对话早于海战 HUD。只收起突发事件打断的指令列，不拦主动侦察和普通子栏。
const INTERRUPTS: Array[StringName] = [
	&"combat.preparing",
	&"combat.started",
	&"combat.duel_started",
	&"story.event_started",
	&"world.sea_event"
]
## 1920 设计值：菜单钮矩形；指令列首行顶边、行高、行距（定稿帧 05）。
const BUTTON: Rect2 = Rect2(8, 84, 200, 56)
const COLUMN_TOP: float = 154.0
const ROW: float = 56.0
const GAP: float = 6.0
const FONT: int = 28
const ICON: float = 36.0
## 行内左让：普通行、选中行（金三角之后）。
const LEAD: float = 16.0
const LEAD_ACTIVE: float = 38.0
const ICON_GAP: float = 12.0
const ARROW_SIZE: int = 20
const ARROW_INSET: float = 18.0
const STATES: Array[StringName] = [
	&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"
]
## 定稿帧 21：奇异事件期间 HUD 压暗到约六成亮度（插图与对白框不压，见 SeaOverlay）。
const QUIET_TINT: float = 0.6
const INKS: Array[StringName] = [
	&"font_color",
	&"font_hover_color",
	&"font_pressed_color",
	&"font_focus_color",
	&"font_hover_pressed_color",
]

var button: Button
## 钮右端的开合标记：收起 ▼、展开 ▲。
var arrow: Label
var open: bool = false
## 键盘／手柄展开指令列时当前选中的行（0..action_count 为主命令＋停船，-1 为未导航）。
var nav_row: int = -1
## 从海上根子菜单按左键退回主命令列时保持展开，不走关闭延迟收起。
var keep_open: bool = false
## 组合根注入：当前 GameUi 是否正停在海上根子菜单（SeaSubPanel.ROOTS）。
var root_open: Callable
## 组合根注入：海上视图是否正处于地图选格模式（TravelInput.is_map_mode）。
var picking: Callable
## 定稿帧 21：奇异事件插图显示期间收起“菜单”钮、HUD 压暗，收起插图后恢复原样
## （SeaOverlay.picture_toggled 经组合根接入）；GameHud 重排时也按它判断。
var quiet: bool = false:
	set(value):
		if button != null and value != quiet:
			if value:
				_shown_before_quiet = button.visible
			button.visible = false if value else _shown_before_quiet
			_tint_host(QUIET_TINT if value else 1.0)
		quiet = value
var _shown_before_quiet: bool = false
## 手动收栏触发退出确认时，答「否」会直接重开原子界面，不经过根菜单。
var _closing_command: int = -1
var _lt_down: bool = false
var _stick_y: int = 0
var _stick_x: int = 0
var _host: Node
var _art: ArtResolver
var _k: float = -1.0
## [纸钮, 悬停, 选中]；界面倍率变了重取。
var _styles: Array[StyleBox] = []


func _init(host: Node) -> void:
	_host = host
	button = Button.new()
	button.name = "SeaMenuButton"
	button.focus_mode = Control.FOCUS_NONE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.hide()
	host.add_child(button)
	arrow = Label.new()
	arrow.name = "Arrow"
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	arrow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(arrow)


static func interrupts(event: GameEvent) -> bool:
	return (
		event.type in INTERRUPTS
		or (event.type == SeaEncounterCue.SHOWN and event.data.get("hostile", false))
	)


func set_art(art: ArtResolver) -> void:
	_art = art
	_styles.clear()


## 指令列此刻要不要展开：玩家点开了，或有子菜单开着（active 为所开主命令下标）。
func expanded(active: int) -> bool:
	return open or active >= 0


## 摆菜单钮并换开合外观。caption 为钮上的字（“菜单”）。
func layout(safe: Rect2, k: float, caption: String, shown_open: bool) -> void:
	button.position = safe.position + BUTTON.position * k
	button.size = BUTTON.size * k
	if not caption.is_empty():
		button.text = caption
	button.icon = row_icon("command.sail")
	dress(button, shown_open, k)
	arrow.text = "▲" if shown_open else "▼"
	arrow.offset_right = -ARROW_INSET * k
	ParchmentSkin.text(arrow, ParchmentSkin.INK, ceili(ARROW_SIZE * k))


## 指令列第 index 行的矩形（全局坐标）。squeeze 为行高与行距的压缩比（见 squeeze_for）。
func row_rect(index: int, safe: Rect2, k: float, squeeze: float = 1.0) -> Rect2:
	var top: float = COLUMN_TOP + (ROW + GAP) * squeeze * index
	return Rect2(
		safe.position + Vector2(BUTTON.position.x, top) * k,
		Vector2(BUTTON.size.x, ROW * squeeze) * k
	)


## 详情也在栏内，不再为上沿纸签留空。
static func fleet_top(safe: Rect2, k: float) -> float:
	if HdFleetBar.bar_top < INF:
		return HdFleetBar.bar_top
	return safe.end.y - (HdFleetBar.SMALL.y if k < .8 else GameHud.FLEET_BAR.size.y * k)


func squeeze_for(count: int, safe: Rect2, k: float) -> float:
	if count <= 0:
		return 1.0
	var top: float = row_rect(0, safe, k).position.y
	var bottom: float = row_rect(count - 1, safe, k).end.y
	var limit: float = fleet_top(safe, k) - PanelFit.MARGIN * k
	if bottom <= limit or bottom <= top:
		return 1.0
	return clampf((limit - top) / (bottom - top), 0.75, 1.0)


## 主栏、子栏、海图或对话占用输入时，阻止剩余的方向与点击排到下一航步。
func blocks_sea_move() -> bool:
	if not is_instance_valid(_host):
		return false
	var hud: GameHud = _host as GameHud
	return (
		hud != null
		and hud.is_sea()
		and (open or (hud.city_menu.busy.is_valid() and hud.city_menu.busy.call()))
	)


func reset_nav() -> void:
	_closing_command = -1
	nav_row = -1
	keep_open = false
	_stick_y = 0
	_stick_x = 0


## 当前是否正处于海上地图选格（任意点航行、登陆、侦察）。
func is_picking(hud: GameHud) -> bool:
	return not hud.sea_pick.is_empty() or (picking.is_valid() and picking.call())


## 仅玩家主动收栏才记住退出问句的来源。问句本身不接受收栏，也不代答。
func toggle(hud: GameHud) -> void:
	var active: int = hud.active_command
	if active >= 0 and hud.city_menu.busy.is_valid() and hud.city_menu.busy.call():
		if not hud.city_menu.submenu.is_valid() or not hud.city_menu.submenu.call():
			return
	hud.set_sea_open(not expanded(active))
	if hud._collapse_frames > 0:
		_closing_command = active


func interrupt(hud: GameHud) -> void:
	_closing_command = -1
	hud.set_sea_open(false)


## 普通确认属于当前子栏。只有直接盖住主列的问句和真正的遇敌才收栏。
func menu_requested(hud: GameHud, menu: MenuSpec) -> void:
	var index: int = GameHud.command_for(menu.id)
	if menu.id == &"combat.encounter":
		interrupt(hud)
	elif menu is ConfirmCardSpec:
		if hud.active_command < 0:
			hud.set_sea_open(false)
	elif hud._collapse_frames == 0 and _closing_command >= 0:
		if index < 0:
			index = _closing_command
		_closing_command = -1
	hud.set_active_command(index, menu.id)


## 同步收起命令列和高亮，选格时不另发开合信号。
func close_quietly(hud: GameHud) -> void:
	open = false
	reset_nav()
	hud.active_command = -1
	hud._sea_clear = 0
	hud._layout()


## 海上子菜单全关、没有界面在场满 SEA_CLEAR_FRAMES 帧：撤高亮并收起指令列（海面让出来）。
func settle(hud: GameHud, busy: bool) -> void:
	if not busy:
		_closing_command = -1
	if hud._sea_clear <= 0:
		return
	if busy:
		hud._sea_clear = GameHud.SEA_CLEAR_FRAMES
		return
	hud._sea_clear -= 1
	if hud._sea_clear == 0:
		var was_open: bool = open
		hud.active_command = -1
		open = false
		reset_nav()
		hud._layout()
		if was_open:
			hud.menu_toggled.emit(false)


## 海上指令列的键盘、手柄与指针交互（DEC-FLEET-MENU-SPLIT / P7）：
## 1) 航行等待时 LT 可直接开合指令列；
## 2) 在任意海上根子菜单（情报/人事/舰队/指令/航海，无论鼠标或快捷键打开）按左键可退回左侧主命令列；
## 3) 展开时支持 ↑↓（含左摇杆）选行、确认／→ 激活（含“舰队”与“停船/出航”）、直达快捷键与 Esc/Tab/B/Start 收起。
func handle_input(hud: GameHud, event: InputEvent) -> void:
	if is_picking(hud):
		if open:
			hud.set_sea_open(false)
		return
	var busy: bool = hud.city_menu.busy.is_valid() and hud.city_menu.busy.call()
	var lt: bool = _lt_pressed(event)
	# 直达键开子栏时 open 为假。仅截取整列开合键，Esc、右键和 B 交给当前子菜单逐级返回。
	if (
		hud.active_command >= 0
		and hud.city_menu.submenu.is_valid()
		and hud.city_menu.submenu.call()
		and (lt or GameInputActions.pressed(event, &"app_menu"))
	):
		toggle(hud)
		hud.get_viewport().set_input_as_handled()
		return
	if lt:
		if not busy and not quiet:
			if expanded(hud.active_command):
				hud.set_sea_open(false)
			else:
				nav_row = 0
				hud.set_sea_open(true)
			hud.get_viewport().set_input_as_handled()
		return
	if (
		hud.active_command >= 0
		and root_open.is_valid()
		and root_open.call()
		and hud.city_menu.back.is_valid()
		and _step_left(event)
	):
		nav_row = hud.active_command
		keep_open = true
		open = true
		hud.city_menu.back.call()
		hud._layout()
		hud.menu_toggled.emit(true)
		hud.get_viewport().set_input_as_handled()
		return
	if not open or busy:
		return
	if hud.city_menu.toggle_event(event):
		hud.set_sea_open(false)
		hud.get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var click: InputEventMouseButton = event as InputEventMouseButton
		if click.pressed:
			var rows: Array[Button] = hud.command_buttons.slice(0, hud.action_count())
			rows.append(hud.anchor_button)
			if not covers(click.position, rows):
				hud.set_sea_open(false)
				if click.shift_pressed and click.button_index == MOUSE_BUTTON_LEFT:
					hud.get_viewport().set_input_as_handled()
	else:
		_handle_nav(hud, event)


func _handle_nav(hud: GameHud, event: InputEvent) -> void:
	var is_key: bool = event is InputEventKey
	var is_pad: bool = event is InputEventJoypadButton
	var is_stick: bool = (
		event is InputEventJoypadMotion
		and (event as InputEventJoypadMotion).axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]
	)
	if not (is_key or is_pad or is_stick):
		return
	if is_key or is_pad:
		for action: StringName in [&"app_preferences", &"app_fullscreen"]:
			if event.is_action(action, true):
				return
		if not event.is_pressed():
			return
		if _dispatch_shortcut(hud, event):
			hud.get_viewport().set_input_as_handled()
			return
	var count: int = hud.action_count() + 1
	var step: int = _vertical_step(event)
	if step != 0:
		if nav_row < 0:
			nav_row = 0 if step > 0 else count - 1
		else:
			nav_row = posmod(nav_row + step, count)
		hud._layout()
	elif (
		(is_key or is_pad) and GameInputActions.pressed(event, &"app_confirm") or _step_right(event)
	):
		var target: int = maxi(nav_row, 0)
		if target < hud.action_count():
			if not hud.command_buttons[target].disabled:
				_submit_command(hud, target)
		else:
			hud._anchor_pressed()
	if is_stick and absf((event as InputEventJoypadMotion).axis_value) < TravelInput.DEAD_ZONE:
		return
	hud.get_viewport().set_input_as_handled()


## 展开命令列后仍响应非移动直达快捷键（F1–F4、F、S、M、5 与其改绑键），复用按钮入口收列并提交。
func _dispatch_shortcut(hud: GameHud, event: InputEvent) -> bool:
	var action: StringName = TravelInput.event_action(event)
	if action.is_empty():
		return false
	var mapped: StringName = &"menu" if action == &"fourth" else action
	var index: int = GameHud.ACTIONS.find(mapped)
	if index >= 0:
		if not hud.command_buttons[index].disabled:
			_submit_command(hud, index)
		return true
	if action == &"stop":
		hud._anchor_pressed()
		return true
	if action in [&"harbor_map", &"destination"]:
		var chart: bool = action == &"harbor_map"
		if not chart or not hud.fleet_bar.chart_button.disabled:
			reset_nav()
			open = false
			hud._layout()
			hud.sidebar_requested.emit(&"chart" if chart else &"destination")
		return true
	return false


func _submit_command(hud: GameHud, index: int) -> void:
	reset_nav()
	open = false
	hud._layout()
	hud._command_pressed(index)


func _lt_pressed(event: InputEvent) -> bool:
	if not event is InputEventJoypadMotion:
		return false
	var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
	if motion.axis != JOY_AXIS_TRIGGER_LEFT:
		return false
	var down: bool = motion.axis_value > (0.4 if _lt_down else 0.5)
	var fresh: bool = down and not _lt_down
	_lt_down = down
	return fresh


func _vertical_step(event: InputEvent) -> int:
	if event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
		if motion.axis != JOY_AXIS_LEFT_Y:
			return 0
		var next: int = (
			0
			if absf(motion.axis_value) < 0.35
			else (-1 if motion.axis_value < -0.5 else (1 if motion.axis_value > 0.5 else _stick_y))
		)
		var delta: int = next if next != _stick_y and next != 0 else 0
		_stick_y = next
		return delta
	if GameInputActions.pressed(event, &"app_up", true):
		return -1
	if GameInputActions.pressed(event, &"app_down", true):
		return 1
	return 0


func _step_left(event: InputEvent) -> bool:
	if event is InputEventJoypadMotion:
		return _horizontal_step(event as InputEventJoypadMotion) < 0
	return (
		(event is InputEventKey or event is InputEventJoypadButton)
		and GameInputActions.pressed(event, &"app_left")
	)


func _step_right(event: InputEvent) -> bool:
	if event is InputEventJoypadMotion:
		return _horizontal_step(event as InputEventJoypadMotion) > 0
	return (
		(event is InputEventKey or event is InputEventJoypadButton)
		and GameInputActions.pressed(event, &"app_right")
	)


func _horizontal_step(motion: InputEventJoypadMotion) -> int:
	if motion.axis != JOY_AXIS_LEFT_X:
		return 0
	var next: int = (
		0
		if absf(motion.axis_value) < 0.35
		else (-1 if motion.axis_value < -0.5 else (1 if motion.axis_value > 0.5 else _stick_x))
	)
	var delta: int = next if next != _stick_x and next != 0 else 0
	_stick_x = next
	return delta


## 行图标：有大号图标（96 源像素）用大号，缩小更干净；没有时用 48 的命令图标，再没有留透明位。
func row_icon(key: String) -> Texture2D:
	var large: Texture2D = UiSkinHd.icon(_art, key, "icon_lg")
	return large if large != null else UiSkinHd.icon_or_blank(_art, key)


## 羊皮纸小钮：普通是一块细边纸面，悬停浅纸金边，按下与选中（active）金底加左侧金三角；字一律深墨。
func dress(target: Button, active: bool, k: float) -> void:
	_prepare(k)
	# RC-411：同一颗钮外观依据没变就不再重设十几项主题覆盖（每项都触发一次主题变更与重算最小尺寸）。
	var basis: Array = [active, k, _styles[0], UiSkinHd.font(true)]
	if target.get_meta(&"sea_menu_dress", []) == basis:
		return
	target.set_meta(&"sea_menu_dress", basis)
	target.theme_type_variation = &""
	target.alignment = HORIZONTAL_ALIGNMENT_LEFT
	# 行宽是定的：字再长也不把钮撑宽，放不下加省略号。
	target.clip_text = true
	target.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for state: StringName in STATES:
		var style: StyleBox = _styles[0]
		if active or state in [&"pressed", &"hover_pressed"]:
			style = _styles[2]
		elif state == &"hover":
			style = _styles[1]
		target.add_theme_stylebox_override(state, style)
	for ink: StringName in INKS:
		target.add_theme_color_override(ink, ParchmentSkin.INK)
	target.add_theme_color_override(&"font_disabled_color", ParchmentSkin.OFF)
	target.add_theme_font_override(&"font", UiSkinHd.font(true))
	target.add_theme_font_size_override(&"font_size", TextFit.font_size(FONT, k))
	target.add_theme_constant_override(&"h_separation", roundi(ICON_GAP * k))
	target.add_theme_constant_override(&"icon_max_width", roundi(ICON * k))


## 点在菜单钮或展开的指令行上（全局坐标）。
func covers(point: Vector2, rows: Array[Button]) -> bool:
	if button.get_global_rect().has_point(point):
		return true
	for row: Button in rows:
		if row.visible and row.get_global_rect().has_point(point):
			return true
	return false


func _prepare(k: float) -> void:
	if not _styles.is_empty() and is_equal_approx(_k, k):
		return
	_k = k
	var plain: StyleBox = StyleBoxEmpty.new()
	if HdWidgets.has_cut(_art, "panel.s"):
		plain = HdPaper.panel(_art, k, Vector2.ZERO)
	plain.content_margin_left = LEAD * k
	var hover: StyleBox = _row("list.row.hover", plain, LEAD, k)
	_styles = [plain, hover, _row("list.row.selected", hover, LEAD_ACTIVE, k)]


func _row(key: String, fallback: StyleBox, lead: float, k: float) -> StyleBox:
	if not HdWidgets.has_cut(_art, key):
		return fallback
	return HdPaper.row(_art, key, k, lead)


## HUD 各部件只乘亮度、不动透明度（按键提示条靠透明度淡入淡出）。
func _tint_host(level: float) -> void:
	if not is_instance_valid(_host):
		return
	for child: Node in _host.get_children():
		if child is CanvasItem:
			var item: CanvasItem = child as CanvasItem
			item.modulate = Color(level, level, level, item.modulate.a)
