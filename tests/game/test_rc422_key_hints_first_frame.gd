# 验收：无（RC-422 回归：跟随输入的键位提示条首帧按最近一次真实输入的设备画，7 处用法各用键盘打开断言第 0 帧）
# 机制：HdKeyHints（follows_input）原先默认按鼠标画，要等自己可见后收到下一次输入才换设备；按下键打开页面、松开时才换，
# 首帧普查里按键设置页底边提示条第 0 帧 500 宽、第 1 帧 688 宽。修后提示条记下最近一次输入的设备，进树、变可见时按它起步。
# 7 处：按键设置页、名册、海图、航海日志、标题、选主角、开场章节卡；各自打开后键盘→鼠标→手柄来回切，宽度跟着变、按宿主摆法重摆。
# 另测手柄打开、换设备后不残留、还没有输入时照旧鼠标。
extends HdReleaseTest

var host: GameUi
var art: ArtResolver
var window_size: Vector2i
var _snapshot: Dictionary = {}
var _last: StringName


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	for action: StringName in InputMap.get_actions():
		_snapshot[action] = InputMap.action_get_events(action)
	GameInputBindings.reset()
	_last = HdKeyHints.last_device
	HdKeyHints.last_device = &""
	window_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	await get_tree().process_frame


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_window().size = window_size
	HdKeyHints.last_device = _last
	for action: StringName in _snapshot:
		InputMap.action_erase_events(action)
		for event: InputEvent in _snapshot[action]:
			InputMap.action_add_event(action, event)
	await get_tree().process_frame
	await super.after_each()


func _choose(menu: MenuSpec) -> void:
	var ui: GameUi = host
	var task: Callable = func() -> void: await ui.choose(menu)
	task.call()


func _binding_page(pixels: Vector2i) -> Array:
	var holder: Array = [null]
	var text: TextService = host.text_service
	var open: Callable = func() -> void:
		UiScale.configure(1.0, 100, Vector2(pixels))
		var page: HdBindingPage = HdBindingPage.new()
		add_child_autofree(page)
		page.open({}, text, Rect2(Vector2.ZERO, Vector2(pixels)))
		holder[0] = page
	var hints: Callable = func() -> Variant:
		var page: HdBindingPage = holder[0]
		return page._hints if page != null else null
	return [open, hints]


func test_binding_page_keyboard_first_frame_1920() -> void:
	get_window().size = Vector2i(1920, 1080)
	var parts: Array = _binding_page(Vector2i(1920, 1080))
	var open: Callable = parts[0]
	var hints: Callable = parts[1]
	var bar: HdKeyHints = await KeyHintsFirstFrame.check(self, &"keyboard", open, hints)
	await KeyHintsFirstFrame.cycle(self, bar)


func test_binding_page_keyboard_first_frame_1280() -> void:
	var parts: Array = _binding_page(Vector2i(1280, 720))
	var open: Callable = parts[0]
	var hints: Callable = parts[1]
	var bar: HdKeyHints = await KeyHintsFirstFrame.check(self, &"keyboard", open, hints)
	await KeyHintsFirstFrame.cycle(self, bar)


## 手柄打开时首帧就是手柄键帽。
func test_binding_page_controller_first_frame() -> void:
	var parts: Array = _binding_page(Vector2i(1280, 720))
	var open: Callable = parts[0]
	var hints: Callable = parts[1]
	var bar: HdKeyHints = await KeyHintsFirstFrame.check(self, &"controller", open, hints)
	await KeyHintsFirstFrame.cycle(self, bar)


