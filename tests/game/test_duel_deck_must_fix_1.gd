# 需求：单挑甲板读招界面照定稿 B 修必修第一批（主导 11-20 派）   验收：无（定稿帧 B/05、B/06、B/12、B/17、B/18 的界面回归，未编验收号）
# 说明卡只跟玩家挪的焦点（询问开始默认停第一张不出）、状态条贴托盘左上、背靠船舷左缘红光与原因、
# 终局收起手牌与托盘、结果卷轴单独居中；悬停左边的牌时状态条整条让开、说明卡牌名写在加高的标题条上、1280 下牌面数字行与类别小标完整（主导 11-20）；终局卷轴不写原因（用户 11-20）。
extends GutTest

var _window: Vector2i


func before_each() -> void:
	_window = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)


func after_each() -> void:
	get_tree().root.size = _window


func _spec() -> DeckDuelSpec:
	var table: DeckDuelFlow.Table = DeckDuelFlow.Table.new()
	table.catalog = DeckDuelCatalog.load_default()
	table.rng = GameRng.create_ext(5)
	var me: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 20, 0, 0)
	var foe: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 10, 0, 0)
	table.game = DeckDuelMatch.new(table.catalog, me, foe)
	table.game.deal(table.rng)
	return DeckDuelFlow.turn_spec(table, &"attack")


func _board(spec: DeckDuelSpec) -> HdDuelDeckBoard:
	var board: HdDuelDeckBoard = HdDuelDeckBoard.new()
	add_child_autofree(board)
	board.show_spec(spec)
	await get_tree().process_frame
	await get_tree().process_frame
	return board


func _detail(board: HdDuelDeckBoard) -> Control:
	return board.get(&"_detail")


func test_detail_waits_for_player_focus() -> void:
	var board: HdDuelDeckBoard = await _board(_spec())
	assert_gt(board.hand.hover, -1, "键盘、手柄焦点默认停在第一张能出的牌")
	assert_false(_detail(board).visible, "没悬停、没挪焦点时不出说明卡")
	var lit: int = board.hand.call(&"_lit")
	assert_eq(lit, -1, "默认焦点那张不升起，不盖状态条（B/05）")
	var card: HdDuelDeckCard = board.hand.cards[0]
	card.pointed.emit(card, true)
	assert_true(_detail(board).visible, "鼠标悬停出说明卡")
	card.pointed.emit(card, false)
	assert_false(_detail(board).visible, "鼠标移开就收")
	board.hand.call(&"_step", 1)
	assert_true(_detail(board).visible, "键盘、手柄左右移焦点时出说明卡")


func test_status_sits_on_tray_corner() -> void:
	var board: HdDuelDeckBoard = await _board(_spec())
	var status: Control = board.get(&"_status")
	var rect: Rect2 = status.get_global_rect()
	assert_almost_eq(rect.end.y, HdDuelDeckBoard.STATUS_BOTTOM, 2.0, "下沿贴托盘左上（B/05）")
	assert_almost_eq(rect.position.x, HdDuelDeckBoard.STATUS_LEFT, 2.0)
	assert_false(board.rail_glow.visible, "没靠船舷不闪红")


func test_rail_glows_and_says_why() -> void:
	var spec: DeckDuelSpec = _spec()
	spec.balance = spec.rail_zone
	var board: HdDuelDeckBoard = await _board(spec)
	assert_true(board.rail_glow.visible, "背靠船舷：左缘红光（B/12）")
	var hint: Label = board.get(&"_status_hint")
	assert_true(hint.is_visible_in_tree(), "状态条第二行写原因")
	assert_eq(hint.text, board.catalog.say("ui", "cant_back"))
	var status: Control = board.get(&"_status")
	assert_almost_eq(status.get_global_rect().end.y, HdDuelDeckBoard.STATUS_BOTTOM, 2.0, "多一行往上长")


func test_end_retracts_hand_and_centers_result() -> void:
	var spec: DeckDuelSpec = _spec()
	spec.finished = 1
	spec.end_reason = &"rail"
	var board: HdDuelDeckBoard = await _board(spec)
	await get_tree().create_timer(HdDuelDeckBoard.SLIDE_SECONDS + 0.1).timeout
	assert_true(board.hand.items.is_empty(), "终局收起手牌（B/17）")
	assert_false(board.hand.table_button.visible, "牌表钮一起收")
	assert_almost_eq(board.frame.tray_drop, 1.0, 0.01, "托盘降下去")
	var result: Control = board.get(&"_result")
	assert_almost_eq(result.get_global_rect().get_center().x, 960.0, 2.0, "结果卷轴水平居中")
	assert_false(board.rail_glow.visible)
	var backs: Control = board.get(&"_enemy_backs")
	var used: Control = board.get(&"_enemy_used")
	assert_false(backs.visible, "对手牌背扇形一起收")
	assert_false(used.visible, "对手已出列一起收")


