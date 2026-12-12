# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-081（RCW-0030）：同一艘船水手上限海上显示 30、海战显示 40。线 2 核对原版：海战信息面板与海上舰队栏
# 都取本船人员舱 Ship.crew_capacity（改舱后会变），不取船型最大值。
extends GutTest


func _event(kind: StringName, data: Dictionary = {}) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message


func test_hud_unit_crew_limit_uses_ship_crew_capacity() -> void:
	var battle_session: BattleSession = CombatFixture.session([], fail_test)
	var combat: CombatService = battle_session.services.combat
	combat._battle = battle_session.battle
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
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	var unit: BattleUnit = combat.list_visible_units()[0]
	var ship: Ship = session.ctx.state.ship(unit.ship_uid)
	assert_not_null(ship)
	if ship == null:
		host.clear()
		return
	var kind: ShipTypeDef = session.ctx.data.ship_type(ship.type_id)
	ship.crew_capacity = kind.max_crew_count() - 10 if kind != null else 30
	var shown: CombatHudUnit = BattleHudFeed.unit(view, unit)
	assert_eq(shown.max_crew, ship.crew_capacity, "水手上限取本船人员舱，与海上舰队栏一致")
	host.clear()
