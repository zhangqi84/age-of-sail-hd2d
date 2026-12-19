# 需求：单挑甲板读招（用户 2026-11-09 定 v3；11-10 选 B 羊皮纸界面）   验收：无（docs/design/duel-deck.md §9）
# 出牌界面骨架：同名叠放与够不着、单击选中再确认、双击与按住确认键快捷出、取消、特技圆钮、
# 悬停详情卡的数字带含义（RC-265）、亮牌与结算分两拍（B/09、B/10）、紫色标签。
extends HdReleaseTest


func _spec(hero: StringName, distance: int = 0) -> DeckDuelSpec:
	var table: DeckDuelFlow.Table = DeckDuelFlow.Table.new()
	table.catalog = DeckDuelCatalog.load_default()
	table.rng = GameRng.create_ext(5)
	var me: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 20, 0, 0)
	me.set_hero(hero)
	var foe: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 10, 0, 0)
	table.game = DeckDuelMatch.new(table.catalog, me, foe)
	table.game.deal(table.rng)
	if distance > 0:
		table.game.distance = distance
	return DeckDuelFlow.turn_spec(table, &"attack")


func _board(spec: DeckDuelSpec) -> HdDuelDeckBoard:
	var board: HdDuelDeckBoard = HdDuelDeckBoard.new()
	add_child_autofree(board)
	board.show_spec(spec)
	return board


func _first_playable(board: HdDuelDeckBoard) -> HdDuelDeckCard:
	for card: HdDuelDeckCard in board.hand.cards:
		if not card.locked:
			return card
	return null


func _texts(board: HdDuelDeckBoard) -> String:
	var texts: Array[String] = []
	for label: Node in board.find_children("*", "Label", true, false):
		if (label as Label).is_visible_in_tree():
			texts.append((label as Label).text)
	return "\n".join(texts)


func test_hand_stacks_same_cards_and_makes_discs() -> void:
	var spec: DeckDuelSpec = _spec(&"original:person:0")
	var board: HdDuelDeckBoard = _board(spec)
	var unique: Array[StringName] = []
	for key: StringName in spec.hand:
		if not key in unique:
			unique.append(key)
	assert_eq(board.hand.cards.size(), unique.size(), "同名叠成一张")
	var moves: int = 0
	for key: StringName in spec.actions:
		if not key in spec.hand:
			moves += 1
	assert_eq(board.hand.discs.size(), moves + 1, "走步、奥义做圆钮，另有看破")
	for card: HdDuelDeckCard in board.hand.cards:
		assert_eq(card.locked, not card.key in spec.actions, "不许出的手牌灰显")


func test_far_cards_warn_but_stay_playable() -> void:
	var spec: DeckDuelSpec = _spec(&"", 3)
	var board: HdDuelDeckBoard = _board(spec)
	var far: HdDuelDeckCard
	for card: HdDuelDeckCard in board.hand.cards:
		if card.far:
			far = card
			break
	assert_not_null(far, "两步之外有够不着的牌")
	assert_false(far.locked, "够不着照样能出（会落空）")
	far.picked.emit(far, false)
	assert_eq(board.hand.selected, board.hand.items.find(far), "单击选中")
	assert_string_contains(_texts(board), "够不着", "说明卡加红色够不着签")
	assert_string_contains(_texts(board), "要先上前")


func test_click_selects_then_confirm_plays() -> void:
	var spec: DeckDuelSpec = _spec(&"original:person:0")
	var board: HdDuelDeckBoard = await _full_board(spec)
	var card: HdDuelDeckCard = _first_playable(board)
	# 出牌后这张牌会被释放，先记下键。
	var key: StringName = card.key
	watch_signals(board)
	assert_true(await click_control(card), "真实点手牌")
	assert_signal_not_emitted(board, "answered", "单击只选中")
	assert_true(board.hand.confirm_button.visible, "选中后出“出招 / 取消”")
	await RealInput.press(self, board.hand.cancel_button)
	assert_eq(board.hand.selected, -1, "取消退掉选中")
	assert_true(await click_control(card), "再点手牌")
	await RealInput.press(self, board.hand.confirm_button)
	assert_signal_emitted(board, "answered")
	var command: DuelCommand = get_signal_parameters(board, "answered")[0]
	assert_eq(command.action, DeckDuelSpec.PLAY)
	assert_eq(spec.actions[command.value], key, "答的是这张牌的行动下标")
	assert_false(board.waiting, "答完收起")


