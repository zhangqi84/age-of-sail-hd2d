# 需求：REQ-M06-SHIPYARD   验收：ACC-M06-SHIPYARD、ACC-X-STAGED-CANCEL
extends GutTest


## ACC-M06-SHIPYARD-C02
func test_price_material_half_credit_and_unsigned_quote_input() -> void:
	# MOD06:SHIPYARD:DOS-EN:price-negotiation，合成边界，不声称原机回放。
	assert_eq(ShipyardRules.quote(1001, 2, 50, true), 10000)
	assert_eq(ShipyardRules.quote(1001, 2, 50, false), 10010)
	assert_eq(ShipyardRules.credit(1001, 2, 51), 5050)
	assert_eq(ShipyardRules.minimum_offer(10001, 99), 8020)
	assert_eq(ShipyardRules.quote(65536 + 1001, 2, 50, false), 10010)


## ACC-M06-SHIPYARD-C03
func test_steel_and_zero_day_order() -> void:
	assert_eq(ShipyardRules.material_count(22, 0), 6)
	assert_eq(ShipyardRules.material_count(0, 500), 3)
	assert_eq(ShipyardRules.material_count(0, 900), 5)
	assert_eq(ShipyardRules.durability(50, 5), 65)
	assert_eq(ShipyardRules.build_days(1, 1000), 0)
	assert_eq(ShipyardRules.used_durability(100), 84)


## ACC-M07-CONDITION-C18、ACC-M06-SHIPYARD-C15
func test_repair_uses_current_damage_not_max_hull_increase() -> void:
	var desc: FleetShip = FleetShip.new()
	desc.max_durability = 70
	desc.durability = 60
	desc.rudder = 7
	desc.sails = 4
	var definition: ShipTypeDef = ShipTypeDef.new({"base_rudder": 10, "base_sails": 6})
	assert_eq(ShipyardRules.repair_cost(desc, definition), 300)


## ACC-M06-SHIPYARD-C18
func test_rare_figurehead_gate_r20_then_luck_roll_boundaries() -> void:
	# effective-shipyard-contracts figurehead：N=min(Economy//100+1,8)；
	# Industry>800、Economy>800、Luck>80 才抽R20，结果0再抽R(Luck)>=90。
	var port: PortState = PortState.new()
	port.commerce = 800
	port.industry = 900
	var rng: TestSequenceRng = TestSequenceRng.new([])
	assert_eq(ShipyardRules.figurehead_count(port, 100, rng), 8)
	port.commerce = 801
	assert_eq(ShipyardRules.figurehead_count(port, 80, rng), 8)
	assert_eq(rng.bounds, [], "门外不抽随机")
	rng = TestSequenceRng.new([1])
	assert_eq(ShipyardRules.figurehead_count(port, 81, rng), 8)
	assert_eq(rng.bounds, [20], "R20非零不再抽幸运")
	rng = TestSequenceRng.new([0, 89])
	assert_eq(ShipyardRules.figurehead_count(port, 81, rng), 9)
	assert_eq(rng.bounds, [20, 81])
	rng = TestSequenceRng.new([0, 90])
	assert_eq(ShipyardRules.figurehead_count(port, 100, rng), 10)
	assert_eq(rng.tags, [&"shipyard.figurehead.rare", &"shipyard.figurehead.extra"])
	port.commerce = 0
	port.industry = 0
	assert_eq(ShipyardRules.figurehead_count(port, 100, TestSequenceRng.new([])), 1)


## ACC-M06-SHIPYARD-C19
func test_rare_gun_gate_single_r20_and_count_cap() -> void:
	# effective-shipyard-contracts guns：N=min((Industry+Economy)//200+1,6)；
	# 两者>900且Luck>90才抽一次R20，结果0加第7种。
	var port: PortState = PortState.new()
	port.commerce = 901
	port.industry = 900
	var rng: TestSequenceRng = TestSequenceRng.new([])
	assert_eq(ShipyardRules.gun_count(port, 100, rng), 6)
	port.industry = 901
	assert_eq(ShipyardRules.gun_count(port, 90, rng), 6)
	assert_eq(rng.bounds, [])
	rng = TestSequenceRng.new([1])
	assert_eq(ShipyardRules.gun_count(port, 91, rng), 6)
	rng = TestSequenceRng.new([0])
	assert_eq(ShipyardRules.gun_count(port, 91, rng), 7)
	assert_eq(rng.bounds, [20])
	assert_eq(rng.tags, [&"shipyard.guns.rare"])
	port.commerce = 199
	port.industry = 0
	assert_eq(ShipyardRules.gun_count(port, 100, TestSequenceRng.new([])), 1)
	port.commerce = 200
	assert_eq(ShipyardRules.gun_count(port, 100, TestSequenceRng.new([])), 2)


## ACC-M06-SHIPYARD-C02
func test_odd_credit_and_synthetic_out_of_domain_repair_wrap() -> void:
	assert_eq(ShipyardRules.credit(1002, 2, 50), 5005)
	# 人工异常宽度夹具；正常u8字段不可能产生units2000，不宣称原机正常费用。
	var desc: FleetShip = FleetShip.new()
	desc.max_durability = 2000
	desc.durability = 0
	desc.rudder = 0
	desc.sails = 0
	var definition: ShipTypeDef = ShipTypeDef.new({"base_rudder": 0, "base_sails": 0})
	assert_eq(ShipyardRules.repair_cost(desc, definition), -25536)
