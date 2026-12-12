# 验收：无（RC-354 鼠标审计：名单＋详情卡、人事一屏、码头补给表只能右键退出；主导 11-22 裁定画面不变、现有“返回”字样可点）
extends GutTest

var host: GameUi
var art: ArtResolver
var window_size: Vector2i
var last_device: StringName
var held_probe: Callable
var focus_probe: Callable


func before_each() -> void:
	last_device = HdKeyHints.last_device
	held_probe = UiScale.held_probe
	focus_probe = UiScale.focus_probe
	GameInputActions.register()
	window_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	# 有的用例手动显示了设施视图（没配切图）；恢复窗口尺寸会触发重排，设施版式取标题切图时 _art 为空，
	# after_each 里报 ui_skin.gd SCRIPT ERROR。先收起设施视图再还原尺寸（实机设施视图总带切图）。
	host.facility_view.hide()
	HdMenuLayout.art = art
	HdKeyHints.last_device = last_device
	UiScale.held_probe = held_probe
	UiScale.focus_probe = focus_probe
	get_window().size = window_size
	await get_tree().process_frame


func _menu(cancellable: bool = true) -> MenuSpec:
	var menu: MenuSpec = MenuSpec.make(&"test.rc354")
	menu.cancellable = cancellable
	for index: int in 3:
		menu.options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	return menu


func _ask(menu: MenuSpec, answer: Array) -> void:
	var ui: GameUi = host
	var ask: Callable = func() -> void: answer.append(await ui.choose(menu))
	ask.call()
	await wait_process_frames(3)


## 人事一屏（定稿帧 16，主导 11-22 选 A）：左下补提示条，“返回”格点了等同右键返回。
func test_roster_hint_back_cell_click_cancels() -> void:
	HdKeyHints.last_device = &""
	await _roster_back_click()


## RC-470（夜跑 12-06、12-07）：前面用过键盘（提示条按键盘键帽起步），第一次用鼠标点“返回”格也要返回；
## 改前按下当帧提示条换回鼠标版、整排重建，按中的格被换掉，这一下点击落空。
func test_roster_hint_back_cell_click_after_keyboard() -> void:
	HdKeyHints.last_device = &"keyboard"
	await _roster_back_click()


func _roster_back_click() -> void:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	for uid: int in [2000, 2001]:
		options.append(MenuOption.make(uid, TextRef.ui("fleet.ship", ["船%d" % uid])))
		rows.append({"ship_type": 1, "sub": TextRef.ui("fleet.captain.vacant")})
	var spec: RosterPickSpec = RosterPickSpec.make_roster(
		&"fleet.captain.ship", options, RosterPickSpec.SHIP, rows
	)
	spec.ask = TextRef.ui("fleet.captain.ask_ship")
	var answer: Array = []
	await _ask(spec, answer)
	var board: RosterBoard = A3Screens.of(host).roster
	var hints: HdKeyHints = board.find_child("KeyHints", true, false) as HdKeyHints
	assert_not_null(hints, "左下有提示条")
	assert_true(hints.is_visible_in_tree())
	var safe: Rect2 = DisplayLayout.safe_rect(board.get_viewport_rect().size)
	assert_lt(hints.get_global_rect().position.x, safe.size.x * 0.25, "摆在左下")
	var ask: Control = board.find_child("AskBox", true, false) as Control
	assert_false(hints.get_global_rect().intersects(ask.get_global_rect()), "提示条不压问句框")
	var cell: Control = hints.find_child("Back", true, false) as Control
	var at: Vector2 = cell.get_global_rect().get_center()
	await RealInput.move(get_tree(), cell.get_viewport(), at)
	await _held_click(cell.get_viewport(), at)
	assert_eq(answer.size(), 1)
	if answer.size() == 1:
		var choice: Choice = answer[0]
		assert_true(choice.cancelled, "等同右键返回")


