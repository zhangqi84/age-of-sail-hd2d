# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# C1 第二步：删除忠实 2D 视图前，把 test_classic_combat.gd 的
# test_mode_zero_maps_player_actions_actor_and_balance_to_left
# 断言的规则部分在 HD-2D 单挑视图（Hd2dDuelView，宿主挂 HD 面板）上补成用例：玩家在规则层第 1 方时，
# 玩家的攻招由左边（显示位置 0）的人物出、对手的由右边出；余额按玩家一方换算后放在左边名牌，终局余额 0 显示为玩家满条。
# 状态条文字外观不测；test_hd2d_duel_hud 已测过一次余额换算，这里补攻方映射与终局换算。
extends GutTest


func combat_host() -> CombatViewHost:
	var battle_session: BattleSession = CombatFixture.session([], fail_test)
	(battle_session.services.combat as CombatService)._battle = battle_session.battle
	var session: GameSession = GameSession.new(
		battle_session.ctx.data, ScriptedInteraction.new([], fail_test), battle_session.ctx.events
	)
	session.ctx = battle_session.ctx
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var text: GameTextBox = GameTextBox.new()
	add_child_autofree(text)
	var host: CombatViewHost = CombatViewHost.new()
	host.views = ViewSet.new(false)
	add_child_autofree(host)
	host.configure(session, GameInteraction.new(ui, text), ui, null)
	return host


func event(kind: StringName, data: Dictionary = {}) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message


## 开始放一个交锋：等到演出进入第一处等待，记下两边人物相对站位的偏移，再等放完。
func lunge_offsets(view: Hd2dDuelView) -> Array[float]:
	var finished: Array[bool] = [false]
	var drain: Callable = func() -> void:
		await view.drain_events()
		finished[0] = true
	drain.call()
	var offsets: Array[float] = [
		view.fighters[0].position.x - view.stands[0], view.fighters[1].position.x - view.stands[1]
	]
	await wait_until(func() -> bool: return finished[0], 3.0)
	return offsets


func test_player_on_rule_side_one_maps_actor_and_balance_to_left() -> void:
	var host: CombatViewHost = fixture_named()
	host.speed = 1.0
	var state: GameState = host.session.ctx.state
	var player_id: int = state.player.hero_id
	host.on_event(
		event(
			&"combat.duel_started",
			{"player_id": player_id, "opponent_id": 1, "naval": true, "mode": 0, "player_side": 1}
		)
	)
	var view: Hd2dDuelView = host.duel as Hd2dDuelView
	var hud: HdDuelHud = host.duel_hud
	assert_not_null(view)
	assert_not_null(hud)
	await view.drain_events()
	# 没有单挑素材时两边是占位剪影，攻方前冲一下；有素材时不走这里，用例按占位核对。
	assert_null(view.sprites[0])
	assert_null(view.sprites[1])
	# 规则层第 1 方（玩家）出手：左边前冲，右边不动。
	host.on_event(
		event(
			&"combat.duel_round",
			{"exchange": 0, "actor": 1, "actions": [2, 1], "damage": 9, "balance": 91}
		)
	)
	var first: Array[float] = await lunge_offsets(view)
	assert_gt(first[0], 0.1, "玩家出手时左边人物前冲")
	assert_almost_eq(first[1], 0.0, 0.001, "玩家出手时右边人物不动")
	assert_eq(hud.state.player.person_id, player_id, "左边名牌是玩家")
	assert_eq(hud.state.player.value, DuelFlow.MAX_BALANCE - 91, "余额按玩家一方换算")
	assert_eq(hud.state.opponent.value, 91)
	# 规则层第 0 方（对手）出手：右边前冲（朝左），左边不动。
	host.on_event(
		event(
			&"combat.duel_round",
			{"exchange": 1, "actor": 0, "actions": [0, 2], "damage": 5, "balance": 96}
		)
	)
	var second: Array[float] = await lunge_offsets(view)
	assert_almost_eq(second[0], 0.0, 0.001, "对手出手时左边人物不动")
	assert_lt(second[1], -0.1, "对手出手时右边人物朝左前冲")
	assert_eq(hud.state.player.value, DuelFlow.MAX_BALANCE - 96)
	# 终局余额 0（规则层第 0 方无余额）= 玩家满条。
	host.on_event(event(&"combat.duel_ended", {"balance": 0, "result_code": 0}))
	await view.drain_events()
	assert_eq(hud.state.player.value, DuelFlow.MAX_BALANCE, "终局余额换算到玩家一方")
	assert_eq(hud.state.opponent.value, 0)
	host.clear()
	await get_tree().process_frame


func fixture_named() -> CombatViewHost:
	var host: CombatViewHost = combat_host()
	var state: GameState = host.session.ctx.state
	var hero: Person = state.person(state.player.hero_id)
	hero.custom_first_name = "测试"
	hero.custom_last_name = "玩家"
	state.person(1).custom_first_name = "测试"
	state.person(1).custom_last_name = "对手"
	return host
