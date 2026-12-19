# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# RC-363、RCW-0286：海战敌舰栏（ui-hd2d.md §6.8）只显示视窗内仍在场的敌舰。
extends HdReleaseTest

var _host: CombatViewHost
var _view: Hd2dBattleView
var _combat: CombatService
var _battle: BattleState
var _flag: BattleUnit
var _enemy: BattleUnit


func before_each() -> void:
	await super.before_each()
	var fixture: BattleSession = CombatFixture.session([], fail_test)
	_combat = fixture.services.combat
	_battle = fixture.battle
	_combat._battle = _battle
	_flag = _battle.sides[0].units[0]
	_enemy = _battle.sides[1].units[0]
	var session: GameSession = GameSession.new(
		fixture.ctx.data, ScriptedInteraction.new([], fail_test), fixture.ctx.events
	)
	session.ctx = fixture.ctx
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var text: GameTextBox = GameTextBox.new()
	add_child_autofree(text)
	_host = CombatViewHost.new()
	_host.views = ViewSet.new(true)
	add_child_autofree(_host)
	_host.configure(session, GameInteraction.new(ui, text), ui, null)
	_host.speed = 0.0
	var event: GameEvent = GameEvent.new()
	event.type = &"combat.started"
	_host.on_event(event)
	_view = _host.battle as Hd2dBattleView
	await _view.drain_events()
	_view._selected_uid = _flag.id()


func after_each() -> void:
	_host.clear()
	await super.after_each()


func _add_ship(side: int, cell: Vector2i) -> BattleUnit:
	var state: GameState = _host.session.ctx.state
	var ship: Ship = Ship.from_dict(state.ship(_flag.ship_uid).to_dict())
	ship.uid = state.alloc_uid()
	ship.crew_capacity = 80
	state.ships.append(ship)
	var unit: BattleUnit = BattleUnit.new()
	unit.side = side
	unit.ship_uid = ship.uid
	unit.fleet_ship_uid = state.alloc_uid()
	unit.position = cell
	unit.durability = 24
	unit.max_durability = 47
	unit.crew = 0
	if _battle.sides[side].fleet_uid < 0:
		_battle.sides[side].fleet_uid = state.alloc_uid()
	_battle.sides[side].units.append(unit)
	return unit


func _play(kind: StringName, data: Dictionary) -> void:
	var event: GameEvent = GameEvent.new()
	event.type = kind
	event.data = data
	_view.on_event(event)
	await _view.drain_events()
	_view.flush_hud()


func _next_command() -> void:
	_battle.round_number += 1
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.command"
	spec.unit_uid = _flag.id()
	spec.options.append(MenuOption.make(0, TextRef.ui("battle.hud.action.move")))
	var ask: Callable = func() -> void: await _view.request_input(spec)
	ask.call()
	_view.flush_hud()
	assert_eq(_view.hud.state.round, _battle.round_number)
	assert_eq(_view._enemy_uid, -1, "新回合不留失效目标")
	assert_null(_view.hud.state.enemy)
	await BattleInput.press_action(self, _view.hud, &"move")


func _shot_from_outside(side: int) -> void:
	var escort: BattleUnit = _add_ship(side, Vector2i(24, 24))
	_battle.round_number = 2
	_flag.position = Vector2i(29, 24)
	_battle.center_player()
	_view.refresh()
	assert_false(_view.units.has(_enemy), "旗舰东移后开炮方已在视窗外")
	assert_true(_view.units.has(escort), "挨打的船仍在视窗内")
	assert_true(_combat.is_player_camp_unit(escort))
	var card: CombatHudUnit = BattleHudFeed.unit(_view, escort)
	assert_eq([card.crew, card.max_crew, card.durability, card.max_durability], [0, 80, 24, 47])
	var uid: int = Hd2dBattleTargetPick.enemy_side_uid(_enemy.id(), escort.id(), _combat)
	assert_eq(uid, -1, "视窗外的敌舰开炮，不显示挨打的我方或友军")
	await _play(&"combat.shot", {"attacker": _enemy.id(), "target": escort.id(), "damage": 1})
	assert_eq(_view._enemy_uid, -1)
	assert_null(_view.hud.state.enemy)


func test_offscreen_shot_at_escort_stays_hidden_after_command_and_information() -> void:
	await _shot_from_outside(0)
	await _next_command()
	var menu: MenuSpec = MenuSpec.make(
		&"combat.information.fleets", [MenuOption.make(_enemy.side, TextRef.ui("common.yes"))]
	)
	var ask: Callable = func() -> void: await _view.choose_here(menu)
	ask.call()
	await get_tree().process_frame
	assert_true(_view.hud.fleet_list.open)
	await BattleInput.key(self, KEY_ESCAPE)
	assert_false(_view.hud.fleet_list.open)
	_view.refresh()
	_view.flush_hud()
	assert_null(_view.hud.state.enemy, "退出情报后敌舰栏仍收起")


func test_offscreen_shot_at_reinforcement_never_shows_ally() -> void:
	await _shot_from_outside(2)
	assert_eq(_view.hud.state.friend_ships, 1)
	assert_not_null(_view.hud.state.own)


