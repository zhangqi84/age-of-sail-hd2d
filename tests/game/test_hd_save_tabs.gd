# 验收：无（图 13 存读档纸面，标题仅可读档，游戏内模式按真实菜单）
extends HdReleaseTest


func after_each() -> void:
	HdSaveLayout.load_only = false
	await super.after_each()


func _open(load_only: bool, saving: bool = false) -> GameUi:
	HdSaveLayout.load_only = load_only
	var host: GameUi = GameUi.new()
	host.text_service = TextService.load_from("res://content/text")
	add_child_autofree(host)
	var spec: SaveMenuSpec = SaveMenuSpec.new()
	spec.id = &"app.save" if saving else &"app.load"
	spec.saving = saving
	spec.cancellable = true
	spec.title = TextRef.ui("menu." + String(spec.id))
	for index: int in 7:
		spec.options.append(MenuOption.make(index, TextRef.ui("save.empty_slot", [index + 1])))
		spec.slots.append(SaveSlotStatus.new())
	host.choose(spec)
	await wait_process_frames(4)
	return host


func test_title_load_shows_only_load_mode() -> void:
	var host: GameUi = await _open(true)
	assert_eq(host._title.text, host.label(TextRef.ui("menu.app.load")))
	assert_false(host._menu_column.has_node(^"HdSaveTabs"))
	assert_eq(host._slot_list.rows_per_page, 4)
	var hints: HdKeyHints = host._slot_list.get_node(^"HintBar")
	hints.set_device(&"controller")
	assert_eq(str(hints.items()[1][2]), host.label(TextRef.ui("save.tab_load")))
	assert_false(host._panel.get_global_rect().intersects(hints.get_global_rect()))
	assert_true(await RealInput.click_control(get_tree(), host._facility_back))
	assert_false(host.active)


func test_in_game_save_keeps_back_outside_scroll() -> void:
	var host: GameUi = await _open(false, true)
	var back: Rect2 = host._facility_back.get_global_rect()
	assert_eq(host._title.text, host.label(TextRef.ui("menu.app.save")))
	assert_false(host._scroll.is_ancestor_of(host._facility_back))
	host._slot_list.turn_page(1)
	await wait_process_frames(3)
	assert_eq(host._facility_back.get_global_rect(), back)
	assert_true(await RealInput.click_control(get_tree(), host._slot_list.buttons[0]))
	assert_false(host.active)


func test_valid_slot_shows_real_thumbnail_and_medallion() -> void:
	var host: GameUi = await _open(false)
	var list: SaveSlotList = host._slot_list
	var status: SaveSlotStatus = list._spec.slots[0]
	status.exists = true
	status.valid = true
	status.info = SaveSlotInfo.new()
	status.info.hero_id = 0
	status.info.date = GameDate.new()
	var picture: Image = Image.create(32, 18, false, Image.FORMAT_RGB8)
	picture.fill(Color.GREEN)
	status.info.thumbnail = picture.save_png_to_buffer()
	list._spec.options[0].label = TextRef.ui("save.summary", ["存档 1", "若昂", 1522, 5, 24, "里斯本"])
	list.refresh_ui_scale()
	await wait_process_frames(4)
	var row: Button = list._all_buttons[0]
	var thumb: TextureRect = row.get_node(^"HdRow/ThumbFrame/Thumbnail")
	assert_eq(thumb.texture.get_size(), Vector2(32, 18))
	var medal: DialogMedallion = row.get_node(^"HdRow/DialogMedallion")
	assert_true(medal.visible)
	assert_true(row.get_global_rect().encloses(medal.get_global_rect()))
	assert_lt(thumb.get_global_rect().end.x, medal.get_global_rect().position.x)
	assert_false(list._all_buttons[1].has_node(^"HdRow/ThumbFrame"))
	host.cancel()
