# 需求：单挑新手引导（local/duel-review/新手引导分镜-甲板读招.md）   验收：无（RC-390 回归）
# 出处：RCW-0228。第 2 课讲解条亮着时两张亮牌留在桌上，这时点“跳过教学”，正式单挑开局发牌没清桌，
# “劈”“上前”两张牌一直亮到发完牌、第一次询问。
# 发布特性下的真实 GameMain，真实点击走到第 2 课讲解条再点跳过；到第一次询问前逐帧核对桌面与首次进场一致：
# 没有亮牌、结算卡、起手标签、牌表，也没有教学那一局的已出列与对手气势。
extends UiWalkTest

## 教学前两课与正式开局发牌均按真实时间播放，快机器无头改按游戏时间设上限（GameTimeBudget）。
const BUDGET_SECONDS: float = 60.0
## 正式开局（摊牌、洗牌、发牌）期间不该看得见的牌桌部件。
const PARTS: Array[StringName] = [
	&"_tell",
	&"_table",
	&"_result",
	&"_status",
	&"_detail",
	&"_used_title",
	&"_enemy_used",
	&"_enemy_momentum"
]

var _hold: float = 1.0
## combat.duel_tutorial 说教学已结束。
var _ended: bool = false


func before_each() -> void:
	_hold = HdDuelDeckPool.auto_hold
	_ended = false
	await super()


func after_each() -> void:
	HdDuelDeckPool.auto_hold = _hold
	await super()


func test_skip_at_lesson_2_settle_leaves_no_cards() -> void:
	if not ready_to_walk():
		return
	# 摊牌后只等鼠标点，负载高时也看得到待洗牌那一段。
	HdDuelDeckPool.auto_hold = 3600.0
	main.combat_host.speed = 4.0
	var ctx: FlowContext = session.ctx
	ctx.state.world.current_port_id = -1
	ctx.events.emitted.connect(_watch)
	var service: CombatService = ctx.services.combat as CombatService
	service.duel_rules = CombatService.DUEL_DECK
	service.deck_tutorial = true
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = data.id_of(&"original:person:1")
	var runner: Callable = func() -> void: await service.run_duel(ctx, setup)
	runner.call()
	var skipped: bool = false
	var shuffled: bool = false
	var formal: bool = false
	var deal_frames: int = 0
	var left: Dictionary = {}
	var budget: GameTimeBudget = GameTimeBudget.new(BUDGET_SECONDS)
	while budget.left():
		await get_tree().process_frame
		budget.spend(main)
		var view: Hd2dDuelView = main.combat_host.duel as Hd2dDuelView
		if view == null or view.deck == null:
			continue
		var board: HdDuelDeckBoard = view.deck
		if skipped and _ended:
			if board.dealing:
				deal_frames += 1
				for name: String in _shown(board):
					left[name] = true
				if board.deal_waiting and board.pool.waiting and not board.pool.busy:
					await _click(board.pool)
					shuffled = true
			elif board.waiting:
				formal = true
				break
			continue
		if not board.waiting:
			continue
		skipped = await _lesson_step(board)
	assert_true(skipped, "在第 2 课讲解条点了“跳过教学”")
	assert_true(deal_frames > 2, "看到了正式单挑的开局（%d 帧）" % deal_frames)
	assert_true(shuffled, "点牌堆洗牌")
	assert_true(formal, "发完牌进第一次询问")
	assert_eq(left.keys(), [], "开局期间桌上没有教学留下的东西")


func _watch(event: GameEvent) -> void:
	if event.type == &"combat.duel_tutorial" and not event.data.get("active", false):
		_ended = true


## 教学里走一步；在第 2 课讲解条点了跳过时返回真。
func _lesson_step(board: HdDuelDeckBoard) -> bool:
	for frame: int in 12:
		await get_tree().process_frame
	var spec: DeckDuelSpec = board.get(&"_spec")
	var tutorial: HdDuelDeckTutorial = board.tutorial
	var step: StringName = spec.tutorial.get("step", &"")
	if step == DeckDuelTutorial.EXPLAIN:
		var slots: Array = board.get(&"_slots")
		var first: Control = slots[0]
		assert_true(first.is_visible_in_tree(), "前提：讲解条时两张亮牌留在桌上")
		var skip: Control = tutorial.get(&"_skip")
		await _click(skip)
		return not board.waiting
	if step == DeckDuelTutorial.ASK:
		for item: Control in board.hand.items:
			var card: HdDuelDeckCard = item as HdDuelDeckCard
			if card != null and not card.locked:
				await _click(card)
				break
		for frame: int in 4:
			await get_tree().process_frame
		if board.waiting and board.hand.confirm_button.is_visible_in_tree():
			await _click(board.hand.confirm_button)
		return false
	var bubble: Control = tutorial.get(&"_bubble")
	await _click(bubble)
	return false


func _click(target: Control) -> void:
	await RealInput.click_control(get_tree(), target)


## 看得见的牌桌部件名。
func _shown(board: HdDuelDeckBoard) -> Array[String]:
	var names: Array[String] = []
	var slots: Array = board.get(&"_slots")
	for index: int in slots.size():
		var slot: Control = slots[index]
		if slot.is_visible_in_tree():
			names.append("_slots[%d]" % index)
	if board.plate.is_visible_in_tree():
		names.append("plate")
	for part: StringName in PARTS:
		var control: Control = board.get(part)
		if control.is_visible_in_tree():
			names.append(String(part))
	return names