## 名单＋详情卡（定稿帧 05 等）：左侧残影菜单末行“离开”点了等同右键返回。
func test_menu_ghost_last_row_click_cancels() -> void:
	var answer: Array = []
	await _ask(_menu(), answer)
	var ghost: TextureRect = TextureRect.new()
	ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.position = host._panel.global_position
	ghost.size = host._panel.size
	host.facility_view.show()
	host.facility_view.add_child(ghost)
	var hit: Control = HdNumberGhost.back_hit(host, ghost)
	assert_not_null(hit, "快照末行叠了热区")
	# 真实流程里菜单面板已收起、快照留在原位；这里把快照挪开，免得被仍在的面板挡住。
	ghost.position.x += host._panel.size.x + 40
	await wait_process_frames(2)
	var last: Control = HdNumberGhost._last_row(host)
	assert_almost_eq(hit.get_global_rect().size.y, last.get_global_rect().size.y, 1.0, "热区就是末行")
	assert_true(await RealInput.click_control(get_tree(), hit))
	await wait_process_frames(3)
	assert_eq(answer.size(), 1)
	var choice: Choice = answer[0]
	assert_true(choice.cancelled)


func _hints(parent: Node) -> HdKeyHints:
	var hints: HdKeyHints = HdKeyHints.new()
	hints.steady = true
	parent.add_child(hints)
	hints.set_art(ArtResolver.new())
	hints.show_hints({&"mouse": [["mouse_left", "左键", "确定"], ["mouse_right", "右键", "返回"]]})
	hints.fit(Rect2(Vector2.ZERO, Vector2(1280, 720)), 1.0 / 1.5)
	# 用例里通用菜单面板还开着（真实补给表不开），提示条挪到左上角，免得被它盖住。
	hints.position = Vector2(20, 20)
	return hints


## 码头补给表等 HD 屏：提示条“返回”那一格点了等同右键返回，悬停字变金色；其余格仍穿透。
func test_key_hints_back_cell_click_cancels_and_hovers_gold() -> void:
	var answer: Array = []
	await _ask(_menu(), answer)
	var hints: HdKeyHints = _hints(host.facility_view)
	host.facility_view.show()
	await wait_process_frames(2)
	var cell: Control = hints.find_child("Back", true, false) as Control
	assert_not_null(cell)
	assert_eq(cell.mouse_filter, Control.MOUSE_FILTER_STOP, "返回格可点")
	var other: Control = hints.get_child(0).get_child(0) as Control
	assert_eq(other.mouse_filter, Control.MOUSE_FILTER_IGNORE, "其余格仍穿透")
	var over: Control = await RealInput.hovered(
		get_tree(), cell.get_viewport(), cell.get_global_rect().get_center()
	)
	assert_eq(over, cell, "指针落在返回格上")
	await wait_process_frames(2)
	var words: Label = cell.get_node("Words") as Label
	assert_eq(words.get_theme_color(&"font_color"), HdKeyHints.BACK_HOVER, "悬停变金色")
	assert_true(await RealInput.click_control(get_tree(), cell))
	await wait_process_frames(3)
	assert_eq(answer.size(), 1)
	var choice: Choice = answer[0]
	assert_true(choice.cancelled)


## 当前不可取消的屏：点“返回”格无效（不作答、不弹拒绝以外的反应），悬停也不变色。
func test_key_hints_back_cell_ignored_when_not_cancellable() -> void:
	var answer: Array = []
	await _ask(_menu(false), answer)
	var hints: HdKeyHints = _hints(host.facility_view)
	host.facility_view.show()
	await wait_process_frames(2)
	var cell: Control = hints.find_child("Back", true, false) as Control
	await RealInput.move(get_tree(), cell.get_viewport(), cell.get_global_rect().get_center())
	var words: Label = cell.get_node("Words") as Label
	assert_eq(words.get_theme_color(&"font_color"), ParchmentSkin.INK, "不可取消时不变色")
	assert_true(await RealInput.click_control(get_tree(), cell))
	await wait_process_frames(3)
	assert_eq(answer.size(), 0, "不可取消：点了无效")
	assert_true(host.active, "菜单还在")


