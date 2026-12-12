# 验收：无（RC-303：1280×720 下造船厂“修理”选船子菜单只露出“返回”和上下滚动箭头，船行滚出可见区）
# 现在修理选船走 A3 ⑧ 名单（HdPickList，定稿帧 13）。三档窗口 × 100/125/150%：名单与船况卡在窗口内，
# 每一条船行都露在名单的可见区里（不用滚动就看得到要修的船），点得到第一行。
extends GutTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const PERCENTS: Array[int] = [100, 125, 150]

var host: GameUi
var art: ArtResolver
var window_size: Vector2i


func before_each() -> void:
	GameInputActions.register()
	window_size = get_window().size
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()


func after_each() -> void:
	if is_instance_valid(host) and host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_window().size = window_size
	UiScale.configure(1.0, 100, Vector2(window_size))
	await get_tree().process_frame


## 实机 RC-303：里斯本造船厂两条船（一条要修、一条完好）。
func _spec() -> PickListSpec:
	var entries: Array[MenuOption] = [
		MenuOption.make(1, TextRef.ui("common.yes")), MenuOption.make(2, TextRef.ui("common.no"))
	]
	var spec: PickListSpec = PickListSpec.make_pick(&"shipyard.repair.ship", entries, &"ship")
	spec.rows = [
		{
			"bar": Vector2i(32, 50),
			"value": TextRef.ui("trade.coins", [1600]),
			"ship_type": -1,
			"crew": 48,
			"used_space": 230,
			"cargo_capacity": 450,
		},
		{"bar": Vector2i(50, 50), "value": TextRef.ui("shipyard.repair.intact"), "muted": true},
	]
	return spec


func test_repair_rows_visible_without_scrolling() -> void:
	for window: Vector2i in SIZES:
		get_window().size = window
		await get_tree().process_frame
		var viewport: Vector2 = get_viewport().get_visible_rect().size
		var screen: Rect2 = Rect2(Vector2.ZERO, viewport).grow(0.5)
		for percent: int in PERCENTS:
			UiScale.configure(1.0, percent, viewport)
			host = GameUi.new()
			add_child_autofree(host)
			host.text_service = TextService.load_from("res://content/text")
			var ui: GameUi = host
			var spec: PickListSpec = _spec()
			var answer: Array = []
			var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
			ask.call()
			await wait_process_frames(4)
			var tag: String = "%dx%d %d%%" % [window.x, window.y, percent]
			var view: HdPickList = A3Screens.of(ui).pick_list
			assert_true(view.visible, "%s：修理选船用名单" % tag)
			var rows: Array[Button] = view.rows()
			assert_eq(rows.size(), 2, "%s：两条船" % tag)
			var shown: Rect2 = view._scroll.get_global_rect().grow(0.5)
			for row: Button in rows:
				var rect: Rect2 = row.get_global_rect()
				assert_true(shown.encloses(rect), "%s：船行在名单可见区内 %s ⊄ %s" % [tag, rect, shown])
				assert_true(screen.encloses(rect), "%s：船行在窗口内 %s" % [tag, rect])
			var card: Rect2 = view.card().get_global_rect()
			assert_true(screen.encloses(card), "%s：船况卡在窗口内 %s" % [tag, card])
			assert_true(await RealInput.click_control(get_tree(), rows[0]), "%s：点得到第一行" % tag)
			for frame: int in 10:
				if not answer.is_empty():
					break
				await get_tree().process_frame
			assert_eq(answer.size(), 1, "%s：点行作答" % tag)
			if host.active:
				host.release_for_quit()
			await wait_process_frames(2)
