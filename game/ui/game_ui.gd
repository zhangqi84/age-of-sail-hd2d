# PR-2：常驻UI宿主，规则域/禁用状态只取MenuSpec及输入参数。
class_name GameUi
extends CanvasLayer
signal menu_requested(menu: MenuSpec)
signal answered(choice: Choice)
signal device_changed(device: StringName)
signal ui_sound(kind: StringName)
## #207：功能菜单里的“设置”入口；只打开现代偏好面板，不回答菜单、不进规则。
signal preferences_requested
## #220：标题菜单的“回想”入口；只打开回想画廊，不回答菜单、不改变原版选项编号。
signal gallery_requested

## 附加“设置”入口的菜单：标题与海上功能菜单（中文267BD）。原版选项不变，入口追加在末尾。
const PREFERENCE_MENUS: Array[StringName] = [&"app.title", &"app.sea_options"]
## 附加“回想”入口的菜单：只有标题菜单（#220）。入口追加在原版选项之后。
const GALLERY_MENUS: Array[StringName] = [&"app.title"]

var facility_view: FacilityView
var reference_resolver: Callable
var text_service: TextService
var layout: StringName = &"classic"
var hold: InputHold = InputHold.new()
var active: bool = false:
	set(value):
		active = hold.filter(value)
		if not active and is_instance_valid(_frame_scroll):
			_frame_scroll.reset_pointer()
## 当前菜单的 MenuSpec.id；确认、数字、姓名输入时为空。
var menu_id: StringName = &""
## HD 标题画面的齿轮（PreferenceGear），只在标题菜单时注入，可用上下键选到。
var title_extra: Button
var avoid_rect: Rect2
## #209：组合根注入；移动端用它弹系统软键盘，桌面行为不变。
var platform: PlatformServices
## APP-5：HD 选主角画面，宿主注入；没注入时选主角仍是文字菜单。
var hero_select: HeroSelectView
## HD 整屏视图（§6.14 航海日志、§6.6.1 造船单件、RC-155 水手分配）；收到菜单与输入先逐个问接不接管（_screens）。
var voyage_log: VoyageLogView = VoyageLogView.new()
var sea_chart: SeaChartView = SeaChartView.new()
var ship_detail: ShipDetailView = ShipDetailView.new()
var confirm_card: ConfirmCardView = ConfirmCardView.new()
var sea_encounter: SeaEncounterView = SeaEncounterView.new()
var sea_landing: SeaLandingView = SeaLandingView.new()
var duel_challenge: HdDuelChallengeView = HdDuelChallengeView.new()
var trade_desk: TradeDeskView = TradeDeskView.new()
var info_dossier: InfoDossierView = InfoDossierView.new()
var loot_desk: LootDeskView = LootDeskView.new()
var item_bag: ItemBagView = ItemBagView.new()
var crew_assign: CrewAssignView = CrewAssignView.new()
var _root: Control
var _panel: PanelContainer
var _scroll: ScrollContainer
var _list: VBoxContainer
var _title: Label
var _hint: Label
var _buttons: Array[Button] = []
var _cancel: bool = true
var _edit: LineEdit
var _number: SpinBox
var _max_chars: int = 0
var _kind: StringName
var _device: StringName = &"keyboard"
var _pad_layout: StringName = &"xbox"
var _settings_button: Button
var _gallery_button: Button
var _name_status: Label
## 姓名输入的预填值（已按格数截断、去掉空白）；“恢复默认”填回它。
var _name_default: String = ""
var _table_panel: ListPanel
var _slot_list: SaveSlotList
var _text_input_open: bool = false
var _facility_back: Button
var _menu_column: VBoxContainer
var _confirm_pending: Button
var _rivet_up: FacilityScrollHint
var _rivet_down: FacilityScrollHint
var _frame_scroll: FrameScrollController
@onready var navigation: MenuNavigation = MenuNavigation.new()


func _ready() -> void:
	layer = 10
	add_child(navigation)
	GameInputActions.register()
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	facility_view = FacilityView.new()
	facility_view.heading_formatter = label
	_root.add_child(facility_view)
	for screen: UiScreen in _screens():
		screen.host = self
		_root.add_child(screen)
	facility_view.settings_requested.connect(preferences_requested.emit)
	_panel = PanelContainer.new()
	_root.add_child(_panel)
	_list = VBoxContainer.new()
	UiScale.control_constant(_list, &"separation", 8)
	_scroll = ScrollContainer.new()
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_menu_column = VBoxContainer.new()
	UiScale.control_constant(_menu_column, &"separation", 8)
	_panel.add_child(_menu_column)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_menu_column.add_child(_scroll)
	_scroll.add_child(_list)
	_scroll.get_v_scroll_bar().value_changed.connect(_refresh_whole_rows, CONNECT_DEFERRED)
	_scroll.resized.connect(_refresh_whole_rows, CONNECT_DEFERRED)
	_list.resized.connect(_refresh_whole_rows, CONNECT_DEFERRED)
	_scroll.resized.connect(_reveal_layout_focus, CONNECT_DEFERRED)
	_list.resized.connect(_reveal_layout_focus, CONNECT_DEFERRED)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel.hide()
	_frame_scroll = FrameScrollController.new()
	_panel.add_child(_frame_scroll)
	_frame_scroll.bind(_scroll, _list, _panel, ArtResolver.new(), _scroll_allowed)
	_frame_scroll.set_process_input(false)
	_rivet_up = _frame_scroll.up
	_rivet_down = _frame_scroll.down
	get_viewport().size_changed.connect(_layout)


