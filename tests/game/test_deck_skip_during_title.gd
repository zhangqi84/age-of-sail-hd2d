# 需求：单挑新手引导（local/duel-review/新手引导分镜-甲板读招.md）   验收：无（主导 11-15 服务器全量必现的回归）
# 出处：第 11 课开场标题还在播、整副牌还没摊开时点“跳过教学”，牌桌立刻开始洗牌；牌堆里一张牌都没有，
# 收牌那段补间是空的、永远等不到结束，发牌协程挂死，单挑停在第 11 课（服务器帧慢，用例必现；实机同样会卡）。
# 改为摊牌没摊好时先记下洗牌请求，摊好再洗。
extends GutTest

const DECK: Array = ["thrust", "thrust", "slash", "slash", "cleave", "kick", "parry", "dodge"]


func test_skip_before_deck_is_laid_out_still_deals() -> void:
	var board: HdDuelDeckBoard = HdDuelDeckBoard.new()
	add_child_autofree(board)
	await get_tree().process_frame
	var data: Dictionary = {"deck": DECK, "enemy_count": 4, "balance": 100}
	var dealing: Callable = func() -> void:
		await board.show_deal(data, DeckDuelCatalog.load_default())
	dealing.call()
	await get_tree().process_frame
	assert_true(board.deal_waiting and board.dealing, "前提：开场标题期间已在等洗牌")
	assert_false(board.pool.waiting, "前提：整副牌还没摊开")
	board.tutorial.call(&"_on_skip")
	var dealt: Array[bool] = [false]
	board.dealt.connect(func() -> void: dealt[0] = true)
	var deadline: int = Time.get_ticks_msec() + 15000
	while not dealt[0] and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	assert_true(dealt[0], "摊好牌后照常洗牌发牌，不挂死")
	assert_false(board.dealing)
	assert_false(board.pool.busy)


## 跳过加速后一张牌的飞行在一帧内就放完（帧慢时也一样）：发牌照常结束，不再等一个已经发过的 finished。
func test_deal_finishes_when_flight_ends_within_one_frame() -> void:
	var pool: HdDuelDeckPool = HdDuelDeckPool.new()
	add_child_autofree(pool)
	pool.set_frame(Vector2.ZERO, 1.0)
	pool.show_deck(DECK, DeckDuelCatalog.load_default(), "")
	pool.skip()
	var scale: float = Engine.time_scale
	# 时间放大到每帧都远超一张牌的飞行时长，与机器快慢无关。
	Engine.time_scale = 2000.0
	var spot: Callable = func(serial: int) -> Vector2: return Vector2(200 + serial * 40, 800)
	var sizes: Array[Vector2] = [Vector2(80, 120), Vector2(120, 180)]
	var done: Array[bool] = [false]
	var dealing: Callable = func() -> void:
		await pool.deal(DECK.size(), spot, spot, sizes, func(_to_player: bool) -> void: pass)
		done[0] = true
	dealing.call()
	for frame: int in 400:
		if done[0]:
			break
		await get_tree().process_frame
	Engine.time_scale = scale
	assert_true(done[0], "发牌结束")
	assert_false(pool.busy)
