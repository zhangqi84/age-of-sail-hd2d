# 验收：无（A3 设施骨架通-02，用户 2026-11-12 定稿帧 01；主导 2026-11-12 批准 PR 1 范围）
# HD 设施根菜单在 1280×720、1920×1080、2560×1440（1x 密度）三档：满宽羊皮纸顶栏、无标题命令列、
# 不透明羊皮纸对白框与深墨台词、立绘下沿不露、左下角提示条；各设施命令列行首图标齐全。
extends GutTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]

var original_size: Vector2i


func before_each() -> void:
	original_size = get_window().size


func after_each() -> void:
	get_window().size = original_size


func _build() -> GameUiCoordinator:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		directory = "res://data"
	if not PackFiles.exists(directory.path_join("manifest.json")):
		pending("需要真实生成内容；没有数据不计通过")
		return null
	var host: GameUi = GameUi.new()
	var box: GameTextBox = GameTextBox.new()
	var coordinator: GameUiCoordinator = GameUiCoordinator.new()
	add_child_autofree(host)
	add_child_autofree(box)
	add_child_autofree(coordinator)
	coordinator.set_process(false)
	var store: AppSettings = AppSettings.new(MemorySaveBackend.new())
	coordinator.configure(host, box, store, store.load_settings(), directory, ArtResolver.new())
	var data: GameData = GameData.load_from(directory)
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	# 数据没读全（例如复验中途默认数据目录被重建切换）时只留这一条失败，不再往下报空引用。
	if not session.reset_title():
		fail_test("标题会话没建起来：%s" % directory)
		return null
	coordinator.attach_session(session)
	return coordinator


## 进里斯本旅馆根菜单（第二项在首都是灰项），台词一句留在对白框里。
func _open_lodge(coordinator: GameUiCoordinator) -> void:
	var ui: GameUi = coordinator.ui
	var current: FacilitySession = FacilitySession.new(
		&"lodge", coordinator.session.data.id_of(&"original:port:1")
	)
	coordinator.present_facility(current)
	var options: Array[MenuOption] = []
	for index: int in 4:
		options.append(MenuOption.make(index, TextRef.ui("common.yes"), index != 1))
	ui.choose(MenuSpec.make(&"facility.lodge", options))
	# 问候与菜单同屏（FacilityMenuFlow：不等按键），逐字印完仍挂在对白框里。
	var greeting: FormattedText = FormattedText.new()
	greeting.text = "哎呀呀，累了吧！快歇会儿吧！"
	coordinator.text_box.present(greeting)
	coordinator.text_box.tick(10.0)
	for frame: int in 6:
		await get_tree().process_frame
	coordinator.present_facility(current)
	for frame: int in 4:
		await get_tree().process_frame


func test_shell_three_sizes() -> void:
	for pixels: Vector2i in SIZES:
		get_window().size = pixels
		var coordinator: GameUiCoordinator = _build()
		if coordinator == null:
			return
		await _open_lodge(coordinator)
		_check_shell(coordinator, Vector2(pixels))
		coordinator.ui.cancel()
		coordinator.present_facility(null)
		assert_eq(
			coordinator.text_box.normal_ink, FacilityChrome.dialogue_ink(false), "离开设施后正文框回到奶油色"
		)
		await get_tree().process_frame


## 线 2 11-19 复现（主导转）：一个进程里连改窗口尺寸，已建好的设施根菜单要按新窗口的倍率重排，
## 不能停在旧倍率（改到 1920 偏小、改回 1366 偏大）。各屏只在协调器重算倍率后的统一通知
## UiScale.announce 里重排，不各自监听 size_changed。
func test_shell_reflows_when_window_resized() -> void:
	get_window().size = Vector2i(1280, 720)
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	await _open_lodge(coordinator)
	for pixels: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768), Vector2i(1280, 720)]:
		get_window().size = pixels
		for frame: int in 6:
			await get_tree().process_frame
		var view: FacilityView = coordinator.ui.facility_view
		var expected: float = minf(pixels.x / 1280.0, pixels.y / 720.0)
		assert_almost_eq(view.layout_scale(), expected, 0.02, "%s 用新窗口的倍率" % pixels)
		_check_shell(coordinator, Vector2(pixels))
	coordinator.ui.cancel()
	coordinator.present_facility(null)
	await get_tree().process_frame


