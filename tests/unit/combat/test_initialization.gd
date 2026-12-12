# 需求：REQ-M10-INIT   验收：ACC-M10-INIT
# #72：中文九族边界；期望来自142C6/1433F/14459/1483B/14005/13DCE。
extends GutTest


class SequenceRng:
	extends GameRng
	var values: Array[int] = []
	var bounds: Array[int] = []

	func roll(bound: int, _tag: StringName) -> int:
		bounds.append(bound)
		return values.pop_front() if not values.is_empty() else 0


## ACC-M10-INIT-C06
func test_orders_equality_and_merchant_gun_bits() -> void:
	var rng: SequenceRng = SequenceRng.new()
	rng.values = [49, 49, 0, 0]
	assert_eq(OrderRules.initial(49, 1, true, 11, rng), 0x1b)
	assert_eq(OrderRules.initial(48, 1, true, 11, rng), 0x1a)
	assert_eq(OrderRules.initial(0, 0, true, 61, rng), 3)
	assert_eq(OrderRules.initial(0, 1, false, 15, rng), 3)
	assert_eq(rng.bounds, [50, 50, 50, 50])


## ACC-M10-INIT-C03、ACC-M10-INIT-C04、ACC-M10-INIT-C05
func test_coefficients_cover_every_gun_and_original_first_boat() -> void:
	assert_eq(CombatCoefficients.firepower(1), PackedByteArray([0, 200, 180, 0, 0]))
	assert_eq(CombatCoefficients.firepower(7), PackedByteArray([0, 200, 180, 160, 140]))
	assert_eq(CombatCoefficients.firepower(0), PackedByteArray([0, 0, 0, 0, 0]))
	assert_eq(CombatCoefficients.boarding(100, 100, true), 150)
	assert_eq(CombatCoefficients.boarding(100, 100, false), 100)
	assert_eq(CombatCoefficients.boarding(255, 255, true), 9)  # 650+127=777→BYTE9。
	var rng: SequenceRng = SequenceRng.new()
	rng.values = [2, 2, 0]
	assert_eq(CombatCoefficients.ammunition(20, true, 15, rng), 6)
	assert_eq(CombatCoefficients.ammunition(20, true, 11, rng), 2)
	assert_eq(CombatCoefficients.ammunition(0, false, 11, rng), 0)
	assert_eq(rng.bounds, [4, 4, 0])


## ACC-M10-INIT-C07、ACC-M10-INIT-C08
func test_flagship_uses_strict_maximum_then_preserves_physical_slot() -> void:
	var side: BattleSide = BattleSide.new()
	for slot: int in 3:
		var unit: BattleUnit = BattleUnit.new()
		unit.original_slot = slot
		unit.ship_uid = 100 + slot
		unit.max_durability = [70, 90, 90][slot]
		unit.orders = 0x1b
		side.units.append(unit)
	OrderRules.reorder(side)
	assert_eq(side.units[0].ship_uid, 101)
	assert_eq(side.units[1].ship_uid, 100)
	assert_eq(side.units[2].ship_uid, 102)
	assert_eq(side.units[0].original_slot, 1)
	assert_eq(side.units[0].ordinal, 0)
	assert_eq(side.units[0].orders, 0x22)
	assert_eq(side.units[1].orders, 0x1b)


## ACC-M10-INIT-C07
func test_player_flagship_follows_captain_and_not_durability() -> void:
	var side: BattleSide = BattleSide.new()
	for index: int in 2:
		var unit: BattleUnit = BattleUnit.new()
		unit.captain_id = index + 5
		unit.original_slot = index
		unit.max_durability = 100 - 99 * index
		side.units.append(unit)
	OrderRules.reorder(side, 6)
	assert_eq(side.units[0].captain_id, 6)
	assert_eq(side.units[0].original_slot, 1)


## ACC-M10-INIT-C12
func test_coast_all_256_masks_match_chinese_static_oracle() -> void:
	var fixture: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/combat/zh_initial_tables.json")
	)
	for row: Dictionary in fixture.coast:
		var mask: int = row.mask
		var tile: int = row.tile
		assert_eq(BattleMap.coast_tile(mask), tile, str(mask))


## ACC-M10-INIT-C10
func test_all_sea_and_all_land_expansion_have_no_random() -> void:
	var rng: SequenceRng = SequenceRng.new()
	for tile: int in [0x33, 0x34]:
		var samples: PackedByteArray = []
		samples.resize(36)
		samples.fill(tile)
		var map: BattleMap = BattleMap.from_samples(samples, rng)
		assert_eq(map.tiles.size(), 52 * 48)
		for cell: int in map.tiles:
			assert_eq(cell, 1 if tile == 0x33 else 0x84)
	assert_eq(rng.bounds.size(), 0)


## ACC-M10-INIT-C15
func test_deployment_draws_pairs_even_when_first_coordinate_is_invalid() -> void:
	var side: BattleSide = BattleSide.new()
	side.index = 0
	side.world_position = Vector2i(10, 10)
	side.heading = 7
	side.units = [BattleUnit.new(), BattleUnit.new()]
	var map: BattleMap = BattleMap.new()
	map.tiles.fill(0x84)
	# 原目标26,24为陆。第一次随机18,16也陆；第二次27,25才可用。
	map.tiles[25 * 52 + 27] = 1
	map.tiles[26 * 52 + 28] = 1
	var rng: SequenceRng = SequenceRng.new()
	rng.values = [0, 0, 9, 9, 4, 4, 5, 5]
	DeployRules.place(side, Vector2i(10, 10), map, rng)
	assert_eq(side.units[0].position, Vector2i(27, 25))
	assert_eq(side.units[1].position, Vector2i(28, 26))
	assert_eq(side.units[0].direction, 5)
	assert_eq(rng.bounds, [16, 16, 16, 16, 8, 8, 8, 8])
	assert_eq(map.tiles[25 * 52 + 27], 0x21)
