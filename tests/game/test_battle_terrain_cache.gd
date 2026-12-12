# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
extends GutTest


class CountingCombat:
	extends CombatService
	var terrain_queries: int = 0

	func get_terrain_class(cell: Vector2i) -> TerrainClass:
		terrain_queries += 1
		return super.get_terrain_class(cell)


func test_two_argument_capture_keeps_existing_terrain_behavior() -> void:
	var combat: CountingCombat = CountingCombat.new()
	combat._battle = BattleState.new()
	combat._battle.map = BattleMap.new()
	combat._battle.map.tiles[0] = 5
	var frame: BattleFrame = BattleFrame.capture(combat, GameEvent.new())
	assert_eq(frame.terrain_classes.size(), 2496)
	assert_eq(frame.terrain_classes[0], CombatService.TerrainClass.COAST)
	assert_eq(combat.terrain_queries, 2496)
