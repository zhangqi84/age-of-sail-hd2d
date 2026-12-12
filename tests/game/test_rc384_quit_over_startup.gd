# 验收：无（RC-384：片头播放中点窗口 ×，进标题后问句与标题菜单同屏、点击穿到菜单、取消后标题菜单消失）
# 问句开着时流程自己打开菜单、出正文或换画面：输入仍归问句；“否”之后新菜单、新正文照常可用，“是”退出。
extends GutTest

var _size: Vector2i
var _ui: GameUi
var _box: GameTextBox
var _host: GameUiCoordinator


class MemoryPlatform:
	extends DesktopPlatformServices
	var backend: MemorySaveBackend = MemorySaveBackend.new()

	func storage() -> SaveBackend:
		return backend


class Opening:
	extends GameMain
	signal opening_done

	func _play_opening() -> void:
		await opening_done


var _main: Opening
var _quits: Array[int] = []


func before_each() -> void:
	GameInputActions.ensure()
	_size = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	_quits.clear()
	_main = Opening.new()
	_main.views = ViewSet.new()
	_main.content_directory = CityFixture.package()
	_main.injected_data = GameData.load_from(_main.content_directory)
	_main.platform = MemoryPlatform.new()
	add_child_autofree(_main)
	await wait_process_frames(6)
	_ui = _main.ui
	_box = _main.text_box
	_host = _main.presentation
	_main.platform_hook.quit_callback = func() -> void: _quits.append(1)


func after_each() -> void:
	if is_instance_valid(_main):
		_main.opening_done.emit()
		await wait_process_frames(4)
		await _main.prepare_shutdown()
	get_tree().root.size = _size
	UiScale.configure(1.0, 100)


func _close_then_title() -> QuitPrompt:
	_main.platform_hook.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var prompt: QuitPrompt = _host.quit_prompt
	assert_true(prompt.visible, "片头中关窗先问")
	_main.opening_done.emit()
	for frame: int in 60:
		await get_tree().process_frame
		if _ui.menu_id == &"app.title":
			break
	await wait_process_frames(6)
	assert_eq(_ui.menu_id, &"app.title", "标题菜单已由流程打开")
	return prompt


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		get_viewport().push_input(event)


func test_title_menu_under_prompt_takes_no_input_and_yes_quits() -> void:
	var prompt: QuitPrompt = await _close_then_title()
	assert_false(_ui.active, "问句下的标题菜单不接输入")
	var focus: Control = get_viewport().gui_get_focus_owner()
	assert_true(focus != null and prompt.is_ancestor_of(focus), "焦点仍在问句里")
	watch_signals(_ui)
	var at: Vector2 = prompt.yes_button().get_global_rect().get_center()
	await RealInput.move(get_tree(), get_viewport(), at)
	var hit: Control = get_viewport().gui_get_hovered_control()
	assert_eq(hit, prompt.yes_button(), "指针落在“是”上：%s %s %s" % [hit, at, prompt.get_global_rect()])
	await RealInput.click_control(get_tree(), prompt.yes_button())
	assert_signal_not_emitted(_ui, "answered", "点“是”不穿到标题菜单")
	assert_eq(_quits.size(), 1, "点“是”退出")


func test_keyboard_stays_in_prompt_and_no_gives_title_menu_back() -> void:
	var prompt: QuitPrompt = await _close_then_title()
	watch_signals(_ui)
	_key(KEY_ENTER)
	assert_signal_not_emitted(_ui, "answered")
	assert_false(prompt.visible, "默认在“否”，确认键关掉问句")
	assert_eq(_quits.size(), 0)
	await wait_process_frames(2)
	assert_true(_ui.active, "标题菜单回来了")
	assert_true(_ui._panel.is_visible_in_tree())
	var focus: Control = get_viewport().gui_get_focus_owner()
	assert_true(focus != null and _ui._list.is_ancestor_of(focus), "焦点回到标题菜单")
	_main.platform_hook.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_true(prompt.visible)
	_key(KEY_ESCAPE)
	await wait_process_frames(2)
	assert_true(_ui.active, "稳定标题下取消后仍可用")


func test_text_page_under_prompt_survives_no() -> void:
	_main.opening_done.emit()
	await wait_process_frames(20)
	_main.platform_hook.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var words: FormattedText = FormattedText.new()
	words.text = "风向变了，船长。"
	_box._start(words)
	assert_false(_box.active, "问句下的正文不接输入")
	await wait_process_frames(6)
	await RealInput.click_control(get_tree(), _host.quit_prompt.no_button())
	assert_false(_host.quit_prompt.visible, "点“否”关掉问句")
	assert_true(_box.active, "答“否”后正文照常翻页")
	assert_true(_box._panel.visible)
	_box.dismiss()


func test_opening_shows_prompt_above_and_ignores_skip_while_asking() -> void:
	var opening: OpeningVideo = OpeningVideo.new()
	opening.hold = func() -> bool: return true
	add_child_autofree(opening)
	var modal: CanvasLayer = _host.quit_prompt.get_parent().get_parent() as CanvasLayer
	assert_lt(opening.layer, modal.layer, "问句盖在片头上")
	watch_signals(opening)
	await wait_process_frames(2)
	assert_true(opening.player.paused, "问句期间片头停住")
	_key(KEY_A)
	assert_signal_not_emitted(opening, "finished", "问句期间按键不跳片头")
	opening.hold = func() -> bool: return false
	await wait_process_frames(2)
	assert_false(opening.player.paused)
	_key(KEY_A)
	assert_signal_emitted(opening, "finished")