## 主导 11-19：倍率改变只走 UiScale.announce；界面各屏不再自行监听窗口 size_changed
## （GameUi、正文框与协调器本身由协调器在重算倍率时直接重排，不在此列）。
func test_screens_do_not_listen_to_size_changed() -> void:
	var allowed: Array[String] = [
		"res://game/ui/game_ui.gd", "res://game/ui/game_ui_coordinator.gd"
	]
	var pending_dirs: Array[String] = ["res://game/ui"]
	while not pending_dirs.is_empty():
		var directory: String = pending_dirs.pop_back()
		for sub: String in DirAccess.get_directories_at(directory):
			pending_dirs.append(directory.path_join(sub))
		for file: String in DirAccess.get_files_at(directory):
			var path: String = directory.path_join(file)
			if not file.ends_with(".gd") or path in allowed:
				continue
			var source: String = FileAccess.get_file_as_string(path)
			assert_false(
				source.contains("get_viewport().size_changed.connect"),
				"%s 改用 UiScale.listen" % path
			)


func _check_shell(coordinator: GameUiCoordinator, viewport: Vector2) -> void:
	var ui: GameUi = coordinator.ui
	var view: FacilityView = ui.facility_view
	assert_true(view.visible, "%s 走设施画面" % viewport)
	var k: float = view.layout_scale() / 1.5
	var bar: Rect2 = view.hd_bar.get_global_rect()
	var gear: Rect2 = coordinator.preference_button.get_global_rect()
	gut.p("%s k=%s bar=%s gear=%s panel=%s" % [viewport, k, bar, gear, ui._panel.get_global_rect()])
	assert_true(view.hd_bar.parchment, "羊皮纸顶栏")
	assert_true(bar.position.x < viewport.x * 0.05, "顶栏从左缘起")
	assert_true(bar.end.x > viewport.x * 0.85, "顶栏铺满到齿轮左侧：%s" % bar)
	assert_true(bar.end.x <= gear.position.x + 1.0, "顶栏不压齿轮")
	assert_false(ui._title.visible, "命令列不带标题")
	var panel: Rect2 = ui._panel.get_global_rect()
	assert_true(panel.position.y >= bar.end.y, "命令列在顶栏下")
	# 对白框：不透明羊皮纸，按 1920 稿 (752,872,1152,184) 等比。
	var dialogue: Rect2 = view.dialogue.get_global_rect()
	assert_true(view.dialogue.visible, "问候留在对白框")
	assert_true(view.dialogue.get_theme_stylebox(&"panel") is StyleBoxTexture, "羊皮纸框")
	assert_almost_eq(dialogue.size.x, 1152.0 * k, 2.0)
	assert_almost_eq(dialogue.size.y, 184.0 * k, 2.0)
	assert_eq(coordinator.text_box.normal_ink, ParchmentSkin.INK, "纸上深墨字")
	# 立绘下沿不露：落在对白框里或屏幕外。
	if view.clerk.visible:
		var clerk: Rect2 = view.clerk.get_global_rect()
		assert_true(
			(
				clerk.end.y >= viewport.y - 1.0
				or dialogue.encloses(Rect2(clerk.end - Vector2.ONE, Vector2.ONE))
			),
			"立绘下沿 %s 不露在对白框外" % clerk
		)
	# 左下角提示条：命令列左缘对齐，在屏幕下部、不压对白框。
	var hints: HdKeyHints = view.key_hints
	assert_true(hints.visible, "提示条亮着")
	var strip: Rect2 = hints.get_global_rect()
	assert_almost_eq(strip.position.x, panel.position.x, 2.0 * k + 1.0, "与命令列左缘对齐")
	assert_true(strip.position.y > viewport.y * 0.8, "在底边")
	assert_false(strip.intersects(dialogue), "不压对白框")
	assert_false(strip.intersects(panel), "不压命令列")
	assert_true(DisabledHint.paper_mode(ui), "灰项说明用纸签")


