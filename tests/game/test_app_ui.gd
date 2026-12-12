# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT
extends HdReleaseTest
var host: GameUi
var box: GameTextBox
var input: GameInteraction
var micros: int = 0
var response: Choice


func before_each() -> void:
	await super.before_each()
	micros = 0
	host = GameUi.new()
	host.text_service = TextService.new()
	box = GameTextBox.new()
	add_child_autofree(host)
	add_child_autofree(box)
	input = GameInteraction.new(host, box, func() -> int: return micros)
	response = null


func _menu(menu: MenuSpec) -> void:
	response = await input.choose(menu)


func _confirm() -> void:
	response = await input.confirm(TextRef.ui("test"))


func _number() -> void:
	response = await input.input_number(TextRef.ui("test"), 3, 9)


func _name() -> void:
	response = await input.input_name(TextRef.ui("test"), 6)


func test_menu_disabled_cancel_and_elapsed_units() -> void:
	var menu: MenuSpec = MenuSpec.make(&"test")
	menu.options = [
		MenuOption.make(7, TextRef.ui("test"), false), MenuOption.make(8, TextRef.ui("test"))
	]
	micros = 0
	_menu(menu)
	await get_tree().process_frame
	assert_true(host._buttons[0].disabled)
	assert_same(get_viewport().gui_get_focus_owner(), host._buttons[1])
	micros = 1000000
	await RealInput.press(self, host._buttons[1])
	assert_eq(response.value, 8)
	assert_eq(response.wait_units, 18)
	assert_eq(GameInteraction.wait_units(54945), 0)
	assert_eq(GameInteraction.wait_units(54946), 1)
	_menu(menu)
	host.cancel()
	assert_true(response.cancelled)
	menu.cancellable = false
	_menu(menu)
	host.cancel()
	assert_true(host.active)
	await RealInput.press(self, host._buttons[1])


func test_confirmation_numeric_bounds_and_name_empty_cancel() -> void:
	_confirm()
	await RealInput.press(self, host._buttons[0])
	assert_eq(response.value, 1)
	_number()
	host._number.get_line_edit().text = "999"
	host._accept_edit()
	assert_eq(response.value, 9)
	_name()
	host._accept_edit()
	assert_eq(response.value, 3, "空提交保留原名")
	assert_false(response.cancelled)
	_name()
	host._edit.text = "船長甲"
	host._accept_edit()
	assert_eq(response.text, "船長甲")
	_name()
	host.cancel()
	assert_true(response.cancelled)


func test_empty_views_cancel_without_mutating_state() -> void:
	var city: CityCommand = await input.city_input()
	assert_true(city.cancelled)
	assert_eq(city.action, &"unavailable", "缺视图必须与玩家取消分开，避免城市忙循环")
	assert_true((await input.sea_input()).cancelled)
	assert_true((await input.battle_input(BattleInputSpec.new())).cancelled)
	assert_true((await input.duel_input(DuelInputSpec.new())).cancelled)
	assert_true((await input.pick_on_map(MapPickSpec.new())).cancelled)


func test_wait_control_is_not_skipped_by_fast_forward_or_zero_speed() -> void:
	var text: FormattedText = FormattedText.new()
	text.text = "甲乙"
	var wait: TextControl = TextControl.new()
	wait.kind = TextControl.Kind.WAIT
	wait.at = 1
	wait.value = 182
	text.controls.append(wait)
	box.speed = 0
	box.set_process(false)
	_display(text)
	box.tick(0.0)
	assert_eq(box.rendered, "甲")
	assert_almost_eq(box.pending_wait, 10.0, 0.001)
	box.advance()
	box.tick(9.0)
	assert_eq(box.rendered, "甲")
	box.tick(1.0)
	assert_eq(box.rendered, "甲乙")
	box.advance()
	assert_false(box.active)


func _display(text: FormattedText) -> void:
	await box.present(text)


func test_input_registration_is_idempotent() -> void:
	GameInputActions.register()
	var count: int = InputMap.action_get_events(&"app_confirm").size()
	GameInputActions.register()
	assert_eq(InputMap.action_get_events(&"app_confirm").size(), count)


func after_each() -> void:
	await get_tree().process_frame
	await super.after_each()


func test_text_controls_clear_color_newline_position_and_unknown() -> void:
	var text: FormattedText = FormattedText.new()
	text.text = "甲乙丙"
	for row: Array in [
		[0, TextControl.Kind.COLOR, 0],
		[1, TextControl.Kind.NEWLINE, 0],
		[2, TextControl.Kind.CLEAR, 0],
		[2, TextControl.Kind.POSITION, 0],
		[2, TextControl.Kind.OTHER, 0]
	]:
		var control: TextControl = TextControl.new()
		control.at = row[0]
		control.kind = row[1]
		control.value = row[2]
		text.controls.append(control)
	box.speed = 0
	box.set_process(false)
	_display(text)
	box.tick(0.0)
	assert_eq(box.rendered, "丙")
	assert_eq(box._unknown, 1)
	box.advance()
	assert_false(box.active)


