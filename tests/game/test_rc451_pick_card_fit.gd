# 验收：无（RC-451：1920×1080 界面倍率 125% 时酒馆“与航海者闲聊”右侧人物卡超出屏幕右缘，第三个钮只露“雇”字）
# 名单＋详情卡（HdPickList，各设施共用）：左边有设施命令列快照时，三档窗口 × 五档界面倍率下名单与卡整块在屏幕
# 安全区内、卡内三个钮都看得全、名单与卡不重叠；名单不压左下提示条；100% 时位置照旧（贴命令列右边、宽 560）。
extends HdReleaseTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const PERCENTS: Array[int] = [80, 90, 100, 125, 150]
## RC23 截图里命令列快照的位置（1920 设计值：左缘、宽）。
const GHOST: Vector2 = Vector2(32, 390)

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
	await super.after_each()
	if is_instance_valid(host) and host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_window().size = window_size
	UiScale.configure(1.0, 100, Vector2(window_size))
	await get_tree().process_frame


## 酒馆闲聊名单：三人（一人已在船队），卡内请客、交谈、雇用三钮。
func _spec() -> PickListSpec:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, FacilityInteraction.new(), events, Services.for_state(state, data, events)
	)
	for person: Person in state.persons:
		person.fleet_interaction_eligible = false
	var listed: Array[int] = [1, 2, 3]
	var options: Array[MenuOption] = []
	for index: int in listed:
		var person: Person = state.person(index)
		person.fleet_interaction_eligible = true
		person.port_id = 0
		person.fleet_link = Person.FleetLink.NONE
		options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	state.person(2).fleet_link = Person.FleetLink.FLEET
	state.person(2).fleet_uid = state.player_fleet().uid
	return PubMeetFlow.roster(ctx, 0, listed, options)


## 设施命令列快照（真实游戏里由 HdNumberGhost 放在 facility_view 下）。
func _ghost(k: float) -> void:
	var ghost: Control = Control.new()
	ghost.name = HdNumberGhost.NAME
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.facility_view.add_child(ghost)
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	ghost.global_position = Vector2(safe.position.x + GHOST.x * k, safe.position.y + 136 * k)
	ghost.size = Vector2(GHOST.y * k, 470 * k)


func test_pub_person_card_stays_on_screen_at_all_scales() -> void:
	for window: Vector2i in SIZES:
		get_window().size = window
		await get_tree().process_frame
		var viewport: Vector2 = get_viewport().get_visible_rect().size
		for percent: int in PERCENTS:
			UiScale.configure(1.0, percent, viewport)
			var k: float = UiScale.factor / 1.5
			host = GameUi.new()
			add_child_autofree(host)
			host.text_service = TextService.load_from("res://content/text")
			await get_tree().process_frame
			_ghost(k)
			var ui: GameUi = host
			var spec: PickListSpec = _spec()
			var ask: Callable = func() -> void: await ui.choose(spec)
			ask.call()
			await wait_process_frames(4)
			var view: HdPickList = A3Screens.of(ui).pick_list
			var tag: String = "%dx%d 倍率 %d%%" % [window.x, window.y, percent]
			var safe: Rect2 = DisplayLayout.safe_rect(viewport).grow(0.5)
			var card: Rect2 = view.card().get_global_rect()
			var list: Rect2 = view._panel.get_global_rect()
			print("NK2_RC451 %s list=%s card=%s" % [tag, list, card])
			assert_true(safe.encloses(card), "%s：卡在屏内 %s" % [tag, card])
			assert_true(safe.encloses(list), "%s：名单在屏内 %s" % [tag, list])
			assert_false(list.intersection(card).has_area(), "%s：名单与卡不重叠 %s %s" % [tag, list, card])
			var ghost_rect: Rect2 = (
				(host.facility_view.get_node(NodePath(HdNumberGhost.NAME)) as Control)
				. get_global_rect()
			)
			assert_false(
				list.intersection(ghost_rect).has_area(),
				"%s：名单不压命令列快照（RC-452：放不下三块一起缩）%s %s" % [tag, list, ghost_rect]
			)
			assert_true(safe.encloses(ghost_rect), "%s：命令列快照在屏内" % tag)
			assert_eq(view.action_buttons().size(), 3, "%s：请客、交谈、雇用三钮" % tag)
			for button: Button in view.action_buttons():
				assert_true(
					card.grow(0.5).encloses(button.get_global_rect()),
					"%s：“%s”整颗在卡内" % [tag, button.text]
				)
			var bottom: float = viewport.y - (HdPickList.BOTTOM_RESERVE - 1.0) * k
			assert_lte(list.end.y, bottom, "%s：名单不压左下提示条" % tag)
			if window == Vector2i(1920, 1080) and percent == 100:
				var ghost: Control = host.facility_view.get_node(NodePath(HdNumberGhost.NAME))
				assert_almost_eq(
					list.position.x,
					ghost.get_global_rect().end.x + HdPickList.GAP,
					1.0,
					"100%：贴命令列"
				)
				assert_almost_eq(list.size.x, HdPickList.LIST_WIDTH, 1.0, "100%：名单宽不变")
			host.cancel()
			await wait_process_frames(2)
			host.queue_free()
			await get_tree().process_frame


