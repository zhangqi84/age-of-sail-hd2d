# 人工集成夹具：不是原版完整回放，不包含原版资源。
class_name CombatFixture
extends RefCounted


## 单挑走原版三按钮规则（CombatService.DUEL_CLASSIC）的夹具：应答按 duel.attack/duel.defend 录制的用例用它。
static func classic(
	answers: Array[Dictionary], failure: Callable, interaction: Interaction = null
) -> BattleSession:
	var result: BattleSession = session(answers, failure, interaction)
	(result.services.combat as CombatService).duel_rules = CombatService.DUEL_CLASSIC
	return result


static func session(
	answers: Array[Dictionary], failure: Callable, interaction: Interaction = null
) -> BattleSession:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.calendar.tick = 20
	state.person(state.player.hero_id).battle_level = 20
	state.person(state.player.hero_id).battle_exp = 0
	var player: Fleet = state.player_fleet()
	var enemy: Fleet = Fleet.from_dict(player.to_dict())
	enemy.uid = state.alloc_uid()
	enemy.slot = 15
	enemy.admiral_id = 1
	var ship: Ship = Ship.from_dict(state.ships[0].to_dict())
	ship.uid = state.alloc_uid()
	ship.slot = 35
	state.ships.append(ship)
	enemy.ships[0].uid = state.alloc_uid()
	enemy.ships[0].ship_uid = ship.uid
	state.fleets.append(enemy)
	state.person(1).fleet_link = Person.FleetLink.FLEET
	state.person(1).fleet_uid = enemy.uid
	var battle: BattleState = BattleState.new()
	battle.map = BattleMap.new()
	battle.wind_strength = 1
	for index: int in 2:
		var owner: Fleet = [player, enemy][index]
		var desc: FleetShip = owner.ships[0]
		desc.activity = 1
		desc.crew = 100
		desc.durability = 100
		desc.max_durability = 100
		var side: BattleSide = battle.sides[index]
		side.is_player = index == 0
		side.fleet_uid = owner.uid
		side.admiral_id = owner.admiral_id
		var unit: BattleUnit = BattleUnit.new()
		unit.side = index
		unit.ship_uid = desc.ship_uid
		unit.fleet_ship_uid = desc.uid
		unit.captain_id = state.player.hero_id if index == 0 else 1
		unit.position = Vector2i(20 + index * 2, 24)
		unit.crew = 100
		unit.durability = 100
		unit.max_durability = 100
		unit.sails = 100
		unit.rudder = 100
		unit.cannons = 10
		unit.cannon_range = 3
		unit.ammunition = 10
		unit.combat_share = 50
		unit.firepower = PackedByteArray([0, 20, 10, 0, 0])
		unit.boarding_factor = 10
		unit.orders = 0x22
		side.units.append(unit)
		battle.map.tiles[AiScores.index(unit.position)] |= 0x20 << index
	battle.center_player()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		interaction if interaction != null else ScriptedInteraction.new(answers, failure),
		EventBus.new(),
		Services.for_state(state, data, EventBus.new())
	)
	return BattleSession.new(ctx, battle)
