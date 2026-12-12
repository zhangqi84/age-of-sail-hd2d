# 需求：REQ-M10-INIT   验收：ACC-M10-INIT
# M3收尾G组：exports/combat/dos-v1/rules/contracts.json units/positions/flagship 边界补测。
# 期望按合同文字手算，不由被测实现生成。
extends GutTest


class Fixture:
	extends RefCounted
	var data: GameData
	var state: GameState
	var enemy: Fleet
	var ship: Ship
	var setup: BattleSetup


func _battle_state() -> Fixture:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var player: Fleet = state.player_fleet()
	player.world_x = 100
	player.world_y = 100
	player.heading = 0
	player.ships[0].activity = 1
	var enemy: Fleet = Fleet.from_dict(player.to_dict())
	enemy.uid = 9000
	enemy.slot = 15
	enemy.admiral_id = 1
	enemy.world_x = 101
	var ship: Ship = Ship.from_dict(state.ships[0].to_dict())
	ship.uid = 9001
	state.ships.append(ship)
	enemy.ships[0].uid = 9002
	enemy.ships[0].ship_uid = ship.uid
	state.fleets.append(enemy)
	state.person(1).fleet_link = Person.FleetLink.FLEET
	state.person(1).fleet_uid = enemy.uid
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = player.uid
	setup.defender_fleet_uid = enemy.uid
	setup.terrain_samples.resize(36)
	setup.terrain_samples.fill(0)
	var result: Fixture = Fixture.new()
	result.data = data
	result.state = state
	result.enemy = enemy
	result.ship = ship
	result.setup = setup
	return result


func _row(source: FleetShip, uid: int, slot: int, activity: int, max_hull: int) -> FleetShip:
	var row: FleetShip = FleetShip.from_dict(source.to_dict())
	row.uid = uid
	row.slot = slot
	row.activity = activity
	row.max_durability = max_hull
	return row


## ACC-M10-INIT-C01、ACC-M10-INIT-C08
func test_only_active_descriptors_project_in_original_slot_order() -> void:
	var fixture: Fixture = _battle_state()
	var state: GameState = fixture.state
	var enemy: Fleet = fixture.enemy
	var base: FleetShip = enemy.ships[0]
	base.slot = 0
	base.max_durability = 50
	# 输入顺序故意倒置；活动性0/2的描述符不进入单位表。
	enemy.ships.assign(
		[
			_row(base, 9105, 5, 1, 40),
			_row(base, 9104, 4, 2, 99),
			_row(base, 9103, 3, 0, 99),
			_row(base, 9102, 2, 1, 30),
			base
		]
	)
	var rng: GameRng = GameRng.create_main(7)
	var battle: BattleState = BattleInitializer.build(state, fixture.data, fixture.setup, rng)
	assert_not_null(battle)
	var side: BattleSide = battle.sides[1]
	var slots: Array[int] = []
	for unit: BattleUnit in side.units:
		slots.append(unit.original_slot)
	# 旗舰为严格最大耐久的原槽0；其余保持原槽升序。
	assert_eq(slots, [0, 2, 5])
	var ordinals: Array[int] = []
	for unit: BattleUnit in side.units:
		ordinals.append(unit.ordinal)
	assert_eq(ordinals, [0, 1, 2])
	assert_true(battle.sides[2].units.is_empty())
	assert_true(battle.sides[3].units.is_empty())


## ACC-M10-INIT-C01
func test_eleventh_active_descriptor_rejects_before_any_random() -> void:
	var fixture: Fixture = _battle_state()
	var enemy: Fleet = fixture.enemy
	var base: FleetShip = enemy.ships[0]
	base.slot = 0
	for index: int in range(1, 11):
		enemy.ships.append(_row(base, 9200 + index, index, 1, 10))
	assert_eq(enemy.ships.size(), 11)
	var rng: GameRng = GameRng.create_main(7)
	rng.set_trace(true)
	var before: Dictionary = fixture.state.to_dict()
	Diagnostics.clear()
	assert_null(BattleInitializer.build(fixture.state, fixture.data, fixture.setup, rng))
	assert_eq(rng.trace().size(), 0)
	assert_eq(fixture.state.to_dict(), before)
	var codes: Array[StringName] = []
	for record: Dictionary in Diagnostics.history():
		codes.append(record.code)
	assert_has(codes, &"combat.invalid_unit_reference")


## ACC-M10-INIT-C02
func test_computer_combat_share_follows_sail_or_oar_and_player_wraps_byte() -> void:
	for sail: bool in [true, false]:
		var fixture: Fixture = _battle_state()
		var ship: Ship = fixture.ship
		ship.wind_floor_disabled = sail
		var inventory: ShipInventory = fixture.state.inventories[0]
		inventory.secondary_crew_percent = 0
		inventory.sailing_crew_percent = 101
		var battle: BattleState = BattleInitializer.build(
			fixture.state, fixture.data, fixture.setup, GameRng.create_main(3)
		)
		assert_eq(battle.sides[1].units[0].combat_share, 25 if sail else 50)
		# 100-0-101=-1，按BYTE写入为255。
		assert_eq(battle.sides[0].units[0].combat_share, 255)


