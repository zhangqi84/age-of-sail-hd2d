# 验收：无（RC-020 余差：125%、150% 下标题菜单各项字距被撑开、行首不齐，100% 正常）
# 真实标题文案（原版 MENU.DAT 带字间半角空格与行首全角空格）：首次打开、在标题上改界面倍率后重排、存设置后
# 当场换字（MenuRelabel，根因：换字时没去空格），
# 三档窗口 × 五档倍率下各项都去掉字间空格、行首不留空白，与 100% 一样左对齐。
extends HdReleaseTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const PERCENTS: Array[int] = [80, 90, 100, 125, 150]
const KEYS: Array[String] = ["title.load", "title.new", "title.options", "title.quit"]

var host: GameUi
var menu_spec: MenuSpec
var saved_art: ArtResolver
var saved_layout: Array = []


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	saved_art = HdMenuLayout.art
	saved_layout = [HdMenuLayout.anchor, HdMenuLayout.grow_up, HdMenuLayout.row_height]
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.anchor = Rect2(752, 642, 416, 362)
	HdMenuLayout.grow_up = true
	HdMenuLayout.row_height = 52.0


func after_each() -> void:
	if is_instance_valid(host) and host.active:
		host.release_for_quit()
	HdMenuLayout.art = saved_art
	HdMenuLayout.anchor = saved_layout[0]
	HdMenuLayout.grow_up = saved_layout[1]
	HdMenuLayout.row_height = saved_layout[2]
	await get_tree().process_frame
	await super.after_each()


func _open(text: TextService) -> void:
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = text
	var menu: MenuSpec = MenuSpec.make(&"app.title")
	menu.cancellable = false
	for index: int in KEYS.size():
		menu.options.append(MenuOption.make(index, TextRef.ui(KEYS[index])))
	var ui: GameUi = host
	menu_spec = menu
	var task: Callable = func() -> void: await ui.choose(menu)
	task.call()
	await wait_process_frames(3)


func _check(tag: String) -> void:
	var shown: int = 0
	for button: Button in host._buttons:
		if not button.is_visible_in_tree():
			continue
		shown += 1
		var caption: String = button.text
		assert_eq(caption, UiSkinHd.tighten(caption), "%s：“%s”去掉字间空格、行首空白" % [tag, caption])
		assert_false(caption.begins_with("　"), "%s：“%s”行首不留全角空格" % [tag, caption])
		assert_eq(button.alignment, HORIZONTAL_ALIGNMENT_LEFT, "%s：左对齐" % tag)
	assert_gte(shown, 4, "%s：四项以上可见" % tag)


func test_title_rows_tight_at_all_scales() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("需要 NEWKOUKAI2_DATA（原版标题文案带字间空格）")
		return
	var text: TextService = TextService.load_from(directory.path_join("text"))
	for size: Vector2i in SIZES:
		await use_size(size)
		for percent: int in PERCENTS:
			var tag: String = "%dx%d 倍率 %d%%" % [size.x, size.y, percent]
			# 首次打开。
			UiScale.configure(1.0, percent, Vector2(size))
			await _open(text)
			_check(tag + " 首次打开")
			# 在标题上改倍率：同 GameUiCoordinator._refresh_scale（rescale_controls 后重排）。
			var previous: float = UiScale.factor
			UiScale.configure(1.0, 100 if percent != 100 else 150, Vector2(size))
			UiScale.rescale_controls(host._root, UiScale.factor / previous)
			host._layout()
			await wait_process_frames(2)
			_check(tag + " 改倍率后")
			# 存设置后 GameUiCoordinator._relabel 当场换字（RC-217，MenuRelabel）。
			MenuRelabel.apply(host, menu_spec)
			await wait_process_frames(1)
			_check(tag + " 存设置换字后")
			host.release_for_quit()
			await wait_process_frames(2)
