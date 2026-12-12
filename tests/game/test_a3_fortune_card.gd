# 验收：无（A3 ④ 占-04 签文卡，定稿帧 09：居中卷轴卡、运势图案、运势名、签文）
# 1280×720 与 1920×1080 整张在画面内并大致居中、卷轴不被正文撑高、展开时对白框收起；鼠标点一下收起后还原。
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


func test_fortune_card_centered_and_click_closes() -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = window
		await get_tree().process_frame
		var screen_size: Vector2 = get_viewport().get_visible_rect().size
		UiScale.configure(1.0, 100, screen_size)
		host = GameUi.new()
		add_child_autofree(host)
		host.text_service = TextService.load_from("res://content/text")
		var gap: Dictionary = {
			"nav_gap": 1240, "battle_gap": 380, "fame_message": 547, "fame_gap": 500
		}
		var dialogue: PanelContainer = host.facility_view.dialogue
		dialogue.visible = true
		var spec: InfoCardSpec = FortuneCard.career(gap)
		var answer: Array = []
		var ui: GameUi = host
		var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
		ask.call()
		await wait_process_frames(4)
		var view: InfoCardView = A3Screens.of(host).info_card
		assert_true(view.visible, "%s 出签文卡" % window)
		var screen: Rect2 = Rect2(Vector2.ZERO, screen_size).grow(0.5)
		var shown: Rect2 = Rect2()
		for child: Node in view.get_children():
			var part: Control = child as Control
			if part != null and part.visible and part.size.x > 0.0:
				assert_true(screen.encloses(part.get_global_rect()), "%s 卡在画面内" % window)
				shown = (
					part.get_global_rect()
					if not shown.has_area()
					else shown.merge(part.get_global_rect())
				)
		assert_almost_eq(
			shown.get_center().x, screen_size.x * 0.5, screen_size.x * 0.05, "%s 居中" % window
		)
		# 卷轴定宽、九宫切随内容收短，最高不超过整张原比例；运势图案在标题上方。
		var card: PanelContainer = view.find_child("InfoCard", true, false)
		var k: float = UiScale.factor / 1.5
		assert_almost_eq(
			card.size.x, roundf(InfoCardView.SCROLL_WIDTH * k), 1.0, "%s 卷轴定宽" % window
		)
		assert_lt(card.size.y, card.size.x * 1120.0 / 784.0 + 2.0, "%s 不比整张卷轴高" % window)
		var column: Node = card.get_child(0)
		assert_eq(column.get_child(0).name, &"Crest", "%s 图案在最上" % window)
		assert_not_null(column.find_child("Pairs", false, false), "%s 两栏" % window)
		assert_eq(dialogue.modulate.a, 0.0, "%s 签文卡展开时对白框收起" % window)
		await RealInput.click(get_tree(), get_viewport(), shown.get_center())
		await wait_process_frames(2)
		assert_eq(answer.size(), 1, "%s 点一下收起" % window)
		assert_eq(dialogue.modulate.a, 1.0, "%s 收卷后对白框还原" % window)
		host.queue_free()
		await get_tree().process_frame


## 行少的签（人生运一行）卷轴收短，不留大片空白（用例只读源文本，不带原版短评句）。
func test_short_fortune_scroll_is_shorter() -> void:
	get_window().size = Vector2i(1920, 1080)
	await get_tree().process_frame
	UiScale.configure(1.0, 100, get_viewport().get_visible_rect().size)
	var heights: Array[float] = []
	for spec: InfoCardSpec in [
		FortuneCard.career({"nav_gap": 1, "battle_gap": 2, "fame_message": 547, "fame_gap": 3}),
		FortuneCard.spec(&"life", [[TextRef.ui("fortune.card.luck"), FortuneCard.tier("luck", 2)]])
	]:
		host = GameUi.new()
		add_child_autofree(host)
		host.text_service = TextService.load_from("res://content/text")
		var ui: GameUi = host
		var ask: Callable = func() -> void: await ui.choose(spec)
		ask.call()
		await wait_process_frames(4)
		var card: PanelContainer = A3Screens.of(host).info_card.find_child("InfoCard", true, false)
		heights.append(card.size.y)
		host.submit(Choice.answer(0))
		await wait_process_frames(2)
		host.queue_free()
		await get_tree().process_frame
	assert_lt(heights[1], heights[0] - 40.0, "人生运卷轴比事业运短")


## 卷轴短评要折行时行宽收匀，末行不剩孤字（主导 11-16：“财富/的。”）。
func test_scroll_comment_lines_are_balanced() -> void:
	get_window().size = Vector2i(1920, 1080)
	await get_tree().process_frame
	UiScale.configure(1.0, 100, get_viewport().get_visible_rect().size)
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	var spec: InfoCardSpec = FortuneCard.spec(
		&"life",
		[[TextRef.ui("fortune.card.luck"), FortuneCard.tier("luck", 0)]],
		TextRef.ui("story.task_offer_desc.5")
	)
	var ui: GameUi = host
	var ask: Callable = func() -> void: await ui.choose(spec)
	ask.call()
	await wait_process_frames(4)
	var card: PanelContainer = A3Screens.of(host).info_card.find_child("InfoCard", true, false)
	var column: VBoxContainer = card.get_child(0)
	var comment: Label = column.get_child(column.get_child_count() - 1)
	var room: float = card.size.x * (1.0 - 2.0 * InfoCardView.SCROLL_INSET.x)
	assert_gt(comment.get_line_count(), 1, "长短评要折行")
	assert_lt(comment.size.x, room - 1.0, "折行时行宽收匀，不按满宽折出孤字")
	host.submit(Choice.answer(0))
	await wait_process_frames(2)
