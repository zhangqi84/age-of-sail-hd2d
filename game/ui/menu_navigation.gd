# 可见父栏的鼠标导航。只在同一次作答同步退回匹配的选择器时复选，不缓存跨帧的命令。
class_name MenuNavigation
extends Node

const SUBPAGES: Array[StringName] = [
	&"voyage.auto_port",
	&"app.sea_options",
	&"item.pick",
	&"item.action",
	&"city.sidebar.crew_ratio.ship",
	&"city.sidebar.scrap.ship",
	&"fleet.crew.ratio",
	&"city.sidebar.rations",
	&"app.save",
	&"app.load"
]
var menu: MenuSpec
var coordinator: GameUiCoordinator
var _ui: GameUi
var _down: Button
var _start: Vector2
var _parent: StringName
var _value: int
var _command: bool
var _serial: int


func _ready() -> void:
	_ui = get_parent() as GameUi
	_ui.menu_requested.connect(_opened)
	_ui.answered.connect(_answered)
	get_tree().node_added.connect(_watch)


func _watch(node: Node) -> void:
	if not node is BaseButton:
		return
	var owned: bool = _ui.is_ancestor_of(node)
	if owned or (is_instance_valid(coordinator) and coordinator.is_ancestor_of(node)):
		if not node.get_parent().get_parent() is HdMenuSnapshot:
			MenuPress.watch(node as BaseButton)


func _opened(spec: MenuSpec) -> void:
	menu = spec
	_serial += 1
	_reset()


func _answered(_choice: Choice) -> void:
	_reset()


func _reset() -> void:
	MenuPress.end(_down)
	_down = null


## 港内与海上共用的逐层返回。遇敌三选取消会默认开战，收栏不能代答，也不抢海图的 Tab / Start。
func bind_hud(hud: GameHud) -> void:
	hud.city_menu.busy = coordinator._hud_menu_busy
	hud.city_menu.submenu = func() -> bool:
		if not is_instance_valid(_ui) or coordinator.text_box.active:
			return false
		if not hud.is_sea():
			return _ui.active and _ui._cancel
		return _allowed() and _ui.menu_id != &"combat.encounter" and not _ui.sea_chart.visible
	hud.city_menu.back = _ui.cancel
	hud.sea_menu.root_open = func() -> bool:
		return SeaSubPanel.is_root_menu(_ui) and not coordinator._hud_menu_busy(true)
	hud.city_menu.covered = func() -> bool:
		return is_instance_valid(_ui) and CityMenu.screen_open(_ui)


func _allowed() -> bool:
	if not _ui.active or not _ui._cancel or _ui._kind in [&"confirm", &"name"]:
		return false
	return not is_instance_valid(coordinator) or not coordinator._hud_menu_busy(true)


func _input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	if is_instance_valid(_down) and event is InputEventMouseMotion:
		if (
			(event as InputEventMouseMotion).position.distance_to(_start)
			> 6 * UiScale.device_factor
		):
			_reset()
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return
	if click.canceled:
		_reset()
	elif click.pressed:
		_reset()
		if _allowed() and _hit(click.position):
			if _covered(click.position):
				_reset()
				return
			_start = click.position
			MenuPress.begin(_down)
			get_viewport().set_input_as_handled()
	elif is_instance_valid(_down):
		get_viewport().set_input_as_handled()
		var button: Button = _down
		_reset()
		if not _allowed() or click.position.distance_to(_start) > 6 * UiScale.device_factor:
			return
		if not _over(button, click.position) or _covered(click.position):
			return
		if _command:
			_switch_command(_value)
		else:
			select_parent(_parent, _value)


func _over(button: Button, point: Vector2) -> bool:
	return (
		button.is_visible_in_tree()
		and not button.disabled
		and button.get_global_rect().has_point(point)
	)


func _covered(point: Vector2) -> bool:
	if _ui._panel.is_visible_in_tree() and _ui._panel.get_global_rect().has_point(point):
		return true
	for screen: UiScreen in _ui._screens():
		if screen.visible and _covers(screen, point):
			return true
	return false


