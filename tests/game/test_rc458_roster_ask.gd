# 验收：无（RC-458：150% 船长变更问句框“要换哪条船的船长？”压住选船名单第三行）
# 人事一屏（RosterBoard）：三档窗口 × 三档倍率，选船、选人两段，问句框不压任何一栏，提示条不压问句框，
# 整屏（含问句框与提示条）在安全区内。
extends HdReleaseTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const PERCENTS: Array[int] = [100, 125, 150]

var host: GameUi
var art: ArtResolver
var window_size: Vector2i


func before_each() -> void:
	await super.before_each()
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
	await super.after_each()


func _side() -> MenuSpec:
	var side: MenuSpec = MenuSpec.make(&"city.sidebar.menu27")
	for index: int in 6:
		side.options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	return side


func _ships() -> RosterPickSpec:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	for uid: int in [2000, 2001, 2002]:
		options.append(MenuOption.make(uid, TextRef.ui("fleet.ship", ["船%d" % uid])))
		rows.append({"ship_type": 1, "sub": TextRef.ui("fleet.captain.vacant")})
	var spec: RosterPickSpec = RosterPickSpec.make_roster(
		&"fleet.captain.ship", options, RosterPickSpec.SHIP, rows
	)
	spec.side = _side()
	spec.side_value = 0
	spec.ask = TextRef.ui("fleet.captain.ask_ship")
	return spec


func _people(parent: RosterPickSpec) -> RosterPickSpec:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	for id: int in [0, 5, 7]:
		options.append(MenuOption.make(id, TextRef.ui("fleet.hero")))
		rows.append({})
	var spec: RosterPickSpec = RosterPickSpec.make_roster(
		&"fleet.captain.person", options, RosterPickSpec.PERSON, rows
	)
	spec.side = parent.side
	spec.side_value = 0
	spec.parent = parent
	spec.parent_value = 2001
	spec.ask = TextRef.ui("fleet.captain.ask", ["白鸥号"])
	return spec


func test_ask_box_clears_columns_at_all_scales() -> void:
	for window: Vector2i in SIZES:
		get_window().size = window
		await get_tree().process_frame
		var viewport: Vector2 = get_viewport().get_visible_rect().size
		var safe: Rect2 = DisplayLayout.safe_rect(viewport).grow(0.5)
		for percent: int in PERCENTS:
			UiScale.configure(1.0, percent, viewport)
			for stage: int in 2:
				host = GameUi.new()
				add_child_autofree(host)
				host.text_service = TextService.load_from("res://content/text")
				var ships: RosterPickSpec = _ships()
				var menu: RosterPickSpec = ships if stage == 0 else _people(ships)
				var ui: GameUi = host
				var task: Callable = func() -> void: await ui.choose(menu)
				task.call()
				await wait_process_frames(4)
				var board: RosterBoard = A3Screens.of(ui).roster
				var tag: String = "%dx%d %d%% %s" % [window.x, window.y, percent, menu.id]
				var ask: Control = board.get_node_or_null(^"AskBox") as Control
				assert_not_null(ask, "%s：有问句框" % tag)
				if ask != null:
					var box: Rect2 = ask.get_global_rect()
					assert_true(safe.encloses(box), "%s：问句框在屏内 %s" % [tag, box])
					for name: String in ["Side", "Live", "Parent"]:
						var column: Control = board.get_node_or_null(NodePath(name)) as Control
						if column == null:
							continue
						var rect: Rect2 = column.get_global_rect()
						assert_true(safe.encloses(rect), "%s：%s 在屏内 %s" % [tag, name, rect])
						if name != "Side":
							assert_false(
								rect.intersects(box), "%s：问句框不压 %s %s ∩ %s" % [tag, name, rect, box]
							)
					var hints: HdKeyHints = board.get_node_or_null(^"KeyHints") as HdKeyHints
					if hints != null and hints.is_visible_in_tree():
						var strip: Rect2 = hints.get_global_rect()
						assert_false(strip.intersects(box), "%s：提示条不压问句框" % tag)
						# 实拍：换成键盘键帽后提示条按摆放区重摆，仍不压问句框。
						hints.set_device(&"keyboard")
						await wait_process_frames(2)
						strip = hints.get_global_rect()
						assert_false(strip.intersects(box), "%s：换设备后提示条不压问句框" % tag)
				host.release_for_quit()
				await wait_process_frames(2)


## B7：人事一屏自带提示条时，外层（HUD、设施）提示条整条收起，不两条并列；收起名单后外层复原。
func test_outer_hints_hide_while_board_owns_hints() -> void:
	get_window().size = Vector2i(1920, 1080)
	await get_tree().process_frame
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	UiScale.configure(1.0, 150, viewport)
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	var outer: HdKeyHints = HdKeyHints.new()
	add_child_autofree(outer)
	outer.show_hints({&"mouse": [["", "", "返回"]]})
	outer.fit(DisplayLayout.safe_rect(viewport), 1.0)
	var guard: HintGuard = HintGuard.new(outer, UiScreen.on_screen)
	add_child_autofree(guard)
	guard.settle(outer.position, 1.0)
	assert_false(outer.blocked, "名单未开：外层提示条照常")
	var ui: GameUi = host
	var menu: RosterPickSpec = _ships()
	var task: Callable = func() -> void: await ui.choose(menu)
	task.call()
	await wait_process_frames(4)
	var board: RosterBoard = A3Screens.of(ui).roster
	assert_true(board.owns_hints(), "名单自带提示条")
	guard.apply()
	assert_true(outer.blocked, "名单开着：外层提示条收起")
	assert_false(outer.visible, "外层提示条不显示")
	# 实机作答或返回走 submit：不留的整屏视图收起（release_for_quit 只管退出，不收视图）。
	host.submit(Choice.cancel())
	await wait_process_frames(2)
	guard.apply()
	assert_false(outer.blocked, "名单收起：外层提示条复原")
