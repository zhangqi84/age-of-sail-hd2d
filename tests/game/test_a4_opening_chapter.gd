# 验收：无（A4 新-09 开场章题卡定稿帧：年份·出发港、全名、短引子；停够时间且舞台就绪才收，可按键提前）
extends GutTest

var card: OpeningChapterCard
var original_size: Vector2i


func before_each() -> void:
	GameInputActions.register()
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	card = OpeningChapterCard.new()
	card.instant = false
	add_child_autofree(card)
	card.set_art(ArtResolver.new())


func after_each() -> void:
	get_window().size = original_size
	await get_tree().process_frame


func test_contents_read_year_port_name_and_lead_from_state() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	assert_eq(OpeningChapterCard.contents(null, _echo), {}, "没有会话时不显示")
	var before: Dictionary = session.ctx.state.to_dict()
	var shown: Dictionary = OpeningChapterCard.contents(session, _echo)
	assert_eq(session.ctx.state.to_dict(), before, "只读，不写状态")
	if shown.is_empty():
		pass_test("合成数据的标题态没有玩家主角：不显示")
		return
	var year: int = GameDate.for_display(session.ctx.state.calendar).year
	assert_string_contains(str(shown["heading"]), "new_game.chapter.heading")
	assert_string_contains(str(shown["heading"]), str(year))
	assert_false(str(shown["name"]).is_empty())


func test_card_shows_texts_inside_screen() -> void:
	card.open(_shown())
	await wait_process_frames(2)
	assert_true(card.is_open())
	assert_eq(card._heading.text, "1522年 · 里斯本")
	assert_eq(card._name.text, "若昂・法雷尔")
	assert_eq(card._lead.text, "为葡萄牙的荣誉，去寻找祭司王约翰之国。")
	assert_true(card._wait.visible, "港口没搭好时写“准备出航…”")
	var screen: Rect2 = get_viewport().get_visible_rect()
	for label: Label in [card._heading, card._name, card._lead, card._wait]:
		assert_true(screen.encloses(label.get_global_rect()), "文字不出屏幕")
	assert_lt(card._heading.get_global_rect().end.y, card._name.get_global_rect().get_center().y)
	assert_gt(card._lead.get_global_rect().end.y, card._name.get_global_rect().get_center().y)
	assert_eq(card._hints.items().size(), 1)
	assert_eq(str(card._hints.items()[0][2]), "进港")
	card.open({})
	assert_true(card.is_open(), "空内容不改变现状")


func test_card_waits_for_stage_and_hold_before_closing() -> void:
	watch_signals(card)
	card.open(_shown())
	card._process(OpeningChapterCard.HOLD + 1.0)
	assert_true(card.is_open(), "舞台没就绪，停再久也不收")
	assert_false(card._closing)
	card.stage_ready()
	assert_false(card._wait.visible)
	card._process(0.01)
	assert_true(card._closing, "停够时间且舞台就绪：开始淡出")
	card._process(OpeningChapterCard.FADE_OUT + 0.1)
	assert_false(card.is_open())
	assert_signal_emitted(card, "closed")
	card.open(_shown())
	card.stage_ready()
	card._process(0.1)
	assert_false(card._closing, "没停够时间不收")
	assert_eq(card.modulate.a, 1.0, "再次打开时不带上次的淡出")


func test_confirm_skips_once_stage_is_ready() -> void:
	card.open(_shown())
	var press: InputEventAction = InputEventAction.new()
	press.action = &"app_confirm"
	press.pressed = true
	card._input(press)
	card._process(0.1)
	assert_true(card.is_open(), "舞台没就绪时按键只记下")
	assert_false(card._closing)
	card.stage_ready()
	card._process(0.01)
	assert_true(card._closing, "就绪后立即进港")


func test_headless_runs_never_open_the_card() -> void:
	card.instant = true
	card.open(_shown())
	assert_false(card.is_open(), "无界面运行不亮出章题卡，不拦脚本的输入")
	card.stage_ready()
	assert_false(card.is_open())


func _shown() -> Dictionary:
	return {
		"key": "joao",
		"heading": "1522年 · 里斯本",
		"name": "若昂・法雷尔",
		"lead": "为葡萄牙的荣誉，去寻找祭司王约翰之国。",
		"wait": "准备出航…",
		"enter": "进港",
	}


func _echo(ref: TextRef) -> String:
	return "%s%s" % [ref.id, ref.args] if ref != null else ""
