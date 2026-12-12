# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主导 10-26 海战缺口第 1 项：HD 海战按动画时间点代播原版效果音（炮声对火光、命中声对落点、接舷声对靠拢）。
# 规则层发出的顺序与时机由 tests/flows/test_original_sfx.gd 守着；这里只验视图推迟播放，不重排、不丢。
extends GutTest

var _played: Array = []
## 游戏时间（按帧 delta 累加）：无头运行时帧很快但 delta 可能很大，补间一帧就走完，墙钟间隔不代表演出时长。
var _clock: float = 0.0


func before_each() -> void:
	_clock = 0.0
	get_tree().process_frame.connect(_tick)


func after_each() -> void:
	get_tree().process_frame.disconnect(_tick)


func _tick() -> void:
	_clock += get_process_delta_time()


func combat_host(speed: float) -> CombatViewHost:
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
	host.views = ViewSet.new(true)
	add_child_autofree(host)
	host.configure(session, GameInteraction.new(ui, text), ui, null)
	host.speed = speed
	host.sfx_sink = _record
	_played.clear()
	host.on_event(event(&"combat.started"))
	return host


func event(kind: StringName, data: Dictionary = {}) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message


func sound(identifier: int) -> GameEvent:
	return event(&"audio.sfx", {"id": identifier})


func _record(message: GameEvent) -> void:
	var label: Variant = message.data.get("id", -1) if message.type == &"audio.sfx" else "clear"
	_played.append([label, _clock])


func labels() -> Array:
	return _played.map(func(row: Array) -> Variant: return row[0])


func units(host: CombatViewHost) -> Array[BattleUnit]:
	return (host.session.ctx.services.combat as CombatService).list_visible_units()


func test_cannon_launch_waits_for_flash_and_hit_waits_for_landing() -> void:
	var host: CombatViewHost = combat_host(1.0)
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	var visible: Array[BattleUnit] = units(host)
	# 与 core 相同的顺序：发炮声 → 发炮动画阶段 → 命中声 → combat.shot。
	# 无头运行一帧的 delta 可能超过默认飞行时长（每格 0.07 秒），补间会在同一帧走完；放慢到每格 1 秒再量。
	view.fx.flight_per_cell = 1.0
	assert_true(host.take_sfx(sound(0)), "HD 海战接管发炮声")
	await view.drain_events()
	assert_eq(_played, [], "发炮动画阶段只排队，不先响")
	assert_true(host.take_sfx(sound(0)), "命中声跟着排")
	host.on_event(
		event(&"combat.shot", {"attacker": visible[0].id(), "target": visible[1].id(), "damage": 0})
	)
	await view.drain_events()
	assert_eq(labels(), [0, 0], "两声都放出，顺序不变")
	var gap: float = _played[1][1] - _played[0][1]
	assert_gt(gap, 0.5, "命中声等到炮弹落点")
	host.clear()


func test_boarding_sound_spans_the_boarding_show_then_clears() -> void:
	var host: CombatViewHost = combat_host(1.0)
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	var visible: Array[BattleUnit] = units(host)
	assert_true(host.take_sfx(sound(1)))
	assert_true(host.take_sfx(event(&"audio.sfx_clear")), "排队中的清除也跟着排，不插队")
	host.on_event(
		event(&"combat.boarded", {"attacker": visible[0].id(), "target": visible[1].id()})
	)
	await view.drain_events()
	assert_eq(labels(), [1, "clear"])
	var wait: float = _played[1][1] - _played[0][1]
	assert_gt(wait, 0.1, "清除等接舷演出结束")
	host.clear()


func test_other_events_leave_and_duel_release_pending_sounds_in_order() -> void:
	var host: CombatViewHost = combat_host(1.0)
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	var mover: BattleUnit = units(host)[0]
	assert_true(host.take_sfx(sound(0)))
	host.on_event(
		event(&"combat.moved", {"id": mover.id(), "positions": [], "direction": mover.direction})
	)
	await view.drain_events()
	assert_eq(labels(), [0], "别的演出之前先放出，不跨过去")
	assert_true(host.take_sfx(sound(1)))
	assert_true(host.take_sfx(sound(6)), "排队中有声时其余效果音也跟着排")
	view.hibernate()
	assert_eq(labels(), [0, 1, 6], "让给单挑时全部按原序放出")
	assert_false(host.take_sfx(sound(0)), "单挑期间不接管")
	view.wake()
	assert_true(host.take_sfx(sound(0)))
	view.leave()
	assert_eq(labels(), [0, 1, 6, 0], "离场时放出，不丢")
	host.clear()


func test_instant_speed_and_unrelated_sounds_are_not_taken() -> void:
	var host: CombatViewHost = combat_host(0.0)
	assert_false(host.take_sfx(sound(0)), "速度 0 不演出，按规则层时机直接播")
	host.clear()
	host = combat_host(1.0)
	assert_false(host.take_sfx(sound(4)), "暴风雨等非海战声不接管")
	assert_false(host.take_sfx(event(&"audio.sfx_clear")), "没有排队的声时清除直接执行")
	host.sfx_sink = Callable()
	assert_false(host.take_sfx(sound(0)), "没接播放出口时不接管")
	host.clear()