func test_result_says_only_win_or_lose() -> void:
	for finished: int in [1, -1]:
		var spec: DeckDuelSpec = _spec()
		spec.finished = finished
		spec.end_reason = &"rail"
		var board: HdDuelDeckBoard = await _board(spec)
		var result: Control = board.get(&"_result")
		var texts: Array[String] = []
		for label: Node in result.find_children("*", "Label", true, false):
			if (label as Label).is_visible_in_tree() and not (label as Label).text.is_empty():
				texts.append((label as Label).text)
		var want: String = board.catalog.say("ui", "result_win" if finished > 0 else "result_lose")
		assert_eq(texts, [want], "终局卷轴只写胜负大字，不写原因（用户 11-20）")
		# 大字与继续钮一组，在纸面可用区（内容区）里上下居中（用户 11-20）。
		var title: Control = board.get(&"_result_title")
		var button: Control = board.get(&"_result_button")
		var inner: Rect2 = result.get_global_rect()
		var style: StyleBox = result.get_theme_stylebox(&"panel")
		inner.position.y += style.content_margin_top
		inner.size.y -= style.content_margin_top + style.content_margin_bottom
		var top: float = title.get_global_rect().position.y
		var bottom: float = button.get_global_rect().end.y
		assert_almost_eq((top + bottom) * 0.5, inner.get_center().y, 2.0, "大字与钮一组上下居中")
		assert_almost_eq(button.get_global_rect().get_center().x, 960.0, 2.0, "钮左右居中")
		board.free()


func test_status_yields_whole_to_lifted_left_cards() -> void:
	var board: HdDuelDeckBoard = await _board(_spec())
	var status: Control = board.get(&"_status")
	var ribbon: Rect2 = status.get_global_rect()
	for at: int in 2:
		var card: HdDuelDeckCard = board.hand.cards[at]
		card.pointed.emit(card, true)
		await get_tree().process_frame
		await get_tree().process_frame
		var lifted: Rect2 = board.hand.goal_rect(card)
		if at == 0:
			assert_true(lifted.intersects(ribbon), "最左一张升起会压到状态条")
		# 升起的牌压到就整条让开，压不到就照常显示：不半压半露（主导 11-20）。
		var want: float = 0.0 if lifted.intersects(ribbon) else 1.0
		assert_eq(status.modulate.a, want, "悬停左数第 %d 张" % (at + 1))
		card.pointed.emit(card, false)
		await get_tree().process_frame
		assert_eq(status.modulate.a, 1.0, "移开就露出")


func test_detail_title_sits_on_tall_bar() -> void:
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		get_tree().root.size = size
		var board: HdDuelDeckBoard = await _board(_spec())
		var card: HdDuelDeckCard = board.hand.cards[0]
		card.pointed.emit(card, true)
		await get_tree().process_frame
		var detail: Control = _detail(board)
		var title: Label = detail.get(&"_title")
		var color: Color = title.get_theme_color(&"font_color")
		assert_eq(color, HdDuelDeckDetail.CREAM, "%s：牌名浅米黄字写在深色标题条上" % size)
		var points: int = title.get_theme_font_size(&"font_size")
		var line: float = title.get_theme_font(&"font").get_height(points)
		assert_gte(title.size.y, line, "%s：标题条加高到放得下牌名" % size)
		var art: HdDuelDeckNine = detail.get_theme_stylebox(&"panel") as HdDuelDeckNine
		assert_not_null(art)
		if art != null:
			assert_gt(art.band_height, 0.0, "标题条按牌名行高拉高")
		board.queue_free()


func test_stats_row_fits_at_1280() -> void:
	get_tree().root.size = Vector2i(1280, 720)
	var board: HdDuelDeckBoard = await _board(_spec())
	var shown: int = 0
	for card: HdDuelDeckCard in board.hand.cards:
		var stats: Label = card.get(&"_stats")
		if stats.text.is_empty():
			continue
		shown += 1
		assert_true(stats.visible, "%s：1280 下也写速·距·推" % card.title())
		var points: int = stats.get_theme_font_size(&"font_size")
		assert_gte(points, HdDuelDeckBoard.MIN_FONT, "字号不低于界面最小字号")
		var need: Vector2 = stats.get_minimum_size()
		# 垫底条占牌宽 10%–90%，字左右各留至少 6 像素。
		assert_lte(need.x, card.size.x * 0.8 - 12.0, "%s：一行放得下、左右留边" % card.title())
		assert_lte(need.y, stats.size.y + 1.0, "%s：条高放得下字" % card.title())
		var kind: Label = card.get(&"_kind")
		if kind.visible and not kind.text.is_empty():
			var floor_y: float = card.size.y * HdDuelDeckCard.INNER_BOTTOM + 0.5
			assert_lte(kind.position.y + kind.size.y, floor_y, "%s：类别小标不压牌框" % card.title())
			assert_lte(stats.position.y + stats.size.y, kind.position.y + 0.5, "数字行在小标上面")
		assert_lte(
			card.small_figure_bottom(), stats.position.y, "%s：人物缩小上移，脚底在数字行之上" % card.title()
		)
	assert_gt(shown, 0)


func test_board_uses_serif_and_dark_ink() -> void:
	var spec: DeckDuelSpec = _spec()
	spec.finished = -1
	spec.end_reason = &"rail"
	var board: HdDuelDeckBoard = await _board(spec)
	var title: Label = board.get(&"_result_title")
	var serif: Font = UiSkinHd.serif(true)
	assert_eq(title.get_theme_font(&"font"), serif, "单挑界面用衬线字（定稿 B，用户 11-20）")
	var turn: Label = board.get(&"_turn")
	assert_eq(turn.get_theme_font(&"font"), serif, "交锋数也用衬线字")
	var ink: Color = title.get_theme_color(&"font_color")
	assert_eq(ink, HdDuelDeckBoard.DARK_INK, "输了也用深墨字，不用红字")
