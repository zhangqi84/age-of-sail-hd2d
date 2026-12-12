# 需求：单挑甲板读招照定稿 B 补样式（用户 11-20：衬线字、亮牌与结算托盘变化、顶栏、终局牌）   验收：无（定稿帧 B/09、B/10、B/17 的界面回归，未编验收号）
extends GutTest

var _window: Vector2i


func before_each() -> void:
	_window = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)


func after_each() -> void:
	get_tree().root.size = _window
	HdDuelDeckArt.hidden = PackedStringArray()


## 定稿 B 顶栏与终局牌这批新切图的名字：隐藏它们即构造出 main 上“还没有新图”的环境。
func _new_art() -> PackedStringArray:
	return [
		HdDuelDeckTug.PLANK_ART,
		HdDuelDeckTug.BUCKLE_ART,
		HdDuelDeckEndArt.PLAQUE_ART,
		HdDuelDeckEndArt.TRAY_ART,
		HdDuelDeckEndArt.SEAL_ART,
	]


func _board() -> HdDuelDeckBoard:
	var table: DeckDuelFlow.Table = DeckDuelFlow.Table.new()
	table.catalog = DeckDuelCatalog.load_default()
	table.rng = GameRng.create_ext(5)
	var me: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 20, 0, 0)
	var foe: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 10, 0, 0)
	table.game = DeckDuelMatch.new(table.catalog, me, foe)
	table.game.deal(table.rng)
	var board: HdDuelDeckBoard = HdDuelDeckBoard.new()
	add_child_autofree(board)
	board.show_spec(DeckDuelFlow.turn_spec(table, &"attack"))
	await get_tree().process_frame
	await get_tree().process_frame
	return board


func test_reveal_and_settle_reshape_tray_and_hand() -> void:
	var board: HdDuelDeckBoard = await _board()
	var tray: Control = board.frame.tray
	board.hand.freeze()
	for stage: int in [HdDuelDeckFrame.REVEAL, HdDuelDeckFrame.SETTLE]:
		board.frame.set_stage(stage, board.hand)
		assert_eq(board.hand.cards[0].modulate, Color.WHITE, "亮牌、结算两拍托盘里的牌不压暗（定稿是亮的）")
		var want: Rect2 = HdDuelDeckFrame.STAGE_TRAYS[stage]
		assert_eq(tray.get_global_rect(), want, "托盘照定稿换摆法（B/09 居中木框、B/10 大木桌）")
		assert_eq(board.hand.area, HdDuelDeckFrame.STAGE_HANDS[stage])
		var card: HdDuelDeckCard = board.hand.cards[0]
		assert_eq(card.size, HdDuelDeckFrame.STAGE_CARDS[stage], "手牌随托盘换大小")
		for disc: HdDuelDeckRound in board.hand.discs:
			assert_false(disc.visible, "亮牌、结算时圆钮收起")
	board.frame.set_stage(HdDuelDeckFrame.PLAY, board.hand)
	assert_eq(tray.get_global_rect(), HdDuelDeckFrame.TRAY, "回到出牌摆法")
	for disc: HdDuelDeckRound in board.hand.discs:
		assert_true(disc.visible)


func test_tug_and_result_fall_back_without_new_art() -> void:
	# 显式隐藏新切图（合并树上有图也走回退），与 main 上没有图时一致。
	HdDuelDeckArt.hidden = _new_art()
	var board: HdDuelDeckBoard = await _board()
	var tug: HdDuelDeckTug = board.get(&"_tug")
	assert_eq(tug.rect(), HdDuelDeckTug.BAR_RECT, "没有定稿粗木板：拉锯条照旧")
	var result: Control = board.get(&"_result")
	assert_false(result.get_theme_stylebox(&"panel") is HdDuelDeckEndArt, "终局牌切图没到照旧用卷轴")


func test_tug_and_result_use_new_art_when_indexed() -> void:
	# 索引里有新切图（合并树）时按定稿摆；main 上还没有就跳过。
	var plank: bool = HdDuelDeckArt.has(HdDuelDeckTug.PLANK_ART)
	if not plank and not HdDuelDeckEndArt.ready():
		pass_test("这批切图还没入库")
		return
	var board: HdDuelDeckBoard = await _board()
	var tug: HdDuelDeckTug = board.get(&"_tug")
	if plank:
		assert_eq(tug.rect(), HdDuelDeckTug.PLANK_RECT, "有定稿粗木板按定稿摆")
	if HdDuelDeckEndArt.ready():
		var result: Control = board.get(&"_result")
		assert_true(result.get_theme_stylebox(&"panel") is HdDuelDeckEndArt, "有终局牌切图就用")
		assert_eq(result.custom_minimum_size, HdDuelDeckEndArt.GROUP.size, "整组照定稿大小")


