# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# C1 第二步：删除忠实 2D 单挑视图（ClassicDuelView）前，把它在 test_classic_combat.gd 里断言的交互规则补到
# HD 单挑视图（Hd2dDuelView + HdDuelHud）上：
# - test_real_duel_flow_completes_with_view_input_and_event_queue
#   → test_hd_real_duel_flow_completes_through_hud
#   （旧三按钮规则 DUEL_CLASSIC：经 HD 面板按钮作答、演出队列排空，两档动画速度、延迟返回时状态与随机轨迹一致）；
# - test_clash_duel_completes_through_classic_menu → test_hd_clash_duel_completes_through_board
#   （暗牌交锋 DUEL_CARDS：经 HD 底部按钮过渡件的出牌、不出、推演按钮打完一整局。
#    暗牌交锋面板 HdDuelClashBoard 已删（#1475，玩家走不到暗牌规则），过渡件随 core 退役一起删）。
# 视图由 CombatViewHost 按 HD 视图集挂上（与游戏同一条路），开打后的事件直接交给视图，
# 不让宿主在 combat.duel_ended 时收走视图，便于终局后核对视图与面板。
extends HdReleaseTest


class ViewInteraction:
	extends ScriptedInteraction
	var host: CombatViewHost
	var defer_duel_return: bool = false

	func duel_input(spec: DuelInputSpec) -> DuelCommand:
		var view: Hd2dDuelView = host.duel as Hd2dDuelView
		if view == null:
			# 视图没挂上时等一帧再交取消，防止流程同步死循环。
			await host.get_tree().process_frame
			var missing: DuelCommand = DuelCommand.new()
			missing.cancelled = true
			return missing
		var answer: DuelCommand = await view.request_input(spec)
		if defer_duel_return:
			await view.get_tree().process_frame
		return answer

	func confirm(_question: TextRef) -> Choice:
		return Choice.answer(1)


func before_each() -> void:
	screen = Vector2i(1920, 1080)
	await super.before_each()


func after_each() -> void:
	await super.after_each()


func run_duel(session: BattleSession, result: Array[DuelOutcome]) -> void:
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = 1
	result.append(await (session.services.combat as CombatService).run_duel(session.ctx, setup))


