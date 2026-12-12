# 验收：无（A3 ⑦ 酒-10 女侍菜单态与询问消息、赌博二级菜单：女侍胸像下沿压出屏幕底边、站老板左前方三档一致、命令列照根菜单画、末行“回吧台”）
extends GutTest

var host: GameUi
var art: ArtResolver
var window_size: Vector2i


func before_each() -> void:
	GameInputActions.register()
	window_size = get_window().size
	get_window().size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	art = HdMenuLayout.art
	# 设施画面显示时会按美术目录查索引：给一个空目录，免得空引用。
	HdMenuLayout.art = ArtResolver.new("user://a3_pub_none", "user://none")
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_window().size = window_size
	await get_tree().process_frame


## 主导 11-18（立绘下沿必须遮住）：女侍菜单下对白框可能空着，胸像（512 方图，底下透明 4 像素）
## 在 1280、1366、1920 三档的不透明下沿都要压过视口底边；头顶位置不动（定稿帧 10 的 216 行）。
func test_barmaid_bust_bottom_reaches_viewport_bottom() -> void:
	var view: FacilityView = host.facility_view
	view.facility = &"pub"
	view._art = HdMenuLayout.art
	var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	view.background.texture = ImageTexture.create_from_image(image)
	view.barmaid.texture = ImageTexture.create_from_image(image)
	view.show()
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1920, 1080)]:
		get_window().size = size
		UiScale.configure(1.0, 100, Vector2(size))
		await wait_process_frames(2)
		view.fit_area()
		var bottom: float = view.get_viewport().get_visible_rect().size.y
		var rect: Rect2 = Rect2(view.barmaid.position, view.barmaid.size)
		var clear: float = rect.size.y * 4.0 / 512.0
		assert_true(
			rect.end.y - clear >= bottom - 0.5,
			"%s：女侍不透明下沿 %.1f 未到底边 %.1f" % [size, rect.end.y - clear, bottom]
		)
		var k: float = view.layout_scale() / 1.5
		var top: float = view.design_area().position.y + 216.0 * k
		assert_almost_eq(rect.position.y, top, 1.0, "%s：头顶位置不动" % size)
		# 主导 11-19：女侍在老板左前方、三档一致，中线落在设计稿 1040 列附近（定稿帧 10 约 1060）。
		var center: float = (rect.get_center().x - view.design_area().position.x) / k
		assert_almost_eq(center, 1040.0, 2.0, "%s：女侍中线（设计稿列）" % size)


## 定稿帧 10：女侍菜单照根菜单画，末行写“回吧台”，四行借现有图标（发现物、道具、舰队、闲聊）。
func test_waitress_menu_is_root_like_with_back_to_bar() -> void:
	assert_true(FacilityChrome.root_like(&"pub.waitress", &"pub"))
	var back: String = FacilityChrome.ROOT_LIKE[&"pub.waitress"]
	assert_eq(back, "pub.waitress.back")
	assert_eq(host.label(TextRef.ui("pub.waitress.back")), "回吧台")
	var icons: Array = UiSkinHd.MENU_ICONS["pub.waitress"]
	assert_eq(icons, ["info.discoveries", "sail.items", "info.fleet", "verb.gossip"])


## 主导 11-19 裁定 A：女侍“询问消息”、赌博两个二级菜单照女侍菜单替换命令列，无标题，末行“返回”，
## 行首借现有图标（每行都有图，整列才显示）。
func test_pub_second_level_menus_are_root_like() -> void:
	for menu: StringName in [&"pub.waitress.topic", &"pub.gamble"]:
		assert_true(FacilityChrome.root_like(menu, &"pub"), "%s 照根菜单画" % menu)
		var back: String = FacilityChrome.ROOT_LIKE[menu]
		assert_eq(host.label(TextRef.ui(back)), "返回")
		assert_false(String(menu) in ParchmentSkin.MENUS, "%s 不走羊皮纸子菜单" % menu)
	var topic: Array = UiSkinHd.MENU_ICONS["pub.waitress.topic"]
	assert_eq(topic.size(), 3, "询问消息三行都有图标")
	var gamble: Array = UiSkinHd.MENU_ICONS["pub.gamble"]
	assert_eq(gamble.size(), 2, "赌博两行都有图标")


## 用户 11-19：酒馆酒客头像按城市美术分区映射到组（南北欧合用 europe，其余同名），取
## modern:portrait:patron:<组>:<n>（带 :face）；该组没入库返回空（调用方走通用池）；挑哪张由随机脸号决定，不另取随机。
func test_pub_patron_portrait_by_culture_region() -> void:
	var root: String = "user://a3_pub_patron"
	DirAccess.make_dir_recursive_absolute(root.path_join("shared"))
	var assets: Dictionary = {}
	for n: int in 3:
		assets["modern:portrait:patron:europe:%d:face" % n] = "portraits/x/face_156.png"
	assets["modern:portrait:patron:africa:0:face"] = "portraits/y/face_156.png"
	var file: FileAccess = FileAccess.open(root.path_join("shared/index.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"assets": assets}))
	file.close()
	var patrons: ArtResolver = ArtResolver.new("user://a3_pub_none", root)
	var picked: StringName = PortraitIds.pub_patron(patrons, &"south_europe", 0xC000 | 4)
	assert_eq(picked, &"modern:portrait:patron:europe:1", "南欧退到 europe 组，4 % 3 = 1")
	assert_eq(
		PortraitIds.pub_patron(patrons, &"africa", 0xC000 | 7),
		&"modern:portrait:patron:africa:0",
		"非洲有自己的组"
	)
	assert_eq(PortraitIds.pub_patron(patrons, &"japan", 5), &"", "日本组没入库走通用池")
	assert_eq(PortraitIds.pub_patron(patrons, &"islamic", 5), &"", "伊斯兰组没入库走通用池")
	assert_eq(PortraitIds.pub_patron(patrons, &"", 5), &"", "不在港口里也走通用池")


## A3 酒-12：送礼确认句把道具名填进去（原 {0} 缺类型，实机印出“将{0}送给她吗？”）。
func test_gift_confirm_names_item() -> void:
	var line: String = host.label(TextRef.ui("pub.waitress.gift_confirm", ["王冠"]))
	assert_eq(line, "将王冠送给她吗？")
