# 需求：REQ-M13-HELP   验收：ACC-M13-HELP
# #221 T3：帮助入口、状态不变、三种输入两种布局、规则摘要出处的验收映射。
# 全部为无头组件级验证；鼠标模拟触屏不等于实体触屏设备，物理设备另见真机清单。
extends HdReleaseTest

const HELP_KEYS: Array[String] = [
	"app_confirm",
	"app_cancel",
	"app_menu",
	"app_page_up",
	"app_page_down",
	"app_sidebar_1",
	"app_sidebar_2",
	"app_destination",
	"app_stop",
	"app_preferences",
	"directions",
	"app_fullscreen",
	"number_pad",
	"pointer",
	"sea",
	"save",
	"time_failure",
	"settings",
]
const SOURCES: String = "res://docs/validation/m5-b-help-sources.md"

var host: GameUi
var box: GameTextBox
var coordinator: GameUiCoordinator


class MemoryPlatform:
	extends DesktopPlatformServices
	var backend: MemorySaveBackend = MemorySaveBackend.new()

	func storage() -> SaveBackend:
		return backend


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()


func after_each() -> void:
	await super.after_each()


func _frames(count: int = 2) -> void:
	for index: int in count:
		await get_tree().process_frame


func _coordinator(layout: StringName) -> void:
	host = GameUi.new()
	host.text_service = TextService.load_from("res://content/text")
	host.layout = layout
	box = GameTextBox.new()
	add_child_autofree(host)
	add_child_autofree(box)
	coordinator = GameUiCoordinator.new()
	coordinator.platform = DesktopPlatformServices.new()
	add_child_autofree(coordinator)
	var settings: AppSettings = AppSettings.new(MemorySaveBackend.new())
	coordinator.configure(
		host,
		box,
		settings,
		settings.load_settings(),
		"user://missing-m5d-help",
		ArtResolver.new("user://missing-m5d-help")
	)
	await _frames()


func _main() -> GameMain:
	var main: GameMain = GameMain.new()
	main.content_directory = CityFixture.package()
	main.injected_data = GameData.load_from(main.content_directory)
	main.platform = MemoryPlatform.new()
	add_child_autofree(main)
	await _frames(4)
	return main


func _poll(condition: Callable, limit: int = 240) -> bool:
	for frame: int in limit:
		if condition.call():
			return true
		await get_tree().process_frame
	return condition.call()


func _scripts(path: String, found: Array[String]) -> void:
	for file: String in DirAccess.get_files_at(path):
		if file.ends_with(".gd"):
			found.append(path.path_join(file))
	for directory: String in DirAccess.get_directories_at(path):
		_scripts(path.path_join(directory), found)


