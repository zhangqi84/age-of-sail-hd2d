# 需求：REQ-M06-DISPATCH   验收：ACC-M06-DISPATCH
# 中文2C7D2..2C81E（CITY-10）：主角+31 bit10置位时，能否见到女侍看旧AEEE的+12 bit01。
extends GutTest

var _state: GameState


func before_each() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	_state = GameState.from_dict(data.initial_state())
	for npc: PubNpc in _state.pub_npcs:
		npc.port_id = 99
	PubWaitressRules.previous_id = -1


func after_each() -> void:
	PubWaitressRules.previous_id = -1


func _waitress(index: int, port_id: int, role: int) -> PubNpc:
	var npc: PubNpc = _state.pub_npcs[index]
	npc.port_id = port_id
	npc.eligible = true
	npc.excluded = false
	npc.role = role
	return npc


func _hero(special: bool) -> Person:
	var hero: Person = _state.person(_state.player.hero_id)
	hero.national_command_modifier = special
	return hero


## ACC-M06-DISPATCH-C12
func test_plain_hero_always_gets_first_candidate() -> void:
	var cold: PubNpc = _waitress(0, 1, 0)
	var other: PubNpc = _waitress(1, 2, 0)
	assert_eq(PubWaitressRules.at_entry(_state, 2, _hero(false)), other)
	assert_eq(PubWaitressRules.at_entry(_state, 1, _hero(false)), cold)
	assert_eq(PubWaitressRules.previous_id, cold.id)


## ACC-M06-DISPATCH-C12
func test_null_old_pointer_reads_runtime_string_bit_and_passes() -> void:
	var npc: PubNpc = _waitress(0, 1, 0)
	assert_eq(PubWaitressRules.at_entry(_state, 1, _hero(true)), npc, "DS:12为0x65，bit01为1")
	assert_eq(PubWaitressRules.previous_id, npc.id)


## ACC-M06-DISPATCH-C12
func test_old_waitress_bit01_clear_hides_next_and_resets_pointer() -> void:
	var old: PubNpc = _waitress(0, 1, 0)
	var next: PubNpc = _waitress(1, 2, 1)
	PubWaitressRules.previous_id = old.id
	assert_null(PubWaitressRules.at_entry(_state, 2, _hero(true)), "看旧指针，不看新候选的bit01")
	assert_eq(PubWaitressRules.previous_id, -1)
	assert_eq(PubWaitressRules.at_entry(_state, 2, _hero(true)), next, "AEEE清零后下次放行")


## ACC-M06-DISPATCH-C12
func test_old_waitress_bit01_set_passes_and_no_candidate_clears_pointer() -> void:
	var old: PubNpc = _waitress(0, 1, 1)
	var next: PubNpc = _waitress(1, 2, 0)
	PubWaitressRules.previous_id = old.id
	assert_eq(PubWaitressRules.at_entry(_state, 2, _hero(true)), next)
	assert_null(PubWaitressRules.at_entry(_state, 3, _hero(true)))
	assert_eq(PubWaitressRules.previous_id, -1, "没有候选也写回AEEE=0")
