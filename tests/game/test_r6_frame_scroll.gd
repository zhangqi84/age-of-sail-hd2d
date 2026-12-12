# 验收：ACC-M13-INPUT、ACC-X-DEVICE
# #302/#299：行高与滚动必须来自同一整数步长，全部列表复用机关控制器。
extends GutTest

var original_size: Vector2i


func before_each() -> void:
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame


func after_each() -> void:
	get_window().size = original_size
	UiScale.configure(1.0, 100)
	await get_tree().process_frame


func test_shared_controller_exists_for_all_row_families() -> void:
	assert_true(PackFiles.exists("res://game/ui/widgets/frame_scroll_controller.gd"))


func test_list_rebuild_before_queued_reveal_does_not_retain_freed_focus_rows() -> void:
	# headless初始可为64×64；这里只核销毁边界，不把小视口称作可用业务界面。
	get_window().size = Vector2i(64, 64)
	await wait_process_frames(2)
	var spec: TableMenuSpec = TableMenuSpec.new()
	spec.columns = [TextRef.ui("common.confirm")]
	for index: int in 20:
		spec.options.append(MenuOption.make(700 + index, TextRef.ui("common.confirm"), index != 0))
		spec.cells.append([TextRef.ui("common.confirm")])
	var panels: Array[ListPanel] = [ListPanel.new(), ItemPicker.new()]
	var answers: Array[Choice] = []
	for panel: ListPanel in panels:
		add_child_autofree(panel)
		panel.answered.connect(func(choice: Choice) -> void: answers.append(choice))
		panel.build(spec, func(ref: TextRef) -> String: return String(ref.id))
		# 控制焦点通知与子节点销毁的交错；这是生命周期单测，不冒称原生输入。
		var obsolete: Button = panel._all_buttons[1]
		panel._focused(obsolete, 1)
		obsolete.get_parent().remove_child(obsolete)
		obsolete.free()
		panel.fit_area(Vector2(480, 600))
	await wait_process_frames(4)
	for panel: ListPanel in panels:
		assert_true(answers.is_empty(), "旧焦点的延迟滚入不能提交答案")
		assert_gt(panel.buttons.size(), 0)
		for button: Button in panel.buttons:
			assert_true(is_instance_valid(button))
			assert_same(button.get_parent(), panel._rows)
		assert_eq(spec.options[0].value, 700)
		var last: MenuOption = spec.options.back()
		assert_eq(last.value, 719)


func test_deferred_geometry_after_removal_does_not_access_viewport() -> void:
	var host: GameUi = _menu()
	await wait_process_frames(5)
	var controller: FrameScrollController = host._frame_scroll
	controller._geometry_changed.call_deferred()
	controller.get_parent().remove_child(controller)
	await wait_process_frames(2)
	assert_false(controller.is_inside_tree())
	assert_false(controller.allowed())
	host._panel.add_child(controller)
	host.release_for_quit()
	host.free()


func test_initially_hidden_button_restores_original_hover_filter() -> void:
	var host: GameUi = _menu()
	await wait_process_frames(5)
	var last: Button = host._buttons.back()
	assert_eq(last.modulate.a, 0.0, "末行初始在屏外")
	var original: int = last.get_meta(&"whole_row_mouse")
	assert_ne(original, Control.MOUSE_FILTER_IGNORE)
	host._frame_scroll.reveal(last)
	await wait_process_frames(4)
	assert_gt(last.modulate.a, 0.0, "末行已完整滚入")
	assert_eq(last.mouse_filter, original, "恢复显隐前的hover过滤")
	host.release_for_quit()
	host.free()


func test_phone_clasp_hotspots_stay_inside_safe_viewport() -> void:
	get_window().size = Vector2i(2532, 1170)
	UiScale.configure(3.0, 100, Vector2(2532, 1170))
	await wait_process_frames(2)
	var host: GameUi = _menu()
	host.release_for_quit()
	host.facility_view.hide()
	var spec: MenuSpec = MenuSpec.make(&"fixture.phone")
	for index: int in 24:
		spec.options.append(MenuOption.make(index, TextRef.ui("common.confirm")))
	host.choose(spec)
	await wait_process_frames(6)
	var safe: Rect2 = DisplayLayout.safe_rect(Vector2(get_window().size)).grow(0.05)
	for hint: Button in [host._rivet_up, host._rivet_down]:
		assert_true(hint.visible)
		assert_gte(hint.size.y, 132.0, "保留44pt热区")
		assert_true(safe.encloses(hint.get_global_rect()), "完整热区不得越安全区")
	host.release_for_quit()
	host.free()


func test_phone_combat_clasp_images_stay_inside_safe_viewport() -> void:
	get_window().size = Vector2i(2532, 1170)
	UiScale.configure(3.0, 100, Vector2(2532, 1170))
	await wait_process_frames(2)
	var overlay: CombatOverlay = CombatOverlay.new()
	add_child_autofree(overlay)
	var theme: Theme = Theme.new()
	theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	UiSkin.apply(theme, ArtResolver.new())
	overlay.root.theme = theme
	overlay.begin()
	for index: int in 24:
		overlay.add_button("命令 %d" % index, &"command", index)
	await wait_process_frames(6)
	var safe: Rect2 = DisplayLayout.safe_rect(Vector2(get_window().size)).grow(0.05)
	for hint: FacilityScrollHint in [overlay.frame_scroll.up, overlay.frame_scroll.down]:
		assert_true(hint.visible)
		assert_gte(hint.size.y, 132.0, "保留44pt热区")
		for picture: TextureRect in [hint._slot, hint._clasp]:
			assert_not_null(picture.texture)
			assert_true(safe.encloses(picture.get_global_rect()), "机关贴图也必须完整可见")


func _menu() -> GameUi:
	var host: GameUi = GameUi.new()
	add_child(host)
	var base: Theme = Theme.new()
	base.default_font = FontResolver.new().resolve(&"zh_Hans")
	UiSkin.apply(base, ArtResolver.new())
	host._root.theme = base
	host.text_service = TextService.load_from("res://content/text")
	host.facility_view.open_facility(ArtResolver.new(), &"market", 0, "港口", "交易所", "", 1)
	var spec: MenuSpec = MenuSpec.make(&"facility.market")
	for index: int in 12:
		spec.options.append(MenuOption.make(100 + index, TextRef.ui("common.confirm")))
	host.choose(spec)
	return host
