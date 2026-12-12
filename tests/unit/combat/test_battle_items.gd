# 需求：REQ-M10-COMMAND   验收：ACC-M10-COMMAND
extends GutTest


## ACC-M10-RESULT-C25
func test_first_empty_slot_only_and_no_random_consumption() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	session.state.party.item_ids.assign([1, -1, -1])
	var before: int = session.ctx.rng.main.seed_state
	assert_true(session.services.economy.add_battle_item(2))
	assert_eq(session.state.party.item_ids, [1, 2, -1])
	assert_eq(session.ctx.rng.main.seed_state, before)


## ACC-M10-RESULT-C25
func test_full_original_twenty_slots_does_not_write_extension_slot() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	session.state.party.item_ids.resize(21)
	session.state.party.item_ids.fill(1)
	session.state.party.item_ids[20] = -1
	var before: Dictionary = session.state.to_dict()
	assert_false(session.services.economy.add_battle_item(2))
	assert_eq(session.state.to_dict(), before)


## ACC-M10-RESULT-C25
func test_invalid_id_is_rejected_without_mutation() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var before: Dictionary = session.state.to_dict()
	assert_false(session.services.economy.add_battle_item(999999))
	assert_false(session.services.economy.add_battle_item(999999))
	assert_eq(session.state.to_dict(), before)
