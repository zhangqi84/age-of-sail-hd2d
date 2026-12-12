# 验收：无（主导 12-07 A2 海上帧 23 实拍核对：情报面板末行下面空着半行，选甲取整到整行）
# 海上“情报”十一项放不下要翻页：滚动区取整到整行，露出的都是整行，末行到下沿铆扣只留 RC-452 的内边距；
# 面板随之缩短（放不下时顶边可上移到“菜单”钮顶，主导 12-07）。放得下的六项（人事）版面不变。三档窗口 × 100%／125%／150%。
extends HdReleaseTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const PERCENTS: Array[int] = [100, 125, 150]
const SEA_ANCHOR: Rect2 = Rect2(222, 176, 336, 652)

var original_size: Vector2i
var saved: Array = []


func before_each() -> void:
	await super.before_each()
	GameInputActions.ensure()
	original_size = get_window().size
	saved = [
		HdMenuLayout.art,
		HdMenuLayout.anchor,
		HdMenuLayout.bottom_align,
		HdMenuLayout.hide_back,
		HdMenuLayout.row_height,
	]
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.anchor = SEA_ANCHOR
	HdMenuLayout.bottom_align = false
	HdMenuLayout.hide_back = true
	HdMenuLayout.row_height = 56.0


func after_each() -> void:
	await super.after_each()
	HdMenuLayout.art = saved[0]
	HdMenuLayout.anchor = saved[1]
	HdMenuLayout.bottom_align = saved[2]
	HdMenuLayout.hide_back = saved[3]
	HdMenuLayout.row_height = saved[4]
	get_window().size = original_size
	UiScale.configure(1.0, 100, Vector2(original_size))


func _host() -> GameUi:
	var host: GameUi = GameUi.new()
	host.text_service = TextService.load_from("res://content/text")
	add_child_autofree(host)
	var theme: Theme = Theme.new()
	theme.default_font = FontResolver.new().resolve(host.text_service.locale())
	theme.default_font_size = UiScale.font_size(24)
	UiSkin.apply(theme, ArtResolver.new())
	host._root.theme = theme
	UiSkin.prepare_root(host._root)
	return host


func _spec(id: StringName, count: int) -> MenuSpec:
	var options: Array[MenuOption] = []
	for index: int in count:
		options.append(MenuOption.make(options.size(), TextRef.ui("common.yes")))
	return MenuSpec.make(id, options)


## 打开菜单，返回 [host, 行高, 滚动区高, 面板矩形]。
func _open(id: StringName, count: int) -> Array:
	var host: GameUi = _host()
	var spec: MenuSpec = _spec(id, count)
	var waiter: Callable = func() -> void: await host.choose(spec)
	waiter.call()
	await wait_process_frames(4)
	var pitch: float = host._buttons[0].size.y
	return [host, pitch, host._scroll.size.y, host._panel.get_global_rect()]


func test_paged_info_panel_shows_whole_rows_only() -> void:
	for window: Vector2i in SIZES:
		get_window().size = window
		await get_tree().process_frame
		var viewport: Vector2 = get_viewport().get_visible_rect().size
		var safe: Rect2 = DisplayLayout.safe_rect(viewport)
		for percent: int in PERCENTS:
			UiScale.configure(1.0, percent, viewport)
			var tag: String = "%dx%d 倍率 %d%%" % [window.x, window.y, percent]
			var opened: Array = await _open(&"fleet.information", 11)
			var host: GameUi = opened[0]
			var pitch: float = opened[1]
			var room: float = opened[2]
			var rows: float = room / pitch
			print("NK2_WHOLE_ROWS %s pitch=%.2f room=%.2f rows=%.3f" % [tag, pitch, room, rows])
			assert_gt(pitch, 0.0, "%s：有行" % tag)
			assert_almost_eq(rows, roundf(rows), 0.02, "%s：滚动区是整行高" % tag)
			assert_lt(roundf(rows), 11.0, "%s：仍要翻页" % tag)
			var k: float = UiScale.factor / 1.5
			var top: float = safe.position.y + SEA_ANCHOR.position.y * k
			var panel: Rect2 = opened[3]
			# 主导 12-07：放不下时面板顶可上移，最高与“菜单”钮顶对齐。
			assert_between(
				panel.position.y, HdMenuLayout.sea_top(safe, k) - 0.5, top + 0.5, "%s：顶边" % tag
			)
			# 末行到下沿：只剩纸面下边距（含 RC-452 加的铆扣留白），不再多出半行。
			var scroll: Rect2 = host._scroll.get_global_rect()
			var below: float = panel.end.y - scroll.end.y
			var margin: float = host._panel.get_theme_stylebox(&"panel").get_margin(SIDE_BOTTOM)
			assert_almost_eq(below, margin * host._panel.scale.y, 1.0, "%s：末行下面没有空行" % tag)
			host.release_for_quit()
			await wait_process_frames(2)


func test_fitting_panel_unchanged() -> void:
	get_window().size = Vector2i(1920, 1080)
	await get_tree().process_frame
	UiScale.configure(1.0, 100, get_viewport().get_visible_rect().size)
	var opened: Array = await _open(&"sea.menu27", 6)
	var host: GameUi = opened[0]
	var room: float = opened[2]
	var rows: float = host._list.get_combined_minimum_size().y
	assert_almost_eq(room, rows, 0.5, "六项放得下：滚动区就是列表高")
	host.release_for_quit()
	await wait_process_frames(2)