func test_roster_keyboard_first_frame() -> void:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	for uid: int in [2000, 2001]:
		options.append(MenuOption.make(uid, TextRef.ui("fleet.ship", ["船%d" % uid])))
		rows.append({"ship_type": 1, "sub": TextRef.ui("fleet.captain.vacant")})
	var spec: RosterPickSpec = RosterPickSpec.make_roster(
		&"fleet.captain.ship", options, RosterPickSpec.SHIP, rows
	)
	var side: MenuSpec = MenuSpec.make(&"city.sidebar.menu27")
	for index: int in 6:
		side.options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	spec.side = side
	spec.side_value = 0
	spec.ask = TextRef.ui("fleet.captain.ask_ship")
	var ui: GameUi = host
	var open: Callable = func() -> void: _choose(spec)
	var hints: Callable = func() -> Variant:
		var roster: RosterBoard = A3Screens.of(ui).roster
		return roster._hints if roster != null and roster.visible else null
	var bar: HdKeyHints = await KeyHintsFirstFrame.check(self, &"keyboard", open, hints)
	await KeyHintsFirstFrame.cycle(self, bar)


func test_sea_chart_keyboard_first_frame() -> void:
	var spec: SeaChartSpec = SeaChartSpec.new()
	spec.id = SeaChartSpec.SELECT
	spec.title = TextRef.ui("common.back")
	spec.cell = Vector2i(10, 10)
	spec.fleet_position = Vector2i(spec.cell * SeaChartRules.CELL)
	spec.charted.resize(SeaChartRules.ROWS * SeaChartRules.STRIDE)
	spec.charted.fill(true)
	var tiles: PackedByteArray = PackedByteArray()
	tiles.resize(2160 * 1080)
	spec.map = WorldMapDef.new(2160, 1080, tiles)
	var view: SeaChartView = host.sea_chart
	var open: Callable = func() -> void: _choose(spec)
	var hints: Callable = func() -> Variant: return view._hints if view.visible else null
	var bar: HdKeyHints = await KeyHintsFirstFrame.check(self, &"keyboard", open, hints)
	await KeyHintsFirstFrame.cycle(self, bar)


func test_voyage_log_keyboard_first_frame() -> void:
	var spec: VoyageLogSpec = VoyageLogSpec.new()
	spec.id = VoyageLogView.MENU
	spec.title = TextRef.ui("log.entry")
	for index: int in 3:
		spec.entries.append(
			{
				"date": Vector3i(1522, 6, index + 1),
				"value": TextRef.ui("common.confirm"),
				"kind": VoyageLogRules.KIND_ARRIVAL
			}
		)
	var view: VoyageLogView = host.voyage_log
	var open: Callable = func() -> void: _choose(spec)
	var hints: Callable = func() -> Variant: return view._hints if view.visible else null
	var bar: HdKeyHints = await KeyHintsFirstFrame.check(self, &"keyboard", open, hints)
	await KeyHintsFirstFrame.cycle(self, bar)


## 标题：读档、退回标题后标题画面重新显示，提示条按最近一次输入的设备。
func test_title_keyboard_first_frame() -> void:
	var screen: HdTitleScreen = HdTitleScreen.new()
	add_child_autofree(screen)
	screen.set_art(ArtResolver.new())
	screen.key_hints.show_hints(
		{&"mouse": [["mouse_left", "", "选"]], &"keyboard": [["enter", "", "选"]]}
	)
	var open: Callable = func() -> void:
		screen.show()
		screen.show_plaque(true)
	var hints: Callable = func() -> Variant: return screen.key_hints if screen.visible else null
	var bar: HdKeyHints = await KeyHintsFirstFrame.check(self, &"keyboard", open, hints)
	await KeyHintsFirstFrame.cycle(self, bar)


func test_hero_select_keyboard_first_frame() -> void:
	var view: HeroSelectView = HeroSelectView.new()
	view.labeler = host.label
	view.host = host
	host.add_child(view)
	view.set_art(ArtResolver.new(), null)
	host.hero_select = view
	var profiles: Array[HeroProfile] = []
	for index: int in 6:
		var profile: HeroProfile = HeroProfile.new()
		profile.value = index
		profile.id = index
		profile.short_name = "主角%d" % index
		profile.full_name = "主角%d・测试" % index
		profile.nation = "葡萄牙"
		profile.age = 18 + index
		profile.port = "里斯本"
		profile.first_name = "主角%d" % index
		profile.last_name = "测试"
		profile.abilities = [["统率", 50], ["剑术", 60], ["航海", 70]]
		profiles.append(profile)
	view.set_profiles(profiles)
	var menu: MenuSpec = MenuSpec.make(HeroSelectView.MENU)
	for index: int in 6:
		menu.options.append(MenuOption.make(index, TextRef.ui("hero.%d" % index)))
	var open: Callable = func() -> void: _choose(menu)
	var hints: Callable = func() -> Variant: return view._hints if view.visible else null
	var bar: HdKeyHints = await KeyHintsFirstFrame.check(self, &"keyboard", open, hints)
	await KeyHintsFirstFrame.cycle(self, bar)