func test_root_menus_have_row_icons() -> void:
	var art: ArtResolver = ArtResolver.new()
	for facility: StringName in FacilityMenuFlow.COMMANDS:
		var keys: Array = UiSkinHd.MENU_ICONS.get("facility." + String(facility), [])
		var commands: Array = (
			FacilityMenuFlow.COMMANDS[facility] + FacilityMenuFlow.MODERN_COMMANDS.get(facility, [])
		)
		assert_eq(keys.size(), commands.size(), "%s 每个命令都有图标键" % facility)
		for key: String in keys:
			assert_not_null(UiSkinHd.icon(art, key), "%s 图标 %s 已入库" % [facility, key])
	assert_not_null(UiSkinHd.icon(art, UiSkinHd.LEAVE_ICON), "离开的门图标")


func test_paper_dialogue_recolors_printed_text() -> void:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	box.normal_ink = UiSkinHd.CREAM
	var line: FormattedText = FormattedText.new()
	line.text = "哎呀呀"
	box.present(line)
	box.tick(10.0)
	box.normal_ink = ParchmentSkin.INK
	for cell: Dictionary in box._lines[0]:
		var color: Color = cell["color"]
		assert_eq(color, ParchmentSkin.INK, "已印出的常态字换成深墨")


## 酒馆根菜单不再为行尾标价留宽，最长的“与航海者闲聊”也要显示完整。
## 主导 11-19：酒馆用标准右侧窄框，提示条留在左下角，不挪到对白框上方。
func test_pub_menu_width_and_hints() -> void:
	get_window().size = Vector2i(1920, 1080)
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	var ui: GameUi = coordinator.ui
	var current: FacilitySession = FacilitySession.new(
		&"pub", coordinator.session.data.id_of(&"original:port:1")
	)
	coordinator.present_facility(current)
	var options: Array[MenuOption] = []
	for command: StringName in FacilityMenuFlow.COMMANDS[&"pub"]:
		options.append(MenuOption.make(options.size(), TextRef.ui("facility.pub.%s" % command)))
	ui.choose(MenuSpec.make(&"facility.pub", options))
	for frame: int in 6:
		await get_tree().process_frame
	coordinator.present_facility(current)
	for frame: int in 4:
		await get_tree().process_frame
	assert_null(ui._buttons[4].get_node_or_null(^"NoteTag"))
	assert_null(ui._buttons[4].get_node_or_null(^"Note"))
	assert_almost_eq(ui._panel.size.x, 368.0, 1.0)
	var view: FacilityView = ui.facility_view
	var strip: Rect2 = view.key_hints.get_global_rect()
	var dialogue: Rect2 = view.dialogue.get_global_rect()
	assert_almost_eq(dialogue.position.x, 752.0, 1.0, "标准窄框左缘（设计稿 752 列）")
	assert_lt(strip.end.x, dialogue.position.x, "提示条在对白框左边")
	assert_gt(strip.end.y, dialogue.position.y, "提示条留在左下角，不抬到对白框上方")
	assert_false(strip.intersects(dialogue), "不压对白框")
	assert_false(strip.intersects(view.nameplate.get_global_rect()), "不压名牌")
	assert_false(strip.intersects(ui._panel.get_global_rect()), "不压命令列")
	# clip_tooltip 仅在图标、文字和两侧边距合计超出行宽时保留提示。
	for pixels: Vector2i in SIZES:
		get_window().size = pixels
		await wait_process_frames(6)
		for row: Button in ui._buttons:
			assert_eq(row.tooltip_text, "", "%s 整行显示 %s" % [pixels, row.text])
	ui.cancel()


