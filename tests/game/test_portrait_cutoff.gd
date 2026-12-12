# 验收：无（用户 2026-11-08：立绘只画到腰，截断边在任何窗口比例、任何对话框版式下都不能露出来）
# 对话框底改不透明（设施对话框、造船详情对话框与 HD 文字框）；剧情立绘按方案 A（用户 11-09）高 80%、
# 头顶留白 4%，下沿压进剧情框、不超过框底；结局立绘底边压进文字框上沿以下 StoryOverlay.STAND_SINK；
# 立绘贴图都是方图，按比例居中时正好填满、底边不上浮。
extends GutTest

const SIZES: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1920, 1080),
	Vector2i(1920, 1200),
	Vector2i(1440, 1080),
	Vector2i(2560, 1080),
]

var _art: ArtResolver
var _size: Vector2i


func before_each() -> void:
	_art = HdMenuLayout.art
	_size = get_window().size


func after_each() -> void:
	HdMenuLayout.art = _art
	get_window().size = _size


func test_dialog_boxes_are_opaque_menus_stay_translucent() -> void:
	var art: ArtResolver = ArtResolver.new()
	var dialog: HdPanelStyle = UiSkinHd.thin(art, &"hd2d.dialog.frame")
	assert_eq(dialog.fill.a, 1.0, "设施、造船详情对话框不透明")
	assert_eq(dialog.copy().fill.a, 1.0, "副本保留底色")
	var menu: HdPanelStyle = UiSkinHd.thin(art, &"hd2d.panel.frame")
	assert_lt(menu.fill.a, 1.0, "菜单等面板仍半透明")
	var text: HdPanelStyle = UiSkinHd.opaque(UiSkinHd.text_panel(menu)) as HdPanelStyle
	assert_eq(text.fill.a, 1.0, "HD 文字框底不透明")
	assert_lt(menu.fill.a, 1.0, "不改原样式")
	var body: StyleBoxFlat = text.boxes()[1]
	assert_eq(body.bg_color.a, 1.0)


func test_story_stand_bottom_sinks_into_dialog_at_every_size() -> void:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	var overlay: StoryOverlay = StoryOverlay.new()
	overlay.time_scale = 0.0
	add_child_autofree(overlay)
	overlay.configure(ArtResolver.new(), box)
	for size: Vector2i in SIZES:
		get_window().size = size
		await get_tree().process_frame
		overlay._layout()
		var viewport: Vector2 = overlay.get_viewport().get_visible_rect().size
		var frame: Rect2 = HdStoryBox.box_rect(viewport)
		var safe: Rect2 = DisplayLayout.safe_rect(viewport)
		for picture: TextureRect in [overlay._solo, overlay._stands[StoryOverlay.STAND_LEFT]]:
			var rect: Rect2 = Rect2(picture.position, picture.size)
			assert_almost_eq(rect.size.x, rect.size.y, 0.01, "%s 方框" % size)
			assert_gt(rect.end.y, frame.position.y + viewport.y * 0.03, "%s 底边压进对话框" % size)
			assert_lte(rect.end.y, frame.end.y + 0.01, "%s 底边不超过剧情框底边" % size)
			assert_gte(rect.position.y, 0.0, "%s 顶边不出画面" % size)
			if picture != overlay._solo:
				continue
			# 用户 11-09 选方案 A：高 80%、头顶留白 4%；下沿压不进框时加高到压进，放不下时以框底为限。
			# 只核单人位：两人同屏的站位在窄屏缩小（test_two_stands_never_overlap_at_every_size）。
			var expected: float = clampf(
				viewport.y * 0.8,
				frame.position.y + viewport.y * StoryOverlay.STAND_SINK - rect.position.y,
				frame.end.y - rect.position.y
			)
			assert_almost_eq(rect.size.y, expected, 0.5, "%s 方案 A 高度" % size)
			assert_almost_eq(
				rect.position.y, safe.position.y + viewport.y * 0.04, 0.5, "%s 头顶留白 4%%" % size
			)