func test_double_click_and_hold_confirm_play_directly() -> void:
	var spec: DeckDuelSpec = _spec(&"original:person:0")
	var board: HdDuelDeckBoard = _board(spec)
	watch_signals(board)
	var card: HdDuelDeckCard = _first_playable(board)
	card.picked.emit(card, true)
	assert_signal_emitted(board, "answered", "双击直接出")
	var again: HdDuelDeckBoard = _board(_spec(&"original:person:0"))
	watch_signals(again)
	again.hand.focus_first()
	again.hand.set(&"_hold", 0.0)
	again.hand._process(HdDuelDeckHand.HOLD_SECONDS + 0.01)
	assert_signal_emitted(again, "answered", "按住确认键直接出")


func test_skill_disc_answers_skill() -> void:
	var board: HdDuelDeckBoard = _board(_spec(&"original:person:0"))
	watch_signals(board)
	var skill: HdDuelDeckRound = board.hand.discs[-1]
	assert_eq(skill.action, -1)
	skill.picked.emit(skill, true)
	var command: DuelCommand = get_signal_parameters(board, "answered")[0]
	assert_eq(command.action, DeckDuelSpec.SKILL)


func test_focus_shows_labeled_numbers() -> void:
	var spec: DeckDuelSpec = _spec(&"", 1)
	var board: HdDuelDeckBoard = _board(spec)
	for card: HdDuelDeckCard in board.hand.cards:
		if card.key == &"thrust":
			card.pointed.emit(card, true)
	var joined: String = _texts(board)
	assert_string_contains(joined, "速度")
	assert_string_contains(joined, "射程")
	assert_string_contains(joined, "推动")


func test_exchange_shows_verdict_and_purple_tags() -> void:
	var board: HdDuelDeckBoard = _board(_spec(&""))
	# 亮牌后结算停留约 0.9 秒再收（分镜第 11 步）：翻牌放完就查，不等收尾。
	(
		board
		. show_exchange(
			{
				"player_name": "重劈",
				"enemy_name": "拆招",
				"note": &"heavy_guarded",
				"push_enemy": 0,
				"push_player": 18,
				"effects":
				[{"side": "enemy", "source": "exclusive", "name": "拆招", "effect": &"heavy_guard"}],
			}
		)
	)
	# 亮牌一拍：翻开后先只见两张牌，结论还没出（B/09）。
	await get_tree().create_timer(HdDuelDeckBoard.FLIP_SECONDS + 0.2).timeout
	assert_false(board.plate.visible, "亮牌那一拍不出结论")
	assert_gt(board._slots[1].outcome, 0, "对手赢下这一手：对手那张金光")
	var loser_title: Label = board._slots[0].get(&"_title")
	assert_eq(loser_title.get_theme_color(&"font_color"), Color("f3e6c8"), "压暗那张牌名改浅色仍可读")
	await get_tree().create_timer(HdDuelDeckBoard.REVEAL_HOLD).timeout
	# 结算一拍：结论在舞台中央（B/10），两张牌收走。
	assert_true(board.plate.visible and board.plate.stage, "结论摆在舞台上")
	var band: PanelContainer = board.plate.get(&"_band")
	assert_true(band.get_theme_stylebox(&"panel") is StyleBoxTexture, "原因、推动垫两端渐隐的深色横带")
	assert_ne(board.plate.reason.get_theme_color(&"font_color"), Color.WHITE, "不用白字")
	var joined: String = _texts(board)
	assert_string_contains(joined, "你被推 18")
	assert_string_contains(joined, "对手赢下这一手")
	assert_string_contains(joined, "拆招挡住了破防招")
	assert_string_contains(joined, "专属牌·拆招：挡住破防招并反推")
	var middle: float = board.plate.get_global_rect().get_center().x
	assert_almost_eq(middle, board.size.x * 0.5, 2.0, "结论水平居中")
	await board.settled()
	assert_false(_texts(board).contains("对手赢下这一手"), "一手结束后结算消失")