func _covers(parent: Node, point: Vector2) -> bool:
	for child: Node in parent.get_children():
		var part: Control = child as Control
		if part == null or not part.visible:
			continue
		if (
			(part is Panel or part is PanelContainer or part is BaseButton or part is HdKeyHints)
			and part.get_global_rect().has_point(point)
		):
			return true
		if _covers(part, point):
			return true
	return false


func _hit(point: Vector2) -> bool:
	var facility: bool = _ui.facility_view.visible
	var ghost: HdMenuSnapshot
	if facility:
		ghost = _ui.facility_view.get_node_or_null(HdNumberGhost.NAME) as HdMenuSnapshot
	else:
		ghost = HdNumberGhost.port_ghost(_ui) as HdMenuSnapshot
	if is_instance_valid(ghost) and ghost.is_visible_in_tree():
		for row: Button in ghost.rows:
			if _over(row, point) and ghost.rows[row] != ghost.selected:
				_down = row
				_value = ghost.rows[row]
				_parent = ghost.menu_id
				_command = false
				return true
	if not facility and is_instance_valid(coordinator) and _sidebar_page():
		var hud: GameHud = coordinator.hud
		for i: int in hud.command_buttons.size():
			var command: Button = hud.command_buttons[i]
			if i != hud.active_command and _over(command, point):
				_down = command
				_value = i
				_command = true
				return true
	return false


func _sidebar_page() -> bool:
	var id: StringName = _ui.menu_id
	return (
		id in HdSubPanel.ROOTS
		or id in SeaSubPanel.ROOTS
		or id in SUBPAGES
		or String(id).begins_with("fleet.information.")
		or (menu is RosterPickSpec and (menu as RosterPickSpec).side != null and menu.id == id)
	)


func _switch_command(index: int) -> void:
	var hud: GameHud = coordinator.hud
	var session: GameSession = coordinator.session
	if session == null or session.ctx == null:
		return
	var state: GameState = session.ctx.state
	var seen: Array[StringName] = []
	while _ui.active:
		if not _allowed() or not _sidebar_page() or _ui.menu_id in seen:
			return
		seen.append(_ui.menu_id)
		_ui.cancel()
		if coordinator.session != session or session.ctx == null or session.ctx.state != state:
			return
	if not coordinator._hud_menu_busy() and hud.command_buttons[index].is_visible_in_tree():
		hud._command_pressed(index)


## 子菜单先交取消，流程可重新检查场景、货物和禁用项。若改问确认或切换会话，本次点击到此结束。
func select_parent(id: StringName, value: int) -> void:
	if not _allowed():
		return
	# 人事三栏允许从选人直接切到另一项业务，必须先按原流程退出选船或选职务。
	var roster: RosterPickSpec = menu as RosterPickSpec
	if roster != null and roster.side != null and roster.side.id == id and roster.parent != null:
		if not _back_to(roster.parent.id) or not _allowed():
			return
	if _back_to(id):
		_repeat.call_deferred(value, _serial)


func _back_to(id: StringName) -> bool:
	var before: int = _serial
	var back: Choice = Choice.cancel()
	back.return_menu = id
	_ui.submit(back)
	return (
		_serial == before + 1
		and _ui.active
		and _ui.menu_id == id
		and menu != null
		and menu.id == id
	)


## 等这一轮容器排版完成再作答，复用刚刚重建的行坐标。切页、关闭时丢弃旧请求。
func _repeat(value: int, serial: int) -> void:
	if _serial != serial or not _allowed() or _ui.menu_id != menu.id:
		return
	if not menu.options.any(
		func(row: MenuOption) -> bool: return row.enabled and row.value == value
	):
		return
	var ledger: HdLedgerView = A3Screens.of(_ui).ledger
	if ledger.visible:
		ledger.select_value(value)
	elif _ui.item_bag.visible:
		_ui.item_bag._pressed(value)
	else:
		var options: Array[MenuOption] = InfoWindow.buttons_of(menu)
		for i: int in mini(options.size(), _ui._buttons.size()):
			if options[i].value == value:
				var button: Button = _ui._buttons[i]
				if not button.disabled:
					button.grab_focus()
					button.pressed.emit()
				return
		_ui.submit(Choice.answer(value))
