# 验收：无（主导 12-07：125%、150% 下海上情报面板盖住舰队栏，150% 下“出航”钮压住“停船”纸签）
# 海上子菜单下沿不越过舰队栏上沿再让出纸签那一段：情报这类纯列表先少露几行（整行、翻页），不缩；
# “航海”面板也一样，说明行挪到列表外常在。指令列末行也不进纸签那一段：放不下时只压行高行距，100% 不变。
# 三档窗口 × 100%／125%／150%。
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


func _open(id: StringName, count: int) -> GameUi:
	var host: GameUi = _host()
	var options: Array[MenuOption] = []
	for index: int in count:
		options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	var spec: MenuSpec = MenuSpec.make(id, options)
	var waiter: Callable = func() -> void: await host.choose(spec)
	waiter.call()
	await wait_process_frames(4)
	return host


func test_sea_panels_stay_above_fleet_bar() -> void:
	for window: Vector2i in SIZES:
		get_window().size = window
		await get_tree().process_frame
		var viewport: Vector2 = get_viewport().get_visible_rect().size
		var safe: Rect2 = DisplayLayout.safe_rect(viewport)
		for percent: int in PERCENTS:
			UiScale.configure(1.0, percent, viewport)
			var k: float = UiScale.factor / 1.5
			var left: float = safe.position.x + SEA_ANCHOR.position.x * k
			var floor_y: float = HdMenuLayout.sea_bottom(safe, k, left)
			var tag: String = "%dx%d 倍率 %d%%" % [window.x, window.y, percent]
			var info: GameUi = await _open(&"fleet.information", 11)
			var panel: Rect2 = info._panel.get_global_rect()
			print(
				(
					"NK2_FLEET_FLOOR %s info=%s floor=%.1f scale=%s"
					% [tag, panel, floor_y, info._panel.scale]
				)
			)
			assert_lte(panel.end.y, floor_y + 0.5, "%s：情报面板不越过舰队栏" % tag)
			assert_eq(info._panel.scale, Vector2.ONE, "%s：情报面板少露行数、不缩" % tag)
			assert_gte(panel.position.y, HdMenuLayout.sea_top(safe, k) - 0.5, "%s：顶边不高于菜单钮顶" % tag)
			var rows: float = info._scroll.size.y / info._buttons[0].size.y
			assert_almost_eq(rows, roundf(rows), 0.02, "%s：仍是整行" % tag)
			if window == Vector2i(1920, 1080):
				assert_gte(roundf(rows), 4.0, "%s：情报至少露 4 行（主导 12-07）" % tag)
			info.release_for_quit()
			await wait_process_frames(2)
			var sail: GameUi = await _open(&"sea.29", 6)
			var box: Rect2 = sail._panel.get_global_rect()
			print("NK2_FLEET_FLOOR %s sail=%s scale=%s" % [tag, box, sail._panel.scale])
			assert_lte(box.end.y, floor_y + 0.5, "%s：航海面板不越过舰队栏" % tag)
			assert_eq(sail._panel.scale, Vector2.ONE, "%s：航海面板上移、少露行数，不缩" % tag)
			if percent == 150:
				var shown: float = sail._scroll.size.y / sail._buttons[0].size.y
				assert_gte(roundf(shown), 3.0, "%s：航海每页至少 3 行（主导 12-07）" % tag)
			var note: Node = sail._menu_column.get_node_or_null(SeaSubPanel.NOTE_BOX)
			assert_not_null(note, "%s：航海面板说明行在列表外" % tag)
			sail.release_for_quit()
			await wait_process_frames(2)


func test_command_column_clears_status_tags() -> void:
	for window: Vector2i in SIZES:
		get_window().size = window
		await get_tree().process_frame
		var viewport: Vector2 = get_viewport().get_visible_rect().size
		var safe: Rect2 = DisplayLayout.safe_rect(viewport)
		for percent: int in PERCENTS:
			UiScale.configure(1.0, percent, viewport)
			var hud: GameHud = GameHud.new()
			add_child_autofree(hud)
			hud.set_skin(Theme.new(), ArtResolver.new())
			hud.set_labels(["情报", "人事", "舰队", "指令", "航海"] as Array[String], true)
			hud.set_phase(GameFlow.Phase.SEA)
			hud.set_sea_open(true)
			await wait_process_frames(2)
			var k: float = UiScale.factor / 1.5
			var last: Rect2 = hud.anchor_button.get_global_rect()
			var limit: float = SeaMenu.fleet_top(safe, k) - PanelFit.MARGIN * k
			var tag: String = "%dx%d 倍率 %d%%" % [window.x, window.y, percent]
			print("NK2_FLEET_FLOOR %s column_last=%s limit=%.1f" % [tag, last, limit])
			assert_true(hud.anchor_button.visible, "%s：指令列展开" % tag)
			assert_lte(last.end.y, limit + 0.5, "%s：末行不压纸签" % tag)
			if percent == 100:
				var plain: Rect2 = hud.sea_menu.row_rect(5, safe, k)
				assert_almost_eq(last.size.y, plain.size.y, 0.5, "%s：100%% 行高不变" % tag)
			hud.queue_free()
			await wait_process_frames(1)


## 展开时按实高让位，连同详情内的两枚纸签。
func test_command_column_clears_real_double_status_tags_at_150() -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		for order: String in ["tags_then_open", "open_then_tags"]:
			get_window().size = window
			await get_tree().process_frame
			var viewport: Vector2 = get_viewport().get_visible_rect().size
			UiScale.configure(1.0, 150, viewport)
			var hud: GameHud = GameHud.new()
			add_child_autofree(hud)
			hud.set_skin(Theme.new(), ArtResolver.new())
			hud.set_labels(["情报", "人事", "舰队", "指令", "航海"] as Array[String], true)
			hud.set_phase(GameFlow.Phase.SEA)
			hud.fleet_bar.set_collapsed(false)
			if order == "tags_then_open":
				hud.fleet_bar.set_tags([["暴风雨", true], ["停船", false]])
				await wait_process_frames(2)
				hud.set_sea_open(true)
			else:
				hud.set_sea_open(true)
				await wait_process_frames(2)
				hud.fleet_bar.set_tags([["暴风雨", true], ["停船", false]])
			await wait_process_frames(2)
			var last: Rect2 = hud.anchor_button.get_global_rect()
			assert_lt(
				last.end.y,
				hud.fleet_bar.global_position.y - 1.0,
				"%s 150%% %s：末行严格在真实双纸签上沿之上" % [window, order]
			)
			hud.queue_free()
			await wait_process_frames(1)
