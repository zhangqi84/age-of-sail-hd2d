# 需求：RC-096   验收：无（RC-096 甲板读招交锋演出：动作与结算一致、同时出手不叠身，用户 12-08 看样片定方向）
# 正式装配（UiWalkTest）下奥托对马修打甲板读招，轮换出够得着的牌覆盖多种结算，逐帧记下双方播过的动作与身体最小间距。
# 断言：每一手两人身体前沿之间都留有空隙（不叠身）；“互相砍中”双方都出刀、都受击；先打中时慢的一方受击。
extends UiWalkTest

const ATTACKS: Array[String] = ["attack_1", "attack_2", "attack_3", "attack_kick"]
## 等待上限按游戏时间算（GameTimeBudget；按处理帧数算时快机器无头每帧只过零点几毫秒，#1828 起的垫步、
## 重受击这类长动画在本机放不完）。一手最长约 5 秒：亮牌 0.3 + 0.36，出招加重受击约 2，两步垫步 2 × 0.75，
## 结算 0.4，收牌 0.5；开场标题、摊牌、洗牌、发牌约 10 秒。上限 = 开场 + 手数 × 一手，再留一倍余量。
const OPENING_SECONDS: float = 10.0
const HAND_SECONDS: float = 5.0


func test_seed_7_actions_match_notes_and_bodies_never_overlap() -> void:
	await _run(7, 12)


func test_seed_23_actions_match_notes_and_bodies_never_overlap() -> void:
	await _run(23, 12)


func _run(seed: int, rounds: int) -> void:
	if not ready_to_walk():
		return
	session.deck_tutorial = false
	var ctx: FlowContext = session.ctx
	ctx.state.world.current_port_id = 29
	ctx.rng.main = GameRng.create_main(seed)
	var service: CombatService = ctx.services.combat as CombatService
	service.duel_rules = CombatService.DUEL_DECK
	var hero_id: int = data.id_of(&"original:person:2")
	var opponent_id: int = data.id_of(&"original:person:75")
	ctx.state.player.hero_id = hero_id
	for id: int in [hero_id, opponent_id]:
		ctx.state.person(id).swordplay = 85
	main.combat_host.speed = 1.0
	var rows: Array[Dictionary] = []
	var listener: Callable = func(event: GameEvent) -> void:
		if event.type == &"combat.duel_deck_exchange":
			(
				rows
				. append(
					{
						"note": str(event.data.get("note")),
						"push_enemy": event.data.get("push_enemy", 0),
						"push_player": event.data.get("push_player", 0),
						"seen": [{}, {}],
						"min_gap": 99.0,
					}
				)
			)
	ctx.events.emitted.connect(listener)
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = opponent_id
	var done: Array[bool] = []
	var runner: Callable = func() -> void:
		await service.run_duel(ctx, setup)
		done.append(true)
	runner.call()
	var budget: GameTimeBudget = GameTimeBudget.new(_budget_seconds(rounds))
	while budget.left():
		await get_tree().process_frame
		budget.spend(self)
		if not done.is_empty():
			break
		var view: Hd2dDuelView = main.combat_host.duel as Hd2dDuelView
		if view == null or view.deck == null:
			continue
		if not rows.is_empty() and view.sprites[0] != null and view.sprites[1] != null:
			_observe(view, rows[-1])
		var board: HdDuelDeckBoard = view.deck
		if board.deal_waiting and not board.pool.busy and board.pool.waiting:
			board.start_shuffle()
			continue
		if not board.waiting or board.paused:
			continue
		var spec: DeckDuelSpec = board.get(&"_spec")
		if spec.finished != 2 or spec.exchange >= rounds:
			board.call(&"_answer", DeckDuelSpec.PLAY, 0)
			break
		board.call(&"_answer", DeckDuelSpec.PLAY, _pick(board, spec, seed))
	ctx.events.emitted.disconnect(listener)
	assert_gt(rows.size(), 3, "打过几手交锋")
	for index: int in rows.size():
		_check(index + 1, rows[index])


## 这一局最多等多少游戏秒（见 HAND_SECONDS 注释）。
static func _budget_seconds(rounds: int) -> float:
	return (OPENING_SECONDS + rounds * HAND_SECONDS) * 2.0


## 记下这一帧双方的动作与两人身体前沿的间距（左边的前沿往右、右边的前沿往左）。
func _observe(view: Hd2dDuelView, row: Dictionary) -> void:
	var left: Hd2dIndexedSprite = view.sprites[0]
	var right: Hd2dIndexedSprite = view.sprites[1]
	if left.position.x > right.position.x:
		var swap: Hd2dIndexedSprite = left
		left = right
		right = swap
	var gap: float = (
		(right.position.x - right.front_meters()) - (left.position.x + left.front_meters())
	)
	var low: float = row["min_gap"]
	row["min_gap"] = minf(low, gap)
	var seen: Array = row["seen"]
	for side: int in 2:
		var sprite: Hd2dIndexedSprite = view.sprites[side]
		if sprite.state != &"idle":
			var acts: Dictionary = seen[side]
			acts[String(sprite.state)] = true


func _check(number: int, row: Dictionary) -> void:
	var note: String = row["note"]
	var seen: Array = row["seen"]
	var mine: Dictionary = seen[0]
	var theirs: Dictionary = seen[1]
	var gap: float = row["min_gap"]
	var label: String = (
		"第 %d 手 %s（你 %s｜对手 %s｜最小身距 %.2f）" % [number, note, mine.keys(), theirs.keys(), gap]
	)
	gut.p(label)
	assert_gt(gap, 0.0, "两人身体不叠：" + label)
	match note:
		"trade":
			for acts: Dictionary in [mine, theirs]:
				assert_true(_attacked(acts), "互相砍中双方都出刀：" + label)
				assert_true(_hit(acts), "互相砍中双方都受击：" + label)
		"faster", "slower", "out_reached":
			var push_enemy: int = row["push_enemy"]
			var push_player: int = row["push_player"]
			var pushed_enemy: bool = push_enemy >= push_player
			var victim: Dictionary = theirs if pushed_enemy else mine
			assert_true(_hit(victim), "先打中时慢的一方受击：" + label)


## 受击：普通受击或重受击（有重受击帧的角色播 hit_heavy）。
static func _hit(acts: Dictionary) -> bool:
	return acts.has("hit") or acts.has("hit_heavy")


static func _attacked(acts: Dictionary) -> bool:
	for name: String in ATTACKS:
		if acts.has(name):
			return true
	return false


## 换着出：按交锋序号轮转第一批够得着的牌，多覆盖几种结算；都够不着就上前。
static func _pick(board: HdDuelDeckBoard, spec: DeckDuelSpec, seed: int) -> int:
	var reach: Array[int] = []
	for card: HdDuelDeckCard in board.hand.cards:
		if not card.locked and not card.far and card.action >= 0:
			reach.append(card.action)
	if reach.is_empty():
		var forward: int = spec.actions.find(DeckDuelSide.FORWARD)
		return forward if forward >= 0 else 0
	return reach[(spec.exchange + seed) % reach.size()]
