# gdlint: disable=max-public-methods
# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# 线4（#397/#408 风格 B 高清）：hd2d.* 切图读 ui_hd2d 清单，按源倍率 2 线性缩放并按倍率缓存；
# hd 变体由 UiSkinHd 构建主题：面板角件、金色选中条与右侧箭头、深棕选中字。
extends GutTest

const ROOT: String = "user://test_ui_skin_hd"


func after_each() -> void:
	UiSkinHd.set_locale(&"zh_Hans")
	UiScale.configure(1.0, 100)


func test_hd2d_row_scales_from_source_basis_at_1080p_and_1440p() -> void:
	var art: ArtResolver = _art()
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var box: StyleBoxTexture = UiSkin.box(art, &"hd2d.test.window")
	# 96×64 原图按 2560×1440 绘制：1080p 倍率 1.5，缩到 0.75 倍。
	assert_eq(box.texture.get_size(), Vector2(72, 48))
	for side: int in 4:
		assert_eq(box.get_texture_margin(side), 18.0, "24px 边按 0.75 取整一次")
		assert_eq(
			box.get_content_margin(side),
			18.0 + roundi(UiScale.px(UiSkin.HD_INNER_PAD)),
			"高清行内容边距＝边框宽度＋统一内边距（文字不贴边框）"
		)
	UiScale.configure(1.0, 100, Vector2(2560, 1440))
	box = UiSkin.box(art, &"hd2d.test.window")
	assert_eq(box.texture.get_size(), Vector2(96, 64), "1440p 原样使用")
	assert_eq(box.get_texture_margin(SIDE_LEFT), 24.0)


func test_hd2d_resample_is_linear_not_nearest() -> void:
	var art: ArtResolver = _art()
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var box: StyleBoxTexture = UiSkin.box(art, &"hd2d.test.window")
	var raw: Image = (art.resolve(&"ui:hd2d.test.window", &"shared") as Texture2D).get_image()
	var nearest: Image = raw.duplicate() as Image
	nearest.resize(72, 48, Image.INTERPOLATE_NEAREST)
	var lanczos: Image = raw.duplicate() as Image
	lanczos.resize(72, 48, Image.INTERPOLATE_LANCZOS)
	assert_true(box.texture.get_image().get_data() == lanczos.get_data(), "高清行用 Lanczos 预缩放")
	assert_false(box.texture.get_image().get_data() == nearest.get_data())


func test_scaled_texture_is_cached_per_factor() -> void:
	var art: ArtResolver = _art()
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var first: Texture2D = UiSkin.box(art, &"hd2d.test.window").texture
	assert_same(UiSkin.box(art, &"hd2d.test.window").texture, first, "同倍率复用缩放结果")
	UiScale.configure(1.0, 125, Vector2(1920, 1080))
	var other: Texture2D = UiSkin.box(art, &"hd2d.test.window").texture
	assert_ne(other, first, "倍率变化后重新缩放")
	assert_eq(other.get_size(), Vector2(90, 60))


## C1 第二步：只剩高清皮肤。界面根按线性过滤；--ui-skin=hd 照旧接受，旧值 b 等忽略并记诊断；
## 不带 hd2d 前缀的旧像素皮肤 id 记错误、给空图。
func test_root_filter_and_retired_skin_option() -> void:
	var root: Control = Control.new()
	UiSkin.prepare_root(root)
	assert_eq(root.texture_filter, CanvasItem.TEXTURE_FILTER_LINEAR)
	assert_eq(UiSkin.body_size(), UiSkinHd.MENU_SIZE)
	Diagnostics.clear()
	UiSkin.configure_from_args(PackedStringArray(["--smoke-title", "--ui-skin=hd"]))
	assert_eq(Diagnostics.history(), [], "hd 是唯一的皮肤，不记诊断")
	UiSkin.configure_from_args(PackedStringArray(["--ui-skin=b"]))
	var history: Array[Dictionary] = Diagnostics.history()
	assert_eq(history.size(), 1)
	if history.size() == 1:
		var retired: StringName = history[0]["code"]
		assert_eq(retired, &"ui.skin_option_retired")
	UiSkin.prepare_root(root)
	assert_eq(root.texture_filter, CanvasItem.TEXTURE_FILTER_LINEAR, "旧参数不改过滤方式")
	Diagnostics.clear()
	var box: StyleBoxTexture = UiSkin.box(_art(), &"test.window")
	assert_null(box.texture, "旧像素皮肤 id 不再取图")
	history = Diagnostics.history()
	assert_true(history.size() >= 1)
	if not history.is_empty():
		var code: StringName = history[0]["code"]
		assert_eq(code, &"ui.skin_id_retired")
	root.free()


