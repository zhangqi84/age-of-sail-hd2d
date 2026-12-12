# 验收：无（RC8 乙类验证存档夹具，主导 11-11 同意；make_verify_saves.gd 用的构造字段与改炮）
extends GutTest


## RC8 验证夹具（主导 11-11 同意）：敌船耐久、水手与开局钟点只在 verify 为真时放行，
## 路线与回归场景照旧拒绝；玩家舰队、随机、财物仍不开放。
func test_verify_fields_only_open_for_verify_fixture() -> void:
	for path: String in [
		"/fleets/2/ships/0/durability", "/fleets/2/ships/4/crew", "/calendar/tick"
	]:
		assert_false(ConstructedSaveSetup._allowed(path), "普通场景拒绝 " + path)
		assert_true(ConstructedSaveSetup._allowed(path, true), "验证夹具放行 " + path)
	for path: String in [
		"/fleets/0/ships/0/cannons",
		"/fleets/1/ships/0/durability",
		"/fleets/2/ships/0/cannons",
		"/fleets/2/ships/x/durability",
		"/calendar/day",
		"/player/money",
		"/rng/main/seed_state"
	]:
		assert_false(ConstructedSaveSetup._allowed(path, true), "验证夹具也拒绝 " + path)


## 旗舰改炮走造船厂装炮同一规则：装上指定类型与门数，超载拒绝；0 为卸光。
func test_flagship_cannons_follow_ship_rules() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var fleet: Fleet = state.player_fleet()
	if fleet == null or fleet.ships.is_empty():
		pending("合成开局没有玩家旗舰")
		return
	var flagship: FleetShip = fleet.ships[0]
	for desc: FleetShip in fleet.ships:
		if desc.slot == 0:
			flagship = desc
	# 合成开局的船不一定能装炮，固定成 5 门容量再测。
	var capacity: int = 5
	state.ship(flagship.ship_uid).cannon_capacity = capacity
	assert_true(ConstructedSaveSetup.set_flagship_cannons(state, 1, 3))
	assert_eq([flagship.cannon_type, flagship.cannons], [1, 3])
	assert_false(ConstructedSaveSetup.set_flagship_cannons(state, 1, capacity + 1), "超载拒绝")
	assert_true(ConstructedSaveSetup.set_flagship_cannons(state, 1, 0))
	assert_eq([flagship.cannon_type, flagship.cannons], [0, 0], "零炮门")


## RCW-0212、RC-334：旗舰第一格已装的货改成指定单位并重算载重缓存；超载拒绝且不改；没货拒绝。
func test_flagship_cargo_sets_first_loaded_slot_and_load() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var fleet: Fleet = state.player_fleet()
	if fleet == null or fleet.ships.is_empty():
		pending("合成开局没有玩家旗舰")
		return
	var flagship: FleetShip = fleet.ships[0]
	# 与 set_flagship_cargo 取同一条：第一条 slot 为 0 的船。
	for desc: FleetShip in fleet.ships:
		if desc.slot == 0:
			flagship = desc
			break
	var inventory: ShipInventory = ShipRules.inventory(state, flagship.ship_uid)
	if inventory == null or inventory.cargo_goods_ids.is_empty():
		pending("合成开局旗舰没有货舱")
		return
	for index: int in inventory.cargo_goods_ids.size():
		inventory.cargo_goods_ids[index] = -1
		inventory.cargo_amounts[index] = 0
	assert_false(ConstructedSaveSetup.set_flagship_cargo(state, data, 30), "没货拒绝")
	# 合成开局的粮水、水手可能大到载重 s16 溢出成负数，先清成小值再测。
	inventory.food = 0
	inventory.water = 0
	inventory.materials = 0
	inventory.ammunition = 0
	flagship.crew = 10
	flagship.cannons = 0
	inventory.cargo_goods_ids[0] = 1
	inventory.cargo_amounts[0] = 1
	state.ship(flagship.ship_uid).cargo_capacity = 10000
	assert_true(ConstructedSaveSetup.set_flagship_cargo(state, data, 30))
	assert_eq(inventory.cargo_amounts[0], 30)
	var weight: int = data.gun_cargo_weight(flagship.cannon_type)
	assert_eq(inventory.load_cache, ShipLoadRules.calculate(inventory, flagship, weight), "载重重算")
	state.ship(flagship.ship_uid).cargo_capacity = 1
	assert_false(ConstructedSaveSetup.set_flagship_cargo(state, data, 40), "超载拒绝")
	assert_eq(inventory.cargo_amounts[0], 30, "超载不改")
