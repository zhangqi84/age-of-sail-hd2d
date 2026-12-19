# 验收：无（A2 海上 01、05 定稿帧 B 版与分镜帧 2、7、20；用户 2026-11-11 选定）
# 海上常驻层的交互：“菜单”钮开合指令列、点海面或取消键收起、舰队栏状态纸签、“海图”快捷钮。
# 版式与取数的其余用例在 test_hd_sea_hud.gd。
extends GutTest

var _hud: GameHud
var _size: Vector2i


func before_each() -> void:
	GameInputActions.register()
	_size = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	_hud = GameHud.new()
	add_child_autofree(_hud)
	_hud.set_skin(Theme.new(), ArtResolver.new())
	_hud.set_labels(["情报", "人事", "舰队", "指令", "航海"] as Array[String], true)


func after_each() -> void:
	get_tree().root.size = _size


## 点“菜单”钮展开指令列：五行贴在钮下（行高 56、行距 6），不压舰队栏；再点收起。
func test_menu_button_toggles_command_column() -> void:
	_hud.set_goal(_label, null)
	_hud.set_phase(GameFlow.Phase.SEA)
	await get_tree().process_frame
	await _click(_hud.sea_menu.button.get_global_rect().get_center())
	assert_true(_hud.sea_menu.open)
	assert_eq(_hud.sea_menu.arrow.text, "▲", "展开态")
	var k: float = UiScale.factor / 1.5
	var menu: Rect2 = _hud.sea_menu.button.get_global_rect()
	var previous: Rect2 = menu
	for button: Button in _rows():
		var rect: Rect2 = button.get_global_rect()
		assert_true(button.visible, "五行都显示")
		assert_almost_eq(rect.size, Vector2(200, 56) * k, Vector2.ONE * 0.5)
		assert_almost_eq(rect.position.x, menu.position.x, 0.5, "与菜单钮左对齐")
		assert_gt(rect.position.y, previous.end.y, "一行接一行")
		assert_eq(button.get_theme_color(&"font_color"), ParchmentSkin.INK, "纸上深墨字")
		previous = rect
	assert_lt(previous.end.y, _hud.fleet_bar.get_global_rect().position.y, "不压舰队栏")
	assert_true(
		_hud.occupied_rects().any(func(rect: Rect2) -> bool: return rect.encloses(previous)),
		"展开的指令列算占用区"
	)
	await _click(menu.get_center())
	assert_false(_hud.sea_menu.open, "再点收起")
	assert_false(_hud.command_buttons[0].visible)


## 展开后点列外（海面）或按取消键收起；点列外的那一下不吞，照常交给海面。
func test_click_outside_or_cancel_collapses_column() -> void:
	_hud.set_goal(_label, null)
	_hud.set_phase(GameFlow.Phase.SEA)
	await get_tree().process_frame
	_hud.set_sea_open(true)
	await _click(Vector2(1200, 500))
	assert_false(_hud.sea_menu.open, "点海面收起")
	_hud.set_sea_open(true)
	var cancel: InputEventKey = InputEventKey.new()
	cancel.keycode = KEY_ESCAPE
	cancel.physical_keycode = KEY_ESCAPE
	cancel.pressed = true
	get_viewport().push_input(cancel)
	await get_tree().process_frame
	assert_false(_hud.sea_menu.open, "取消键收起")