func test_opening_chapter_keyboard_first_frame() -> void:
	var card: OpeningChapterCard = OpeningChapterCard.new()
	card.instant = false
	add_child_autofree(card)
	card.set_art(ArtResolver.new())
	var shown: Dictionary = {
		"key": "joao",
		"heading": "1522年 · 里斯本",
		"name": "若昂・法雷尔",
		"lead": "为葡萄牙的荣誉，去寻找祭司王约翰之国。",
		"wait": "准备出航…",
		"enter": "进港",
	}
	var open: Callable = func() -> void: card.open(shown)
	var hints: Callable = func() -> Variant: return card._hints if card.visible else null
	var bar: HdKeyHints = await KeyHintsFirstFrame.check(self, &"keyboard", open, hints)
	await KeyHintsFirstFrame.cycle(self, bar)


## 换设备后不残留：先按键盘、再点鼠标，新打开的提示条按鼠标（以最近一次真实输入为准）。
func test_latest_real_input_wins_after_switching_device() -> void:
	var listener: HdKeyHints = HdKeyHints.new()
	add_child_autofree(listener)
	KeyHintsFirstFrame._push(self, &"keyboard", true)
	KeyHintsFirstFrame._push(self, &"keyboard", false)
	assert_eq(HdKeyHints.last_device, &"keyboard")
	KeyHintsFirstFrame._push(self, &"mouse", true)
	KeyHintsFirstFrame._push(self, &"mouse", false)
	assert_eq(HdKeyHints.last_device, &"mouse", "最近一次是鼠标")
	var hints: HdKeyHints = HdKeyHints.new()
	hints.follows_input = true
	add_child_autofree(hints)
	assert_eq(hints.device, &"mouse", "新提示条按鼠标起步，不残留键盘")


## 读档、切场景：旧提示条随场景释放，新场景的提示条按释放前最近一次真实输入起步，不是按旧场景提示条自己的设备。
func test_new_scene_hints_follow_last_real_input_not_old_bar() -> void:
	var old: HdKeyHints = HdKeyHints.new()
	old.follows_input = true
	add_child(old)
	old.set_device(&"controller")
	KeyHintsFirstFrame._push(self, &"keyboard", true)
	KeyHintsFirstFrame._push(self, &"keyboard", false)
	old.free()
	var fresh: HdKeyHints = HdKeyHints.new()
	fresh.follows_input = true
	add_child_autofree(fresh)
	assert_eq(fresh.device, &"keyboard")


## 还没有任何输入时照旧按鼠标起步（开场画面不变）；不跟随输入的提示条（HUD 等由宿主转告设备）不受影响。
func test_defaults_unchanged_without_input_or_follow() -> void:
	var first: HdKeyHints = HdKeyHints.new()
	first.follows_input = true
	add_child_autofree(first)
	assert_eq(first.device, &"mouse", "还没有输入：鼠标")
	HdKeyHints.last_device = &"keyboard"
	var plain: HdKeyHints = HdKeyHints.new()
	add_child_autofree(plain)
	assert_eq(plain.device, &"mouse", "不跟随输入的不动")


## 隐藏期间换了设备，再显示时按最新设备重排。
func test_hidden_hints_catch_up_when_shown_again() -> void:
	var hints: HdKeyHints = HdKeyHints.new()
	hints.follows_input = true
	add_child_autofree(hints)
	hints.show_hints({&"mouse": [["mouse_left", "", "选"]], &"keyboard": [["enter", "", "选"]]})
	hints.hide()
	HdKeyHints.last_device = &"keyboard"
	hints.show()
	assert_eq(hints.device, &"keyboard")
