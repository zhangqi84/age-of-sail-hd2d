# MOD08中文38EB4..39276：整备、单账户投资、交易；有界写回经K08/K09。
# 原版NPC资金单位百金，物资不走玩家船舱，也不发玩家设施表现事件。
class_name NpcBusiness
extends RefCounted


static func ready(world: WorldService, fleet: Fleet) -> bool:
	if (
		world.fleet_writer == null
		or world.economy_writer == null
		or world.state.port(fleet.objective_argument) == null
	):
		world.warn_once(&"world.npc_business_inputs_missing")
		return false
	return true


## 中文38EB4..38FBE：行情→修船→四槽道具递增门→强度→现金→清货；调用方再派任务。
static func turnaround(world: WorldService, fleet: Fleet, rng: GameRng) -> bool:
	if not ready(world, fleet):
		return false
	var nation: NationState = NpcMissionRules.nation(world.state, fleet)
	var port: PortState = world.state.port(fleet.objective_argument)
	var goods: GoodsDef = world.data.goods(fleet.goods_id) if fleet.goods_id != -1 else null
	if nation == null or (fleet.goods_id != -1 and goods == null):
		world.warn_once(&"world.npc_turnaround_goods_missing")
		return false
	for ordinal: int in range(50, 70):
		if world.data.id_of(StringName("original:item:%d" % ordinal)) < 0:
			world.warn_once(&"world.npc_turnaround_items_missing")
			return false
	if goods != null:
		var rates: Array[int] = port.market_rates.duplicate()
		for index: int in rates.size():
			rates[index] = maxi(
				0,
				(
					rates[index]
					- rng.roll(3, &"world.npc.sell_rate")
					- (2 if index == goods.category else 0)
				)
			)
		world.economy_writer.apply_world_port(port.id, {"market_rates": rates})
	for slot: int in ShipRules.ACTIVE_CAPACITY:
		var ship: FleetShip = NationDomain.ship_at(fleet, slot)
		if ship != null:
			world.fleet_writer.commit_world_ship(
				fleet.uid, ship.uid, {"durability": ship.max_durability}
			)
	for slot: int in fleet.item_ids.size():
		if rng.roll(2 * (slot + 1), &"world.npc.item_gate") != 0:
			break
		if fleet.item_ids[slot] == -1:
			fleet.item_ids[slot] = world.data.id_of(
				StringName("original:item:%d" % (rng.roll(20, &"world.npc.item") + 50))
			)
	NationRebuild.refresh(fleet)
	fleet.money_hundreds = IntOps.u16(
		(
			IntOps.div_trunc(IntOps.s16(nation.guild_profit), 10)
			+ 1
			+ rng.roll(3, &"world.npc.treasury")
		)
	)
	fleet.goods_id = -1
	fleet.goods_amount = 0
	return true


## 中文38FBF..39148：低发展优先、相等先工业；两账户已满仍扣半现金。
static func invest(world: WorldService, fleet: Fleet) -> void:
	if not ready(world, fleet):
		return
	var nation: NationState = NpcMissionRules.nation(world.state, fleet)
	var port: PortState = world.state.port(fleet.objective_argument)
	if nation == null or nation.id < 0 or nation.id > NationDomain.PIRATES:
		world.warn_once(&"world.npc_invest_support_outside")
		NpcMissionRules.home(world.state, world.data, fleet)
		return
	if fleet.money_hundreds < 2 or port.id == nation.capital_port_id:
		NpcMissionRules.home(world.state, world.data, fleet)
		return
	var half: int = fleet.money_hundreds >> 1
	var fields: Array[String] = ["commerce_investment", "industry_investment"]
	if port.industry <= port.commerce:
		fields.reverse()
	for field: String in fields:
		var old: int = port.get(field)
		if old != 50000:
			world.economy_writer.apply_world_port(port.id, {field: mini(50000, old + half * 100)})
			break
	fleet.money_hundreds -= half
	var support: Array[int] = port.support.duplicate()
	var rates: Array[int] = port.market_rates.duplicate()
	# 中文39093..39148：a=6访问record+0x0E，即第一个行情BYTE；仍只循环六国支持。
	var own: int = rates[0] if nation.id == NationDomain.PIRATES else support[nation.id]
	var gain: int = mini(
		IntOps.u16(100 - own), IntOps.div_trunc(IntOps.u16(6 * fleet.money_hundreds), 10)
	)
	if nation.id == NationDomain.PIRATES:
		rates[0] = IntOps.u8(own + gain)
	else:
		support[nation.id] = IntOps.u8(own + gain)
	var others: int = 0
	for index: int in support.size():
		if index != nation.id:
			others += support[index]
	var count: int = mini(gain, others)
	while count > 0:
		for index: int in support.size():
			if count > 0 and index != nation.id and support[index] > 0:
				support[index] -= 1
				count -= 1
	world.economy_writer.apply_world_port(port.id, {"support": support, "market_rates": rates})
	NpcMissionRules.home(world.state, world.data, fleet)


## 中文39148..39276：sell_prices signedWORD、long除法取商低WORD，再封1000。
static func trade(world: WorldService, fleet: Fleet, rng: GameRng) -> void:
	if not ready(world, fleet):
		return
	var port: PortState = world.state.port(fleet.objective_argument)
	var region: TradeRegionDef
	for row: Dictionary in world.data.table(&"trade_regions"):
		if row.id == port.trade_region_id:
			region = TradeRegionDef.new(row)
			break
	if region == null or not trade_inputs(world.data, region):
		world.warn_once(&"world.npc_trade_prices_missing")
		return
	var goods_id: int = world.data.id_of(
		StringName("original:goods:%d" % (rng.roll(16, &"world.npc.goods") + 10))
	)
	var goods: GoodsDef = world.data.goods(goods_id)
	var rate: int = port.market_rates[goods.category]
	var price: int = IntOps.div_trunc(IntOps.s16(region.sell_price(goods_id)) * (rate + 50), 100)
	if price == 0:
		# TODO(needs-research): 原版除零不可定义；已选货，保留现金/旧货、诊断并不伪造购买。
		world.warn_once(&"world.npc_trade_zero_price")
		NpcMissionRules.home(world.state, world.data, fleet)
		return
	if fleet.money_hundreds * 100 >= price:
		var quantity: int = mini(
			1000, IntOps.u16(IntOps.div_trunc(fleet.money_hundreds * 100, price))
		)
		var rates: Array[int] = port.market_rates.duplicate()
		rates[goods.category] = IntOps.u8(
			rate + mini(IntOps.u16(100 - rate), rng.roll(3, &"world.npc.buy_rate") + 3)
		)
		world.economy_writer.apply_world_port(port.id, {"market_rates": rates})
		fleet.money_hundreds = IntOps.u16(
			fleet.money_hundreds + IntOps.div_trunc(IntOps.s32(quantity * price), -100)
		)
		fleet.goods_id = goods_id
		fleet.goods_amount = quantity
	NpcMissionRules.home(world.state, world.data, fleet)


static func trade_inputs(data: GameData, region: TradeRegionDef) -> bool:
	for ordinal: int in range(10, 26):
		var identifier: int = data.id_of(StringName("original:goods:%d" % ordinal))
		if identifier < 0:
			return false
		var found: bool = false
		for row: Dictionary in region.sell_prices:
			found = found or row.goods_id == identifier
		if not found:
			return false
	return true