## 详情内的状态纸签，常驻态不占海面；给空数组全撤。
func test_fleet_bar_status_tags() -> void:
	_hud.set_phase(GameFlow.Phase.SEA)
	_hud.fleet_bar.set_tags([["委任：里斯本", false]])
	await get_tree().process_frame
	assert_false(_hud.fleet_bar.tags.visible)
	_hud.fleet_bar.set_collapsed(false)
	await get_tree().process_frame
	var tags: HBoxContainer = _hud.fleet_bar.tags
	assert_eq(tags.get_child_count(), 1)
	assert_true(tags.visible)
	var texts: Array[Node] = tags.find_children("*", "Label", true, false)
	var first: Label = texts[0]
	assert_eq(first.text, "委任：里斯本")
	var bar: Rect2 = _hud.fleet_bar.get_global_rect()
	var tag: Rect2 = tags.get_global_rect()
	assert_true(bar.encloses(tag), "收进详情")
	assert_gte(tag.position.x, bar.position.x)
	_hud.fleet_bar.set_tags([])
	await get_tree().process_frame
	assert_false(tags.visible, "没有状态时不留空签")
	# 换外观（或界面倍率变了）之后状态已清空：旧签也要撤掉，不留残签（实拍发现）。
	_hud.fleet_bar.set_tags([["停船", false]])
	_hud.fleet_bar.set_art(ArtResolver.new())
	_hud.fleet_bar.set_tags([])
	await get_tree().process_frame
	assert_eq(tags.get_child_count(), 0, "重设外观后空名单也撤旧签")


## 状态纸签取数：登陆待机优先，其次停船，再次委任（目标格是已知港口才写港名）。
func test_status_tags_follow_voyage_state() -> void:
	var state: GameState = _fleet_state([0])
	state.voyage = VoyageControl.new()
	var ctx: FlowContext = FlowContext.new(state, null, null, null, null)
	var fleet: Fleet = state.fleets[0]
	var label: Callable = func(ref: TextRef) -> String: return String(ref.id)
	assert_eq(HudStatus.status_tags(ctx, fleet, label), [], "航行中、没委任：不挂签")
	state.voyage.anchored = true
	assert_eq(HudStatus.status_tags(ctx, fleet, label), [["ui:sea.gauge.stopped", false]])
	state.voyage.landing_kind = 1
	assert_eq(HudStatus.status_tags(ctx, fleet, label), [["ui:hud.status.landed", false]])


## “海图”快捷钮：鼠标点一下发 chart（航行输入在海上接受、航行流程直接开航海图）。
func test_chart_button_requests_chart() -> void:
	var sent: Array[StringName] = []
	_hud.sidebar_requested.connect(func(action: StringName) -> void: sent.append(action))
	_hud.set_phase(GameFlow.Phase.SEA)
	_hud.fleet_bar.set_chart_caption("海图")
	await get_tree().process_frame
	await get_tree().process_frame
	await _click(_hud.fleet_bar.chart_button.get_global_rect().get_center())
	assert_eq(sent, [&"chart"] as Array[StringName])
	assert_has(TravelInput.SEA_QUEUED, &"chart")
	assert_true(
		_hud.fleet_bar.get_global_rect().encloses(_hud.fleet_bar.chart_button.get_global_rect())
	)


func _rows() -> Array[Button]:
	var rows: Array[Button] = _hud.command_buttons.slice(0, _hud.action_count())
	rows.append(_hud.anchor_button)
	return rows


func _label(ref: TextRef) -> String:
	return String(ref.id)


func _click(point: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	get_viewport().push_input(motion)
	await get_tree().process_frame
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.position = point
		event.global_position = point
		get_viewport().push_input(event)
		await get_tree().process_frame


func _fleet_state(captains: Array[int]) -> GameState:
	var state: GameState = GameState.new()
	state.player = PlayerState.new()
	state.player.hero_id = 0
	var fleet: Fleet = Fleet.new()
	for index: int in captains.size():
		var ship: Ship = Ship.new()
		ship.uid = 10 + index
		ship.crew_capacity = 29 + index
		state.ships.append(ship)
		var member: FleetShip = FleetShip.new()
		member.ship_uid = ship.uid
		member.activity = 0 if index == 0 else 1
		member.durability = 40
		member.max_durability = 50
		member.crew = 10
		fleet.ships.append(member)
		if captains[index] >= 0:
			var inventory: ShipInventory = ShipInventory.new()
			inventory.ship_uid = ship.uid
			inventory.captain_id = captains[index]
			state.inventories.append(inventory)
	state.fleets.append(fleet)
	return state
