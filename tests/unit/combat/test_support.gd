# 需求：REQ-M10-INIT   验收：ACC-M10-INIT
# #72：扫描资格与人物fleet_link分开；中文181EA→16068→147A9。
extends GutTest


func _state() -> GameState:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.person(state.player.hero_id).nation_id = 0
	for fleet: Fleet in state.fleets:
		fleet.status_condition_0 = false
	state.player_fleet().world_x = 100
	state.player_fleet().world_y = 100
	return state


func _fleet(state: GameState, slot: int, person_id: int, point: Vector2i) -> Fleet:
	var fleet: Fleet = Fleet.new()
	fleet.slot = slot
	fleet.uid = 100000 + slot
	fleet.admiral_id = person_id
	fleet.status_condition_0 = true
	fleet.world_x = point.x
	fleet.world_y = point.y
	state.fleets.append(fleet)
	var person: Person = state.person(person_id)
	if person == null:
		person = Person.new()
		person.id = person_id
		state.persons.append(person)
	person.fleet_link = Person.FleetLink.FLEET
	person.fleet_uid = fleet.uid
	return fleet


## ACC-M10-INIT-C17
func test_chebyshev_distance_two_includes_diagonal_three_is_out() -> void:
	var state: GameState = _state()
	var first: Fleet = _fleet(state, 65, 901, Vector2i(102, 98))
	_fleet(state, 66, 902, Vector2i(103, 100))
	var docked: Fleet = _fleet(state, 67, 903, Vector2i(100, 100))
	docked.status_condition_4 = true
	_fleet(state, 70, 904, Vector2i(100, 100))  # 原70记录域外的扩展不混进原扫描。
	assert_eq(SupportRules.nearby(state, Vector2i(100, 100)), [first])


## ACC-M10-INIT-C18
func test_same_nation_prefers_defender_and_uses_person_linked_fleet() -> void:
	var state: GameState = _state()
	var attacker: Fleet = _fleet(state, 10, 905, Vector2i(100, 100))
	var defender: Fleet = _fleet(state, 11, 906, Vector2i(100, 100))
	var scanned: Fleet = _fleet(state, 15, 907, Vector2i(100, 100))
	var linked: Fleet = _fleet(state, 16, 908, Vector2i(500, 500))
	state.person(scanned.admiral_id).fleet_uid = linked.uid
	var second: Fleet = _fleet(state, 17, 909, Vector2i(100, 100))
	var notices: Array[Vector2i] = []
	assert_eq(SupportRules.choose(state, attacker, defender, notices), [second.uid, linked.uid])
	assert_eq(notices, [Vector2i(1, linked.uid), Vector2i(0, second.uid)])
	state.person(state.player.hero_id).nation_id = 6
	assert_eq(SupportRules.choose(state, attacker, defender), [-1, -1])