func test_wait_consumes_remainder_of_large_frame_instead_of_adding_frame_delay() -> void:
	var text: FormattedText = FormattedText.new()
	text.text = "甲乙"
	var control: TextControl = TextControl.new()
	control.at = 1
	control.kind = TextControl.Kind.WAIT
	control.value = 182
	text.controls.append(control)
	box.speed = 0
	box.set_process(false)
	_display(text)
	box.tick(10.1)
	assert_eq(box.rendered, "甲乙")
	assert_eq(box.pending_wait, 0.0)
	box.advance()
	assert_false(box.active)


class TimedCityView:
	extends CityViewBase
	var respond: Callable

	func request_input() -> CityCommand:
		respond.call()
		var command: CityCommand = CityCommand.new()
		command.action = &"step"
		command.value = 2
		return command


func test_view_command_reports_monotonic_wait_without_changing_action() -> void:
	var view: TimedCityView = TimedCityView.new()
	add_child_autofree(view)
	view.respond = func() -> void: micros = 1000000
	input.city_view = view
	var command: CityCommand = await input.city_input()
	assert_eq(command.wait_units, 18)
	assert_eq(command.action, &"step")
	assert_eq(command.value, 2)


func test_position_uses_rows_columns_and_overwrites_without_losing_colors() -> void:
	box.palette = [Color.BLACK, Color.RED, Color.BLUE]
	var text: FormattedText = FormattedText.new()
	text.text = "甲乙丙丁"
	for spec: Array in [
		[0, TextControl.Kind.COLOR, 1, 0],
		[1, TextControl.Kind.POSITION, 0, 3],
		[2, TextControl.Kind.COLOR, 2, 0],
		[2, TextControl.Kind.POSITION, 0, 0],
		[3, TextControl.Kind.POSITION, 2, 1]
	]:
		var control: TextControl = TextControl.new()
		control.at = spec[0]
		control.kind = spec[1]
		control.value = spec[2]
		control.metadata["column"] = spec[3]
		text.controls.append(control)
	box.speed = 0
	box.set_process(false)
	_display(text)
	box.tick(0.0)
	assert_eq(box.rendered, "丙  乙\n\n 丁")
	assert_eq(box._unknown, 0)
	box.advance()


func test_numeric_keyboard_enter_submits_focused_spinbox() -> void:
	_number()
	await get_tree().process_frame
	host._number.get_line_edit().text = "7"
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_ENTER
	key.physical_keycode = KEY_ENTER
	key.pressed = true
	Input.parse_input_event(key)
	await get_tree().process_frame
	key.pressed = false
	Input.parse_input_event(key)
	assert_not_null(response)
	if response != null:
		assert_eq(response.value, 7)
		assert_false(response.cancelled)


func test_numeric_controller_accept_submits_focused_spinbox() -> void:
	_number()
	await get_tree().process_frame
	host._number.get_line_edit().text = "8"
	var button: InputEventJoypadButton = InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_A
	button.pressed = true
	Input.parse_input_event(button)
	await get_tree().process_frame
	button.pressed = false
	Input.parse_input_event(button)
	assert_not_null(response)
	if response != null:
		assert_eq(response.value, 8)
		assert_false(response.cancelled)


## DEC-NAME-INPUT：直接文本输入；过滤控制字符与末尾全角空格，字库缺字拦下不提交。
func test_name_direct_input_filters_and_blocks_missing_glyphs() -> void:
	_name()
	assert_not_null(host._edit, "一开始就是文本输入框，没有选字格")
	host._edit.text = "甲\n乙　"
	host._accept_edit()
	assert_eq(response.text, "甲乙")
	assert_eq(response.value, 1)
	response = null
	_name()
	host._edit.text = "甲\ue000"
	host._accept_edit()
	assert_null(response, "缺字不提交")
	assert_eq(host.missing_glyphs("甲\ue000乙\ue000"), "\ue000")
	assert_eq(host._name_status.text, host.label(TextRef.ui("name.missing_glyph", ["\ue000"])))
	host.cancel()
	assert_true(response.cancelled)


## 新游戏引导（10-24）：预填并全选；没改就按空提交3；恢复默认填回预填值；返回为 cancelled+BACK。
func test_name_prefill_restore_and_back() -> void:
	var raw: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://content/text/ui/zh_hans.json")
	)
	host.text_service._packages = {"zh_Hans": raw["entries"]}
	var initial: TextRef = TextRef.ui("name.value", ["若昂"])
	_prefilled(initial)
	assert_eq(host._edit.text, "若昂")
	host._accept_edit()
	assert_eq(response.value, 3, "没改预填值不写自定义名")
	assert_eq(response.text, "")
	_prefilled(initial)
	host._edit.text = "甲"
	host._restore_name()
	assert_eq(host._edit.text, "若昂")
	host._edit.text = "乙"
	host._accept_edit()
	assert_eq(response.value, 1)
	assert_eq(response.text, "乙")
	_prefilled(initial)
	host._cancel_name()
	assert_true(response.cancelled)
	assert_eq(response.value, NewGameFlow.BACK)


func _prefilled(initial: TextRef) -> void:
	response = await input.input_name(TextRef.ui("new_game.name.0"), 6, initial)