## 用户 11-09：窄屏两人同屏时左右立绘缩小到不相交；下沿仍压进剧情框、不超过框底；单人位不受影响。
func test_two_stands_never_overlap_at_every_size() -> void:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	var overlay: StoryOverlay = StoryOverlay.new()
	overlay.time_scale = 0.0
	add_child_autofree(overlay)
	overlay.configure(ArtResolver.new(), box)
	for size: Vector2i in SIZES:
		get_window().size = size
		await get_tree().process_frame
		overlay._layout()
		var viewport: Vector2 = overlay.get_viewport().get_visible_rect().size
		var frame: Rect2 = HdStoryBox.box_rect(viewport)
		var left: Rect2 = overlay._stands[StoryOverlay.STAND_LEFT].get_rect()
		var right: Rect2 = overlay._stands[StoryOverlay.STAND_RIGHT].get_rect()
		assert_false(left.intersects(right), "%s 两人立绘不相交" % size)
		for rect: Rect2 in [left, right]:
			assert_almost_eq(rect.size.x, rect.size.y, 0.01, "%s 方框" % size)
			assert_gt(rect.end.y, frame.position.y + viewport.y * 0.03, "%s 底边压进对话框" % size)
			assert_lte(rect.end.y, frame.end.y + 0.01, "%s 底边不超过剧情框底边" % size)
		var solo: Rect2 = overlay._solo.get_rect()
		assert_almost_eq(solo.end.y, left.end.y, 0.5, "%s 下沿与单人位一致" % size)
		assert_gte(solo.size.y, left.size.y, "%s 单人位不缩" % size)


## 用户 11-08：立绘大小与位置整段对话固定。镜头推近、拉远、平移只动插图，立绘不跟着缩放移动；
## 说话人不再轻推放大，单人位换人只淡入淡出、不滑动。
func test_story_stands_stay_put_under_camera_and_speaker_changes() -> void:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	var overlay: StoryOverlay = StoryOverlay.new()
	overlay.time_scale = 0.0
	add_child_autofree(overlay)
	overlay.configure(ArtResolver.new(), box)
	get_window().size = Vector2i(1920, 1080)
	await get_tree().process_frame
	overlay._layout()
	var pictures: Array[TextureRect] = [overlay._solo]
	for stand: StringName in [StoryOverlay.STAND_LEFT, StoryOverlay.STAND_RIGHT]:
		pictures.append(overlay._stands[stand])
	var before: Array[Rect2] = []
	for picture: TextureRect in pictures:
		before.append(picture.get_global_rect())
	for camera: Dictionary in [
		{"kind": "push_in", "to_scale": 1.2, "seconds": 0.0},
		{"kind": "pan", "offset": [0.0, -0.2], "seconds": 0.0},
	]:
		overlay.apply_camera(camera)
		await get_tree().process_frame
		for index: int in pictures.size():
			assert_eq(pictures[index].get_global_rect(), before[index], "镜头 %s 不动立绘" % camera)
	assert_false(overlay._stage.is_ancestor_of(overlay._solo), "立绘不在镜头层里")
	overlay._refresh_focus()
	for picture: TextureRect in pictures:
		assert_eq(picture.scale, Vector2.ONE, "说话人不放大")


## 剧情、结局、选主角都按方图排版：仓库里的半身立绘必须是方图，否则按比例居中后底边会上浮露出截断边。
func test_portrait_art_is_square() -> void:
	var art: ArtResolver = ArtResolver.new()
	var index: Dictionary = ArtResolver._object(art.art_directory.path_join("shared/index.json"))
	var assets: Dictionary = index.get("assets", {})
	var checked: int = 0
	for key: String in assets:
		if not (key.ends_with(":bust") or key.begins_with("original:portrait:")):
			continue
		# :face 是小头像、:plate 是单挑名牌头肩像（200×232，另由下一条查），都不是方形半身立绘。
		if key.ends_with(":face") or key.ends_with(":plate"):
			continue
		var texture: Texture2D = art.resolve(StringName(key), &"shared") as Texture2D
		if texture == null:
			continue
		checked += 1
		assert_eq(texture.get_width(), 512, key + " 宽 512")
		# 加长半身像（键尾 :bust_tall，美术补长了下半身）只要求不矮于宽；其余都是 512 见方。
		if key.ends_with(":bust_tall"):
			assert_gte(texture.get_height(), 512, key + " 加长半身像不矮于 512")
		else:
			assert_eq(texture.get_height(), 512, key + " 512 见方")
	assert_gt(checked, 100, "核到了立绘")


## 单挑名牌头肩像（<立绘键>:plate、original:person:N:plate）按定稿 B 规格 200×232（主导 11-21）；
## 还没入库（main）时没有可核的键，跳过。
func test_duel_plate_art_is_200_by_232() -> void:
	var art: ArtResolver = ArtResolver.new()
	var index: Dictionary = ArtResolver._object(art.art_directory.path_join("shared/index.json"))
	var assets: Dictionary = index.get("assets", {})
	var checked: int = 0
	for key: String in assets:
		if not key.ends_with(":plate"):
			continue
		var texture: Texture2D = art.resolve(StringName(key), &"shared") as Texture2D
		if texture == null:
			continue
		checked += 1
		assert_eq(Vector2i(texture.get_size()), Vector2i(200, 232), key)
	if checked == 0:
		pass_test("名牌头肩像还没入库")