func wait_condition(condition: Callable, timeout_seconds: float = 3.0) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(timeout_seconds * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return condition.call()


## 按游戏的组合方式搭 HD 战斗宿主（ViewSet(true) 即 HD 视图集）。
func combat_host(battle: BattleSession, speed: float) -> CombatViewHost:
	var owner: GameSession = GameSession.new(
		battle.ctx.data, ScriptedInteraction.new([], fail_test), battle.ctx.events
	)
	owner.ctx = battle.ctx
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var text: GameTextBox = GameTextBox.new()
	add_child_autofree(text)
	var host: CombatViewHost = CombatViewHost.new()
	host.views = ViewSet.new(true)
	add_child_autofree(host)
	host.configure(owner, GameInteraction.new(ui, text), ui, null)
	host.speed = speed
	return host


## combat.duel_started 交给宿主挂视图与面板，其余单挑事件直接交给视图（不在终局时收走视图）。
func route(event: GameEvent, host: CombatViewHost) -> void:
	if event.type == &"combat.duel_started":
		host.on_event(event)
	elif is_instance_valid(host.duel):
		host.duel.on_event(event)


func test_hd_real_duel_flow_completes_through_hud() -> void:
	var states: Array[String] = []
	var traces: Array[String] = []
	for defer_return: bool in [false, true]:
		for speed: float in [0.0, 1.0]:
			var battle: BattleSession = CombatFixture.session([], fail_test)
			var hero: Person = battle.state.person(battle.state.player.hero_id)
			hero.swordplay = 0
			hero.battle_level = 0
			battle.state.person(1).swordplay = 0
			battle.state.person(1).battle_level = 0
			var host: CombatViewHost = combat_host(battle, speed)
			var bridge: ViewInteraction = ViewInteraction.new([], fail_test)
			bridge.host = host
			bridge.defer_duel_return = defer_return
			battle.ctx.ui = UiPort.new(bridge, battle.ctx.rng)
			# 原用例核对原版三按钮规则的余额与随机轨迹，走旧规则开关。
			(battle.services.combat as CombatService).duel_rules = CombatService.DUEL_CLASSIC
			var router: Callable = route.bind(host)
			battle.ctx.events.emitted.connect(router)
			battle.ctx.rng.main.set_trace(true)
			var result: Array[DuelOutcome] = []
			run_duel(battle, result)
			assert_true(await wait_condition(func() -> bool: return host.duel != null))
			var view: Hd2dDuelView = host.duel as Hd2dDuelView
			var hud: HdDuelHud = host.duel_hud
			assert_not_null(hud, "HD 皮肤下单挑挂上面板")
			if view == null or hud == null:
				battle.ctx.events.emitted.disconnect(router)
				continue
			for turn: int in DuelFlow.MAX_EXCHANGES:
				# 实时条件加超时；无头帧率可能远高于动画计时器。
				assert_true(await wait_condition(func() -> bool: return view.is_menu_waiting()))
				assert_eq(hud.buttons.size(), 3, "攻防各三项")
				# C2：经面板按钮真实点击作答。
				await RealInput.press(self, hud.buttons[0])
			# 强制返回链延迟一帧：原用例同帧发 pressed，能在这一帧里看到“队列已空但结果仍未返回”。
			# C2 改真实点击后，点击本身就要走几帧，延迟的那一帧已过，看不到这个窗口；只核下面的完成条件。
			if defer_return and speed == 0.0:
				await view.drain_events()
			# drain 只保证演出完成，不能代替领域协程完成条件。
			assert_true(await wait_condition(func() -> bool: return result.size() == 1))
			await view.drain_events()
			assert_eq(result.size(), 1)
			if result.is_empty():
				battle.ctx.events.emitted.disconnect(router)
				continue
			assert_eq(result[0].exchanges, 20)
			assert_eq(view.exchange, 20)
			var shown: int = view._display_balance(result[0].balance)
			assert_eq(view.balance.value, float(shown))
			assert_eq(hud.state.player.value, shown, "面板名牌与终局余额一致")
			assert_false(view.is_menu_waiting(), "终局后不再等输入")
			states.append(JSON.stringify(battle.state.to_dict()))
			var trace_values: Array = []
			for entry: RngTraceEntry in battle.ctx.rng.main.trace():
				trace_values.append(
					[entry.tag, entry.bound, entry.before_state, entry.after_state, entry.value]
				)
			traces.append(JSON.stringify(trace_values))
			battle.ctx.events.emitted.disconnect(router)
			host.clear()
	assert_eq(states.size(), 4)
	if states.size() != 4:
		return
	for index: int in range(1, states.size()):
		assert_eq(states[0], states[index])
		assert_eq(traces[0], traces[index])


## 一次作答（HD 底部按钮过渡件）：推演四选一点第一项；选牌时按第一张能出的牌，没有能出的牌就“不出”。
func answer_clash(hud: HdDuelHud) -> String:
	var options: Array[CombatHudOption] = hud.state.menu.options
	assert_eq(hud.buttons.size(), options.size(), "按钮与选项一一对应")
	var passing: int = -1
	for index: int in options.size():
		var option: CombatHudOption = options[index]
		if option.action == DuelClashMenu.PREDICT:
			await RealInput.press(self, hud.buttons[index])
			return "predict"
		if option.action == DuelClashMenu.PLAY:
			assert_eq(hud.buttons[index].disabled, not option.enabled, "不能出的牌置灰")
			if option.enabled:
				await RealInput.press(self, hud.buttons[index])
				return "play:%d" % option.value
		if option.action == DuelClashMenu.PASS:
			passing = index
	assert_gt(passing, -1, "没有能出的牌时可以不出")
	await RealInput.press(self, hud.buttons[passing])
	return "pass"


## DEC-DUEL-CARDS：经 HD 底部按钮过渡件打完一整局暗牌交锋（已退役规则，RC-475 起需显式设置）。
func test_hd_clash_duel_completes_through_board() -> void:
	var battle: BattleSession = CombatFixture.session([], fail_test)
	var host: CombatViewHost = combat_host(battle, 0.0)
	var bridge: ViewInteraction = ViewInteraction.new([], fail_test)
	bridge.host = host
	battle.ctx.ui = UiPort.new(bridge, battle.ctx.rng)
	# 退役路径专测，随退役删（RC-475：默认已改为甲板读招，这里显式设暗牌交锋）。
	(battle.services.combat as CombatService).duel_rules = CombatService.DUEL_CARDS
	assert_eq((battle.services.combat as CombatService).duel_rules, CombatService.DUEL_CARDS)
	var router: Callable = route.bind(host)
	battle.ctx.events.emitted.connect(router)
	var clashes: Array[Dictionary] = []
	battle.ctx.events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type == &"combat.duel_clash":
				clashes.append(event.data)
	)
	var result: Array[DuelOutcome] = []
	run_duel(battle, result)
	assert_true(await wait_condition(func() -> bool: return host.duel != null))
	var view: Hd2dDuelView = host.duel as Hd2dDuelView
	var hud: HdDuelHud = host.duel_hud
	assert_not_null(hud, "HD 皮肤下单挑挂上面板")
	if view == null or hud == null:
		battle.ctx.events.emitted.disconnect(router)
		return
	var answers: Array[String] = []
	for ask: int in 400:
		var asked: Callable = func() -> bool: return _clash_menu(hud) or result.size() == 1
		assert_true(await wait_condition(asked))
		if result.size() == 1:
			break
		assert_false(hud.buttons.is_empty(), "交锋询问摊成底部按钮")
		answers.append(await answer_clash(hud))
		await get_tree().process_frame
	assert_true(await wait_condition(func() -> bool: return result.size() == 1))
	await view.drain_events()
	battle.ctx.events.emitted.disconnect(router)
	if result.is_empty():
		return
	assert_false(clashes.is_empty())
	assert_false(answers.is_empty())
	assert_true(answers[0].begins_with("play:"), "第一问是选牌：%s" % answers[0])
	assert_true(result[0].balance >= 0 and result[0].balance <= DuelFlow.MAX_BALANCE)
	assert_eq(view.balance.value, float(view._display_balance(result[0].balance)))
	assert_false(view.overlay.status.text.is_empty(), "状态条写着最近一回合的结算")
	assert_false(_clash_menu(hud), "终局后面板不再等作答")
	host.clear()


func _clash_menu(hud: HdDuelHud) -> bool:
	return (
		hud.state != null
		and hud.state.menu != null
		and hud.state.menu.id == DuelClashSpec.ID
		and not hud.buttons.is_empty()
	)