func test_card_face_picks_cut_or_blank_frame() -> void:
	# 切图已入库（duel_deck/card/）：有切图的基础牌取自己的牌面；没有切图的牌退回空白框，
	# 专属牌没有自己的剪影时用空白紫框，奥义一律空白金框。
	HdDuelDeckArt.reset()
	assert_eq(HdDuelDeckArt.card_face(&"thrust", {}, false), "card/thrust")
	assert_eq(HdDuelDeckArt.card_face(&"no_such_card", {}, false), "card/blank")
	assert_eq(HdDuelDeckArt.card_face(&"exclusive", {"art": "ex_none"}, true), "card/blank_ex")
	assert_eq(
		HdDuelDeckArt.card_face(DeckDuelSide.ULTIMATE, {}, true),
		"card/ultimate" if HdDuelDeckArt.has("card/ultimate") else "card/blank_ult"
	)
	assert_eq(
		HdDuelDeckArt.card_face(DeckDuelSide.ULTIMATE, {"art": "ult_otto"}, true), "card/ult_otto"
	)


func test_card_face_keeps_retreat_off_card_back() -> void:
	# RC-335：后退的牌键 back 和牌背切图 card/back 同名，后退牌不能取到牌背；通用奥义、后退牌面都按专名取。
	HdDuelDeckArt.reset()
	assert_eq(HdDuelDeckArt.face_path(DeckDuelSide.BACK), "card/retreat")
	assert_eq(HdDuelDeckArt.face_path(DeckDuelSide.FORWARD), "card/forward")
	assert_eq(HdDuelDeckArt.face_path(DeckDuelSide.ULTIMATE), "card/ultimate")
	assert_ne(HdDuelDeckArt.card_face(DeckDuelSide.BACK, {}, false), "card/back", "后退牌不显示牌背")
	var expected: String = "card/retreat" if HdDuelDeckArt.has("card/retreat") else "card/blank"
	assert_eq(HdDuelDeckArt.card_face(DeckDuelSide.BACK, {}, false), expected)
	var ult: String = "card/ultimate" if HdDuelDeckArt.has("card/ultimate") else "card/blank_ult"
	assert_eq(HdDuelDeckArt.card_face(DeckDuelSide.ULTIMATE, {}, true), ult, "通用奥义有图就取图")
	var card: HdDuelDeckCard = HdDuelDeckCard.new()
	add_child_autofree(card)
	card.special = true
	card.dress(&"dodge", {"kind": "dodge"}, DeckDuelCatalog.load_default())
	card.show_face("闪", "", 1)
	var hits: int = 0
	for label: Node in card.find_children("*", "Label", true, false):
		if (label as Label).text == "闪":
			hits += 1
	assert_eq(hits, 2, "牌名和下沿类别小标都写闪")


func test_detail_card_words_and_gear_change() -> void:
	# 说明卡（用户 11-10：不要简陋文字框）：数值用文字档；名器改了牌写“圣骑士剑：速度 慢→中”。
	var catalog: DeckDuelCatalog = DeckDuelCatalog.load_default()
	var base: Dictionary = catalog.card(&"heavy")
	var row: Dictionary = base.duplicate()
	row["speed"] = 2
	row["boosted_by"] = ["圣骑士剑"]
	var info: Dictionary = HdDuelDeckDetail.facts(catalog, row, base, &"heavy", false)
	var rows: Array = info["rows"]
	var speed: Array = rows[0]
	var reach: Array = rows[1]
	assert_eq(speed, ["速度", "中"], "速度写文字档")
	assert_eq(str(reach[1]), "1 步", "射程写几步")
	var mods: Array = info["mods"]
	assert_eq(mods, ["圣骑士剑：速度 慢→中"])
	var beats: Array = info["beats"]
	assert_eq(str(beats[0]), "架", "重劈克架")
	var far: Dictionary = HdDuelDeckDetail.facts(catalog, base, base, &"heavy", true)
	assert_eq(str(far["far"]), "够不着")


## 门槛专项（只用鼠标通关）：真实左键点牌只选中，再点“出招”出牌；点奥义圆钮答特技。
## 真实点击按视口拾取：HdReleaseTest 把窗口摆成 1280×720，牌桌挂在铺满视口的父控件下排版。
func _full_board(spec: DeckDuelSpec) -> HdDuelDeckBoard:
	var layer: Control = Control.new()
	add_child_autofree(layer)
	layer.position = Vector2.ZERO
	layer.size = get_viewport().get_visible_rect().size
	var board: HdDuelDeckBoard = HdDuelDeckBoard.new()
	layer.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await wait_process_frames(1)
	board.show_spec(spec)
	# 发牌动画：牌从小放大飞入，等牌缩放回到 1 再点；按游戏时间等（GameTimeBudget），放大约 0.3 秒，留到 3 秒。
	var budget: GameTimeBudget = GameTimeBudget.new(3.0)
	while budget.left():
		var card: HdDuelDeckCard = _first_playable(board)
		if card != null and card.get_global_transform().get_scale().x > 0.99:
			break
		await get_tree().process_frame
		budget.spend(self)
	await wait_process_frames(2)
	return board


