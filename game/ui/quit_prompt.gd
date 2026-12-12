# #207 Android 返回键（主导已定）：在最外层询问是否退出。
# 现代平台壳层面板，不经规则交互、不消耗随机；确认后由平台钩子先写挂起保护再退出。
# 主导 10-27：齿轮菜单的“返回标题画面”“退出游戏”、桌面关窗与 Cmd+Q 也用这个小窗；
# 按 L2 的 C 条画面居中、标题写问句、底部并排“是 / 否”。
class_name QuitPrompt
extends PanelContainer
signal answered(quit: bool)
signal ui_sound(kind: StringName)
## 这次在问什么：&"quit" 退出游戏，&"title" 返回标题画面（宿主按此处理“是”）。
var purpose: StringName = &"quit"
## RC-384：问句开着时，流程新开的菜单抢走过焦点的控件；答“否”后宿主把焦点还给它。
var stolen_focus: Control
var _title: Label
var _yes: Button
var _no: Button
var _area: Rect2 = Rect2()
var _blocker: Control
## 问句打开前正文框底是否显示（cover_text 记下，uncover_text 还原）。
var _text_panel_shown: bool = false
var _text_waited: bool = false


func _ready() -> void:
	var column: VBoxContainer = VBoxContainer.new()
	UiScale.control_constant(column, &"separation", 8)
	add_child(column)
	_title = Label.new()
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_title)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 丙级系统框（用户 2026-11-03“甲 金线深底”）：问句下一道金细线；焦点钮金底深棕字。
	_title.add_theme_font_override(&"font", UiSkinHd.font(true))
	_title.add_theme_color_override(&"font_color", UiSkinHd.CREAM)
	column.add_child(HdConfirmLayout.rule(UiScale.factor / 1.5))
	UiScale.control_constant(column, &"separation", 16)
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	UiScale.control_constant(row, &"separation", 32)
	column.add_child(row)
	_yes = Button.new()
	_yes.name = "Yes"
	_no = Button.new()
	_no.name = "No"
	for button: Button in [_yes, _no]:
		UiSkinHd.style_back(button, UiScale.factor)
		UiScale.touch_minimum(button, Vector2(120, 44))
		button.focus_entered.connect(func() -> void: ui_sound.emit(&"cursor"))
		row.add_child(button)
	# 焦点在哪个钮哪个金底（用户 11-19 定），默认焦点在“否”。
	var pair: Array[Button] = [_yes, _no]
	UiSkinHd.style_choices_by_focus(pair, UiScale.factor)
	_yes.pressed.connect(_answer.bind(true))
	_no.pressed.connect(_answer.bind(false))
	minimum_size_changed.connect(_hug)
	get_viewport().gui_focus_changed.connect(_keep_focus)
	hide()


## question 为空时问“要退出游戏吗？”；返回标题等传自己的问句。
func open(text: TextService, question: TextRef = null) -> void:
	_title.text = text.plain(question if question != null else TextRef.ui("app.quit_prompt"))
	_yes.text = text.plain(TextRef.ui("common.yes"))
	_no.text = text.plain(TextRef.ui("common.no"))
	_block_below()
	stolen_focus = null
	show()
	# 默认停在“否”，误按确认不会直接退出。
	_no.grab_focus()


## RC-299：小窗是模态的。宿主重建后挂到小窗后面的选项区会先接到点击、悬停还会抢走焦点。
## 打开时把自己挪到同级最后，身后垫一层全屏透明挡板吃掉小窗外的点击；挡板上右键等于“否”。
func _block_below() -> void:
	var host: Node = get_parent()
	if host == null:
		return
	if not is_instance_valid(_blocker):
		_blocker = Control.new()
		_blocker.name = String(name) + "Blocker"
		_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
		_blocker.gui_input.connect(_blocker_input)
		host.add_child(_blocker)
		visibility_changed.connect(func() -> void: _blocker.visible = visible)
	elif _blocker.get_parent() != host:
		_blocker.reparent(host, false)
	# 鼠标拾取时 top_level 控件先于普通控件：挡板与小窗同为或同不为 top_level，才按节点顺序让小窗在上
	# （#1305 复验：协调器的退出小窗不是 top_level，被 top_level 挡板盖住，触屏点“否”落空）。
	_blocker.top_level = top_level
	var screen: Rect2 = get_viewport().get_visible_rect()
	_blocker.global_position = screen.position
	_blocker.size = screen.size
	_blocker.show()
	host.move_child(_blocker, -1)
	host.move_child(self, -1)


