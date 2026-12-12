# 需求：REQ-M07-PEOPLE   验收：ACC-M07-PEOPLE
extends GutTest


func test_role_boundaries_preserve_raw_slot_semantics() -> void:
	var roles: GDScript = load("res://core/rules/combat/battle_fleet_roles.gd")
	assert_true(roles.has_method("national"))
	if not roles.has_method("national"):
		return
	for slot: int in range(-11, 91):
		var national: bool = roles.call("national", slot)
		var position: int = roles.call("position", slot)
		var reactive: bool = roles.call("reactive_pirate", slot)
		assert_eq(national, slot >= 0 and slot < 60)
		assert_eq(position, slot % 10)
		assert_eq(reactive, slot > 60)


func test_stream_keeps_extended_slots_out_of_main() -> void:
	var ctx: FlowContext = FlowContext.new(
		GameState.new(), null, null, EventBus.new(), Services.new()
	)
	ctx.rng = RngSet.new()
	ctx.rng.main = GameRng.create_main(123)
	for slot: int in [-1, 0, 59, 60, 69, 70, 71, 100]:
		var fleet: Fleet = Fleet.new()
		fleet.slot = slot
		assert_same(
			NpcFlow.stream(ctx, fleet), ctx.rng.main if slot >= 0 and slot < 70 else ctx.rng.ext
		)