func test_own_shot_that_sinks_target_never_shows_own_ship() -> void:
	# RC-363：我方击沉敌船，敌船已从可见列表消失，不能退回显示开炮的我舰。
	_enemy.durability = 0
	await _play(&"combat.shot", {"attacker": _flag.id(), "target": _enemy.id(), "damage": 100})
	assert_eq(_view._enemy_uid, -1)
	assert_null(_view.hud.state.enemy)


func test_own_shot_shows_target() -> void:
	await _play(&"combat.shot", {"attacker": _flag.id(), "target": _enemy.id(), "damage": 1})
	assert_eq(_view._enemy_uid, _enemy.id())
	assert_not_null(_view.hud.state.enemy)


func test_enemy_shot_shows_attacker() -> void:
	await _play(&"combat.shot", {"attacker": _enemy.id(), "target": _flag.id(), "damage": 1})
	assert_eq(_view._enemy_uid, _enemy.id())
	assert_not_null(_view.hud.state.enemy)


func test_retreat_invalidates_living_enemy() -> void:
	_view._enemy_uid = _enemy.id()
	_enemy.orders |= 0x40
	assert_gt(_enemy.durability, 0)
	assert_null(BattleHudFeed.build(_view).enemy)
	assert_eq(_view._enemy_uid, -1)
	assert_null(BattleHudFeed.unit(_view, _enemy))


func test_leaving_viewport_hides_card_and_command_clears_cache() -> void:
	_view._enemy_uid = _enemy.id()
	assert_not_null(BattleHudFeed.build(_view).enemy)
	_enemy.position = _battle.viewport.end
	assert_null(BattleHudFeed.build(_view).enemy)
	_view._enemy_uid = _enemy.id()
	await _next_command()


func test_feed_rejects_own_and_allied_uids() -> void:
	var ally: BattleUnit = _add_ship(2, Vector2i(21, 24))
	for unit: BattleUnit in [_flag, ally]:
		_view._enemy_uid = unit.id()
		var state: BattleHudState = BattleHudFeed.build(_view)
		assert_null(state.enemy)
		assert_eq(_view._enemy_uid, -1)
		assert_not_null(state.own)


func test_boarding_and_sinking_update_target() -> void:
	await _play(&"combat.boarded", {"attacker": _enemy.id(), "target": _flag.id()})
	assert_eq(_view._enemy_uid, _enemy.id())
	assert_not_null(_view.hud.state.enemy)
	_enemy.durability = 0
	await _play(&"combat.ship_sunk", {"id": _enemy.id()})
	assert_eq(_view._enemy_uid, -1)
	assert_null(_view.hud.state.enemy)


func test_old_viewport_hides_enemy_without_forgetting_live_target() -> void:
	_view._enemy_uid = _enemy.id()
	var frame: BattleFrame = BattleFrame.new()
	frame.battle = BattleState.new()
	assert_false(frame.battle.viewport.has_point(_enemy.position))
	assert_null(BattleHudFeed.build(_view, frame).enemy)
	assert_eq(_view._enemy_uid, _enemy.id())
	assert_not_null(BattleHudFeed.build(_view).enemy)


func test_offscreen_attack_keeps_only_a_valid_previous_enemy() -> void:
	var outside: BattleUnit = _add_ship(1, _battle.viewport.end)
	_view._enemy_uid = _enemy.id()
	_view._enemy_side_target(outside.id(), _flag.id())
	assert_eq(_view._enemy_uid, _enemy.id())
	_enemy.orders |= 0x40
	_view._enemy_side_target(outside.id(), _flag.id())
	assert_eq(_view._enemy_uid, -1)


func _cancel_hover(retreat: bool) -> void:
	var other: BattleUnit = _add_ship(1, Vector2i(21, 24))
	_view._enemy_uid = _enemy.id()
	var pick: MapPickSpec = MapPickSpec.new()
	pick.id = &"combat.attack"
	pick.options.append(MenuOption.make(other.id(), TextRef.ui("common.yes")))
	var ask: Callable = func() -> void: await _view.pick_on_map(pick)
	ask.call()
	await get_tree().process_frame
	await RealInput.move(get_tree(), get_viewport(), _view.cell_screen_position(other.position))
	assert_eq(_view._enemy_uid, other.id())
	if retreat:
		_enemy.orders |= 0x40
	await BattleInput.key(self, KEY_ESCAPE)
	assert_null(_view._pick)


func test_escape_does_not_restore_retired_enemy() -> void:
	await _cancel_hover(true)
	assert_eq(_view._enemy_uid, -1)
	assert_null(_view.hud.state.enemy)


func test_escape_restores_previous_enemy_and_leave_resets_view() -> void:
	await _cancel_hover(false)
	assert_eq(_view._enemy_uid, _enemy.id())
	_view._last_log = "接舷"
	_view.leave()
	assert_eq(_view._enemy_uid, -1)
	assert_eq(_view._selected_uid, -1)
	assert_eq(_view._last_log, "")
