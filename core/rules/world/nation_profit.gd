# MOD08 WORLD nation-profit，中文1CC80..1CE19；除数MAIN4772A。
class_name NationProfit
extends RefCounted

const DIVISORS: Array[int] = [4, 3, 3, 2, 3, 1, 1, 1]


static func subtotal(industry: Array[int], economy: Array[int]) -> int:
	var value: int = IntOps.div_trunc(economy[0], DIVISORS[0])
	for region: int in range(4, 8):
		if industry[region] < 300:
			break
		value = IntOps.u16(value + IntOps.div_trunc(economy[region], DIVISORS[region]))
	for region: int in [1, 2]:
		if industry[region] >= 300:
			value = IntOps.u16(value + IntOps.div_trunc(economy[region], DIVISORS[region]))
	if (industry[2] >= 300 or industry[4] >= 300) and industry[3] >= 300:
		value = IntOps.u16(value + IntOps.div_trunc(economy[3], DIVISORS[3]))
	return value


static func update(state: GameState, data: GameData) -> void:
	var industries: Array[Array] = []
	var economies: Array[Array] = []
	for country: int in range(NationDomain.KINGDOMS + 1):
		var zeros: Array[int] = []
		zeros.resize(NationDomain.REGIONS)
		zeros.fill(0)
		industries.append(zeros.duplicate())
		economies.append(zeros.duplicate())
	for identifier: int in NationDomain.ports(data):
		var port: PortState = NationDomain.port(state, identifier)
		var location: PortLocation = NationDomain.location(state, identifier)
		if port == null or location == null:
			continue
		var country: int = location.nation_id
		var region: int = port.geography_id
		if (
			country < 0
			or country > NationDomain.PIRATES
			or region < 0
			or region >= NationDomain.REGIONS
		):
			# TODO(needs-research): 原版坏索引越界，不推定邻接国家或区域。
			Diagnostics.warn(&"world.profit_bad_index", {"port": identifier})
			continue
		var old_industry: int = industries[country][region]
		industries[country][region] = IntOps.u16(old_industry + port.industry)
		var weighted: int = IntOps.u16(port.commerce * (2 if location.selected else 1))
		var old_economy: int = economies[country][region]
		economies[country][region] = IntOps.u16(old_economy + weighted)
	var total: int = 0
	for country: int in range(NationDomain.KINGDOMS):
		var row: NationState = NationDomain.nation(state, country)
		if row == null:
			continue
		var industry: Array[int] = []
		var economy: Array[int] = []
		industry.assign(industries[country])
		economy.assign(economies[country])
		row.guild_profit = subtotal(industry, economy)
		total += IntOps.s16(row.guild_profit)
	var pirates: NationState = NationDomain.nation(state, NationDomain.PIRATES)
	if pirates != null:
		pirates.guild_profit = IntOps.u16(IntOps.div_trunc(total, NationDomain.KINGDOMS))