func label(ref: TextRef) -> String:
	return format_text(ref).text if text_service != null else String(ref.id)


func format_text(ref: TextRef) -> FormattedText:
	var displayed: TextRef = reference_resolver.call(ref) if reference_resolver.is_valid() else ref
	return text_service.format(displayed)


func _begin(kind: StringName, title: String, cancellable: bool) -> void:
	HdNumberGhost.keep_for(self, kind)
	_confirm_pending = null
	for screen: UiScreen in _screens():
		screen.visible = screen.visible and screen.keeps_for(kind)
	if is_instance_valid(_facility_back) and _facility_back.get_parent() != _list:
		_facility_back.get_parent().remove_child(_facility_back)
		_facility_back.queue_free()
	_facility_back = null
	UiSkinHd.drop_title(_title, _menu_column)
	_frame_scroll.reset_pointer()
	_rivet_up.hide()
	_rivet_down.hide()
	_scroll.custom_minimum_size.y = 0
	_scroll.remove_theme_stylebox_override(&"panel")
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.follow_focus = kind != &"menu"
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_edit = null
	_name_status = null
	_slot_list = null
	_table_panel = null
	_number = null
	_settings_button = null
	_gallery_button = null
	menu_id = &""
	_kind = kind
	_cancel = cancellable
	active = true
	_title = Label.new()
	_title.text = title
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(_title)
	PromptPanel.bind(self, _title, kind)
	_panel.show()
	_layout()


func _button(
	caption: String, value: int, enabled: bool = true, callback: Callable = Callable()
) -> Button:
	var button: Button = Button.new()
	button.text = caption
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.disabled = not enabled
	button.focus_entered.connect(func() -> void: ui_sound.emit(&"cursor"))
	if is_instance_valid(_table_panel) or _kind == &"pick":
		MenuFocus.follow_pointer(button)
	UiScale.touch_minimum(button)
	if callback.is_valid():
		button.pressed.connect(callback)
	else:
		button.pressed.connect(func() -> void: submit(Choice.answer(value)))
	_list.add_child(button)
	_buttons.append(button)
	return button


func _finish_build() -> void:
	if _cancel and not HdConfirmLayout.applies(self):
		var back: Button = Button.new()
		back.text = label(TextRef.ui("common.back"))
		UiScale.touch_minimum(back)
		back.pressed.connect(cancel)
		if not _scroll_allowed() and _kind in [&"menu", &"pick"]:
			MenuFocus.follow_pointer(back)
		_list.add_child(back)
		if (
			facility_view.visible
			or String(menu_id).begins_with("facility.")
			or _kind == &"number"  # #698：设施外数量框的“返回”也与“确认”并排成带框按钮
			or is_instance_valid(_table_panel)
			or is_instance_valid(_slot_list)
		):
			_facility_back = back
	if (
		(facility_view.visible and _kind == &"menu")
		or is_instance_valid(_table_panel)
		or is_instance_valid(_slot_list)
	):
		if is_instance_valid(_facility_back):
			_facility_back.reparent(_menu_column)
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(_hint)
	_update_hint()
	HdConfirmLayout.focus_default(self)
	_layout.call_deferred()
	_refresh_whole_rows.call_deferred()


