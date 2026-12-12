# 验收：无（RC-020 余差：RC23 正式包 1920×1080 标题“结束游戏吗？”问句框上缘压住标志卷轴下沿约 35 像素）
# 标题标志显示时，确认框整体放到卷轴（含轴头）下方并留出间距，也不压左下按键提示条；框的宽高不变。
# 1280×720、1920×1080、2560×1440 三档，界面倍率 80～150 各档都核；标志收起（读档等子画面）时照常居中。
# 主导 12-04 定方案 A：标志与背景插画一样只随窗口缩放，不随界面倍率放大（否则 125%、150% 竖向放不下）。
# 主导 12-04 并入：标题菜单锚点随倍率放大，125% 起掉出屏幕下沿；同一规则放在卷轴下方、屏幕下沿以内，五项全可见、
# 不压提示条与版本号；100% 保持规格位置。
extends HdReleaseTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const PERCENTS: Array[int] = [80, 90, 100, 125, 150]

var host: GameUi
var title: HdTitleScreen
var saved_art: ArtResolver
var saved_layout: Array = []


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	saved_art = HdMenuLayout.art
	saved_layout = [HdMenuLayout.anchor, HdMenuLayout.grow_up, HdMenuLayout.row_height]
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	title = HdTitleScreen.new()
	add_child_autofree(title)
	title.set_art(HdMenuLayout.art)
	title.set_texts(host.label)
	title.show_plaque(true)
	# 游戏里标题阶段由 GameUiCoordinator 显示（_ready 时先藏起）。
	title.show()
	await get_tree().process_frame


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = saved_art
	HdMenuLayout.anchor = saved_layout[0]
	HdMenuLayout.grow_up = saved_layout[1]
	HdMenuLayout.row_height = saved_layout[2]
	await get_tree().process_frame
	await super.after_each()


func _open() -> void:
	var ui: GameUi = host
	var task: Callable = func() -> void: await ui.confirm(TextRef.ui("title.quit_confirm"))
	task.call()
	await wait_process_frames(3)


## 卷轴图不透明部分（含右下投影）的下沿，全局坐标；不是卷轴图时取标志框下沿。
func _logo_bottom() -> float:
	var logo: TextureRect = title.logo
	var bottom: float = logo.position.y + logo.size.y
	var image: Image = logo.texture.get_image() if logo.texture != null else null
	if image != null and HdTitleScreen.is_scroll_logo(logo.texture):
		if image.is_compressed():
			image.decompress()
		var used: Rect2i = image.get_used_rect()
		bottom = logo.position.y + logo.size.y * float(used.end.y) / image.get_height()
	return bottom


func test_quit_confirm_clears_logo_and_key_hints_at_all_sizes() -> void:
	assert_true(title.logo.visible, "标题标志显示")
	for size: Vector2i in SIZES:
		for percent: int in PERCENTS:
			await use_size(size)
			UiScale.configure(1.0, percent, Vector2(size))
			title._layout()
			await _open()
			var tag: String = "%dx%d 倍率 %d%%" % [size.x, size.y, percent]
			var box: Rect2 = host._panel.get_global_rect()
			var k: float = UiScale.factor / 1.5
			var hints: Rect2 = title.key_hints.get_global_rect()
			assert_true(title.key_hints.visible, "%s：左下提示条显示" % tag)
			assert_gte(box.position.y, _logo_bottom(), "%s：问句框不压卷轴（含投影）%s" % [tag, box])
			assert_gte(
				box.position.y,
				(
					title.logo.position.y
					+ (HdTitleScreen.SCROLL_BODY_BOTTOM + 16.0) * HdTitleScreen.logo_scale()
				),
				"%s：与卷轴下沿留出间距" % tag
			)
			assert_false(box.intersects(hints), "%s：不压提示条 %s ∩ %s" % [tag, box, hints])
			var safe: Rect2 = DisplayLayout.safe_rect(Vector2(size))
			assert_true(safe.encloses(box), "%s：在安全区内" % tag)
			assert_almost_eq(box.get_center().x, safe.get_center().x, 1.0, "%s：水平仍居中" % tag)
			assert_almost_eq(
				box.size.x,
				minf(HdConfirmLayout.WIDTH * k, safe.size.x - UiScale.px(32)),
				1.0,
				"%s：框宽不变" % tag
			)
			host.cancel()
			await wait_process_frames(2)


