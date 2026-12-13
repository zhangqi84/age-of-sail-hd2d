# 需求：REQ-M13-INPUT   验收：无（RC-444：RC21 海战待机结算两帧各 52～54 ms 花在海上 HUD 逐事件重复刷新）
# 原因：协调器对不在 GameHud.TICK_EVENTS 里的每个事件都同步 HudStatus.update；海战一回合结束连发几十个 combat 事件，
# 海上 HUD 此时不显示也逐个全量刷。修复：combat.* 事件同 tick 事件一样只标脏，_process 里每帧最多刷一次。
# 这里核：一帧连发 N 个 combat 事件只刷 1 次；tick 事件照旧合到下一帧；其他事件照旧立刻刷新。
extends "res://tests/game/test_ui_coordinator.gd"

const N: int = 40


func _send(kind: StringName) -> void:
	var event: GameEvent = GameEvent.new()
	event.type = kind
	event.data = {"seq": 0}
	coordinator.on_event(event)


func test_burst_of_combat_events_refreshes_hud_once_per_frame() -> void:
	coordinator._process(0)
	var before: int = HudStatus.updates
	for index: int in N:
		_send(&"combat.round")
		_send(&"combat.log")
	assert_eq(HudStatus.updates - before, 0, "海战事件当场不刷")
	coordinator._process(0)
	assert_eq(HudStatus.updates - before, 1, "%d 个海战事件这一帧只刷 1 次" % (N * 2))
	coordinator._process(0)
	assert_eq(HudStatus.updates - before, 1, "没有新事件不再刷")


func test_tick_events_still_coalesce_and_other_events_still_refresh_at_once() -> void:
	coordinator._process(0)
	var before: int = HudStatus.updates
	_send(&"time.tick")
	_send(&"voyage.moved")
	assert_eq(HudStatus.updates - before, 0, "tick 事件照旧合到下一帧")
	coordinator._process(0)
	assert_eq(HudStatus.updates - before, 1)
	_send(&"world.fame_changed")
	assert_eq(HudStatus.updates - before, 2, "其他事件照旧立刻刷新")
	coordinator._process(0)
	assert_eq(HudStatus.updates - before, 2, "立刻刷过的不再补刷")


func test_city_step_and_idle_events_skip_hud_refresh() -> void:
	coordinator._process(0)
	var before: int = HudStatus.updates
	for _i: int in 20:
		_send(&"city.moved")
		_send(&"city.idle")
	assert_eq(HudStatus.updates - before, 0, "城内移动与空闲不触发同步 HUD 刷新")
	coordinator._process(0)
	assert_eq(HudStatus.updates - before, 0, "下一帧也不额外重刷")
	_send(&"city.entered")
	assert_eq(HudStatus.updates - before, 1, "进城事件仍立刻刷新 HUD")