func choose(menu: MenuSpec) -> Choice:
	menu_requested.emit(menu)
	var kind: StringName = &"confirm" if menu is ConfirmCardSpec else HdPickList.kind_of(menu)
	_begin(kind, label(menu.title) if menu.title != null else "", menu.cancellable)
	menu_id = menu.id
	for screen: UiScreen in _screens():
		if screen.present(menu):
			_panel.hide()
			return await answered
	if menu is SaveMenuSpec:
		_slot_list = SaveSlotList.new()
		_list.add_child(_slot_list)
		_slot_list.answered.connect(submit)
		_slot_list.build(menu as SaveMenuSpec, label)
		_finish_build()
		return await answered
	if menu is InfoPanelSpec:
		var info: InfoWindow = InfoWindow.new()
		_table_panel = info
		_list.add_child(info)
		info.answered.connect(submit)
		info.build_info(menu as InfoPanelSpec, label)
		HdSubPanel.ink_steppers(self)
	elif menu is TableMenuSpec:
		_table_panel = ItemPicker.new() if menu is ItemMenuSpec else ListPanel.new()
		_list.add_child(_table_panel)
		_table_panel.answered.connect(submit)
		_table_panel.build(menu as TableMenuSpec, label)
	if _table_panel == null or (menu is InfoPanelSpec and not menu.cancellable):
		for option: MenuOption in InfoWindow.buttons_of(menu):
			var shown: Button = _button(label(option.label), option.value, option.enabled)
			DisabledHint.watch(shown, option, self)
	if menu.id in GALLERY_MENUS:
		_gallery_button = _button(
			label(TextRef.ui("gallery.menu_entry")), -1, true, gallery_requested.emit
		)
	if menu.id in PREFERENCE_MENUS:
		_settings_button = _button(
			label(TextRef.ui("preferences.menu_entry")), -1, true, preferences_requested.emit
		)
	MenuFocus.finish(self, menu)
	return await answered


func confirm(question: TextRef) -> Choice:
	var displayed: TextRef = (
		reference_resolver.call(question)
		if reference_resolver.is_valid()
		else SeaPresentationRefs.resolve(question)
	)
	var title: String = (
		text_service.plain(displayed) if text_service != null else String(displayed.id)
	)
	_begin(&"confirm", title, true)
	if is_instance_valid(hero_select) and hero_select.ask(question):
		_panel.hide()
		return await answered
	var allowed: bool = HdConfirmLayout.answer_allowed(displayed)
	_button(label(TextRef.ui("common.yes")), 1, allowed)
	_button(label(TextRef.ui("common.no")), 0)
	_finish_build()
	return await answered


func input_number(prompt: TextRef, minimum: int, maximum: int) -> Choice:
	_begin(&"number", label(prompt), true)
	_number = SpinBox.new()
	_number.min_value = minimum
	_number.max_value = maximum
	_number.get_line_edit().text_submitted.connect(
		func(_value: String) -> void:
			# 提交会同步打开下一菜单；先吃掉当前Enter，避免穿透成第二次回答。
			get_viewport().set_input_as_handled()
			_accept_edit()
	)
	_number.value = HdNumberInput.take_initial(minimum, maximum)
	UiScale.touch_minimum(_number)
	_list.add_child(_number)
	var art: ArtResolver = HdNumberInput.art_for(facility_view)
	var scale: float = HdNumberInput.scale_for(facility_view)
	if art != null:
		HdNumberInput.build(_list, _number, art, scale)
	else:
		HdNumberInput.plain_steps(self)
	NumberCap.attach(_list, _number, label, _layout)
	var accept: Button = _button(label(TextRef.ui("common.confirm")), 0, true, _accept_edit)
	_finish_build()
	if art != null:
		HdNumberInput.pair(_list, accept, _facility_back, scale)
	NameText.focus(_number.get_line_edit())
	return await answered


## DEC-NAME-INPUT（10-23）：系统文本输入代替原版选字格，上限照旧、缺字拦下；新游戏引导（10-24）预填当前名字并全选，“恢复默认”填回，“返回”回上一步，手柄焦点在“确认”。
func input_name(prompt: TextRef, capacity: int, initial: TextRef = null) -> Choice:
	_begin(&"name", label(prompt), false)
	if is_instance_valid(hero_select) and hero_select.answer_name():
		return await answered
	_max_chars = capacity
	_name_default = "" if initial == null else NameText.trim(label(initial)).left(capacity)
	_build_name_edit(_name_default)
	if platform != null and platform.supports_text_input():
		_use_soft_keyboard.call_deferred()
	return await answered


func _build_name_edit(initial: String) -> void:
	_edit = LineEdit.new()
	_edit.text = initial
	_edit.max_length = _max_chars
	UiScale.touch_minimum(_edit)
	_edit.text_changed.connect(_filter_name)
	_edit.text_submitted.connect(
		func(_value: String) -> void:
			# 提交会同步打开下一菜单；先吃掉当前Enter，避免穿透成第二次回答。
			get_viewport().set_input_as_handled()
			_accept_edit()
	)
	_list.add_child(_edit)
	_name_status = Label.new()
	_name_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name_status.text = label(TextRef.ui("name.direct_hint", [_max_chars]))
	_list.add_child(_name_status)
	var accept: Button = _button(label(TextRef.ui("common.confirm")), 0, true, _accept_edit)
	_button(label(TextRef.ui("name.restore")), 0, true, _restore_name)
	_button(label(TextRef.ui("name.back")), 0, true, _cancel_name)
	_layout.call_deferred()
	if _device == &"controller":
		accept.grab_focus()
	else:
		NameText.focus(_edit, true)


