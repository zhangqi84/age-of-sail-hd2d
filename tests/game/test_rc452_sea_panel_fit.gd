# 验收：无（RC-452：界面倍率 150% 时海上“情报”等子菜单底边出屏；用户 12-05 定放不下就整块等比缩小）
# 海上锚定矩形 (222,176,336,652) 按倍率放大后，150% 下底边到 1242，超出 1080。
# 三档窗口 × 五档倍率：面板整块在安全区内；放得下的档位不缩；1920×1080 150% 缩小、左上角不动。
extends HdReleaseTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const PERCENTS: Array[int] = [80, 90, 100, 125, 150]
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


## 海上子菜单：十二项，滚动区撑满锚定高度（实机情报面板 150% 时就是撑满的，高 978）。
func _spec() -> MenuSpec:
	var options: Array[MenuOption] = []
	for index: int in 12:
		options.append(MenuOption.make(options.size(), TextRef.ui("common.yes")))
	return MenuSpec.make(&"fleet.information", options)


func test_sea_panel_shrinks_to_fit() -> void:
	for window: Vector2i in SIZES:
		get_window().size = window
		await get_tree().process_frame
		var viewport: Vector2 = get_viewport().get_visible_rect().size
		var safe: Rect2 = DisplayLayout.safe_rect(viewport)
		for percent: int in PERCENTS:
			UiScale.configure(1.0, percent, viewport)
			var host: GameUi = _host()
			var spec: MenuSpec = _spec()
			var waiter: Callable = func() -> void: await host.choose(spec)
			waiter.call()
			await wait_process_frames(4)
			var tag: String = "%dx%d 倍率 %d%%" % [window.x, window.y, percent]
			var panel: Rect2 = host._panel.get_global_rect()
			var k: float = UiScale.factor / 1.5
			var top: float = safe.position.y + SEA_ANCHOR.position.y * k
			var left: float = safe.position.x + SEA_ANCHOR.position.x * k
			print("NK2_RC452 sea %s panel=%s scale=%s" % [tag, panel, host._panel.scale])
			assert_true(SeaSubPanel.wants(host), "%s：按海上子菜单排" % tag)
			assert_true(safe.grow(0.5).encloses(panel), "%s：面板整块在屏内 %s" % [tag, panel])
			# 主导 12-07：放不下时面板顶可上移，最高与“菜单”钮顶对齐。
			assert_between(
				panel.position.y, HdMenuLayout.sea_top(safe, k) - 0.5, top + 0.5, "%s：顶边" % tag
			)
			assert_almost_eq(panel.position.x, left, 0.5, "%s：左边不动（贴着指令列）" % tag)
			if top + host._panel.size.y <= PanelFit.bounds(viewport).end.y:
				assert_eq(host._panel.scale, Vector2.ONE, "%s：放得下不缩" % tag)
			# 主导 12-07：下沿不越过舰队栏，先少露行数（整行、翻页），1920 150% 不再整块缩小。
			var floor_y: float = HdMenuLayout.sea_bottom(safe, k, panel.position.x)
			assert_lte(panel.end.y, floor_y + 0.5, "%s：不越过舰队栏" % tag)
			# 主导 12-05：要翻页时下沿铆扣不压末行——滚动区下沿与面板下沿之间至少留出港名单同样的空。
			var scroll: Rect2 = host._scroll.get_global_rect()
			var room: float = SeaSubPanel.LEAF_PAD_BOTTOM * k * host._panel.scale.y
			assert_gte(panel.end.y - scroll.end.y, room - 0.5, "%s：末行与下沿铆扣留空" % tag)
			host.release_for_quit()
			await wait_process_frames(2)
