# 验收：无（RC-134：设施对话框收尾后留着被截成一行的多行表格，像还有下一页）
# HD 设施对话框在文字收尾后留下最后一句台词；放不下的多行内容（旅馆“海港支持度”这类表格）不留，
# 对话框跟着收起（D2）；放得下的短台词照旧留着。1920×1080 与 1282×686 两档。
extends GutTest

const TABLE: String = "里斯本　所属：葡萄牙\n支持度：\n葡萄牙　　40%\n西班牙　　20%\n土耳其　　10%\n英格兰　　10%\n意大利　　10%\n荷兰　　　10%"
const SHORT: String = "欢迎光临。"

var original_size: Vector2i


func before_each() -> void:
	original_size = get_window().size


func after_each() -> void:
	get_window().size = original_size


func test_leftover_line_kept_only_when_it_fits() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		directory = "res://data"
	if not PackFiles.exists(directory.path_join("manifest.json")):
		pending("需要真实生成内容；没有数据不计通过")
		return
	var data: GameData = GameData.load_from(directory)
	for window: Vector2i in [Vector2i(1920, 1080), Vector2i(1282, 686)]:
		get_window().size = window
		await get_tree().process_frame
		for text: String in [TABLE, SHORT]:
			var host: GameUi = GameUi.new()
			var box: GameTextBox = GameTextBox.new()
			var coordinator: GameUiCoordinator = GameUiCoordinator.new()
			add_child_autofree(host)
			add_child_autofree(box)
			add_child_autofree(coordinator)
			coordinator.set_process(false)
			var store: AppSettings = AppSettings.new(MemorySaveBackend.new())
			coordinator.configure(
				host, box, store, store.load_settings(), directory, ArtResolver.new()
			)
			var session: GameSession = GameSession.new(
				data, ScriptedInteraction.new([], fail_test), EventBus.new()
			)
			assert_true(session.reset_title())
			coordinator.attach_session(session)
			var current: FacilitySession = FacilitySession.new(
				&"lodge", data.id_of(&"original:port:0")
			)
			box.speed = 0
			var message: FormattedText = FormattedText.new()
			message.text = text
			box.append(message)
			coordinator.present_facility(current)
			await wait_process_frames(3)
			box.dismiss()
			coordinator.present_facility(current)
			await wait_process_frames(3)
			var view: FacilityView = host.facility_view
			var why: String = "%s %s" % [window, "表格" if text == TABLE else "短台词"]
			if text == TABLE:
				assert_false(view.line.visible, "%s：放不下的表格不留残行" % why)
				assert_false(view.dialogue.visible, "%s：没有台词时对话框收起" % why)
			else:
				assert_true(view.line.visible, "%s：放得下的台词照旧留着" % why)
				assert_eq(view.line.text, SHORT, why)
				assert_true(view.dialogue.visible, why)
			host.queue_free()
			box.queue_free()
			coordinator.queue_free()
			await get_tree().process_frame