func _restore_name() -> void:
	if _edit == null:
		return
	_edit.text = _name_default
	_name_status.text = label(TextRef.ui("name.direct_hint", [_max_chars]))
	NameText.focus(_edit, true)


## #209：系统软键盘输入姓名（CONTRACT 19异步）；取消或空串时留在界面内输入框。
func _use_soft_keyboard() -> void:
	if _text_input_open or _edit == null:
		return
	var edit: LineEdit = _edit
	_text_input_open = true
	var captions: PackedStringArray = [
		_title.text if is_instance_valid(_title) else "",
		label(TextRef.ui("common.confirm")),
		label(TextRef.ui("name.back")),
	]
	var text: String = await platform.show_text_input(edit.text, _max_chars, captions)
	_text_input_open = false
	# 等待期间可能已退出或换成别的输入；旧结果不得回答新请求。
	if not active or _kind != &"name" or _edit != edit:
		return
	var trimmed: String = NameText.trim(NameText.printable(text).left(_max_chars))
	if trimmed.is_empty():
		NameText.focus(edit)
		return
	edit.text = trimmed
	_accept_edit()


## 名字里字库没有的字（HD 字体与正文主题字体都要能显示，含后备字体），按出现顺序去重。
func missing_glyphs(value: String) -> String:
	var fonts: Array[Font] = [UiSkinHd.font()]
	if _root.theme != null and _root.theme.default_font != null:
		fonts.append(_root.theme.default_font)
	return NameText.missing(value, fonts)


## “返回”与 Esc/B：cancelled 且 value 为 NewGameFlow.BACK；其他调用方只看 cancelled，仍按取消处理。
func _cancel_name() -> void:
	var answer: Choice = Choice.answer(NewGameFlow.BACK)
	answer.cancelled = true
	submit(answer)


func _filter_name(value: String) -> void:
	var filtered: String = NameText.printable(value)
	if filtered != value:
		_edit.text = filtered.left(_max_chars)
		_edit.caret_column = _edit.text.length()


func _accept_edit() -> void:
	if _kind == &"number" and _number != null:
		_number.apply()
		submit(Choice.answer(int(clampf(_number.value, _number.min_value, _number.max_value))))
	elif _kind == &"name" and _edit != null:
		_filter_name(_edit.text)
		var trimmed: String = NameText.trim(_edit.text)
		var missing: String = missing_glyphs(trimmed)
		if not missing.is_empty():
			_name_status.text = label(TextRef.ui("name.missing_glyph", [missing]))
			NameText.focus(_edit)
			return
		# 没改预填值就按空提交（3），不把原版姓名文本写成自定义名。
		if trimmed == _name_default:
			trimmed = ""
		var answer: Choice = Choice.answer(3 if trimmed.is_empty() else 1)
		answer.text = trimmed
		submit(answer)


func submit(choice: Choice) -> void:
	if not active:
		return
	ui_sound.emit(&"cancel" if choice.cancelled else &"confirm")
	if not choice.cancelled:
		HdNumberGhost.capture(self, choice.value)
	active = false
	_panel.hide()
	SeaSubPanel.leaf_closed(self)  # RC-337
	for screen: UiScreen in _screens():
		screen.visible = screen.visible and screen.lingers(choice)
	_rivet_up.hide()
	_rivet_down.hide()
	answered.emit(choice)


func cancel() -> void:
	if active and _kind == &"name":
		_cancel_name()
		return
	if not _cancel:
		ui_sound.emit(&"reject")
		return
	submit(Choice.cancel())


## 右键各层统一为“返回”（P0 鼠标验收）：在原生 GUI 之前处理，不被按钮、表格吃掉；打开的画面先处理。
func _right_click_back(event: InputEvent) -> bool:
	if not (active and NameText.back_event(_kind, event)):
		return false
	get_viewport().set_input_as_handled()
	for screen: UiScreen in _screens():
		if screen.visible and screen.handle_input(event):
			return true
	cancel()
	return true