func test_nameplate_uses_bust_only_when_given() -> void:
	var board: HdDuelDeckBoard = await _board()
	var face: Texture2D = PlaceholderTexture2D.new()
	var bust: Texture2D = PlaceholderTexture2D.new()
	var names: Array[String] = ["甲", "乙"]
	var faces: Array[Texture2D] = [face, face]
	var busts: Array[Texture2D] = [bust, null]
	var flips: Array[bool] = [false, false]
	board.frame.set_fighters(names, faces, busts, flips)
	var discs: Array = board.frame.get(&"_faces")
	var left: HdDuelDeckFrame.FaceDisc = discs[0]
	var right: HdDuelDeckFrame.FaceDisc = discs[1]
	assert_true(left.square, "有透明胸像就直接贴，不套圆框")
	assert_eq(left.texture, bust)
	assert_false(right.square, "没有胸像照旧画圆框头像，不拿方图顶替")
	assert_eq(right.texture, face)
	busts = [bust, bust]
	board.frame.set_fighters(names, faces, busts, flips)
	assert_false(right.mirror, "立绘不许翻转时右名牌头像不翻")
	flips = [false, true]
	board.frame.set_fighters(names, faces, busts, flips)
	assert_true(right.mirror, "允许翻转时右名牌头像翻向画面内侧")


func test_reveal_who_is_small_parchment_tag() -> void:
	var board: HdDuelDeckBoard = await _board()
	var card: HdDuelDeckCard = board.hand.cards[0]
	card.set_who("你出")
	var who: Label = card.get(&"_who")
	assert_true(who.visible)
	if HdDuelDeckArt.has(HdDuelDeckCard.WHO_ART):
		assert_true(who.get_theme_stylebox(&"normal") is HdDuelDeckNine, "“你出”垫小羊皮签")
		assert_eq(who.get_theme_color(&"font_color"), HdDuelDeckBoard.DARK_INK, "签上深墨字")
		assert_lt(who.size.x, card.size.x, "签宽随字，不撑满牌宽")
		assert_almost_eq(who.position.y + who.size.y, 3.0 * card.size.x / 200.0, 0.5, "尖抵住牌上沿")
	card.set_who("")
	assert_false(who.visible, "不亮牌时不留空签")


func test_top_right_parts_and_verdict_clear_each_other() -> void:
	# 结算大字在顶栏底板之下（主导 11-21）；右上气势飘带在底板内，已出签、小牌、牌背在底板下一排、左右留空。
	assert_gt(HdDuelDeckSettle.STAGE_TOP, HdDuelDeckFrame.BAND.end.y, "结论在顶栏下方")
	var fan_end: float = HdDuelDeckFoe.FAN.end.x
	assert_lt(fan_end, HdDuelDeckBoard.USED_AT.x, "对手牌背扇形在已出木框左侧，留空（第二批 1）")
	assert_gte(HdDuelDeckBoard.USED_AT.y, HdDuelDeckFrame.BAND.end.y, "已出在底板之下")
	assert_lt(HdDuelDeckBoard.MOMENTUM_AT.y + 40.0, HdDuelDeckFrame.BAND.end.y, "气势飘带收在底板内")


func test_long_name_shrinks_to_fit() -> void:
	var board: HdDuelDeckBoard = await _board()
	var label: Label = Label.new()
	board.add_child(label)
	label.text = "卡特琳娜·艾兰茨"
	var pt: int = HdDuelDeckFrame.fit_font(label, 200.0, 34.0)
	var font: Font = label.get_theme_font(&"font")
	var wide: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pt).x
	assert_lt(pt, 34, "放不下就缩")
	assert_lte(wide, 200.0, "缩完放得下")
	label.text = "若昂"
	assert_eq(HdDuelDeckFrame.fit_font(label, 200.0, 34.0), 34, "放得下不缩")


## 方案 D 用例：牌桌 1920×1080、k=1，两人身体范围（全局坐标）直接给。
func _plate_with(bodies: Array[Rect2]) -> HdDuelDeckSettle:
	var board: HdDuelDeckBoard = await _board()
	board.size = Vector2(1920, 1080)
	var plate: HdDuelDeckSettle = board.plate
	plate.set_stage(true)
	plate.fill(
		DeckDuelCatalog.load_default(), {"note": &"trade", "push_enemy": 8, "push_player": 55}, -1
	)
	plate.avoid = func() -> Array[Rect2]: return bodies
	plate.show()
	plate.place(Vector2.ZERO, 1.0)
	return plate


func _used(plate: HdDuelDeckSettle) -> Rect2:
	# 内容区（含横带渐隐段）：面板按设计宽撑开，内容在中线两侧。
	var width: float = plate.get_combined_minimum_size().x
	var middle: float = plate.position.x + plate.size.x * 0.5
	return Rect2(middle - width * 0.5, plate.position.y, width, plate.size.y)


func test_plate_centered_when_fighters_far_apart() -> void:
	var bodies: Array[Rect2] = [Rect2(300, 360, 180, 420), Rect2(1440, 360, 180, 420)]
	var plate: HdDuelDeckSettle = await _plate_with(bodies)
	assert_eq(plate.side, 0, "两步以外放得下，照定稿居中")
	assert_almost_eq(_used(plate).get_center().x, 960.0, 1.0)


