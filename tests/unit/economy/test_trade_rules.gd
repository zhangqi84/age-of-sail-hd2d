# 需求：REQ-M06-TRADE   验收：ACC-M06-TRADE、ACC-X-STAGED-CANCEL、ACC-X-WIDTH
extends GutTest


# 手工算例独立于实现：100*101/100=101，低16(101*12)/10=121。
## ACC-M06-TRADE-C31、ACC-X-WIDTH-C04、ACC-X-WIDTH-C06、ACC-X-WIDTH-C07
func test_price_width_and_specialty() -> void:
	assert_eq(TradeRules.buy_price(101, 50, false), 121)
	assert_eq(TradeRules.buy_price(101, 50, true), 101)
	assert_eq(TradeRules.buy_price(6000, 50, false), 646)
	assert_eq(TradeRules.sell_price(101, 50, true), 50)
	assert_eq(TradeRules.sell_price(101, 50, false), 101)
	assert_eq(TradeRules.sell_price(-101, 50, false), 65435)
	assert_eq(TradeRules.bargain_floor(120, 0), 114)
	assert_eq(TradeRules.bargain_threshold(120, 114), 117)
	assert_eq(TradeRules.bargain_floor(4000, 0), 523)


## ACC-M06-TRADE-C31、ACC-X-WIDTH-C05
func test_buy_low_word_and_sell_requote() -> void:
	var rates: Array[int] = [50, 50, 50, 50, 50, 50, 50, 50, 50, 50]
	# 上游 game-details/buildings.md 的 Market/Buying Goods 研究算例（非contracts.json算例）：
	# 723*363=262449，低16=305，两个增量均0。
	TradeRules.buy_rates(rates, 0, 723, 363, 500)
	assert_eq(rates, [50, 50, 50, 50, 50, 50, 50, 50, 50, 50])
	# 20*101=2020，类别减2后重新报价98；1960只减全体1，不能使用旧额2020。
	TradeRules.sell_rates(rates, 0, 20, 101, 101, false, 500)
	assert_eq(rates, [47, 49, 49, 49, 49, 49, 49, 49, 49, 49])
	rates.fill(99)
	TradeRules.buy_rates(rates, 0, 100, 100, 500)
	assert_eq(rates[0], 100)
	rates.fill(1)
	TradeRules.sell_rates(rates, 0, 100, 100, 100, false, 500)
	assert_eq(rates[0], 0)


## ACC-M06-TRADE-C33
func test_cargo_separate_supply_division_and_empty_id() -> void:
	var inventory: ShipInventory = ShipInventory.from_dict(SyntheticData.record("ShipInventory"))
	inventory.water = 19
	inventory.food = 19
	inventory.materials = 2
	inventory.ammunition = 3
	inventory.cargo_goods_ids = [0, -1, -1, -1, -1]
	inventory.cargo_amounts = [7, 999, 0, 0, 0]
	assert_eq(TradeRules.used_space(inventory), 14)


## ACC-M06-TRADE-C33
func test_monthly_order_and_crossing_fifty() -> void:
	var rng: GameRng = GameRng.create_main(0)
	rng.set_trace(true)
	var rates: Array[int] = [50, 51, 50, 51, 50, 51, 50, 51, 50, 51]
	TradeRules.monthly_rates(rates, rng)
	# 由 tools/reference/monthly_market_oracle.py --seed 0 生成，独立于GDScript实现。
	assert_eq(rates, [51, 47, 54, 48, 54, 48, 51, 49, 53, 50])
	assert_eq(rng.trace().size(), 10)
	for entry: RngTraceEntry in rng.trace():
		assert_eq(entry.bound, 5)
		assert_eq(entry.tag, &"economy.market.monthly")