func _input(event: InputEvent) -> void:
	_track_device(event)
	if _mapped_menu_key(event):
		# 映射键在转发整行事件前就被消费，静止鼠标不能立刻抢回焦点。
		_frame_scroll.hold_hover()
		get_viewport().set_input_as_handled()
		return
	if _facility_touch(event):
		get_viewport().set_input_as_handled()
		return
	if _right_click_back(event):
		return
	# 在原生Button.gui_input之前拦住不可见焦点行；按下和松开都不能穿透ui_accept。
	if active and _kind == &"menu" and not event is InputEventMouseButton:
		var focus: Button = get_viewport().gui_get_focus_owner() as Button
		if (
			GameInputActions.matches(event, &"app_confirm")
			and is_instance_valid(focus)
			and focus.get_parent() == _list
			and (_confirm_pending == focus or not _whole_button_visible(focus))
		):
			get_viewport().set_input_as_handled()
			if GameInputActions.pressed(event, &"app_confirm"):
				_confirm_button(focus)
			return
	if (
		active
		and is_instance_valid(_table_panel)
		and (event is InputEventScreenTouch or event is InputEventMouseButton)
		and _table_panel.handle_event(event)
	):
		get_viewport().set_input_as_handled()
		return
	if _text_input_open:
		# 软键盘覆盖层持有焦点；界面快捷键不得截走输入。
		return
	# #137设备走查：数字输入保留原步长/上下限，手柄左右执行与触屏±相同的调整；APP-8 大步进见 NumberPadInput。
	if active and _kind == &"number" and _number != null and NumberPadInput.handle(event, _number):
		get_viewport().set_input_as_handled()
	# ACC-M13-INPUT-C04：表格与存档列表的上下移动先于引擎焦点导航，越过页首/页末时翻页跟随焦点。
	if (
		active
		and (
			GameInputActions.pressed(event, &"app_up", true)
			or GameInputActions.pressed(event, &"app_down", true)
		)
	):
		if (
			(is_instance_valid(_table_panel) and _table_panel.handle_event(event))
			or (is_instance_valid(_slot_list) and _slot_list.handle_event(event))
		):
			get_viewport().set_input_as_handled()


func _track_device(event: InputEvent) -> void:
	# 返回键合成的 InputEventAction 不代表换了设备，提示保持不变。
	var device: StringName = _device if event is InputEventAction else &"keyboard"
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		device = &"controller"
		var pad: StringName = PlatformServices.layout_for_joy_name(Input.get_joy_name(event.device))
		if pad != _pad_layout:
			_pad_layout = pad
			_update_hint()
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		device = &"touch"
	elif event is InputEventMouse:
		device = &"mouse"
	if _device != device:
		_device = device
		device_changed.emit(device)
		_update_hint()


## #298：在原生Button之前消费映射动作，旧ui_accept不能绕过偏好改键。
func _mapped_menu_key(event: InputEvent) -> bool:
	if (
		not active
		or _kind not in [&"menu", &"confirm", &"pick"]
		or event is InputEventMouse
		or event is InputEventScreenTouch
		or event is InputEventScreenDrag
	):
		return false
	for action: StringName in GameInputActions.MENU_KEYS:
		if GameInputActions.pressed(event, action, true):
			if not ConfirmHold.holds(self, event):
				_unhandled_input(event)
			return true
	return (GameInputActions.MENU_KEYS + GameInputActions.ENGINE_MENU_KEYS).any(
		func(action: StringName) -> bool: return GameInputActions.matches(event, action)
	)


func _screens() -> Array[UiScreen]:
	var result: Array[UiScreen] = [voyage_log, sea_chart, ship_detail, crew_assign, duel_challenge]
	result.append_array([confirm_card, trade_desk, info_dossier, loot_desk, hero_select])
	result.append_array([item_bag, sea_encounter, sea_landing] + A3Screens.of(self).all())
	return result.filter(func(screen: UiScreen) -> bool: return is_instance_valid(screen))


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	for screen: UiScreen in _screens():
		if screen.visible and screen.handle_input(event):
			get_viewport().set_input_as_handled()
			return
	if is_instance_valid(_table_panel) and _table_panel.handle_event(event):
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(_slot_list) and _slot_list.handle_event(event):
		get_viewport().set_input_as_handled()
		return
	if GameInputActions.pressed(event, &"app_cancel"):
		cancel()
		get_viewport().set_input_as_handled()
	elif GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		if _kind in [&"name", &"number"]:
			_accept_edit()
		else:
			var focus: Control = get_viewport().gui_get_focus_owner()
			if focus is Button:
				_confirm_button(focus as Button)
		get_viewport().set_input_as_handled()
	elif (
		GameInputActions.pressed(event, &"app_up", true)
		or GameInputActions.pressed(event, &"app_down", true)
		or HdConfirmLayout.side_step(self, event)
	):
		var back: bool = GameInputActions.pressed(event, &"app_up", true)
		back = back or GameInputActions.matches(event, &"app_left")
		var available: Array[Button] = []
		for button: Button in _buttons:
			if not button.disabled or button.has_meta(&"lock_hint"):
				available.append(button)
		for extra: Button in [_facility_back if facility_view.visible else null, title_extra]:
			if is_instance_valid(extra):
				available.append(extra)
		if not available.is_empty():
			var index: int = available.find(get_viewport().gui_get_focus_owner())
			index = posmod(index + (-1 if back else 1), available.size())
			available[index].grab_focus()
		get_viewport().set_input_as_handled()