## 标题菜单（五行）：各尺寸、各倍率整块在屏内、不压卷轴、不压提示条与版本号；100% 时在规格位置。
func test_title_menu_fits_below_logo_at_all_sizes() -> void:
	# 同 GameUiCoordinator 标题阶段的摆法。
	HdMenuLayout.anchor = Rect2(752, 642, 416, 362)
	HdMenuLayout.grow_up = true
	HdMenuLayout.row_height = 52.0
	for size: Vector2i in SIZES:
		for percent: int in PERCENTS:
			await use_size(size)
			UiScale.configure(1.0, percent, Vector2(size))
			title._layout()
			var options: Array[MenuOption] = []
			# 同 TitleFlow：读取进度、开始、设定、结束四项（GameUi 另补“回想”，“设置”行收起）。
			for index: int in 4:
				options.append(MenuOption.make(index, TextRef.ui("common.yes")))
			var ui: GameUi = host
			var task: Callable = func() -> void:
				await ui.choose(MenuSpec.make(&"app.title", options))
			task.call()
			await wait_process_frames(3)
			var tag: String = "%dx%d 倍率 %d%%" % [size.x, size.y, percent]
			var box: Rect2 = host._panel.get_global_rect()
			var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(size))
			assert_true(screen.encloses(box), "%s：菜单整块在屏内 %s" % [tag, box])
			for button: Button in host._buttons:
				if not button.is_visible_in_tree():
					continue
				assert_true(
					screen.encloses(button.get_global_rect()), "%s：%s 在屏内" % [tag, button.name]
				)
			assert_gte(box.position.y, _logo_bottom(), "%s：菜单不压卷轴" % tag)
			for corner: Control in [title.key_hints, title.version]:
				assert_false(
					box.intersects(corner.get_global_rect()), "%s：不压 %s" % [tag, corner.name]
				)
			if size == Vector2i(1920, 1080) and percent == 100:
				assert_almost_eq(box.position.y, 642.0, 1.0, "100%：规格位置不变")
			host.cancel()
			await wait_process_frames(2)


## 方案 A：同一窗口下标志大小不随界面倍率变。
func test_logo_size_follows_window_not_ui_percent() -> void:
	for size: Vector2i in SIZES:
		await use_size(size)
		var sizes: Array[Vector2] = []
		for percent: int in PERCENTS:
			UiScale.configure(1.0, percent, Vector2(size))
			title._layout()
			sizes.append(title.logo.size)
		for at: int in sizes.size():
			assert_eq(
				sizes[at], sizes[0], "%dx%d 倍率 %d%%：标志大小同 80%%" % [size.x, size.y, PERCENTS[at]]
			)
		var wide: float = HdTitleScreen.SCROLL_LOGO.x * minf(size.x / 1920.0, size.y / 1080.0)
		if HdTitleScreen.is_scroll_logo(title.logo.texture):
			assert_almost_eq(sizes[0].x, wide, 1.0, "%dx%d：按窗口缩放" % [size.x, size.y])


## 标志收起（读档等子画面）或离开标题：确认框照常在画面正中。
func test_confirm_centered_when_logo_hidden() -> void:
	await use_size(Vector2i(1920, 1080))
	title._layout()
	title.show_plaque(false)
	await _open()
	var box: Rect2 = host._panel.get_global_rect()
	var safe: Rect2 = DisplayLayout.safe_rect(Vector2(1920, 1080))
	assert_almost_eq(box.get_center().y, safe.get_center().y, 1.0, "标志收起时上下居中")
	host.cancel()
	await wait_process_frames(2)
	title.show_plaque(true)
	title.visible = false
	await _open()
	box = host._panel.get_global_rect()
	assert_almost_eq(box.get_center().y, safe.get_center().y, 1.0, "离开标题时上下居中")
