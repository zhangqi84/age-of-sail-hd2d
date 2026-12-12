# MOD08 monthly-refill：中文1D4F5/1D5E9/1D6DE；P0指针不推进是原玩法缺陷。
class_name NationRebuild
extends RefCounted

# 中文MAIN47772/4779C/477C6，各7国x3 WORD；测试由SHA锁定oracle独立读取。
const TABLES: Array[Array] = [
	[
		1400,
		1929,
		2201,
		1912,
		1929,
		2457,
		1368,
		2185,
		2459,
		1372,
		1417,
		2185,
		1091,
		1075,
		921,
		344,
		1417,
		2457,
		3208,
		2202,
		2458
	],
	[
		2747,
		3036,
		3276,
		2747,
		3036,
		3276,
		2731,
		3004,
		3276,
		21,
		290,
		546,
		2781,
		3532,
		3276,
		17,
		290,
		546,
		2747,
		3020,
		3276
	],
	[
		2201,
		2474,
		2730,
		2201,
		2474,
		2730,
		2201,
		2491,
		3003,
		2201,
		2474,
		2730,
		2099,
		2105,
		2474,
		2201,
		2474,
		2730,
		3272,
		2218,
		2730
	]
]


static func run(ctx: FlowContext, family: int, rng: GameRng) -> void:
	var country_zero: NationState = BattleWorldCommit.nation(ctx.state, 0)
	if ctx.services.fleet == null or country_zero == null:
		Diagnostics.warn(&"world.rebuild_writer_missing")
		return
	var profit: int = IntOps.s16(country_zero.guild_profit)
	var tier: int = mini(IntOps.div_trunc(profit, 500), 2)
	if tier < 0:
		# TODO(needs-research): 原码负tier读表前邻接内存，不能夹到0伪造正常补船。
		Diagnostics.warn(&"world.rebuild_negative_tier")
		return
	var first: int = [1, 5, 7][family]
	var end: int = [5, 7, 10][family]
	for nation: int in range(NationDomain.KINGDOMS + 1):
		var budget: int = IntOps.s16(IntOps.div_trunc(profit, 50 if family == 0 else 75) + 5)
		for position: int in range(first, end):
			if family == 2:
				budget = IntOps.s16(budget - 1)
			if budget == 0:
				break
			var fleet: Fleet = NationDomain.fleet_at(
				ctx.state, nation * NationDomain.FLEETS_PER_NATION + position
			)
			if fleet == null or fleet == ctx.state.player_fleet():
				continue
			for slot: int in ShipRules.ACTIVE_CAPACITY:
				if family != 2 and budget == 0:
					break
				var ship: FleetShip = NationDomain.ship_at(fleet, slot)
				if ship == null or ship.activity != 1:
					var packed: int = TABLES[family][nation * 3 + tier]
					if not templates_ready(ctx.state, packed, family):
						Diagnostics.warn(&"world.rebuild_template_missing")
						break
					var nibble: int = (packed >> (4 * rng.roll(3, &"world.rebuild.type"))) & 15
					var template: int = (48 if family == 1 else 40) + nibble
					var cannon: int = (
						rng.roll(3, &"world.rebuild.cannon") + (4 if family == 0 else 1)
					)
					if not ctx.services.fleet.fill_world_ship(fleet.uid, slot, template, cannon):
						break
					if family != 2:
						budget = IntOps.s16(budget - 1)
				if fleet.status_condition_0:
					break
			refresh(fleet)


static func templates_ready(state: GameState, packed: int, family: int) -> bool:
	for index: int in 3:
		var slot: int = (48 if family == 1 else 40) + ((packed >> (4 * index)) & 15)
		if ShipRules.npc_template(state, slot) == null:
			return false
	return true


## 中文1D4A2..1D4D8：只有累加耐久为0清active，不把缩成BYTE的strength==0混同。
static func refresh(fleet: Fleet) -> void:
	var total: int = 0
	for ship: FleetShip in fleet.ships:
		if ship.activity == 1:
			total = IntOps.u16(total + ship.durability)
	fleet.strength = PreBattleRules.strength(fleet)
	if total == 0:
		fleet.status_condition_0 = false
