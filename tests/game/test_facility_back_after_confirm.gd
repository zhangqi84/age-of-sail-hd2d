# 验收：无（RC-071 回归用例：设施里确认流程结束后“返回”仍在且可见；RC1 现象在 main 上未复现）
# 需求：RC-071（RCW-0020）：设施里确认作答、对白之后，工作列表与设施根菜单仍有“返回”。
# RC 包早于 #667（居中是/否小窗）；当前实现按真实顺序走一遍做回归。
extends GutTest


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
	assert_true(session.reset_title())
	coordinator.attach_session(session)
	return coordinator


func _root() -> MenuSpec:
	var options: Array[MenuOption] = [
		MenuOption.make(0, TextRef.ui("common.yes")), MenuOption.make(1, TextRef.ui("common.no"))
	]
	return MenuSpec.make(&"facility.guild", options)


func _jobs() -> TableMenuSpec:
	var spec: TableMenuSpec = TableMenuSpec.new()
	spec.id = &"guild.jobs"
	for index: int in 3:
		spec.options.append(MenuOption.make(index, TextRef.ui("common.yes")))
		spec.cells.append([TextRef.ui("common.yes"), TextRef.ui("common.no")])
	return spec


func test_back_survives_confirm_and_dialogue() -> void:
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	var ui: GameUi = coordinator.ui
	var current: FacilitySession = FacilitySession.new(
		&"guild", coordinator.session.data.id_of(&"original:port:33")
	)
	coordinator.present_facility(current)
	for step: String in ["root", "jobs", "confirm", "text", "jobs", "root"]:
		match step:
			"root":
				ui.choose(_root())
			"jobs":
				ui.choose(_jobs())
			"confirm":
				ui.confirm(TextRef.ui("common.yes"))
			"text":
				var text: FormattedText = FormattedText.new()
				text.text = "这样可走不了。"
				coordinator.text_box._start(text)
				coordinator.text_box.tick(10.0)
		for frame: int in 4:
			await get_tree().process_frame
		coordinator.present_facility(current)
		await get_tree().process_frame
		if step in ["root", "jobs"]:
			var back: Button = ui._facility_back
			assert_true(is_instance_valid(back), "%s：有返回" % step)
			if is_instance_valid(back):
				assert_true(back.is_visible_in_tree(), "%s：返回可见" % step)
		if step == "text":
			coordinator.text_box.active = false
			coordinator.text_box._panel.hide()
		elif ui.active:
			ui.submit(Choice.answer(0))