func _key(code: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.pressed = true
	return event


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	return event


func _fingerprint(main: GameMain) -> Dictionary:
	var state: GameState = main.session.ctx.state
	var rng: RngSet = state.rng
	return {
		"state": JSON.stringify(state.to_dict(), "", true),
		"seeds": [rng.main.seed_state, rng.story.seed_state, rng.ext.seed_state],
		"trace": [rng.main.trace().size(), rng.story.trace().size(), rng.ext.trace().size()],
	}


## ACC-M13-HELP-C04
## 帮助入口只在偏好面板：源码中仅偏好面板发出请求、协调器接线，
## 标题菜单按钮里没有帮助项，偏好面板里有且仅有一个 Help 按钮。
func test_help_entry_exists_only_in_preferences_panel() -> void:
	var scripts: Array[String] = []
	_scripts("res://game", scripts)
	_scripts("res://core", scripts)
	var allowed: Array[String] = [
		"res://game/ui/help/modern_help.gd",
		# A4：HD 皮肤的帮助页版式（继承 ModernHelp，入口不变）。
		"res://game/ui/help/hd_help_page.gd",
		"res://game/ui/preferences_panel.gd",
		"res://game/ui/game_ui_coordinator.gd",
		# 齿轮菜单离开游戏前收起帮助页（#681），只关不开。
		"res://game/ui/leave_game.gd",
		"res://game/main.gd",
		# A4 结-10 制作名单只读文案键 help.credits 的正文（与帮助页“制作名单”同一份），不开帮助。
		"res://game/views/common/ending_credits.gd",
	]
	var markers: Array[String] = [
		"ModernHelp", "help_requested", "help_panel", "preferences.help", '"help.'
	]
	var referrers: Array[String] = []
	for path: String in scripts:
		var source: String = PackFiles.read_text(path)
		for marker: String in markers:
			if source.contains(marker):
				referrers.append(path)
				break
	for path: String in referrers:
		assert_true(path in allowed, "非预期的帮助入口引用：%s" % path)
	assert_gt(referrers.size(), 0)
	var main: GameMain = await _main()
	assert_true(
		await _poll(func() -> bool: return main.ui.active and main.ui.menu_id == &"app.title"),
		"标题菜单"
	)
	var help_caption: String = main.ui.label(TextRef.ui("preferences.help"))
	assert_ne(help_caption, "")
	for button: Button in main.ui._buttons:
		assert_ne(button.text, help_caption, "标题菜单不得增加帮助项")
		assert_false(button.text.contains("帮助"), "标题菜单不得出现帮助字样")
	main.presentation._open_preferences()
	var helps: Array[Node] = main.presentation.preferences_panel.find_children(
		"Help", "Button", true, false
	)
	assert_eq(helps.size(), 1)
	if helps.size() == 1:
		assert_eq((helps[0] as Button).text, help_caption)
	assert_false(main.presentation.help_panel.visible, "不经偏好面板不会直接显示帮助")
	await main.prepare_shutdown()


## ACC-M13-HELP-C05
## 经真实偏好入口打开帮助，翻遍四页、回翻并关闭：整份 GameState 序列化、
## 三个随机源种子与追踪条数不变，帮助对象不持有会话、交互或随机源。
func test_help_open_page_close_keeps_state_and_three_rng_sources() -> void:
	var main: GameMain = await _main()
	assert_true(
		await _poll(func() -> bool: return main.ui.active and main.ui.menu_id == &"app.title")
	)
	var before: Dictionary = _fingerprint(main)
	var presentation: GameUiCoordinator = main.presentation
	presentation._open_preferences()
	presentation.preferences_panel.help_requested.emit()
	var help: ModernHelp = presentation.help_panel
	assert_true(help.visible)
	assert_eq(help.page, 0)
	for step: int in ModernHelp.PAGES.size() + 1:
		help.turn_page(1)
	assert_eq(help.page, ModernHelp.PAGES.size() - 1, "末页夹紧")
	for step: int in ModernHelp.PAGES.size() + 1:
		help.turn_page(-1)
	assert_eq(help.page, 0, "首页夹紧")
	help.turn_page(1)
	assert_eq(_fingerprint(main), before, "翻页期间状态与随机不变")
	help._close()
	assert_false(help.visible)
	assert_true(presentation.preferences_panel.visible, "关闭帮助回到偏好")
	assert_eq(_fingerprint(main), before, "关闭后状态与随机不变")
	for property: Dictionary in help.get_property_list():
		var usage: int = property["usage"]
		var member: String = property["name"]
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE == 0:
			continue
		var value: Variant = help.get(member)
		assert_false(
			value is GameSession or value is GameInteraction or value is GameRng,
			"帮助对象不得持有会话、交互或随机源：%s" % member
		)
	await main.prepare_shutdown()


## ACC-M13-HELP-C06
## 键盘、手柄、鼠标（点按按钮，模拟触屏）三种注入路径，在 classic 与 modern 两种布局下
## 都能打开、翻页、关闭；每页内容非空。实体触屏事件由 test_m5c_device_flows 另行覆盖。
func test_help_opens_pages_and_closes_on_every_input_path_and_layout() -> void:
	for layout: StringName in [&"classic", &"modern"]:
		for device: StringName in [&"keyboard", &"controller", &"mouse"]:
			await _coordinator(layout)
			var label: String = "%s/%s" % [layout, device]
			coordinator._open_preferences()
			var help_button: Button = (
				coordinator.preferences_panel.find_child("HelpFooter", true, false) as Button
			)
			await RealInput.press(self, help_button)
			var help: ModernHelp = coordinator.help_panel
			assert_true(help.visible, "%s 打开" % label)
			for page: int in ModernHelp.PAGES.size():
				assert_eq(help.page, page, "%s 第%d页" % [label, page])
				assert_ne(help._body.text, "", "%s 第%d页内容" % [label, page])
				if page == ModernHelp.PAGES.size() - 1:
					break
				match device:
					&"keyboard":
						help._unhandled_input(_key(KEY_PAGEDOWN))
					&"controller":
						help._unhandled_input(_pad(JOY_BUTTON_RIGHT_SHOULDER))
					_:
						await RealInput.press(self, (help as HdHelpPage)._tabs[page + 1])
			assert_true(help._next.disabled, "%s 末页下一页禁用" % label)
			# A4 帮-6 B：HD 版式的许可证页翻页键是整屏翻，回翻用左（像素皮肤旧页仍用翻页键）。
			var long_page: bool = help is HdHelpPage
			match device:
				&"keyboard":
					help._unhandled_input(_key(KEY_LEFT if long_page else KEY_PAGEUP))
				&"controller":
					help._unhandled_input(
						_pad(JOY_BUTTON_DPAD_LEFT if long_page else JOY_BUTTON_LEFT_SHOULDER)
					)
				_:
					await RealInput.press(self, (help as HdHelpPage)._tabs[help.page - 1])
			assert_eq(help.page, ModernHelp.PAGES.size() - 2, "%s 回翻" % label)
			match device:
				&"keyboard":
					help._unhandled_input(_key(KEY_ESCAPE))
				&"controller":
					help._unhandled_input(_pad(JOY_BUTTON_B))
				_:
					await RealInput.press(self, help._done)
			assert_false(help.visible, "%s 关闭" % label)
			assert_true(coordinator.preferences_panel.visible, "%s 回到偏好" % label)
			await _frames()


## ACC-M13-HELP-C07
## 四组规则摘要与出处表逐条一致：出处表登记全部帮助文案键；存档槽数、自动槽数、
## 退休年份来自实际常量与日期规则，文案中的数字与之相同。
func test_help_rule_summaries_match_sources_and_actual_constants() -> void:
	var sources: String = PackFiles.read_text(SOURCES)
	assert_ne(sources, "")
	for token: String in [
		"help.app_confirm",
		"help.pointer",
		"help.sea",
		"help.save",
		"help.time_failure",
		"help.settings",
	]:
		assert_true(sources.contains(token), "出处表缺少 %s" % token)
	var text: TextService = TextService.load_from("res://content/text")
	assert_eq(
		ModernHelp.PAGES,
		["controls", "save", "time_failure", "settings", "credits", "licenses"] as Array[String]
	)
	var save: String = text.plain(TextRef.ui("help.save"))
	assert_true(save.contains(str(SaveEntryFlow.MANUAL_SLOT_COUNT)), "手动槽数")
	assert_true(save.contains(str(SaveStore.AUTO_SLOTS.size())), "自动槽数")
	assert_true(save.contains("退休"), "退休保存机会")
	var calendar: Calendar = Calendar.new()
	calendar.year_offset = 52
	var last_year: int = GameDate.from_calendar(calendar).year
	assert_eq(last_year, 1553)
	var failure: String = text.plain(TextRef.ui("help.time_failure"))
	assert_true(failure.contains(str(last_year)), "退休年份来自日期规则")
	var settings: String = text.plain(TextRef.ui("help.settings"))
	assert_true(settings.contains("音乐") and settings.contains("音量"))
	assert_true(settings.contains("窗口"))
	for key: String in HELP_KEYS:
		var line: String = text.plain(TextRef.ui("help." + key, [" / ", "A"]))
		assert_ne(line, "", "文案键 help.%s 有译文" % key)
