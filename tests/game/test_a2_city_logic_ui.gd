# 验收：无（A2 城市对账甲，主导 11-18：系统确认默认“否”、鼠标键帽、入口钮提示按设备、直达键展开根层、海港地图关闭钮）
extends HdReleaseTest

var host: GameUi
var art: ArtResolver


func before_each() -> void:
	await super.before_each()
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	await super.after_each()


func test_system_confirm_defaults_to_no() -> void:
	var ui: GameUi = host
	var ask: Callable = func() -> void: await ui.confirm(TextRef.ui("save.write_confirm", ["1"]))
	ask.call()
	await wait_process_frames(2)
	var focus: Button = get_viewport().gui_get_focus_owner() as Button
	assert_not_null(focus)
	if focus != null:
		assert_eq(focus.text, host.label(TextRef.ui("common.no")), "覆盖存档等系统确认默认在“否”")
	# 用户 11-19 定：焦点在哪个哪个金底；默认焦点“否”金底，“是”深底。
	var yes: Button = host._buttons[0]
	var no: Button = host._buttons[1]
	var gold: StyleBoxFlat = no.get_theme_stylebox(&"normal") as StyleBoxFlat
	var dark: StyleBoxFlat = yes.get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_eq(gold.bg_color, UiSkinHd.PRIMARY_FILL, "焦点“否”金底")
	assert_eq(dark.border_color, UiSkinHd.GOLD_LINE, "“是”深底金细边")
	assert_eq(yes.get_theme_color(&"font_color"), UiSkinHd.CREAM, "“是”奶油字")
	yes.grab_focus()
	gold = yes.get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_eq(gold.bg_color, UiSkinHd.PRIMARY_FILL, "焦点移到“是”就换它金底")


func test_mouse_hints_use_mouse_keycaps() -> void:
	var hud: GameHud = GameHud.new()
	add_child_autofree(hud)
	hud._label = host.label
	var keys: Array[String] = []
	for sets: bool in [false, true]:
		for item: Variant in hud.hint_sets(sets).get(&"mouse", []):
			var row: Array = item
			keys.append(str(row[0]))
	assert_has(keys, "mouse_left")
	assert_has(keys, "mouse_right")


func test_menu_button_caption_follows_device() -> void:
	var hud: GameHud = GameHud.new()
	add_child_autofree(hud)
	hud._label = host.label
	hud.set_device(&"controller")
	assert_eq(hud.city_menu._tip_label.text, host.label(TextRef.ui("hud.menu_button.controller")))
	hud.set_device(&"mouse")
	assert_eq(hud.city_menu._tip_label.text, host.label(TextRef.ui("hud.menu_button.mouse")))


func test_direct_key_submenu_opens_root_column() -> void:
	var hud: GameHud = GameHud.new()
	add_child_autofree(hud)
	await wait_process_frames(1)
	assert_false(hud.city_menu.open)
	hud.set_active_command(-1, &"city.sidebar.menu27")
	assert_true(hud.city_menu.open, "F1、Back 直达子菜单时根层命令列展开")
	assert_eq(hud.active_command, 1, "“人事”高亮")
	hud.set_active_command(-1, &"")
	assert_eq(hud.active_command, 1, "空 id 不误判成第 4 项")


func test_city_map_has_close_button() -> void:
	var panel: MapPanel = MapPanel.new()
	panel.time_scale = 0.0
	panel.art = ArtResolver.new()
	add_child_autofree(panel)
	panel.title = "海港地图"
	var map: CityMapDef = CityMapDef.new()
	map.width = 4
	map.height = 4
	map.tiles.assign([0, 1, 2, 3, 16, 17, 18, 19, 0, 0, 0, 0, 999, 0, 0, 0])
	map.collision_meta.assign([0, 1, 2, 3])
	var tiles: Image = Image.create_empty(256, 240, false, Image.FORMAT_RGBA8)
	panel.open_city(map, tiles, Vector2i(2, 2), [] as Array[Dictionary])
	assert_true(panel._close_button.visible, "右上角关闭钮")
	# 打开后有防误触时间（按真实时钟算，无头跑帧比真实时间快）；同 test_map_panel 直接清掉。
	panel._accept_at = 0
	await RealInput.press(self, panel._close_button)
	await wait_process_frames(2)
	assert_false(panel._open, "点关闭钮收起")