func _update_hint() -> void:
	if is_instance_valid(_hint):
		_hint.text = label(TextRef.ui(hint_key()))
		var pad: String = ""
		if _kind == &"number" and _device == &"controller":
			pad = label(TextRef.ui("input.number_" + String(_pad_layout), [number_big_step()]))
			_hint.text += "\n" + pad
		elif _kind == &"number":
			pad = label(TextRef.ui("number.hint", [number_big_step()]))
		HdNumberInput.pad_hint(_list, pad)


## APP-8：手柄数字输入的大步进，供提示与测试读取。
func number_big_step() -> int:
	return NumberPadInput.big_step(_number)


## 当前输入设备对应的提示键；手柄按 Input.get_joy_name 识别的标识区分按键名。
func hint_key() -> String:
	var pad: bool = _device == &"controller"
	return "input." + ("controller_" + String(_pad_layout) if pad else String(_device))


func pad_layout() -> StringName:
	return _pad_layout


func current_device() -> StringName:
	return _device


func _layout() -> void:
	if not is_instance_valid(_panel):
		return
	PanelFit.reset(_panel)  # RC-452：先撤销上次的等比缩小，各版式按原倍率重排。
	if HdConfirmLayout.fit(self):
		return
	if is_instance_valid(_table_panel) or is_instance_valid(_slot_list):
		# _begin可先经过设施命令布局；复合内容不能沿用其单行固定高度。
		_scroll.custom_minimum_size.y = 0
		_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		# 只有纯内层内容才移除重复边栏；根级情报选项/现代入口仍需自己的箭头空间。
		if _buttons.is_empty():
			_scroll.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
		else:
			_scroll.remove_theme_stylebox_override(&"panel")
	if is_instance_valid(facility_view) and facility_view.visible:
		var sub: bool = not FacilityChrome.root_like(menu_id, facility_view.facility)
		facility_view.current_menu = menu_id
		HdNumberGhost.release_port(self)  # RC-291：港内子菜单快照不跟进设施
		facility_view.set_submenu(sub)
		var area: Rect2 = facility_view.menu_area(sub)
		var plain: bool = (
			_kind == &"menu"
			and not is_instance_valid(_table_panel)
			and not is_instance_valid(_slot_list)
		)
		var back: bool = plain and is_instance_valid(_facility_back)
		if back and _facility_back.get_parent() != _menu_column:
			# 可先choose、后投影设施；要在定密度前迁出列表，“返回”才按带框按钮定样式。
			_facility_back.reparent(_menu_column)
			_facility_back.modulate = _facility_back.get_meta(&"whole_row_color", Color.WHITE)
		_fit_facility_density(area)
		_panel.position = area.position
		if is_instance_valid(_title):
			# 菜单标题与状态条重复；确认问题和输入提示仍是唯一的动作说明。
			_title.visible = _kind != &"menu"
			HdMenuLayout.facility_title(self)
		HdMenuLayout.hide_hint(self)
		if plain:
			if back:
				# F2：先经海上版式布局时返回会被 hide_back 收起，设施里始终显示。
				_facility_back.visible = true
			_fit_facility_rows(area)
			return
		_panel.size = Vector2(
			area.size.x,
			minf(
				area.size.y,
				(
					_list.get_combined_minimum_size().y
					+ _panel.get_theme_stylebox(&"panel").get_minimum_size().y
				)
			)
		)
		_panel.position = HdNumberGhost.beside(self, _panel.position)
		HdNumberInput.fit(self)
		if is_instance_valid(_table_panel) or is_instance_valid(_slot_list):
			_panel.size = TableLayout.facility_size(self, area)
			TableLayout.fit_rows(self)
		return
	_rivet_up.hide()
	_rivet_down.hide()
	if HdMenuLayout.fit(self):
		return
	var city_menu: bool = (
		String(menu_id).begins_with("city.sidebar.")
		or String(menu_id).begins_with("fleet.captain.")
		or String(menu_id).begins_with("fleet.post")
		or String(menu_id).begins_with("fleet.crew.")
	)
	if city_menu:
		_fit_facility_density(Rect2())
	else:
		_panel.theme = null
		UiScale.control_constant(_list, &"separation", 8)
		UiScale.control_constant(_menu_column, &"separation", 8)
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	var width: float = maxf(
		44.0, minf(safe.size.x - UiScale.px(32), UiScale.px(360 if city_menu else 560))
	)
	# 双分页触点在高DPI窄窗中可能宽于设计值，按实际最小宽居中，保留物理热区。
	width = minf(safe.size.x, maxf(width, _panel.get_combined_minimum_size().x))
	_panel.position = (
		safe.position
		+ Vector2(
			(safe.size.x - width) * 0.5,
			maxf(
				UiScale.target() + UiScale.px(24),
				UiScale.px(36) if layout == &"modern" else safe.size.y * 0.12
			)
		)
	)
	var height: float = maxf(44.0, safe.end.y - _panel.position.y - UiScale.px(24))
	if is_instance_valid(_table_panel):
		var rect: Rect2 = TableLayout.place(
			self, Rect2(_panel.position, Vector2(width, height)), safe
		)
		_panel.position = rect.position
		height = rect.size.y
	elif _kind == &"confirm":
		height = minf(height, UiScale.px(200))
		if (
			avoid_rect.has_area()
			and Rect2(_panel.position, Vector2(width, height)).intersects(avoid_rect)
		):
			_panel.position.y = safe.position.y + UiScale.px(16)
			height = maxf(
				44, minf(height, avoid_rect.position.y - _panel.position.y - UiScale.px(16))
			)
	if city_menu or _kind == &"number":  # #698：数量小窗按内容收高，不留大片空白
		height = minf(height, HdMenuLayout.fit_height(self))
	_panel.size = Vector2(width, height)
	HdNumberInput.fit(self)
	if is_instance_valid(_table_panel) or is_instance_valid(_slot_list):
		TableLayout.fit_rows(self)


