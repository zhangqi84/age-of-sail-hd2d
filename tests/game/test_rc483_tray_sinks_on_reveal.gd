# 需求：RC-483   验收：无（单挑甲板读招托盘收放时机的界面回归，未编验收号）
# 近身时站位线压在托盘上沿，交锋期间托盘升着会挡住双方的脚：两张牌落到台中就收下，交锋、受击、走位全程收着，
# 摊下一手之前（settled）升起并等升到位，摊牌时手牌已能点；已在目标状态时再收或再升不动（手牌不跳回起点）；终局照旧收下托盘。
extends GutTest

var _window: Vector2i
var _scale: float


func before_each() -> void:
	_window = get_tree().root.size
	_scale = Engine.time_scale
	get_tree().root.size = Vector2i(1920, 1080)


func after_each() -> void:
	get_tree().root.size = _window
	Engine.time_scale = _scale


func _spec() -> DeckDuelSpec:
	var table: DeckDuelFlow.Table = DeckDuelFlow.Table.new()
	table.catalog = DeckDuelCatalog.load_default()
	table.rng = GameRng.create_ext(5)
	var me: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 20, 0, 0)
	var foe: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 10, 0, 0)
	table.game = DeckDuelMatch.new(table.catalog, me, foe)
	table.game.deal(table.rng)
	return DeckDuelFlow.turn_spec(table, &"attack")


func _board() -> HdDuelDeckBoard:
	var board: HdDuelDeckBoard = HdDuelDeckBoard.new()
	add_child_autofree(board)
	board.show_spec(_spec())
	await get_tree().process_frame
	return board


func _sink(board: HdDuelDeckBoard) -> HdDuelDeckSink:
	return board.get(&"_sink")


func _exchange(board: HdDuelDeckBoard) -> void:
	board.show_exchange({"player_name": "刺", "enemy_name": "劈", "push_enemy": 0, "push_player": 12})


func test_reveal_sinks_tray_and_next_hand_raises_it() -> void:
	var board: HdDuelDeckBoard = await _board()
	assert_false(_sink(board).sunk, "摊牌选牌时托盘升着")
	_exchange(board)
	await get_tree().create_timer(HdDuelDeckSink.SECONDS + 0.05).timeout
	assert_true(_sink(board).sunk, "两张牌落到台中托盘就收下")
	assert_almost_eq(board.frame.tray_drop, 1.0, 0.01, "托盘收到底")
	assert_gt(board.hand.position.y, 0.0, "手牌跟着沉到屏幕下沿以下")
	board.show_spec(_spec())
	await get_tree().create_timer(HdDuelDeckSink.SECONDS + 0.05).timeout
	assert_false(_sink(board).sunk, "下一手摊牌时升起")
	assert_almost_eq(board.frame.tray_drop, 0.0, 0.01)
	assert_almost_eq(board.hand.position.y, 0.0, 0.5)


func test_stage_change_while_sunk_keeps_cards_off_screen() -> void:
	var board: HdDuelDeckBoard = await _board()
	_exchange(board)
	# 亮牌、结算两拍换托盘摆法，手牌区位置会变：收着时牌顶仍不能露出屏幕下沿。
	await (
		get_tree()
		. create_timer(HdDuelDeckBoard.FLIP_SECONDS + HdDuelDeckBoard.REVEAL_HOLD + 0.3)
		. timeout
	)
	assert_true(_sink(board).sunk)
	var bottom: float = board.get_viewport_rect().size.y
	for card: HdDuelDeckCard in board.hand.cards:
		if card.is_visible_in_tree():
			assert_gt(card.get_global_rect().position.y, bottom, "牌顶在屏幕下沿以下")


func test_settled_raises_tray_before_next_hand() -> void:
	var board: HdDuelDeckBoard = await _board()
	_exchange(board)
	await get_tree().create_timer(HdDuelDeckSink.SECONDS + 0.05).timeout
	assert_true(_sink(board).sunk)
	assert_false(board.hand.cards.is_empty(), "收着时托盘里还是上一手剩的牌")
	await board.settled()
	assert_true(board.hand.cards.is_empty(), "空托盘升起，不带上一手的旧牌")
	assert_false(_sink(board).sunk, "摊下一手之前就升起")
	assert_almost_eq(board.hand.position.y, 0.0, 0.5, "等升到位才返回，摊牌时手牌不在上升途中")
	assert_almost_eq(board.frame.tray_drop, 0.0, 0.01)


# 复验偶发：settled 曾另开同长计时器去等，同一帧里引擎先走计时器、后走补间，返回时手牌差最后一帧（实得 0.713）。
# 帧率高时那一帧很短、差值常落在容差内；把游戏时间放快 30 倍，每帧步长变大，旧写法每次都差出几十像素。
func test_settled_waits_tray_tween_even_with_long_frames() -> void:
	var board: HdDuelDeckBoard = await _board()
	_exchange(board)
	await get_tree().create_timer(HdDuelDeckSink.SECONDS + 0.05).timeout
	assert_true(_sink(board).sunk)
	Engine.time_scale = 30.0
	await board.settled()
	var y: float = board.hand.position.y
	var drop: float = board.frame.tray_drop
	Engine.time_scale = _scale
	assert_false(_sink(board).sunk)
	assert_almost_eq(y, 0.0, 0.001, "返回时手牌必在终值，不差最后一帧")
	assert_almost_eq(drop, 0.0, 0.001, "返回时托盘必在终值")


func test_sinking_again_keeps_hand_still() -> void:
	var board: HdDuelDeckBoard = await _board()
	board.sink_hand(true)
	await get_tree().create_timer(HdDuelDeckSink.SECONDS + 0.05).timeout
	var low: float = board.hand.position.y
	assert_gt(low, 0.0)
	board.sink_hand(true)  # 走位时再收一次（亮牌时已收下）
	assert_almost_eq(board.hand.position.y, low, 0.5, "已收着时再收不动，手牌不跳回原位")
	board.sink_hand(false)
	board.sink_hand(false)
	await get_tree().create_timer(HdDuelDeckSink.SECONDS + 0.05).timeout
	assert_almost_eq(board.hand.position.y, 0.0, 0.5, "升起只升一次")


func test_end_still_lowers_tray() -> void:
	var board: HdDuelDeckBoard = await _board()
	_exchange(board)
	await get_tree().create_timer(HdDuelDeckSink.SECONDS + 0.05).timeout
	var spec: DeckDuelSpec = _spec()
	spec.finished = 1
	spec.end_reason = &"rail"
	board.show_spec(spec)
	await get_tree().create_timer(HdDuelDeckBoard.SLIDE_SECONDS + 0.1).timeout
	assert_almost_eq(board.frame.tray_drop, 1.0, 0.01, "终局托盘收下（RC-336）")
	assert_false(_sink(board).sunk, "终局由结果流程接管，收放状态清掉")
