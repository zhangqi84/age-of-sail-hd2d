# 需求：单挑必修第一批在正式装配下照常出牌、结算、终局（主导 11-20 第 3 点）   验收：无（正式装配走通一整局的回归，未编验收号）
# 真实 GameMain、真实交互与界面层（不藏），按新游戏流程开一局后，在海上经会话的战斗服务打一场甲板单挑：
# 每次询问照界面出第一张能出的牌（够不着就上前），直到终局；终局要出结果卷轴、手牌收起，点“继续”后单挑正常结束。
# 拍图夹具 play_deck_duel.gd --formal 用的就是这套装配。
extends UiWalkTest

const MAX_ASKS: int = 60
## 等待上限按游戏时间算（GameTimeBudget；按处理帧数算时快机器无头每帧只过零点几毫秒，#1828 起的垫步、
## 重受击这类长动画在本机放不完）。一手最长约 5 游戏秒（亮牌、出招加重受击、两步垫步、结算），
## 本用例动画 4 倍速但亮牌、结算的停留不随倍速缩短，仍按 5 秒算；开场约 10 秒。上限 = 10 + MAX_ASKS × 5。
const BUDGET_SECONDS: float = 10.0 + MAX_ASKS * 5.0


func test_formal_deck_duel_plays_to_result() -> void:
	if not ready_to_walk():
		return
	session.deck_tutorial = false
	var ctx: FlowContext = session.ctx
	# 在海上（不在港）：舞台搭甲板，同定稿 B。
	ctx.state.world.current_port_id = -1
	var service: CombatService = ctx.services.combat as CombatService
	service.duel_rules = CombatService.DUEL_DECK
	var hero_id: int = ctx.state.player.hero_id
	var opponent_id: int = data.id_of(&"original:person:1")
	for id: int in [hero_id, opponent_id]:
		ctx.state.person(id).swordplay = 85
	main.combat_host.speed = 4.0
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = opponent_id
	var done: Array[DuelOutcome] = []
	var runner: Callable = func() -> void: done.append(await service.run_duel(ctx, setup))
	runner.call()
	var asks: int = 0
	var ended: bool = false
	var budget: GameTimeBudget = GameTimeBudget.new(BUDGET_SECONDS)
	while budget.left():
		await get_tree().process_frame
		budget.spend(self)
		if not done.is_empty():
			break
		var view: Hd2dDuelView = main.combat_host.duel as Hd2dDuelView
		if view == null or view.deck == null:
			continue
		var board: HdDuelDeckBoard = view.deck
		if board.deal_waiting and not board.pool.busy:
			board.start_shuffle()
			continue
		if not board.waiting or board.paused:
			continue
		var spec: DeckDuelSpec = board.get(&"_spec")
		if spec.finished != 2:
			ended = true
			await get_tree().process_frame
			var result: Control = board.get(&"_result")
			assert_true(result.is_visible_in_tree(), "终局出结果卷轴")
			assert_true(board.hand.items.is_empty(), "终局收起手牌")
			board.call(&"_answer", DeckDuelSpec.PLAY, 0)
			continue
		asks += 1
		if asks > MAX_ASKS:
			break
		board.call(&"_answer", DeckDuelSpec.PLAY, _pick(board, spec))
	assert_true(asks > 0, "出过牌")
	assert_true(ended, "打到终局（询问 %d 次）" % asks)
	assert_false(done.is_empty(), "单挑正常结束")


## 第一张能出、够得着的牌；都够不着就上前。
static func _pick(board: HdDuelDeckBoard, spec: DeckDuelSpec) -> int:
	for card: HdDuelDeckCard in board.hand.cards:
		if not card.locked and not card.far and card.action >= 0:
			return card.action
	var forward: int = spec.actions.find(DeckDuelSide.FORWARD)
	return forward if forward >= 0 else 0