## #290更正：设施68px行、48px可视框、20px正文；物理热区下限独立保留。
func _fit_facility_density(_area: Rect2) -> void:
	var base: Theme = _root.theme
	if base == null:
		return
	var scale: float = facility_view.layout_scale() if facility_view.visible else UiScale.factor
	var composite: bool = is_instance_valid(_table_panel) or is_instance_valid(_slot_list)
	# 主题工厂已缓存两种版式；每次查询可正确观察同一基础主题的原地修改。
	_panel.theme = UiSkin.facility_theme(base, scale, not facility_view.visible)
	_list.add_theme_constant_override(&"separation", 0)
	_menu_column.add_theme_constant_override(&"separation", 0)
	for child: Node in _list.get_children():
		if child is Button:
			var button: Button = child as Button
			# F1：与确认稿一致，两字命令名不加字距（首次与再次打开同一版式）。
			button.text = UiSkinHd.tighten(button.text)
			button.custom_minimum_size.y = (
				maxf(
					FrameScrollController.row_pitch(_facility_pitch(), scale),
					44 * UiScale.device_factor if composite else 0.0
				)
				if facility_view.visible
				else ceilf(maxf(44 * scale, 44 * UiScale.device_factor))
			)
			button.add_theme_font_size_override(
				&"font_size",
				ceili(
					maxf(
						(UiSkinHd.facility_font() if facility_view.visible else 16.0) * scale,
						12 * UiScale.device_factor
					)
				)
			)
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			if facility_view.visible:
				# mod长标签省略显示但保留原文/选择值，不能把一行撑成任意高度。
				button.autowrap_mode = TextServer.AUTOWRAP_OFF
				button.clip_text = true
				UiSkinHd.clip_tooltip(button)
				UiSkinHd.dress_row(button, menu_id, facility_view._art)
	if is_instance_valid(_facility_back) and _facility_back.get_parent() != _list:
		_facility_back.custom_minimum_size.y = maxf(
			FrameScrollController.row_pitch(_facility_pitch(), scale),
			44 * UiScale.device_factor if composite else 0.0
		)
		_facility_back.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_facility_back.add_theme_font_size_override(
			&"font_size", ceili(maxf(UiSkinHd.facility_font() * scale, 12 * UiScale.device_factor))
		)
		FacilityChrome.style_back(self, scale)


func _facility_pitch() -> float:
	return UiSkinHd.menu_pitch(menu_id, facility_view.facility)


## #125：组合根注入舰队屏幕矩形；确认框布局不读取规则状态。
func set_avoid_rect(value: Rect2) -> void:
	avoid_rect = value
	if AvoidRectGate.due(_panel, value):
		_layout()


## 整行显隐保留容器几何和焦点序列；复合列表保留其自有分页/输入。
func _scroll_allowed() -> bool:
	return (
		active
		and _kind == &"menu"
		and not is_instance_valid(_table_panel)
		and not is_instance_valid(_slot_list)
	)


func _refresh_whole_rows(_value: float = 0.0) -> void:
	if not is_instance_valid(_frame_scroll):
		return
	_frame_scroll.footer = _facility_back
	var scale_factor: float = (
		facility_view.layout_scale() if facility_view.visible else UiScale.factor
	)
	_frame_scroll.layout(
		scale_factor,
		(
			FrameScrollController.row_pitch(_facility_pitch(), scale_factor)
			if facility_view.visible
			else 0
		)
	)
	_frame_scroll.refresh()


func _set_facility_hit(button: Button) -> void:
	_frame_scroll.set_hit(button)


