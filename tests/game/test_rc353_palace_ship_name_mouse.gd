# 验收：无（RC-353 P0：王宫领赠船后命名框不预填名，空名被拒后一直重问，只用鼠标出不去）
# 按 DEC-SHIP-NAME-DEFAULT（同 RC-305 俘获船）：命名框预填船型默认名，鼠标点“确认”或“返回”即沿用默认名放行。
# 真实 GameUi＋GameInteraction 跑 PalaceShipFlow，全程只注入鼠标事件：援助卡与对白用左键点画面，
# 命名框点“确认”／“返回”按钮；流程须走完并交回赠船。
extends GutTest

const TOP_LAYER: int = 100

var host: GameUi
var box: GameTextBox
var window_size: Vector2i


func before_each() -> void:
	GameInputActions.register()
	window_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	host = GameUi.new()
	host.layer = TOP_LAYER
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	box = GameTextBox.new()
	add_child_autofree(box)


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	get_window().size = window_size
	await get_tree().process_frame


func _context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var input: GameInteraction = GameInteraction.new(host, box)
	var ctx: FlowContext = FlowContext.new(
		state, data, input, events, Services.for_state(state, data, events)
	)
	state.nations[0].capital_port_id = 0
	state.nations[0].aid_ship_count = 2
	state.nations[0].aid_ship_type_id = 1
	state.party.person_ids[0] = 1
	state.person(1).post = Person.Post.FIRST_MATE
	state.port(0).order_days = 255
	return ctx


func _click(at: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	Input.parse_input_event(motion)
	await get_tree().process_frame
	for pressed: bool in [true, false]:
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = at
		click.global_position = at
		Input.parse_input_event(click)
		await get_tree().process_frame
	for frame: int in 3:
		await get_tree().process_frame


func _button(text: String) -> Button:
	for node: Node in host.find_children("*", "Button", true, false):
		var button: Button = node as Button
		if button.text == text and button.is_visible_in_tree():
			return button
	return null


func _visible_buttons() -> Array[Button]:
	var result: Array[Button] = []
	for node: Node in host.find_children("*", "Button", true, false):
		var button: Button = node as Button
		if button.is_visible_in_tree() and not button.disabled:
			result.append(button)
	return result


## 只用鼠标把赠船流程走完：命名框出现时点 key 对应的按钮，其余时候左键点画面中央（收卡、翻对白）。
func _run_with_mouse(ctx: FlowContext, key: String) -> Array:
	var done: Array = []
	var run: Callable = func() -> void: done.append(await PalaceShipFlow.run(ctx, 0))
	run.call()
	var named: int = 0
	for _step: int in 120:
		if not done.is_empty():
			break
		await get_tree().process_frame
		if not done.is_empty():
			break
		var target: Button = (
			_button(host.label(TextRef.ui(key)))
			if host._edit != null and host._edit.is_visible_in_tree()
			else null
		)
		if target != null:
			named += 1
			await _click(target.get_global_rect().get_center())
			continue
		var visible: Array[Button] = _visible_buttons()
		if not visible.is_empty():
			await _click(visible[0].get_global_rect().get_center())
		else:
			await _click(Vector2(640, 360))
	if done.is_empty():
		var labels: PackedStringArray = []
		for button: Button in _visible_buttons():
			labels.append("%s@%s" % [button.text, button.get_global_rect()])
		print(
			(
				"RC353_STUCK active=%s edit=%s box=%s buttons=%s"
				% [host.active, host._edit != null, box.visible, ", ".join(labels)]
			)
		)
	return [done, named]


func _assert_default_kept(ctx: FlowContext, outcome: Array, what: String) -> void:
	var done: Array = outcome[0]
	var named: int = outcome[1]
	assert_eq(done.size(), 1, "%s：只用鼠标走完赠船流程" % what)
	assert_eq(named, 1, "%s：命名框只出一次" % what)
	if done.size() != 1:
		return
	var result: FlowResult = done[0]
	assert_eq(result.kind, FlowResult.Kind.OK)
	var ship: Ship = ctx.state.ship(result.value)
	assert_not_null(ship, "%s：交回赠船" % what)
	if ship != null:
		assert_eq(ship.custom_name, "", "%s：沿用船型默认名" % what)
	assert_eq(ctx.state.nations[0].aid_ship_count, 1, "%s：不二次赠船" % what)


func test_mouse_confirm_keeps_prefilled_type_name() -> void:
	var ctx: FlowContext = _context()
	_assert_default_kept(ctx, await _run_with_mouse(ctx, "common.confirm"), "点确认")


func test_mouse_back_keeps_prefilled_type_name() -> void:
	var ctx: FlowContext = _context()
	_assert_default_kept(ctx, await _run_with_mouse(ctx, "common.back"), "点返回")
