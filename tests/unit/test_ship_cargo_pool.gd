# 需求：REQ-M07-SHIPS   验收：ACC-M07-SHIPS、ACC-M06-TRADE
extends GutTest


## ACC-M07-SHIPS-C13、ACC-M06-TRADE-C45
func test_extract_preserves_zero_goods_and_drops_only_supply_remainders() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var inventory: ShipInventory = ShipRules.inventory(state, 2000)
	inventory.water = 9
	inventory.food = 19
	inventory.materials = 2
	inventory.ammunition = 3
	inventory.cargo_goods_ids.assign([10, 11, -1, 13, 14])
	inventory.cargo_amounts.assign([0, 7, 999, 13, 17])
	var pool: ShipCargoPool = ShipCargoPool.read_inventory(inventory, false)
	assert_eq(pool.items.size(), 7)
	assert_eq(pool.items[0].kind, &"food")
	assert_eq(pool.items[0].amount, 1)
	assert_eq(pool.items[3].goods_id, 10)
	assert_eq(pool.items[3].amount, 0)
	assert_eq(inventory.water, 9, "提取只是读，不先清原船")


## ACC-M06-TRADE-C45
func test_quantity_is_new_total_and_matching_pool_item_wins_before_empty_slot() -> void:
	var pool: ShipCargoPool = ShipCargoPool.new()
	pool.items = [ShipCargoAmount.new(&"goods", 21, 1), ShipCargoAmount.new(&"goods", 10, 7)]
	var ship: ShipCargoPool = ShipCargoPool.new()
	var item: ShipCargoAmount = ShipCargoAmount.new(&"goods", 10, 5)
	ship.items = [item]
	assert_eq(pool.limit(ship, item, 9), 9)
	assert_true(pool.assign(ship, item, 9, 9))
	assert_eq(item.amount, 9)
	assert_eq(pool.items[1].amount, 3)
	assert_eq(pool.items[0].amount, 1)
	assert_true(pool.assign(ship, item, 0, 9))
	assert_true(ship.items.is_empty())
	assert_eq(pool.items[1].amount, 12)


## ACC-M06-TRADE-C45
func test_full_pool_no_matching_type_refuses_transfer() -> void:
	var pool: ShipCargoPool = ShipCargoPool.new()
	for index: int in 9:
		pool.items.append(ShipCargoAmount.new(&"goods", index, 1))
	var ship: ShipCargoPool = ShipCargoPool.new()
	var item: ShipCargoAmount = ShipCargoAmount.new(&"goods", 10, 5)
	ship.items = [item]
	assert_eq(pool.limit(ship, item, 100), -1)
	assert_false(pool.assign(ship, item, 0, 100))
	assert_eq(item.amount, 5)
