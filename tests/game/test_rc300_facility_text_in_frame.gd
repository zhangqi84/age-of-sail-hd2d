# 验收：无（RC-300，RCW-0174：RC9 Windows 1282×687 伦敦港务所问候画在羊皮纸对白框上方）
# 根菜单与问候同屏时“要出航历险呀！”浮在框上方、框内空白（RC-257 同一句淡字浮出，触发不同）。
# 设施根菜单与问候同屏（问候印完转为只读挂页）时，正文框面板与正文都落在设施羊皮纸对白框里。
# 正式组合根同一接法（GameUiCoordinator + 真实数据），多种窗口尺寸、各设施根菜单。
extends GutTest

const SIZES: Array[Vector2i] = [
	Vector2i(1282, 687), Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)
]
const FACILITIES: Array[StringName] = [&"harbor", &"lodge", &"market", &"palace", &"church"]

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
	if not session.reset_title():
		fail_test("标题会话没建起来：%s" % directory)
		return null
	coordinator.attach_session(session)
	return coordinator


## 照 FacilityMenuFlow：问候追加到正文框，不等键就开根菜单，问候转为只读挂页（GameInteraction._linger_page）。
func _open(coordinator: GameUiCoordinator, facility: StringName) -> void:
	var ui: GameUi = coordinator.ui
	var current: FacilitySession = FacilitySession.new(
		facility, coordinator.session.data.id_of(&"original:port:1")
	)
	coordinator.present_facility(current)
	var greeting: FormattedText = FormattedText.new()
	greeting.text = "要出航历险呀！"
	coordinator.text_box.append(greeting)
	coordinator.text_box.linger()
	var options: Array[MenuOption] = []
	for index: int in 4:
		options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	ui.choose(MenuSpec.make(StringName("facility." + String(facility)), options))
	# 组合根每帧调 present_facility（_process 关着，这里手动跑几帧）。
	for frame: int in 6:
		coordinator.present_facility(current)
		await get_tree().process_frame


func test_greeting_stays_inside_parchment_frame() -> void:
	for pixels: Vector2i in SIZES:
		get_window().size = pixels
		for facility: StringName in FACILITIES:
			var coordinator: GameUiCoordinator = _build()
			if coordinator == null:
				return
			await _open(coordinator, facility)
			_check(coordinator, "%s %s" % [pixels, facility])
			coordinator.ui.cancel()
			coordinator.text_box.dismiss()
			coordinator.present_facility(null)
			await get_tree().process_frame


func _check(coordinator: GameUiCoordinator, where: String) -> void:
	var view: FacilityView = coordinator.ui.facility_view
	var box: GameTextBox = coordinator.text_box
	assert_true(box.active, "%s 问候还挂着" % where)
	assert_true(view.dialogue.visible, "%s 对白框在" % where)
	var frame: Rect2 = view.dialogue.get_global_rect().grow(1.0)
	var panel: Rect2 = box._panel.get_global_rect()
	var body: Rect2 = box._body.get_global_rect()
	gut.p("%s frame=%s panel=%s body=%s" % [where, frame, panel, body])
	assert_true(frame.encloses(panel), "%s 正文框面板 %s 在对白框 %s 里" % [where, panel, frame])
	assert_true(frame.encloses(body), "%s 正文 %s 在对白框 %s 里" % [where, body, frame])
	# 正文首行要露在框里：正文区上沿不高于框上沿、且至少放得下一行。
	var font: Font = box._body.get_theme_font(&"normal_font")
	var line: float = font.get_height(box._body.get_theme_font_size(&"normal_font_size"))
	assert_true(body.size.y + 1.0 >= line, "%s 正文区放得下一行（%s / %s）" % [where, body.size.y, line])


## RCW-0174 的时序：某帧正文算出放不下，对白框连同呈现区往上撑高（RC-208）；随后设施画面重排
## （fit_area：状态栏最小尺寸变化的延迟回调、窗口尺寸变化）把对白框复位，而宿主这几帧快照没变、
## 不再交呈现区。以前正文框留在撑高的旧区域，字浮在框上方约一个框高；现在重排后补交。
func test_relayout_after_grow_moves_text_back_into_frame() -> void:
	get_window().size = Vector2i(1282, 687)
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	await _open(coordinator, &"harbor")
	var view: FacilityView = coordinator.ui.facility_view
	var box: GameTextBox = coordinator.text_box
	var home: Rect2 = view.dialogue.get_global_rect()
	view._grow(home.size.y)
	view._hand_text(box)
	assert_lt(box._panel.get_global_rect().position.y, home.position.y - 1.0, "撑高时正文框跟着往上")
	view.fit_area()
	var current: FacilitySession = FacilitySession.new(
		&"harbor", coordinator.session.data.id_of(&"original:port:1")
	)
	for frame: int in 4:
		coordinator.present_facility(current)
		await get_tree().process_frame
	_check(coordinator, "重排后")
	assert_almost_eq(box._panel.get_global_rect().position.y, home.position.y, 2.0, "正文框回到对白框原位")
	coordinator.ui.cancel()
	coordinator.text_box.dismiss()
	coordinator.present_facility(null)