func test_real_click_card_then_confirm_plays() -> void:
	var spec: DeckDuelSpec = _spec(&"original:person:0")
	var board: HdDuelDeckBoard = await _full_board(spec)
	watch_signals(board)
	var card: HdDuelDeckCard = _first_playable(board)
	# 出牌后这张牌会被释放，先记下键。
	var key: StringName = card.key
	var at: Vector2 = card.get_global_rect().get_center()
	var under: Control = await RealInput.hovered(get_tree(), get_viewport(), at)
	assert_eq(under, card, "指针下是这张牌")
	assert_true(await RealInput.click_control(get_tree(), card), "点得到手牌")
	assert_signal_not_emitted(board, "answered", "单击只选中")
	assert_true(board.hand.confirm_button.is_visible_in_tree(), "选中后出“出招”")
	assert_true(await RealInput.click_control(get_tree(), board.hand.confirm_button), "点得到“出招”")
	assert_signal_emitted(board, "answered")
	if get_signal_emit_count(board, "answered") > 0:
		var command: DuelCommand = get_signal_parameters(board, "answered")[0]
		assert_eq(command.action, DeckDuelSpec.PLAY)
		assert_eq(spec.actions[command.value], key)


func test_real_click_skill_disc_answers_skill() -> void:
	var board: HdDuelDeckBoard = await _full_board(_spec(&"original:person:0"))
	watch_signals(board)
	var skill: HdDuelDeckRound = board.hand.discs[-1]
	assert_true(await RealInput.click_control(get_tree(), skill), "点得到奥义圆钮")
	if get_signal_emit_count(board, "answered") == 0:
		assert_true(await RealInput.click_control(get_tree(), board.hand.confirm_button), "再点“出招”")
	assert_signal_emitted(board, "answered")
	if get_signal_emit_count(board, "answered") > 0:
		var command: DuelCommand = get_signal_parameters(board, "answered")[0]
		assert_eq(command.action, DeckDuelSpec.SKILL)


## UX-014：敌方无手牌且满气势时显式标出“奥义就绪”与无手牌纸签；全攻击牌够不着时高亮推荐“上前”，详情写明够不着原因。
func test_ux014_empty_enemy_hand_and_unreachable_forward_suggest() -> void:
	var spec: DeckDuelSpec = _spec(&"", 3)
	spec.hand = [&"heavy", &"slash"]
	spec.actions = [&"heavy", &"slash", DeckDuelSide.FORWARD, DeckDuelSide.BACK]
	spec.enemy_hand_count = 0
	spec.momentum = [0, 3]
	spec.ultimate_need = [3, 3]
	spec.finished = 2
	var board: HdDuelDeckBoard = _board(spec)
	var joined: String = _texts(board)
	assert_true(board._enemy_gems.get_parsed_text().contains("奥义就绪"), "敌方满气势明确提示奥义就绪")
	var empty_tag: Control = board.find_child("EnemyEmptyTag", true, false) as Control
	assert_true(empty_tag != null and empty_tag.visible, "敌方无手牌时显示提醒纸签")
	assert_true(joined.contains("无手牌"), "纸签写明对手无手牌")
	var forward_disc: HdDuelDeckRound = null
	for disc: HdDuelDeckRound in board.hand.discs:
		if disc.action >= 0 and spec.actions[disc.action] == DeckDuelSide.FORWARD:
			forward_disc = disc
			break
	assert_not_null(forward_disc, "有上前圆钮")
	assert_true(forward_disc.suggest, "全攻击手牌够不着时高亮推荐上前")
	var far_card: HdDuelDeckCard = board.hand.cards[0]
	assert_true(far_card.far)
	far_card.picked.emit(far_card, false)
	assert_true(_texts(board).contains("敌方上前也够不着，要先上前"), "两步外射程 1 牌写明敌方上前也够不着")
	# P3：复用同一棋盘重新发牌后，延迟 _layout 不得把上一场的无手牌纸签重新显示出来。
	board.show_deal({"arranged": false, "deck": [], "balance": 100}, DeckDuelCatalog.load_default())
	await wait_process_frames(3)
	assert_false(empty_tag.visible, "重新发牌并经历延迟排版后不残留上一局无手牌纸签")