## 线 3 名牌称呼名单 2026-11-13（主导定方案 A）：旅馆按店主立绘性别分键，组 0～3 老板娘、4～6 老板。
func test_lodge_nameplate_by_tileset() -> void:
	for tileset: int in 7:
		var key: StringName = FacilityChrome.speaker_key(&"lodge", tileset)
		assert_eq(key, &"lodge_male" if tileset >= 4 else &"lodge", "图块组 %d" % tileset)
	assert_eq(FacilityChrome.speaker_key(&"pub", 5), &"pub", "别的设施不变")
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	var ui: GameUi = coordinator.ui
	assert_eq(
		ui.label(TextRef.ui("facility.speaker", [&"lodge"])),
		ui.label(TextRef.ui("facility.landlady"))
	)
	assert_eq(
		ui.label(TextRef.ui("facility.speaker", [&"lodge_male"])),
		ui.label(TextRef.ui("facility.innkeeper"))
	)


## 主导 11-19：酒-03 问句卡答否回到根菜单时，焦点落在“水手雇用”（第一行），不跳到别的行。
func test_pub_root_focus_returns_to_recruit() -> void:
	get_window().size = Vector2i(1920, 1080)
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	var ui: GameUi = coordinator.ui
	var current: FacilitySession = FacilitySession.new(
		&"pub", coordinator.session.data.id_of(&"original:port:1")
	)
	coordinator.present_facility(current)
	var options: Array[MenuOption] = []
	for index: int in 7:
		options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	ui.choose(MenuSpec.make(&"facility.pub", options))
	for frame: int in 4:
		await get_tree().process_frame
	ui._buttons[2].grab_focus()
	ui.submit(Choice.answer(0))
	var question: TextRef = TextRef.ui("facility.say.pub.recruit_confirm")
	ui.confirm(question)
	for frame: int in 4:
		await get_tree().process_frame
	ui.submit(Choice.answer(0))
	ui.choose(MenuSpec.make(&"facility.pub", options))
	for frame: int in 4:
		await get_tree().process_frame
	var focus: Control = get_viewport().gui_get_focus_owner()
	assert_eq(focus, ui._buttons[0], "答否回根菜单，焦点在“水手雇用”")
	ui.cancel()


## A3 酒馆盘点（11-19）：赌博、询问消息这类子菜单行都放得下时不翻页。实机 1280 档按钮按字形高 35、
## 行距 33，照“行数×行距”给滚动区会把末行判成残行藏掉；行都放得下时要按实际内容高度给。
func test_pub_submenu_rows_all_visible() -> void:
	get_window().size = Vector2i(1280, 720)
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	var ui: GameUi = coordinator.ui
	var current: FacilitySession = FacilitySession.new(
		&"pub", coordinator.session.data.id_of(&"original:port:1")
	)
	coordinator.present_facility(current)
	var options: Array[MenuOption] = [
		MenuOption.make(0, TextRef.ui("pub.blackjack")), MenuOption.make(1, TextRef.ui("pub.dice"))
	]
	# 赌博已改照根菜单画（主导 11-19 裁定 A），讲述见闻已迁至 HdLedgerView；这里用仍在子菜单里的女侍“聊天”话题菜单。
	ui.choose(MenuSpec.make(&"pub.waitress.topic", options))
	for frame: int in 4:
		await get_tree().process_frame
	var content: float = ui._list.get_combined_minimum_size().y
	# 行距比按钮矮（模拟实机）：两行都放得下时给足内容高度。
	var short: float = content / 2.0 - 2.0
	assert_almost_eq(FacilityChrome.rows_height(ui, 2, short), content, 0.5, "两行放得下按内容高")
	# 放不下全部行时仍按整行行距翻页。
	assert_almost_eq(FacilityChrome.rows_height(ui, 1, short), short, 0.5, "一屏一行按行距")
	for button: Button in ui._buttons:
		assert_gt(button.modulate.a, 0.0, "%s 不被当成残行藏掉" % button.text)
	ui.cancel()