## 真实设施画面（酒馆，1920×1080，界面倍率 125%、150%）：闲聊名单没有台词、对白框不显示时，左下提示条
## 留在左下角，不被抬到画面中部压在名单或人物卡下面；之后出了台词，提示条照旧让到对白框上方、不压对白框。
func test_facility_hints_clear_pick_card() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not PackFiles.exists(directory.path_join("manifest.json")):
		pending("需要真实生成内容（NEWKOUKAI2_DATA）")
		return
	get_window().size = Vector2i(1920, 1080)
	await get_tree().process_frame
	for percent: int in [125, 150]:
		var ui: GameUi = GameUi.new()
		var box: GameTextBox = GameTextBox.new()
		var coordinator: GameUiCoordinator = GameUiCoordinator.new()
		add_child_autofree(ui)
		add_child_autofree(box)
		add_child_autofree(coordinator)
		coordinator.set_process(false)
		var store: AppSettings = AppSettings.new(MemorySaveBackend.new())
		coordinator.configure(ui, box, store, store.load_settings(), directory, ArtResolver.new())
		var data: GameData = GameData.load_from(directory)
		var session: GameSession = GameSession.new(
			data, ScriptedInteraction.new([], fail_test), EventBus.new()
		)
		assert_true(session.reset_title())
		coordinator.attach_session(session)
		var values: Dictionary = coordinator.preferences.duplicate(true)
		values["ui_scale_percent"] = percent
		coordinator._save_preferences(values)
		host = ui
		var port: int = data.id_of(&"original:port:1")
		var current: FacilitySession = FacilitySession.new(&"pub", port)
		coordinator.present_facility(current)
		var listed: Array[int] = []
		var options: Array[MenuOption] = []
		for person: Person in session.ctx.state.persons:
			if listed.size() >= 3:
				break
			if person != null and person.id > 0:
				listed.append(person.id)
				options.append(MenuOption.make(person.id, TextRef.ui("common.yes")))
		var spec: PickListSpec = PubMeetFlow.roster(session.ctx, port, listed, options)
		var ask: Callable = func() -> void: await ui.choose(spec)
		ask.call()
		for frame: int in 6:
			await get_tree().process_frame
		coordinator.present_facility(current)
		for frame: int in 4:
			await get_tree().process_frame
		var tag: String = "倍率 %d%%" % percent
		var view: FacilityView = ui.facility_view
		var pick: HdPickList = A3Screens.of(ui).pick_list
		var strip: Rect2 = view.key_hints.get_global_rect()
		assert_false(view.dialogue.visible, "%s：名单画面没有台词" % tag)
		assert_false(strip.intersects(pick.card().get_global_rect()), "%s：提示条不压在人物卡下" % tag)
		assert_false(strip.intersects(pick._panel.get_global_rect()), "%s：提示条不压在名单下" % tag)
		# 出了台词：对白框显示，提示条让到对白框上方。
		view.dialogue.visible = true
		await get_tree().process_frame
		strip = view.key_hints.get_global_rect()
		assert_false(strip.intersects(view.dialogue.get_global_rect()), "%s：有台词时提示条不压对白框" % tag)
		ui.cancel()
		await wait_process_frames(2)
