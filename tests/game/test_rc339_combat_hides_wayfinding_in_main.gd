# 需求：A2 海上快捷环与靠港钮只在海上航行时响应   验收：无（RC-339 回归补强：原用例只测判定函数，这里走真组合根）
# RC-339：被袭进海战与单挑后，海上的“靠港”钮、目的地弧线与港名牌（海上指引层）留在战斗画面上。
# 修复后 SeaQuickLink 每帧按 CombatViewHost.in_combat() 收起指引层、停用点船快捷环、隐藏靠港钮。
# 这里核：真组合根（GameMain）进海上，指引层在；海战挂上后下一帧指引层收起、快捷点船关闭、靠港钮不显示；
# 单挑盖上来仍收着；战斗退场（含淡出）结束后指引层回来。
extends GutTest

var main: GameMain


func test_wayfinding_overlay_hides_during_battle_and_duel() -> void:
	var packed: PackedScene = load("res://game/main.tscn")
	main = packed.instantiate() as GameMain
	main.injected_data = GameData.load_from(SyntheticData.write_package())
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		fail_test
	)
	add_child_autofree(main)
	await wait_process_frames(4)
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	session.reset_title()
	main.session = session
	main.switch_stage(GameFlow.Phase.SEA)
	await wait_process_frames(3)
	var link: SeaQuickLink = main.sea_quick
	assert_not_null(link, "海上快捷层挂上了")
	var way: Hd2dSeaWayfinding = Hd2dSeaWayfinding.of(main.stage.get_node_or_null("View"))
	assert_not_null(way, "海上视图挂了指引层")
	if link == null or way == null:
		return
	assert_true(way.overlay.visible, "前提：海上航行时指引层显示")
	# 照真实入口开战：战斗会话的事件经组合根的 CombatViewHost 挂海战视图。
	var battle: BattleSession = CombatFixture.session([], fail_test)
	(battle.services.combat as CombatService)._battle = battle.battle
	var owner: GameSession = GameSession.new(
		battle.ctx.data, ScriptedInteraction.new([], fail_test), battle.ctx.events
	)
	owner.ctx = battle.ctx
	var host: CombatViewHost = main.combat_host
	host.configure(owner, main.interaction, main.ui, null)
	host.on_event(_event(&"combat.started", {}))
	assert_not_null(host.battle, "海战视图挂上")
	await wait_process_frames(2)
	assert_false(way.overlay.visible, "海战中指引层（目的地弧线、港名牌、船圈）收起")
	assert_false(way.quick_pick, "海战中点船不出快捷环")
	assert_false(link.dock.visible, "海战中靠港钮不显示")
	host.on_event(
		_event(
			&"combat.duel_started",
			{"player_id": 0, "opponent_id": 1, "naval": true, "mode": 1, "player_side": 0}
		)
	)
	await wait_process_frames(2)
	assert_false(way.overlay.visible, "单挑中指引层仍收着")
	assert_false(link.dock.visible, "单挑中靠港钮不显示")
	host.clear()
	# 退场淡出按游戏时间等（GameTimeBudget），淡出不到 1 秒，留到 5 秒。
	var budget: GameTimeBudget = GameTimeBudget.new(5.0)
	while budget.left():
		if not host.in_combat():
			break
		await get_tree().process_frame
		budget.spend(self)
	assert_false(host.in_combat(), "战斗退场结束")
	await wait_process_frames(2)
	assert_true(way.overlay.visible, "战斗结束回到海上后指引层回来")
	await main.prepare_shutdown()


func _event(kind: StringName, data: Dictionary) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message