## ACC-M10-INIT-C09
func test_unselectable_flagship_rejects_without_fake_head() -> void:
	var side: BattleSide = BattleSide.new()
	for slot: int in [1, 2]:
		var unit: BattleUnit = BattleUnit.new()
		unit.original_slot = slot
		unit.captain_id = 40 + slot
		unit.max_durability = 0
		side.units.append(unit)
	# 电脑：原槽0不活动且所有最大耐久为0，没有严格大于0的候选。
	assert_eq(OrderRules.selected_index(side), -1)
	# 玩家：主角不在任何活动单位上。
	assert_eq(OrderRules.selected_index(side, 7), -1)
	Diagnostics.clear()
	OrderRules.reorder(side)
	assert_eq(side.units[0].original_slot, 1)
	var last: Dictionary = Diagnostics.history()[-1]
	var code: StringName = last.code
	assert_eq(code, &"combat.flagship_unprojectable")
	# 原槽0存在时即使耐久不胜也作缺省链头。
	side.units[1].original_slot = 0
	assert_eq(OrderRules.selected_index(side), 1)


## ACC-M10-INIT-C14
func test_heading_table_and_clamped_side_anchor() -> void:
	# (heading*5//7)%6：0..7 → 0,0,1,2,2,3,4,5。
	var expected: Array[int] = [0, 0, 1, 2, 2, 3, 4, 5]
	for heading: int in 8:
		var side: BattleSide = BattleSide.new()
		side.world_position = Vector2i(100, 100)
		side.heading = heading
		side.units = [BattleUnit.new()]
		var map: BattleMap = BattleMap.new()
		var rng: TestSequenceRng = TestSequenceRng.new([])
		DeployRules.place(side, Vector2i(100, 100), map, rng)
		assert_eq(side.units[0].direction, expected[heading], str(heading))
		assert_eq(side.units[0].position, Vector2i(26, 24))
		assert_eq(rng.bounds.size(), 0)
	# dx,dy超过±2后夹到0..4：x=8*c+10，y=8*(c+1)。
	var corners: Dictionary = {
		Vector2i(-9, -9): Vector2i(10, 8),
		Vector2i(9, 9): Vector2i(42, 40),
		Vector2i(-2, 2): Vector2i(10, 40),
		Vector2i(1, -1): Vector2i(34, 16)
	}
	for delta: Vector2i in corners:
		var side: BattleSide = BattleSide.new()
		side.index = 1
		side.world_position = Vector2i(100, 100) + delta
		side.units = [BattleUnit.new()]
		var map: BattleMap = BattleMap.new()
		DeployRules.place(side, Vector2i(100, 100), map, TestSequenceRng.new([]))
		var point: Vector2i = corners[delta]
		assert_eq(side.units[0].position, point, str(delta))
		# 侧1写占位40而非20。
		assert_eq(map.tiles[point.y * BattleMap.WIDTH + point.x], 1 | 0x40)


## ACC-M10-INIT-C15
func test_deployment_retries_far_beyond_any_cap_in_pair_order() -> void:
	var side: BattleSide = BattleSide.new()
	side.world_position = Vector2i(100, 100)
	side.units = [BattleUnit.new(), BattleUnit.new()]
	var map: BattleMap = BattleMap.new()
	map.tiles.fill(0x84)
	# 目标26,24为陆；唯一可用的两格。
	map.tiles[30 * BattleMap.WIDTH + 30] = 1
	map.tiles[31 * BattleMap.WIDTH + 31] = 1
	var values: Array[int] = []
	for attempt: int in 300:
		values.append_array([0, 0])  # 18,16 陆。
	values.append_array([12, 14])  # 26+12-8=30,24+14-8=30。
	for attempt: int in 250:
		values.append_array([0, 0])  # 26,26 陆。
	values.append_array([5, 5])  # 30+5-4=31。
	var rng: TestSequenceRng = TestSequenceRng.new(values)
	DeployRules.place(side, Vector2i(100, 100), map, rng)
	assert_eq(side.units[0].position, Vector2i(30, 30))
	assert_eq(side.units[1].position, Vector2i(31, 31))
	assert_eq(rng.bounds.size(), 602 + 502)
	assert_eq(rng.tags[0], &"combat.deploy_flagship_x")
	assert_eq(rng.tags[1], &"combat.deploy_flagship_y")
	assert_eq(rng.tags[602], &"combat.deploy_escort_x")
	assert_eq(rng.tags[603], &"combat.deploy_escort_y")
	assert_eq(rng.values.size(), 0)


## ACC-M10-INIT-C16
func test_coast_conversion_precedes_placement_and_coast_is_never_occupied() -> void:
	var samples: PackedByteArray = []
	samples.resize(36)
	samples.fill(0)
	for row: int in range(2, 5):
		for column: int in range(2, 5):
			samples[row * 6 + column] = 0x34  # 防守锚点26,24位于3×3陆块中心。
	var rng: TestSequenceRng = TestSequenceRng.new([])
	var map: BattleMap = BattleMap.from_samples(samples, rng)
	# 海岸转换已在from_samples完成，部署读到的是转换后的地形。
	var coast: int = 0
	for cell: int in map.tiles:
		if cell >= 0x85 and cell <= 0x8c:
			coast += 1
	assert_gt(coast, 0)
	var side: BattleSide = BattleSide.new()
	side.world_position = Vector2i(100, 100)
	side.units = [BattleUnit.new(), BattleUnit.new()]
	var values: Array[int] = []
	for index: int in 200:
		values.append(index % 16)
	var draws: TestSequenceRng = TestSequenceRng.new(values)
	DeployRules.place(side, Vector2i(100, 100), map, draws)
	for unit: BattleUnit in side.units:
		var cell: int = map.tiles[unit.position.y * BattleMap.WIDTH + unit.position.x]
		assert_eq(cell & 0x80, 0)
		assert_eq(cell & 0x20, 0x20)
