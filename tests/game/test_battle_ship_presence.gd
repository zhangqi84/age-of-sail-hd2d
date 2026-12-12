# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主线二打磨第二档“船只存在感”（用户 2026-10-26 选定）：船随浪摇摆放大（ships.sway_gain），
# 船身贴水处加淡投影与碎白沫（ships.hull_foam），随偏航转、按船长拉伸，沉没时收起。
extends GutTest


func _event(kind: StringName, data: Dictionary = {}) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message


func _host() -> CombatViewHost:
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
	host.speed = 1.0
	host.on_event(_event(&"combat.started"))
	return host


func test_each_ship_gets_hull_foam_scaled_to_its_length() -> void:
	var host: CombatViewHost = _host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	await get_tree().process_frame
	var layer: BattleUnitLayer = view.unit_layer
	assert_gt(layer.sway_gain, 1.0, "摇摆放大")
	assert_gt(layer.hull_alpha, 0.0)
	assert_false(layer.entries.is_empty())
	for uid: int in layer.entries:
		var entry: BattleUnitLayer.Entry = layer.entries[uid]
		assert_eq(entry.hull.get_parent(), entry.ship, "挂在船节点下随偏航转")
		assert_true(entry.hull.visible)
		assert_almost_eq(entry.hull.scale.x, entry.length * 1.5, 0.001, "按船长拉伸")
		var material: ShaderMaterial = entry.hull.material_override
		var mode: int = material.get_shader_parameter("mode")
		assert_eq(mode, BattleUnitLayer.MODE_HULL)
	host.clear()