func _blocker_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT:
		_answer(false)
	_blocker.accept_event()


func fit_area(area: Rect2) -> void:
	var width: float = minf(UiScale.px(480), area.size.x - UiScale.px(32))
	# 自动换行的问句在首次打开时还没有宽度，会按逐字换行算出很高的最小尺寸；先给定换行宽度。
	_title.custom_minimum_size = Vector2(width - UiScale.px(48), 0)
	reset_size()
	size = Vector2(width, 0)
	reset_size()
	size.x = maxf(size.x, width)
	_area = area
	_hug.call_deferred()
	position = area.position + (area.size - size) * 0.5


## RC-114：首次摆放时问句尚未排版，reset_size 按逐字换行得出很高的尺寸，之后容器不会自己缩回，
## 小窗就占满大半屏、下面一大块空白。问句排好版后按内容最小高度收紧，再重新居中。
func _hug() -> void:
	if not _area.has_area() or not is_inside_tree():
		return
	var height: float = get_combined_minimum_size().y
	if is_equal_approx(size.y, height):
		return
	size = Vector2(size.x, height)
	position = _area.position + (_area.size - size) * 0.5


## RC-384：下层菜单被流程新打开时会取焦点，下一帧拿回来，键盘手柄才一直归问句。
func _keep_focus(control: Control) -> void:
	if not is_visible_in_tree() or is_ancestor_of(control):
		return
	# 同在模态层的（另一个问句、画廊）不争，否则互抢没完。
	if control.get_canvas_layer_node() == get_canvas_layer_node():
		return
	stolen_focus = control
	if not get_tree().process_frame.is_connected(_take_focus_back):
		get_tree().process_frame.connect(_take_focus_back, CONNECT_ONE_SHOT)


func _take_focus_back() -> void:
	if is_visible_in_tree():
		_no.grab_focus()


## 问句期间停用正文框。RC-257：设施画面在问句下保持原样（对白框在就连字一起留着）；
## RC-338（RC13）：齿轮→返回标题时设施对白框底已经不画（设置面板开着时刷过），正文框若还显示，问候就脱离框
## 浮在场景上——这时正文跟着框一起收起。
func cover_text(box: GameTextBox, view: FacilityView) -> void:
	_text_panel_shown = box._panel.visible
	_text_waited = box.hold.waits(box.active)
	box.hold.take(box, &"prompt")
	if view != null and view.visible and not view.dialogue.visible:
		box._panel.hide()


## 问句答“否”后还原正文框：期间没变化的，框底显隐回到打开前；期间新出或收掉的正文按现状。
func uncover_text(box: GameTextBox) -> void:
	box.hold.release(box, &"prompt")
	var waits: bool = box.hold.waits(box.active)
	box._panel.visible = _text_panel_shown if waits == _text_waited else waits


func yes_button() -> Button:
	return _yes


func no_button() -> Button:
	return _no


func _answer(quit: bool) -> void:
	if not visible:
		return
	ui_sound.emit(&"confirm" if quit else &"cancel")
	hide()
	answered.emit(quit)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		# 映射须先于 BaseButton 原生 ui_accept；否则旧 Enter/Space 会在未处理阶段前回答。
		_unhandled_input(event)
		for action: StringName in [
			&"ui_accept", &"ui_cancel", &"ui_up", &"ui_down", &"ui_left", &"ui_right"
		]:
			# 这里拦截的是引擎原生 GUI 匹配，故保留其非精确修饰键口径。
			if event.is_action(action):
				get_viewport().set_input_as_handled()
				return


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if GameInputActions.pressed(event, &"app_cancel"):
		_answer(false)
	elif GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		var focus: Control = get_viewport().gui_get_focus_owner()
		if focus is Button and is_ancestor_of(focus):
			(focus as Button).pressed.emit()
	elif [&"app_up", &"app_down", &"app_left", &"app_right"].any(
		func(action: StringName) -> bool: return GameInputActions.pressed(event, action)
	):
		(_yes if get_viewport().gui_get_focus_owner() == _no else _no).grab_focus()
	else:
		return
	get_viewport().set_input_as_handled()
