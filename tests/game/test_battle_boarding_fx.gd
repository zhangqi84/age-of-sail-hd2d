# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主线二打磨第一档“接舷三段”（用户 2026-10-26 选定）：两船靠拢 → 抓钩抛过去收紧 → 刀光闪点与人群烟尘，
# 演完攻方退回原位、绳索与刀光全部清掉；只是画面，不改事件时序与规则状态。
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


func test_rope_spans_both_ends_and_sags_in_the_middle() -> void:
	var rope: Node3D = BattleBoardingFx.rope(Vector3(0, 1, 0), Vector3(4, 1, 0), 0.5, 0.03, 8)
	add_child_autofree(rope)
	assert_eq(rope.get_child_count(), 8, "按段数拼")
	var lowest: float = 1.0
	for piece: Node in rope.get_children():
		lowest = minf(lowest, (piece as Node3D).position.y)
	assert_lt(lowest, 0.6, "中段下垂")
	var first: MeshInstance3D = rope.get_child(0)
	assert_almost_eq(first.position.x, 0.25, 0.05, "从起点开始")


func test_slash_is_additive_bright_streak() -> void:
	var sprite: Sprite3D = BattleBoardingFx.slash(1.0, 0.5)
	add_child_autofree(sprite)
	assert_not_null(sprite.texture)
	assert_almost_eq(sprite.pixel_size * sprite.texture.get_width(), 1.0, 0.001, "长度按世界单位")
	assert_gt(sprite.modulate.r, 1.0, "过亮以便辉光")


func test_boarding_throws_ropes_flashes_and_cleans_up() -> void:
	var host: CombatViewHost = _host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	var visible: Array[BattleUnit] = (
		(host.session.ctx.services.combat as CombatService).list_visible_units()
	)
	var attacker: BattleUnitLayer.Entry = view.unit_layer.entries[visible[0].id()]
	var home: Vector3 = attacker.root.position
	var seen: Dictionary = {}
	var watch: Callable = func() -> void:
		for child: Node in view.fx.get_children():
			seen[String(child.name).rstrip("0123456789@")] = true
	get_tree().process_frame.connect(watch)
	host.on_event(
		_event(&"combat.boarded", {"attacker": visible[0].id(), "target": visible[1].id()})
	)
	await view.drain_events()
	get_tree().process_frame.disconnect(watch)
	for frame: int in 20:
		await get_tree().process_frame
	if view.fx._particles != null:
		assert_true(seen.has("GrappleRope"), "抛出抓钩")
		assert_true(seen.has("Slash"), "刀光闪点")
	for child: Node in view.fx.get_children():
		assert_ne(String(child.name).left(11), "GrappleRope", "绳索清掉")
	assert_almost_eq(attacker.root.position.x, home.x, 0.001, "攻方退回原位")
	assert_false(attacker.busy)
	host.clear()