func test_facility_frame_uses_basis_for_hd2d_rows() -> void:
	var art: ArtResolver = _art()
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var frame: StyleBoxTexture = UiSkin.facility_frame(UiSkin.box(art, &"hd2d.test.window"), 1.5)
	assert_eq(frame.texture.get_size(), Vector2(72, 48), "高清行按 scale/basis，不再乘 2")
	assert_eq(frame.get_texture_margin(SIDE_TOP), 18.0)


func test_hd_theme_uses_delivered_slices_and_selection_rule() -> void:
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var theme: Theme = Theme.new()
	UiSkin.apply(theme, ArtResolver.new())
	var panel: HdPanelStyle = theme.get_stylebox(&"panel", &"PanelContainer") as HdPanelStyle
	assert_not_null(panel)
	# panel.frame 128×128、边距 32：1080p 下 96×96、边距 24（= 16 设计单位）。
	assert_eq(panel.frame.texture.get_size(), Vector2(96, 96))
	assert_eq(panel.get_content_margin(SIDE_LEFT), 24.0 + roundi(UiScale.px(UiSkin.HD_INNER_PAD)))
	# 方案乙细金线框（用户 2026-11-02）：2 像素黄铜线、圆角 6，不画木纹与角件。
	var body: StyleBoxFlat = panel.boxes()[1]
	assert_eq(body.border_width_left, 2)
	assert_eq(body.corner_radius_top_left, 6)
	assert_eq(body.border_color, HdPanelStyle.BRASS)
	var focus: MenuSelectionStyle = theme.get_stylebox(&"focus", &"Button") as MenuSelectionStyle
	# 用户 2026-10-27：选中行只垫金色选中条，不画箭头贴图，也不画小三角。
	assert_null(focus.arrow, "不画箭头贴图")
	assert_eq(focus.triangle_fill.a, 0.0, "不画小三角")
	assert_eq(theme.get_color(&"font_focus_color", &"Button"), UiSkinHd.SELECTED, "选中字深棕，禁止白字")
	assert_eq(theme.get_color(&"font_color", &"Button"), UiSkinHd.CREAM)
	assert_eq(theme.get_color(&"font_disabled_color", &"Button"), UiSkinHd.DISABLED)
	assert_true(theme.get_stylebox(&"normal", &"Button") is StyleBoxEmpty, "未选中行不画底框")
	assert_eq(theme.default_font_size, UiScale.font_size(UiSkinHd.MENU_SIZE))
	assert_eq(theme.get_type_variation_base(&"HdFramedButton"), &"Button")
	var framed: StyleBoxTexture = (
		theme.get_stylebox(&"normal", &"HdFramedButton") as StyleBoxTexture
	)
	assert_eq(framed.texture.get_size(), Vector2(72, 48), "button 96×64 源图在 1080p 为 72×48")


func test_hd_rows_reserve_icon_slot_and_split_amount() -> void:
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var button: Button = Button.new()
	button.text = "葡萄酒　38"
	UiSkinHd.dress_row(button, &"facility.market", null)
	assert_eq(button.text, "葡萄酒")
	assert_eq((button.get_node(^"Amount") as Label).text, "38", "金额拆到行尾右对齐")
	assert_not_null(button.icon, "图标下一批交付，先留透明图标位")
	assert_eq(button.icon.get_size(), Vector2(36, 36), "24 设计单位 × 1.5")
	assert_same(UiSkinHd.blank_icon(), button.icon, "同尺寸复用")
	button.free()


func test_market_header_sits_under_title_and_is_dropped_with_it() -> void:
	var column: VBoxContainer = VBoxContainer.new()
	var title: Label = Label.new()
	column.add_child(title)
	column.add_child(ScrollContainer.new())
	var texts: Array[String] = ["商品", "价格"]
	UiSkinHd.header(column, texts, 1.5)
	UiSkinHd.header(column, texts, 1.5)
	var header: HBoxContainer = column.get_node(^"HdHeader") as HBoxContainer
	assert_eq(column.get_child(1), header, "表头在标题栏下、滚动区上，重复调用不再加行")
	assert_eq(column.get_child_count(), 3)
	assert_eq((header.get_child(0) as Label).text, "商品")
	assert_eq((header.get_child(1) as Label).horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT)
	assert_eq(header.custom_minimum_size.y, 48.0, "表头行高 48（1920 像素）")
	assert_true(UiSkinHd.HEADERS.has("market.buy.goods"))
	assert_eq(UiSkinHd.HEADERS["market.buy.goods"].size(), 2, "用户定：不加库存列")
	UiSkinHd.drop_title(title, column)
	assert_null(column.get_node_or_null(^"HdHeader"), "换菜单时表头随标题一起回收")
	column.free()