func _fit_facility_rows(area: Rect2) -> void:
	var scale: float = facility_view.layout_scale()
	var pitch: float = FrameScrollController.row_pitch(_facility_pitch(), scale)
	var border: StyleBox = _panel.get_theme_stylebox(&"panel")
	var back_height: float = pitch if is_instance_valid(_facility_back) else 0.0
	var heading: float = _title.get_combined_minimum_size().y if _title.visible else 0.0
	# 44pt透明热区可超过68px视觉行；固定返回必须另留两侧扩展量，避免抢最后动作。
	var gap: int = (
		ceili(
			(
				maxf(0.0, 44 * UiScale.device_factor - pitch) * 0.5
				+ maxf(0.0, 44 * UiScale.device_factor - back_height) * 0.5
			)
		)
		if back_height > 0.0
		else 0
	)
	gap = FacilityChrome.back_gap(self, scale, gap)  # §5.5 不限热区；A3“离开”紧接上一行
	_menu_column.add_theme_constant_override(&"separation", gap)
	var rows: int = maxi(
		1, floori((area.size.y - border.get_minimum_size().y - back_height - gap - heading) / pitch)
	)
	rows = mini(rows, maxi(1, _buttons.size()))
	var content: float = FacilityChrome.rows_height(self, rows, pitch)
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.size_flags_vertical = Control.SIZE_FILL
	_scroll.custom_minimum_size.y = content
	_panel.size = Vector2(
		area.size.x, border.get_minimum_size().y + content + back_height + gap + heading
	)
	_refresh_whole_rows.call_deferred()


func _refresh_rivets() -> void:
	_frame_scroll.refresh()


func _page_facility(direction: int) -> void:
	_frame_scroll.turn_page(direction)


func _facility_touch(event: InputEvent) -> bool:
	return _frame_scroll.handle_event(event) if _scroll_allowed() else false


func _facility_button_at(point: Vector2) -> Button:
	return _frame_scroll.button_at(point)


## 初次主题/容器提交几何后重新滚入焦点；普通拖滚只改value，不走此resize回调。
func _reveal_layout_focus() -> void:
	if not active or _kind != &"menu" or not is_instance_valid(_scroll):
		return
	var focus: Button = get_viewport().gui_get_focus_owner() as Button
	if not is_instance_valid(focus) or focus.get_parent() != _list:
		return
	if focus.size.y > _scroll.size.y:
		return
	if not _scroll.get_global_rect().grow(0.05).encloses(focus.get_global_rect()):
		_scroll.ensure_control_visible(focus)
	_refresh_whole_rows.call_deferred()


func _whole_button_visible(button: Button) -> bool:
	return (
		button.modulate.a > 0.0
		and _scroll.get_global_rect().grow(0.05).encloses(button.get_global_rect())
	)


func _confirm_button(button: Button) -> void:
	if button.disabled or _confirm_pending == button:
		return DisabledHint.refuse(button)
	if button.get_parent() != _list or _kind != &"menu" or _whole_button_visible(button):
		button.pressed.emit()
		return
	_confirm_pending = button
	_scroll.ensure_control_visible(button)
	# 一次性绑定Node方法；宿主销毁时自动断连，禁止持有已释放self的await续体。
	get_tree().process_frame.connect(
		_finish_pending_confirm.bind(button.get_instance_id(), 2), CONNECT_ONE_SHOT
	)


func _finish_pending_confirm(button_id: int, frames: int) -> void:
	if not is_instance_valid(_confirm_pending) or _confirm_pending.get_instance_id() != button_id:
		return
	if frames > 1:
		get_tree().process_frame.connect(
			_finish_pending_confirm.bind(button_id, frames - 1), CONNECT_ONE_SHOT
		)
		return
	var button: Button = _confirm_pending
	_confirm_pending = null
	if (
		not active
		or _kind != &"menu"
		or button.get_parent() != _list
		or get_viewport().gui_get_focus_owner() != button
		or button.disabled
	):
		return
	_refresh_whole_rows()
	if _whole_button_visible(button):
		button.pressed.emit()


func is_menu_ready() -> bool:
	return (
		active
		and is_instance_valid(_panel)
		and (
			_screens().any(func(screen: UiScreen) -> bool: return screen.visible)
			or (_panel.visible and (not _buttons.is_empty() or is_instance_valid(_table_panel)))
		)
	)


func is_save_list_open() -> bool:
	return active and is_instance_valid(_slot_list)


func release_for_quit() -> void:
	var mobile: MobilePlatformServices = platform as MobilePlatformServices
	if mobile != null and mobile.active_text_input() != null:
		mobile.active_text_input().cancel()
	active = false
	if is_instance_valid(_panel):
		_panel.hide()
	_rivet_up.hide()
	_rivet_down.hide()
	answered.emit(Choice.cancel())


## 只读表现主题，宿主不访问内部布局节点。
func get_ui_theme() -> Theme:
	return _root.theme
