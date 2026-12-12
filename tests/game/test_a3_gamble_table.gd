# 验收：无（A3 酒-14 赌桌换羊皮纸，界面新增；规则与作答不变）
# 主导 11-20 定：操作菜单照根菜单画、问句卡放牌区下方、下注紧凑卡贴右、右上读数牌只写本局赌注。
extends GutTest

## 对白框上沿（1920 设计值，设施对白框）；问句卡不得压到它。
const DIALOG_TOP: float = 872.0

var host: GameUi
var art: ArtResolver
var table: GambleTable
var window_size: Vector2i


func before_each() -> void:
	GameInputActions.register()
	window_size = get_window().size
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	table = GambleTable.new()
	add_child_autofree(table)
	table.labeler = host.label
	table.set_art(HdMenuLayout.art)
	host.confirm_card.table = table


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_window().size = window_size
	await get_tree().process_frame


func _size(window: Vector2i) -> void:
	get_window().size = window
	UiScale.configure(1.0, 100, Vector2(window))
	table.position = Vector2.ZERO
	table.size = Vector2(window)
	await wait_process_frames(3)


func test_stake_follows_text_args_and_resets_before_bet() -> void:
	await _size(Vector2i(1920, 1080))
	table.observe(TextRef.ui("pub.blackjack.first", [3]))
	assert_eq(table.stake, 0, "发牌时还没下注")
	assert_eq(table.plaque_rect().size, Vector2.ZERO, "下注前读数牌不画（下注卡在右侧不会叠）")
	table.observe(TextRef.ui("pub.blackjack.player", [[3, 9], 14, 120]))
	assert_eq(table.stake, 120)
	var box: Rect2 = table.plaque_rect()
	assert_gt(box.size.x, 0.0, "下注后右上出读数牌")
	assert_true(box.end.x <= 1920.0 and box.position.y >= 90.0, "读数牌在顶栏下、屏内")
	table.observe(TextRef.ui("pub.blackjack.first", [5]))
	assert_eq(table.stake, 0, "再来一局发牌时清零")
	table.observe(TextRef.ui("pub.dice.bet_prompt", [0]))
	assert_eq(table.mode, &"dice")
	table.observe(TextRef.ui("pub.dice.hand", [2, [1, 2, 3, 4, 5], [0, 0, 0, 0, 0], 80]))
	assert_eq(table.stake, 80, "骰子取掷骰文本末参")
	table.observe(TextRef.ui("pub.dice.result", [1, 160]))
	assert_eq(table.stake, 160, "加注后以结算文本为准")
	table.end()
	assert_eq(table.plaque_rect().size, Vector2.ZERO, "离桌收起")


func _check_card(window: Vector2i) -> void:
	await _size(window)
	table.observe(TextRef.ui("pub.blackjack.first", [3]))
	var ask: TextRef = TextRef.ui("pub.blackjack.again")
	var spec: ConfirmCardSpec = ConfirmCardSpec.question(ask)
	spec.default_no = true
	var ui: GameUi = host
	var answer: Array = []
	var open: Callable = func() -> void: answer.append(await ui.choose(spec))
	open.call()
	await wait_process_frames(4)
	var card: Rect2 = ui.confirm_card._panel.get_global_rect()
	var k: float = float(window.y) / 1080.0
	assert_true(
		card.position.y >= GambleTable.TABLE_BOTTOM * k,
		"%s：问句卡 %s 在牌区下沿 %s 之下" % [window, card, GambleTable.TABLE_BOTTOM * k]
	)
	assert_true(
		card.end.y <= DIALOG_TOP * k + 0.5, "%s：问句卡 %s 不压对白框上沿 %s" % [window, card, DIALOG_TOP * k]
	)
	ui.cancel()
	await wait_process_frames(2)


func test_question_card_sits_below_cards_at_1920() -> void:
	await _check_card(Vector2i(1920, 1080))


func test_question_card_sits_below_cards_at_1280() -> void:
	await _check_card(Vector2i(1280, 720))


func test_bet_rect_hugs_right_edge() -> void:
	await _size(Vector2i(1280, 720))
	var safe: Rect2 = DisplayLayout.safe_rect(Vector2(1280, 720))
	var bet: Rect2 = table.bet_rect(safe)
	assert_almost_eq(safe.end.x - bet.end.x, HdNumberInput.EDGE, 0.5, "右缘离屏幕边 16 像素")


func test_action_menus_draw_like_root_menu() -> void:
	# 示意①：同赌博二级菜单照根菜单画（宽列表、左对齐、末行“返回”），不是窄框居中。
	assert_true(FacilityChrome.ROOT_LIKE.has(&"pub.blackjack.action"))
	assert_true(FacilityChrome.ROOT_LIKE.has(&"pub.dice.hold"))


func test_card_finds_table_through_host_facility_view() -> void:
	# 生产里不另接线：确认卡从宿主设施画面取赌桌（main.gd 已到 1000 行上限）。
	host.confirm_card.table = null
	var found: GambleTable = host.confirm_card._table()
	var expected: GambleTable = host.facility_view.gamble
	assert_not_null(expected, "宿主设施画面有赌桌")
	assert_same(found, expected)