func test_top_bar_meter_shows_stock_number() -> void:
	var bar: HdProgressBar = HdProgressBar.new()
	bar.set_value(8, 25)
	assert_eq(bar.value_label.text, "8/25")
	bar.stock_only = true
	bar.ink = UiSkinHd.CREAM
	bar.warn_low = false
	bar.set_value(3, 25)
	assert_eq(bar.value_label.text, "3", "顶栏粮食、水只写存量")
	assert_eq(bar.value_label.get_theme_color(&"font_color"), UiSkinHd.CREAM, "低于 25% 不标红")
	bar.free()


func test_hd_font_is_source_han_subset_per_locale() -> void:
	UiSkinHd.set_locale(&"zh_Hans")
	assert_true(UiSkinHd.font().get_font_name().begins_with("NK2 Han Sans SC"), "简体界面用 SC 子集")
	assert_ne(UiSkinHd.font(true).get_font_style() & TextServer.FONT_BOLD, 0, "标题用 Bold")
	UiSkinHd.set_locale(&"zh_Hant")
	assert_true(UiSkinHd.font().get_font_name().begins_with("NK2 Han Sans TC"), "繁体界面用 TC 子集")


## #416 第二轮：顶栏图标位在栏内、紧贴字段文字左侧，与栏中线垂直居中；空字段不留位。
func test_top_bar_icon_slots_sit_inside_bar_on_midline() -> void:
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var bar: HdTopBar = HdTopBar.new()
	add_child_autofree(bar)
	bar.size = Vector2(1216, 72)
	var right: Array[String] = ["1522年5月22日", "12,345"]
	bar.set_fields("里斯本", right)
	var slots: Array[Rect2] = bar.icon_slots()
	assert_eq(slots.size(), 3)
	for slot: Rect2 in slots:
		assert_eq(slot.size, Vector2(36, 36), "24 设计单位 × 1.5")
		assert_almost_eq(slot.get_center().y, 36.0, 0.01, "与顶栏中线对齐")
		assert_true(Rect2(Vector2.ZERO, bar.size).encloses(slot), "图标位在栏内")
	var money: Label = bar.right_labels[1]
	assert_almost_eq(slots[2].end.x, money.position.x - 12.0, 0.01, "金币位紧贴资金左侧")
	bar.set_fields("", right)
	assert_eq(bar.icon_slots().size(), 2, "海上左侧字段为空时不留图标位")


## #416：图标按 §4.2 ID 取；清单里没有的（尚未交付）返回空、留透明占位，不报缺图。
func test_icons_resolve_by_manifest_and_missing_ones_stay_blank() -> void:
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var art: ArtResolver = _art()
	Diagnostics.clear()
	var gold: Texture2D = UiSkinHd.icon(art, "status.gold")
	assert_not_null(gold)
	assert_eq(gold.get_size(), Vector2(36, 36), "48 源像素 → 24 设计单位 × 1.5")
	assert_null(UiSkinHd.icon(art, "status.food"), "未交付的图标返回空")
	assert_same(UiSkinHd.icon_or_blank(art, "status.food"), UiSkinHd.blank_icon())
	for entry: Dictionary in Diagnostics.history():
		var code: StringName = entry.get("code", &"")
		assert_ne(code, &"art.missing", "缺图标只留空位，不进缺图诊断")
	var bar: HdTopBar = HdTopBar.new()
	add_child_autofree(bar)
	bar.size = Vector2(1216, 72)
	bar.set_art(art)
	var right: Array[String] = ["1522年5月22日", "12,345"]
	var keys: Array[String] = ["status.port", "status.date", "status.gold"]
	bar.set_fields("里斯本", right, {}, keys)
	assert_null(bar.icons[0])
	assert_same(bar.icons[2], gold, "资金字段取金币图标")


