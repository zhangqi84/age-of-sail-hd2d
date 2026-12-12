# 验收：无（A3 ④ 会-03 委托名单＋委托书，定稿帧 06；问题 9 选 A）
# 每行火漆按种类（m01–m05）；委托书卡头火漆＋种类名、一句说明、一行淡墨小字；卡内“听听看”“再看看”。
# 1280×720 与 1920×1080 卡在画面内；鼠标点“听听看”作答动作 0，“再看看”作答动作 1。
extends HdReleaseTest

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


func _host(window: Vector2i) -> void:
	get_window().size = window
	await get_tree().process_frame
	UiScale.configure(1.0, 100, get_viewport().get_visible_rect().size)
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func _spec() -> TaskOfferMenuSpec:
	var options: Array[MenuOption] = []
	var offers: Array[TaskOffer] = []
	for index: int in 5:
		var offer: TaskOffer = TaskOffer.new()
		offer.row = index
		offer.mode = index + 1
		offers.append(offer)
		options.append(MenuOption.make(index, TaskEntryFlow.offer_label(offer)))
	return TaskOfferMenuSpec.of(options, offers)


func test_spec_rows_and_actions() -> void:
	var spec: TaskOfferMenuSpec = _spec()
	assert_true(spec is PickListSpec, "委托名单走名单＋详情卡")
	assert_eq(spec.detail, TaskOfferMenuSpec.DETAIL)
	assert_eq(spec.id, &"story.tasks", "菜单 id 不变")
	for index: int in 5:
		var icon: StringName = spec.row(index)["icon"]
		assert_eq(icon, StringName("commission.seal.m%02d" % (index + 1)))
		var desc: TextRef = spec.row(index)["desc"]
		assert_eq(desc.args, [index + 1])
	assert_eq(spec.actions.size(), 2)
	assert_eq(spec.actions[0].value, TaskOfferMenuSpec.LISTEN)
	assert_eq(spec.actions[1].value, TaskOfferMenuSpec.BROWSE)
	assert_eq(TaskOfferMenuSpec.seal(9), &"", "内容包新种类不放火漆")


func test_commission_card_fits_both_sizes() -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		await _host(window)
		var answer: Array = []
		var view: HdPickList = await _open(_spec(), answer)
		var card: HdPickCard = view.card()
		assert_not_null(card.find_child("Heading", true, false), "%s 卡头" % window)
		var texts: Array = card.find_children("*", "Label", true, false).map(
			func(label: Label) -> String: return label.text
		)
		var desc: String = host.label(TextRef.ui("story.task_offer_desc", [1]))
		assert_has(texts, desc, "%s 写种类说明" % window)
		assert_has(texts, host.label(TextRef.ui("story.task_offer_foot")))
		var screen: Rect2 = Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).grow(0.5)
		assert_true(screen.encloses(card.get_global_rect()), "%s 卡在画面内" % window)
		for row: Button in view.rows():
			assert_true(screen.encloses(row.get_global_rect()), "%s 行在画面内" % window)
		host.cancel()
		await wait_process_frames(2)
		host.queue_free()
		await get_tree().process_frame


func test_mouse_listen_and_browse() -> void:
	await _host(Vector2i(1280, 720))
	for action: int in [TaskOfferMenuSpec.LISTEN, TaskOfferMenuSpec.BROWSE]:
		var answer: Array = []
		var view: HdPickList = await _open(_spec(), answer)
		assert_true(await RealInput.click_control(get_tree(), view.action_buttons()[action]))
		await wait_process_frames(2)
		assert_eq(answer.size(), 1)
		var choice: Choice = answer[0]
		assert_eq(PickListSpec.action_of(choice), action)


func _open(spec: PickListSpec, answer: Array) -> HdPickList:
	var ui: GameUi = host
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(4)
	return A3Screens.of(ui).pick_list