## 不在 GameUi 之下（城市、海上 HUD）的提示条：返回格照旧穿透，不挡点地。
func test_key_hints_outside_game_ui_stay_click_through() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child_autofree(layer)
	var hints: HdKeyHints = _hints(layer)
	await wait_process_frames(1)
	var cell: Control = hints.find_child("Back", true, false) as Control
	assert_eq(cell.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func _key_event() -> InputEventKey:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_SHIFT
	key.physical_keycode = KEY_SHIFT
	key.pressed = true
	return key


## RC-470（RC28 实机：码头→补给）：设施提示条不自己跟随输入，由 GameUi.device_changed 经协调器转告换键帽。
## 先用键盘（提示条是“Esc 返回”），指针早已停在那一格上，不移动直接点一下也要返回；改前按下当帧
## GameUi 报“换成鼠标”，提示条当场整排重建，按中的格被换掉，只换了提示条、没返回，要点第二次。
func test_facility_hint_back_first_click_after_keyboard() -> void:
	var answer: Array = []
	await _ask(_menu(), answer)
	var hints: HdKeyHints = HdKeyHints.new()
	hints.steady = true
	host.facility_view.add_child(hints)
	hints.set_art(ArtResolver.new())
	(
		hints
		. show_hints(
			{
				&"mouse": [["mouse_left", "左键", "确定"], ["mouse_right", "右键", "返回"]],
				&"keyboard": [["enter", "Enter", "确定"], ["esc", "Esc", "返回"]],
			}
		)
	)
	hints.fit(Rect2(Vector2.ZERO, Vector2(1280, 720)), 1.0 / 1.5)
	hints.position = Vector2(20, 20)
	# 与协调器同一接法（game_ui_coordinator.gd：ui.device_changed → _facility_device）。
	host.device_changed.connect(hints.set_device)
	host.facility_view.show()
	var viewport: Viewport = hints.get_viewport()
	viewport.push_input(_key_event())
	await wait_process_frames(3)
	var cell: Control = hints.find_child("Back", true, false) as Control
	var at: Vector2 = cell.get_global_rect().get_center()
	# 指针先停到“返回”格上（这一移会换回鼠标版），再按一下键盘：画面回到键盘版，指针原地不动。
	await RealInput.move(get_tree(), viewport, at)
	viewport.push_input(_key_event())
	await wait_process_frames(3)
	assert_eq(hints.device, &"keyboard", "点之前是键盘版提示条")
	cell = hints.find_child("Back", true, false) as Control
	assert_true(cell.get_global_rect().has_point(at), "指针在键盘版“返回”格上")
	await _held_click(viewport, at)
	assert_eq(answer.size(), 1, "第一次点就作答")
	if answer.size() == 1:
		var choice: Choice = answer[0]
		assert_true(choice.cancelled, "等同右键返回")
	assert_eq(hints.device, &"mouse", "松开后提示条换成鼠标版")


## 原地按下、松开左键。实机事件先更新 Input 的按键状态再分发，按下这一帧“指针按着”为真；
## push_input 不经 Input，这里用探针按同样时序报按着（RC-420 用例同一做法）。
func _held_click(viewport: Viewport, at: Vector2) -> void:
	var held: Array[bool] = [false]
	UiScale.held_probe = func() -> bool: return held[0]
	UiScale.focus_probe = func() -> bool: return true
	for down: bool in [true, false]:
		held[0] = down
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		click.position = at
		click.global_position = at
		viewport.push_input(click)
		await get_tree().process_frame
	await wait_process_frames(3)


## RC-470 推迟只在指针按着时生效：没按着时键盘、手柄互切照旧当场换键帽（同一帧，不等下一帧）。
func test_keyboard_controller_switch_is_immediate_without_pointer_held() -> void:
	UiScale.held_probe = func() -> bool: return false
	var layer: CanvasLayer = CanvasLayer.new()
	add_child_autofree(layer)
	var hints: HdKeyHints = HdKeyHints.new()
	hints.steady = true
	hints.follows_input = true
	layer.add_child(hints)
	hints.set_art(ArtResolver.new())
	(
		hints
		. show_hints(
			{
				&"mouse": [["mouse_right", "右键", "返回"]],
				&"keyboard": [["esc", "Esc", "返回"]],
				&"controller": [["b", "B", "返回"]],
			}
		)
	)
	await wait_process_frames(1)
	var pad: InputEventJoypadButton = InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_B
	pad.pressed = true
	hints.get_viewport().push_input(pad)
	assert_eq(hints.device, &"controller", "按手柄当场换手柄版")
	hints.get_viewport().push_input(_key_event())
	assert_eq(hints.device, &"keyboard", "按键盘当场换键盘版")
	hints.set_device(&"controller")
	assert_eq(hints.device, &"controller", "宿主转告也当场换")


## 设施提示条（会淡出）：键盘版“返回”格，供淡出类用例共用。
func _fading_facility_hints() -> HdKeyHints:
	var hints: HdKeyHints = HdKeyHints.new()
	host.facility_view.add_child(hints)
	hints.set_art(ArtResolver.new())
	(
		hints
		. show_hints(
			{
				&"mouse": [["mouse_left", "左键", "确定"], ["mouse_right", "右键", "返回"]],
				&"keyboard": [["enter", "Enter", "确定"], ["esc", "Esc", "返回"]],
			}
		)
	)
	hints.fit(Rect2(Vector2.ZERO, Vector2(1280, 720)), 1.0 / 1.5)
	hints.position = Vector2(20, 20)
	host.device_changed.connect(hints.set_device)
	host.facility_view.show()
	return hints


## 让提示条走完停留与淡出（_process 按 _shown 算透明度）。
func _fade_out(hints: HdKeyHints) -> void:
	hints._shown = HdKeyHints.HOLD + HdKeyHints.FADE + 0.1
	await wait_process_frames(2)


## RC-470（RC29 录像：补给表 54 秒淡出、61 秒首击被吞）：键盘后提示条已淡出，指针原地不动，首击“返回”格即返回。
## 改前淡出的格仍拦下点击却不响应（“modulate.a > 0.1 才响应”），只把提示条换成鼠标版，要点第二次。
func test_faded_hint_back_first_click_returns() -> void:
	var answer: Array = []
	await _ask(_menu(), answer)
	var hints: HdKeyHints = _fading_facility_hints()
	var viewport: Viewport = hints.get_viewport()
	viewport.push_input(_key_event())
	await wait_process_frames(3)
	var at: Vector2 = (
		(hints.find_child("Back", true, false) as Control).get_global_rect().get_center()
	)
	await RealInput.move(get_tree(), viewport, at)
	viewport.push_input(_key_event())
	await wait_process_frames(3)
	await _fade_out(hints)
	assert_eq(hints.modulate.a, 0.0, "点之前提示条已淡出")
	assert_eq(hints.device, &"keyboard")
	assert_true(
		(hints.find_child("Back", true, false) as Control).get_global_rect().has_point(at),
		"指针在原“Esc 返回”格上"
	)
	await _held_click(viewport, at)
	assert_eq(answer.size(), 1, "淡出后首击即作答")
	if answer.size() == 1:
		var choice: Choice = answer[0]
		assert_true(choice.cancelled, "等同右键返回")


## RC-470：淡出后指针移进提示条（不只是“返回”格）就重新亮起，返回热区人一靠近就看得见。
func test_faded_hint_wakes_on_hover() -> void:
	var answer: Array = []
	await _ask(_menu(), answer)
	var hints: HdKeyHints = _fading_facility_hints()
	await wait_process_frames(2)
	await _fade_out(hints)
	assert_eq(hints.modulate.a, 0.0)
	var first: Control = hints.get_child(0).get_child(0) as Control
	await RealInput.move(get_tree(), hints.get_viewport(), first.get_global_rect().get_center())
	assert_eq(hints.modulate.a, 1.0, "指针移到“确定”那组上就亮起")
	assert_eq(answer.size(), 0, "悬停不作答")
	await wait_process_frames(2)
	assert_eq(hints.modulate.a, 1.0, "亮起后重新计停留时间，不立刻再淡")
	await _fade_out(hints)
	await RealInput.move(get_tree(), hints.get_viewport(), Vector2(1200, 700))
	assert_eq(hints.modulate.a, 0.0, "指针在提示条外不点亮")