func test_row_icon_keys_follow_menu_and_goods_category() -> void:
	var row: Button = Button.new()
	row.set_meta(&"option", MenuOption.make(4, TextRef.ui("facility.pub.waitress")))
	assert_eq(UiSkinHd.row_icon_key(&"facility.pub", row), "verb.barmaid")
	row.set_meta(&"option", MenuOption.make(0, TextRef.ui("menu.sea.scout")))
	assert_eq(UiSkinHd.row_icon_key(&"sea.menu28", row), "sea.scout")
	row.set_meta(&"option", MenuOption.make(3, TextRef.ui("facility.market.rate")))
	assert_eq(UiSkinHd.row_icon_key(&"facility.market", row), "verb.rate", "RC-141：物价已列键，待交图")
	row.set_meta(&"option", MenuOption.make(2, TextRef.ui("market.offer", [15, 40])))
	assert_eq(UiSkinHd.row_icon_key(&"market.buy.goods", row), "", "未注入类别时不配")
	UiSkinHd.goods_category = func(goods_id: int) -> int: return 2 if goods_id == 15 else -1
	assert_eq(UiSkinHd.row_icon_key(&"market.buy.goods", row), "goods_category.2")
	UiSkinHd.goods_key = func(goods_id: int) -> String: return "original:goods:%d" % goods_id
	assert_eq(
		UiSkinHd.row_icon_keys(&"market.buy.goods", row),
		["goods.original_goods_15", "goods_category.2"] as Array[String],
		"逐个商品图标在前，缺图退回类别"
	)
	UiSkinHd.goods_category = Callable()
	UiSkinHd.goods_key = Callable()
	row.set_meta(&"option", MenuOption.make(1, TextRef.ui("title.new")))
	assert_eq(UiSkinHd.row_icon_key(&"app.title", row), "verb.new_game")
	row.set_meta(&"option", MenuOption.make(0, TextRef.ui("title.load")))
	assert_eq(UiSkinHd.row_icon_key(&"app.title", row), "verb.load")
	row.free()


## #424 评审：原版靠半角空格在等宽字里对齐，HD 显示时去掉汉字间的半角空格；全角分隔保留。
func test_tighten_drops_alignment_spaces_between_han_only() -> void:
	assert_eq(UiSkinHd.tighten("继  续  航  海  进  度"), "继续航海进度")
	assert_eq(UiSkinHd.tighten("回想"), "回想")
	assert_eq(UiSkinHd.tighten("　开    始    新    航    海"), "开始新航海", "首部对齐空格也去掉")
	assert_eq(UiSkinHd.tighten("葡萄酒　120"), "葡萄酒　120")
	assert_eq(UiSkinHd.tighten("船名　耐久"), "船名　耐久", "全角空格是字段分隔")
	assert_eq(UiSkinHd.tighten("v 0.5"), "v 0.5")


func _art() -> ArtResolver:
	var shared: String = ROOT.path_join("shared")
	DirAccess.make_dir_recursive_absolute(shared.path_join("ui"))
	DirAccess.make_dir_recursive_absolute(shared.path_join("ui_hd2d"))
	assert_eq(_gradient(96, 64).save_png(shared.path_join("ui_hd2d/window.png")), OK)
	assert_eq(_gradient(48, 48).save_png(shared.path_join("ui_hd2d/gold.png")), OK)
	assert_eq(_gradient(32, 21).save_png(shared.path_join("ui/window.png")), OK)
	_write(
		shared.path_join("index.json"),
		{
			"assets":
			{
				"ui:hd2d.test.window": "ui_hd2d/window.png",
				"ui:hd2d.icon.status.gold": "ui_hd2d/gold.png",
				"ui:test.window": "ui/window.png",
			}
		}
	)
	_write(
		shared.path_join("ui_hd2d/manifest.json"),
		{
			"source_scale": {"pixels_per_unit": 2},
			"rendering": {"filter": "linear"},
			"assets":
			[{"id": "test.window", "margins": [24, 24, 24, 24]}, {"id": "icon.status.gold"}],
		}
	)
	_write(
		shared.path_join("ui/manifest.json"),
		{"assets": [{"id": "test.window", "margins": [8, 8, 8, 8]}]}
	)
	return ArtResolver.new("res://missing", ROOT)