func test_plate_moves_outside_player_when_close() -> void:
	var bodies: Array[Rect2] = [Rect2(580, 360, 180, 420), Rect2(1160, 360, 180, 420)]
	var plate: HdDuelDeckSettle = await _plate_with(bodies)
	var block: Rect2 = _used(plate)
	assert_eq(plate.side, -1, "贴身放不下，挪到主角外侧")
	assert_lte(block.end.x, 580.0 - HdDuelDeckSettle.GAP + 1.0, "不压主角")
	assert_gte(block.position.x, 0.0, "不伸出屏幕")
	assert_eq(plate.position.y, HdDuelDeckSettle.STAGE_TOP, "竖直位置不变")


func test_plate_mirrors_right_and_clears_used_row() -> void:
	var bodies: Array[Rect2] = [Rect2(0, 360, 180, 420), Rect2(1160, 360, 180, 420)]
	var plate: HdDuelDeckSettle = await _plate_with(bodies)
	var block: Rect2 = _used(plate)
	assert_eq(plate.side, 1, "主角贴左边，镜像到对手右侧")
	assert_gte(block.position.x, 1340.0 + HdDuelDeckSettle.GAP - 1.0, "不压对手")
	assert_lte(block.end.x, 1920.0, "不伸出屏幕")
	assert_false(block.intersects(HdDuelDeckSettle.ROW), "不压已出签和对手牌背")


func _rects_of(parent: Node) -> Array[Rect2]:
	var found: Array[Rect2] = []
	for child: Node in parent.get_children():
		var control: Control = child as Control
		if control != null and control.visible:
			found.append(control.get_global_rect())
	return found


func test_tell_never_touches_used_row() -> void:
	# 主导 11-21：起手标签与“已出”签、两张已出小牌、对手牌背任何时刻不相交（三档距离、有无头部范围）。
	for distance: int in [1, 2, 3]:
		var table: DeckDuelFlow.Table = DeckDuelFlow.Table.new()
		table.catalog = DeckDuelCatalog.load_default()
		table.rng = GameRng.create_ext(5)
		var me: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 20, 0, 0)
		var foe: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 10, 0, 0)
		table.game = DeckDuelMatch.new(table.catalog, me, foe)
		table.game.deal(table.rng)
		table.game.distance = distance
		var spec: DeckDuelSpec = DeckDuelFlow.turn_spec(table, &"attack")
		spec.tell = &"attack"
		var used: Array[String] = ["刺", "连刺"]
		spec.enemy_used = used
		var board: HdDuelDeckBoard = HdDuelDeckBoard.new()
		add_child_autofree(board)
		board.show_spec(spec)
		await get_tree().process_frame
		await get_tree().process_frame
		var tell: Control = board.get(&"_tell")
		var title: Control = board.get(&"_used_title")
		var others: Array[Rect2] = [title.get_global_rect()]
		var used_layer: Node = board.get(&"_enemy_used")
		var backs_layer: Node = board.get(&"_enemy_backs")
		others.append_array(_rects_of(used_layer))
		others.append_array(_rects_of(backs_layer))
		assert_true(tell.visible)
		for other: Rect2 in others:
			assert_false(tell.get_global_rect().intersects(other), "距离 %d：起手标签不压那一排" % distance)


func test_tell_follows_head_and_clears_row() -> void:
	var tag: Vector2 = Vector2(330, 60)
	var row: Rect2 = HdDuelDeckSettle.ROW
	for head_x: float in [1150.0, 1384.0, 1520.0, 1700.0]:
		var bodies: Array[Rect2] = [Rect2(600, 360, 180, 230), Rect2(head_x - 90, 360, 180, 230)]
		var at: Vector2 = HdDuelDeckFrame.tell_at(
			bodies, Vector2(1250, 300), tag, Vector2.ZERO, 1.0
		)
		var rect: Rect2 = Rect2(at, tag)
		assert_false(rect.intersects(row), "对手在 %d：不压那一排" % head_x)
		assert_lte(rect.end.y, 360.0, "在对手头顶之上")
		assert_gte(rect.position.y, HdDuelDeckFrame.BAND.end.y, "不进顶栏底板")


func test_confirm_buttons_clear_every_card() -> void:
	# 主导 11-21：出牌、取消两钮与任何手牌不得相交。
	var board: HdDuelDeckBoard = await _board()
	var hand: HdDuelDeckHand = board.hand
	for pick: int in hand.cards.size():
		hand.select(hand.items.find(hand.cards[pick]))
		await get_tree().process_frame
		for index: int in hand.cards.size():
			if index == pick:
				continue
			var card: Rect2 = hand.goal_rect(hand.cards[index])
			for button: Button in [hand.confirm_button, hand.cancel_button]:
				assert_false(
					button.get_global_rect().intersects(card),
					"选第 %d 张时 %s 不压第 %d 张" % [pick, button.text, index]
				)