func _gradient(width: int, height: int) -> Image:
	var pixels: Image = Image.create(width, height, false, Image.FORMAT_RGBA8)
	for y: int in height:
		for x: int in width:
			pixels.set_pixel(
				x, y, Color(float(x) / width, float(y) / height, float((x + y) % 3) / 2.0)
			)
	return pixels


func _write(path: String, value: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()


## #424：标题牌匾用 logo 图（按界面语言选简繁），图未入库时退回文字框；子画面时两者都收起。
func test_title_logo_or_text_plaque_follows_menu() -> void:
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var screen: HdTitleScreen = HdTitleScreen.new()
	add_child_autofree(screen)
	screen.set_art(ArtResolver.new())
	var has_logo: bool = screen.logo.texture != null
	assert_eq(screen.logo.visible, has_logo)
	assert_eq(screen.plaque.visible, not has_logo, "logo 与文字框只出现一个")
	screen.show_plaque(false)
	assert_false(screen.logo.visible)
	assert_false(screen.plaque.visible)
	screen.show_plaque(true)
	assert_eq(screen.logo.visible or screen.plaque.visible, true)


## 标题标志通栏卷轴（美术 11-19）：只有宽高比达到卷轴的新图才用通栏布局——1920 下左上 (168, 0)、
## 1600×516，贴顶居中；1280 等比缩小；下沿让开菜单面板顶（约 y 640）。
func test_title_logo_scroll_art_uses_full_width_top_layout() -> void:
	var screen: HdTitleScreen = HdTitleScreen.new()
	add_child_autofree(screen)
	screen.logo.texture = _blank_texture(1804, 582)
	for viewport: Vector2 in [Vector2(1920, 1080), Vector2(1280, 720)]:
		UiScale.configure(1.0, 100, viewport)
		screen._layout()
		var k: float = viewport.x / 1920.0
		var safe: Rect2 = DisplayLayout.safe_rect(screen.get_viewport().get_visible_rect().size)
		assert_almost_eq(screen.logo.size, Vector2(1600, 516) * k, Vector2(0.5, 0.5), str(viewport))
		assert_almost_eq(screen.logo.position.y, safe.position.y, 0.5, "贴顶")
		assert_almost_eq(
			screen.logo.position.x + screen.logo.size.x * 0.5, safe.get_center().x, 0.5, "水平居中"
		)
		assert_true(screen.logo.get_rect().end.y <= safe.position.y + 640.0 * k, "让开菜单面板")
	assert_eq(screen.logo.stretch_mode, TextureRect.STRETCH_SCALE)
	assert_eq(screen.logo.texture_filter, CanvasItem.TEXTURE_FILTER_LINEAR)


## 新卷轴图入库前（旧木牌图 900×344）保持原木牌布局：850×325 框内等比居中、上边与牌匾位齐，不拉成通栏。
func test_title_logo_old_plaque_art_keeps_plaque_layout() -> void:
	var screen: HdTitleScreen = HdTitleScreen.new()
	add_child_autofree(screen)
	screen.logo.texture = _blank_texture(900, 344)
	for viewport: Vector2 in [Vector2(1920, 1080), Vector2(1280, 720)]:
		UiScale.configure(1.0, 100, viewport)
		screen._layout()
		var k: float = viewport.x / 1920.0
		var safe: Rect2 = DisplayLayout.safe_rect(screen.get_viewport().get_visible_rect().size)
		assert_almost_eq(screen.logo.size, Vector2(850, 325) * k, Vector2(0.5, 0.5), str(viewport))
		assert_almost_eq(screen.logo.position.y, safe.position.y + 24.0 * k, 0.5, "与牌匾位齐")
		assert_almost_eq(
			screen.logo.position.x + screen.logo.size.x * 0.5, safe.get_center().x, 0.5, "水平居中"
		)
	assert_eq(screen.logo.stretch_mode, TextureRect.STRETCH_KEEP_ASPECT_CENTERED)


func _blank_texture(width: int, height: int) -> ImageTexture:
	return ImageTexture.create_from_image(Image.create(width, height, false, Image.FORMAT_RGBA8))


## ART-29：主角小头像取已入库的 face_156（original:person:<id>:face），不再退回半身裁切。
func test_hero_face_uses_delivered_face_crop() -> void:
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var face: Texture2D = UiSkinHd.hero_face(ArtResolver.new(), 0)
	assert_not_null(face)
	assert_false(face is AtlasTexture, "有 face_156 时不从半身立绘裁切")
	assert_eq(face.get_width(), 156)
