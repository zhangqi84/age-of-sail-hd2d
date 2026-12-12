# gdlint: disable=max-public-methods
# K08 EC-1/2：资金与货物唯一写入入口；未调度建筑时间或月周期。
# 领域服务统一持有资金/交易/货舱接口，保留单一写入入口。
class_name EconomyService
extends RefCounted

## 每港商业、工业各自累计投资上限（中文2A2B6、31AD0）。
const INVEST_LIMIT: int = 50000

# MOD10 CB4 中文战利品扫描（MAIN.EXE 15749），库存固定20槽。
const BATTLE_ITEM_SLOTS: int = 20

var _state: GameState
var _data: GameData
var _events: EventBus
var _cargo: FleetCargoService
var _facility: FacilitySession
var _pub: PubSession
var _warned: Dictionary[StringName, bool] = {}
var _investment_world: WeakRef


func _init(state: GameState, data: GameData, events: EventBus) -> void:
	_state = state
	_data = data
	_events = events
	_cargo = FleetCargoService.new(state, events)
	# RC-151（DEC-MODERNIZE）：定价港已存进存档；旧档缺字段（-1）时照旧取读档时所在港。
	if state.world.supply_price_port_id < 0:
		begin_harbor_supply(state.world.current_port_id)


## MOD06 COMMAND:00/01：现金按32位存储，不新增上限。
func get_money() -> int:
	return _state.player.money


func add_money(delta: int, source: StringName) -> void:
	_state.player.money = IntOps.u32(_state.player.money + delta)
	_events.emit(
		&"economy.money_changed", {"delta": delta, "balance": get_money(), "source": source}
	)


func can_pay(amount: int) -> bool:
	return amount >= 0 and IntOps.s32(get_money()) >= amount


## #145/#148批准6226925915；中文2EA35..2EA48：首同ID置FF，不压缩、不随机。
func remove_first_carried_item(item_id: int) -> bool:
	var slot: int = _state.party.item_ids.find(item_id)
	if slot < 0:
		return false
	_state.party.item_ids[slot] = -1
	return true


## #162：中文2F4AC..2F4D7/2F571，20槽中最后一个FF；不压缩、不抽随机。
func grant_carried_item_last_empty(item_id: int) -> bool:
	if not _data.has_id(&"items", item_id):
		return false
	var target: int = -1
	for slot: int in mini(20, _state.party.item_ids.size()):
		if _state.party.item_ids[slot] == -1:
			target = slot
	if target < 0:
		return false
	_state.party.item_ids[target] = item_id
	# A3：王宫证书卡与“获得 ××”短讯用；只通知，不改判定。
	_events.emit(&"economy.item_granted", {"item_id": item_id, "slot": target})
	return true


## #76批准6207747566：只提交物品，不清敌方来源、不抽随机。
func add_battle_item(item_id: int) -> bool:
	if not _data.has_id(&"items", item_id):
		if not _warned.has(&"economy.battle_item_invalid"):
			_warned[&"economy.battle_item_invalid"] = true
			Diagnostics.warn(&"economy.battle_item_invalid")
		return false
	for slot: int in mini(BATTLE_ITEM_SLOTS, _state.party.item_ids.size()):
		if _state.party.item_ids[slot] < 0:
			_state.party.item_ids[slot] = item_id
			return true
	return false


## MOD08 treasure：首个原版宝图编号与宝物差F6才原位替换；无匹配不增添物品。
func replace_treasure_map(content: int) -> bool:
	var item_id: int = _data.id_of(StringName("original:item:%d" % content))
	if item_id < 0:
		return false
	var original: PackedInt32Array = _data.pool(&"items", &"original")
	for slot: int in _state.party.item_ids.size():
		var identifier: int = _state.party.item_ids[slot]
		if not original.has(identifier):
			continue
		var key: String = _data.key_of(&"items", identifier)
		if IntOps.u8(key.get_slice(":", 2).to_int() - content) == 0xf6:
			_state.party.item_ids[slot] = item_id
			return true
	return false


## MOD08 init，仅原版地图物品运行字段；K10决定随机点，K08提交物品映射。
func set_treasure_map_site(map_id: int, site_id: int) -> bool:
	if site_id < 0 or site_id > 255 or not _data.has_id(&"discoveries", site_id):
		return false
	for item: ItemState in _state.items:
		if item.id == map_id:
			item.rating_or_discovery = site_id
			return true
	return false


## 按玩家舰队船序，仅活动船；不将NPC或待交付库存并入玩家。
func cargo_ships() -> Array[ShipInventory]:
	var result: Array[ShipInventory] = []
	var fleet: Fleet = _state.player_fleet()
	if fleet == null:
		return result
	for member: FleetShip in fleet.ships:
		if member.activity != 1 or member.ship_uid < 0:
			continue
		for inventory: ShipInventory in _state.inventories:
			if inventory.ship_uid == member.ship_uid:
				result.append(inventory)
				break
	return result


func inventory_for(ship_uid: int) -> ShipInventory:
	for inventory: ShipInventory in cargo_ships():
		if inventory.ship_uid == ship_uid:
			return inventory
	return null


func free_space(ship_uid: int) -> int:
	var inventory: ShipInventory = inventory_for(ship_uid)
	var ship: Ship = _state.ship(ship_uid)
	if inventory == null or ship == null:
		return 0
	return maxi(0, ship.cargo_capacity - TradeRules.used_space(inventory))


## COMMAND:00：扫描到的第一个空槽或同商品槽，不能擅自优先合并。
func cargo_slot(inventory: ShipInventory, goods_id: int) -> int:
	for index: int in inventory.cargo_goods_ids.size():
		if inventory.cargo_goods_ids[index] in [-1, goods_id]:
			return index
	return -1


func load_cargo(goods_id: int, amount: int) -> int:
	if not _data.has_id(&"goods", goods_id) or amount <= 0:
		return 0
	var remaining: int = amount
	for inventory: ShipInventory in cargo_ships():
		var slot: int = cargo_slot(inventory, goods_id)
		if slot < 0:
			continue
		var quantity: int = mini(remaining, free_space(inventory.ship_uid))
		_cargo.load(inventory, slot, goods_id, quantity)
		remaining -= quantity
		if remaining == 0:
			break
	return amount - remaining


func unload_cargo(goods_id: int, amount: int) -> int:
	var remaining: int = maxi(0, amount)
	for inventory: ShipInventory in cargo_ships():
		for slot: int in inventory.cargo_goods_ids.size():
			if inventory.cargo_goods_ids[slot] != goods_id:
				continue
			var quantity: int = mini(remaining, inventory.cargo_amounts[slot])
			_cargo.unload(inventory, slot, quantity)
			remaining -= quantity
	return maxi(0, amount) - remaining


func list_cargo() -> Array[CargoEntry]:
	var result: Array[CargoEntry] = []
	for inventory: ShipInventory in cargo_ships():
		for slot: int in inventory.cargo_goods_ids.size():
			if not _data.has_id(&"goods", inventory.cargo_goods_ids[slot]):
				continue
			var entry: CargoEntry = CargoEntry.new()
			entry.ship_uid = inventory.ship_uid
			entry.slot = slot
			entry.goods_id = inventory.cargo_goods_ids[slot]
			entry.amount = inventory.cargo_amounts[slot]
			result.append(entry)
	return result


## EN 2A38A–2A3C1：门槛过滤普通商品；FF终止，不能越过空项。
func offers(port_id: int) -> Array[MarketOffer]:
	var result: Array[MarketOffer] = []
	var port: PortState = _state.port(port_id)
	var region: TradeRegionDef = _region(port)
	if region == null:
		return result
	for index: int in region.goods_ids.size():
		var good: int = region.goods_ids[index]
		if good < 0:
			break
		if port.commerce >= region.commerce_thresholds_tens[index] * 10:
			result.append(_offer(port, good, region.buy_prices[index], true))
	if specialty_message(port_id) == 5:
		result.append(_offer(port, port.specialty_goods_id, port.specialty_price, true))
	return result


## EN 2A336–2A44D：特产提示3=门槛不足，4=行情过高，5=可售。
func specialty_message(port_id: int) -> int:
	var port: PortState = _state.port(port_id)
	if port.specialty_goods_id < 0:
		return 3  # EN 2A34A→2A378：无特产也走每轮提示3。
	if port.commerce < port.specialty_threshold_tens * 10:
		return 3
	var good: GoodsDef = _data.goods(port.specialty_goods_id)
	if good == null:
		return 0
	return 4 if port.market_rates[good.category] >= 90 else 5


## EN 29DB8：容量位1与FF空ID位2独立；同货物槽不能代替FF空槽。
func purchase_flags(inventory: ShipInventory) -> int:
	return (
		(1 if free_space(inventory.ship_uid) > 0 else 0)
		| (2 if inventory.cargo_goods_ids.has(-1) else 0)
	)


## EN 29E0F：全船标志OR后区分0x1a/0x1b/0x1c；原码先舱位再现金。
func purchase_failure() -> String:
	var flags: int = 0
	for inventory: ShipInventory in cargo_ships():
		flags |= purchase_flags(inventory)
	if flags != 3:
		return "market.no_empty_slot" if flags == 1 else "market.no_room"
	return "market.no_money" if get_money() == 0 else ""


## EN 29EB7：六国许可证物品0x23+国籍；无控制国不享许可。
func has_permit(port_id: int) -> bool:
	var nation: int = _nation(port_id)
	if nation >= 6:
		return false  # 国家是本批仍固定的六国与中立，不是物品 ID 分类。
	for identifier: int in _state.party.item_ids:
		if identifier < 0:
			continue
		var item: ItemDef = _data.item(identifier)
		if item != null and item.permit_nation_id == nation:
			return true
	return false


## 明确为卖价：不依赖该商品是否出现在本港购买列表。
## rate 给 50 时是常价；缺省取本港行情。
func get_price(port_id: int, goods_id: int, rate: int = -1) -> int:
	var port: PortState = _state.port(port_id)
	var good: GoodsDef = _data.goods(goods_id)
	var region: TradeRegionDef = _region(port)
	if good == null or region == null:
		return 0
	var specialty: bool = goods_id == port.specialty_goods_id
	var base: int = port.specialty_price if specialty else region.sell_price(goods_id)
	if base < 0:
		return 0  # 扩展未提供本区售价时不发明兜底公式。
	var market: int = port.market_rates[good.category] if rate < 0 else rate
	return TradeRules.sell_price(base, market, specialty)


## EN 1CBA2：调用方必须按港口0..99顺序调用，港内按类别0..9取R5。
# 投资/300 的发展结算及上限 1000 在 NationCalendarRules。
func monthly_update(port_id: int, rng: GameRng) -> void:
	var port: PortState = _state.port(port_id)
	if port != null:
		TradeRules.monthly_rates(port.market_rates, rng)


## 只在所有输入已确认后调用；再次验证边界，避免旧UI引用写错船。
func buy(port_id: int, ship_uid: int, goods_id: int, amount: int, price: int) -> bool:
	var inventory: ShipInventory = inventory_for(ship_uid)
	var port: PortState = _state.port(port_id)
	var good: GoodsDef = _data.goods(goods_id)
	if inventory == null or port == null or good == null or amount <= 0 or price <= 0:
		return false
	var slot: int = cargo_slot(inventory, goods_id)
	if (
		purchase_flags(inventory) != 3
		or slot < 0
		or amount > free_space(ship_uid)
		or not can_pay(amount * price)
	):
		return false
	add_money(-amount * price, &"market.buy")
	_cargo.load(inventory, slot, goods_id, amount)
	TradeRules.buy_rates(port.market_rates, good.category, amount, price, port.commerce)
	# 用户 11-26 成交卡铺开：只通知，不改判定与数值。
	_events.emit(
		&"economy.goods_bought", {"goods_id": goods_id, "amount": amount, "money": amount * price}
	)
	return true


## COMMAND:01：零数量仍执行原更新链；取消不调用本方法。
func sell(port_id: int, ship_uid: int, slot: int, amount: int) -> bool:
	var inventory: ShipInventory = inventory_for(ship_uid)
	var port: PortState = _state.port(port_id)
	var region: TradeRegionDef = _region(port)
	if inventory == null or region == null or slot < 0 or slot >= 5 or amount < 0:
		return false
	if amount > inventory.cargo_amounts[slot] or inventory.cargo_goods_ids[slot] < 0:
		return false
	var good: GoodsDef = _data.goods(inventory.cargo_goods_ids[slot])
	if good == null:
		return false
	var specialty: bool = good.id == port.specialty_goods_id
	var base: int = port.specialty_price if specialty else region.sell_price(good.id)
	if base < 0:
		return false
	var price: int = get_price(port_id, good.id)
	add_money(amount * price, &"market.sell")
	_cargo.unload(inventory, slot, amount)
	TradeRules.sell_rates(
		port.market_rates, good.category, amount, price, base, specialty, port.commerce
	)
	if amount > 0:
		# 用户 11-26 成交卡铺开：只通知；零量照原版走更新链，不出卡。
		_events.emit(
			&"economy.goods_sold", {"goods_id": good.id, "amount": amount, "money": amount * price}
		)
	return true


## EN 2A161–2A192：只有港口缓存国籍等于主角国籍时用其爵位。
func bargain_rank(port_id: int) -> int:
	var hero: Person = _state.person(_state.player.hero_id)
	if hero == null or hero.nation_id != _nation(port_id):
		return 0
	for fame: HeroFame in _state.hero_fame:
		if fame.id == hero.id:
			return fame.rank
	return 0


func hero() -> Person:
	return _state.person(_state.player.hero_id)


func accountant() -> Person:
	for identifier: int in _state.party.person_ids:
		if identifier < 0:
			continue
		var person: Person = _state.person(identifier)
		if person != null and person.post == Person.Post.ACCOUNTANT:
			return person
	return null


func run_facility_command(
	ctx: FlowContext, facility: StringName, command: StringName, port_id: int
) -> FlowResult:
	if facility != &"supply_port":
		begin_harbor_supply(port_id)
	return await EconomyCommands.run(ctx, facility, command, port_id)


## MOD07 B05 / F9、FA：港口订单计时器，不能误写库存选择器或船舱交付港。
func story_order_status(port_id: int, days: int) -> void:
	var port: PortState = _state.port(port_id)
	if port == null:
		Diagnostics.warn(&"story.gift_port_missing", {"port": port_id})
		return
	port.order_days = IntOps.u8(days)


func set_order_days(port_id: int, days: int) -> void:
	story_order_status(port_id, days)


## MOD06投资：六个原版国家首都门；不是港口ID的固定上界。
func industry_invest_limit(port_id: int) -> int:
	var port: PortState = _state.port(port_id)
	if port == null:
		return 0
	for nation: NationState in _state.nations:
		if nation.capital_port_id == port_id:
			return 0
	if port.industry_investment >= INVEST_LIMIT:
		return 0
	return maxi(0, mini(IntOps.s32(get_money()), INVEST_LIMIT - port.industry_investment))


## 中文2A2B6（商业）/31AD0（工业）：B578首都门回MESSAGE2，已投资≥50000回MESSAGE7，否则0。
func invest_refusal(port_id: int, industry: bool) -> int:
	var port: PortState = _state.port(port_id)
	if port == null:
		return 2
	for nation: NationState in _state.nations:
		if nation.capital_port_id == port_id:
			return 2
	var invested: int = port.industry_investment if industry else port.commerce_investment
	return 7 if invested >= INVEST_LIMIT else 0


## #119：弱引用防止K08/K10服务互持；不改已有构造与投资签名。
func bind_investment_writer(world: WorldService) -> void:
	_investment_world = weakref(world)


## MOD06 MARKET COMMAND02 EN2ABC7；中文2A2B6（Ghidra未反汇编的空洞，按原字节核对）。
func commerce_invest_limit(port_id: int) -> int:
	var port: PortState = _state.port(port_id)
	if port == null:
		return 0
	for nation: NationState in _state.nations:
		if nation.capital_port_id == port_id:
			return 0
	return maxi(0, mini(IntOps.s32(get_money()), INVEST_LIMIT - port.commerce_investment))


func invest_commerce(port_id: int, amount: int) -> bool:
	if amount <= 0 or amount > commerce_invest_limit(port_id):
		return false
	var port: PortState = _state.port(port_id)
	port.commerce_investment = IntOps.u16(port.commerce_investment + amount)
	# 商业先扣款，再支持/控制；工业顺序相反，不能合并为同一提交序列。
	add_money(-amount, &"market.invest")
	port.support = InvestmentRules.support(port.support, hero().nation_id, amount, port.commerce)
	_commit_investment(port, amount)
	return true


func _commit_investment(port: PortState, amount: int) -> void:
	var controller: int = InvestmentRules.controller(port.support)
	var world: WorldService = _investment_world.get_ref() if _investment_world != null else null
	if world == null:
		warn_unwired(&"investment.world_unwired")
	else:
		if not world.commit_investment(port.id, controller):
			Diagnostics.warn(
				&"investment.world_commit_rejected", {"port_id": port.id, "controller": controller}
			)
	(
		_events
		. emit(
			&"economy.investment",
			{
				"port_id": port.id,
				"amount": amount,
				"controller": controller,
			}
		)
	)


## MOD06 MARKET COMMAND03 EN2AFA5/2ACD7；当前买卖公式，逐类全商品，不过滤发展门槛。
## TODO(needs-research): 中文入口未匹配完整字节锚点，不冒充中文地址。
func market_rate_rows(port_id: int, category: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var port: PortState = _state.port(port_id)
	var region: TradeRegionDef = _region(port) if port != null else null
	if region == null or category < 0 or category >= port.market_rates.size():
		return result
	for identifier: int in _data.ids(&"goods"):
		var good: GoodsDef = _data.goods(identifier)
		if good.category != category:
			continue
		var asking: int = -1
		for slot: int in region.goods_ids.size():
			if region.goods_ids[slot] < 0:
				break
			if region.goods_ids[slot] == identifier:
				asking = _offer(port, identifier, region.buy_prices[slot], true).price
				break
		if asking < 0 and identifier == port.specialty_goods_id:
			asking = _offer(port, identifier, port.specialty_price, true).price
		(
			result
			. append(
				{
					"goods_id": identifier,
					"name": good.name,
					"asking": asking,
					"paying": get_price(port_id, identifier),
				}
			)
		)
	return result


func invest_industry(port_id: int, amount: int) -> bool:
	if amount <= 0 or amount > industry_invest_limit(port_id):
		return false
	var port: PortState = _state.port(port_id)
	port.industry_investment = IntOps.u16(port.industry_investment + amount)
	port.support = InvestmentRules.support(port.support, hero().nation_id, amount, port.industry)
	_commit_investment(port, amount)
	add_money(-amount, &"shipyard.invest")
	return true


## 同一次设施访问复用气氛；K13父层进入/退出必须显式调用begin/end。
## 扩展人物只接收内容包调用方明确声明的名单，不自动混入原版池。
func begin_pub(port_id: int, declared_people: Array[int] = []) -> PubSession:
	_pub = PubSession.new(port_id, hero().charm, declared_people)
	_pub.waitress = PubWaitressRules.at_entry(_state, port_id, hero())
	return _pub


func end_pub() -> void:
	_pub = null


func pub_session(port_id: int) -> PubSession:
	if _pub == null or _pub.port_id != port_id:
		return begin_pub(port_id)
	return _pub


## pub.recruit爵位不附带贸易议价的本国门。
func hero_rank() -> int:
	for fame: HeroFame in _state.hero_fame:
		if fame.id == _state.player.hero_id:
			return fame.rank
	return 0


func expel_from_shipyard() -> void:
	_state.daily.action_condition_2 = true


func can_enter_shipyard() -> bool:
	return not _state.daily.action_condition_2


## #67接口批准；MOD08 midnight EN1E95E：K08负责daily的1/2/64，K10负责128。
func clear_daily_flags() -> void:
	_state.daily.action_condition_1 = false
	_state.daily.action_condition_2 = false
	_state.daily.action_condition_64 = false


func finish_pub_recruit() -> void:
	_state.daily.action_condition_1 = true


func treat_pub(port_id: int, count: int, price: int) -> void:
	var session: PubSession = pub_session(port_id)
	add_money(-count * price, &"pub.treat")
	session.atmosphere = PubRules.atmosphere(
		session.atmosphere, count, _state.port(port_id).commerce, hero().charm
	)


func pub_fame_topic() -> int:
	for fame: HeroFame in _state.hero_fame:
		if fame.id == _state.player.hero_id:
			var values: Array[int] = [fame.trade, fame.piracy, fame.adventure]
			var best: int = 0
			for index: int in values.size():
				if values[index] > values[best]:
					best = index
			return best
	return 0


func warn_unwired(code: StringName) -> void:
	if not _warned.has(code):
		_warned[code] = true
		Diagnostics.warn(code)


## 银行COMMAND:00..03；先核整笔边界，提交百金/余数与现金，不重编码取消结果。
## A3 银行账本卡（只读）：现金、余额（负为欠款）、两种月息、下月结息变化，以及四项操作的上限
## （BankRules.offer 的 limit，-1 表示这项现在不能做）。
func bank_ledger() -> Dictionary:
	var player: PlayerState = _state.player
	var rank: int = hero_rank()
	var limits: Dictionary = {}
	for command: int in [BankRules.DEPOSIT, BankRules.WITHDRAW, BankRules.BORROW, BankRules.REPAY]:
		var plan: Dictionary = BankRules.offer(
			command, player.money, player.bank_hundreds, player.bank_remainder, rank
		)
		limits[command] = plan["limit"]
	return {
		"cash": IntOps.s32(player.money),
		"balance": BankRules.balance(player.bank_hundreds, player.bank_remainder),
		"deposit_rate": NationCalendarRules.DEPOSIT_RATE,
		"loan_rate": NationCalendarRules.LOAN_RATE,
		"monthly_interest": BankRules.monthly_interest(player.bank_hundreds, player.bank_remainder),
		"limits": limits
	}


## A3 贷款金额卡等（只读）：这笔银行操作成交后的现金、余额与下月结息变化（BankRules.preview）。
func bank_preview(command: int, amount: int) -> Dictionary:
	var player: PlayerState = _state.player
	return BankRules.preview(
		command, player.money, player.bank_hundreds, player.bank_remainder, amount, hero_rank()
	)


func bank_transaction(command: int, amount: int, rank: int) -> Dictionary:
	var player: PlayerState = _state.player
	var result: Dictionary = BankRules.commit(
		command, player.money, player.bank_hundreds, player.bank_remainder, amount, rank
	)
	if result["committed"]:
		var values: Array = result["state"]
		var money: int = values[0]
		player.bank_hundreds = values[1]
		player.bank_remainder = values[2]
		add_money(money - player.money, &"bank.transaction")
	return result


func _region(port: PortState) -> TradeRegionDef:
	if port == null:
		return null
	for entry: Dictionary in _data.table(&"trade_regions"):
		if entry["id"] == port.trade_region_id:
			return TradeRegionDef.new(entry)
	Diagnostics.error(&"economy.missing_region", {"port": port.id})
	return null


func _nation(port_id: int) -> int:
	for location: PortLocation in _state.port_locations:
		if location.id == port_id:
			return location.nation_id
	return 6


func _offer(port: PortState, good_id: int, base: int, available: bool) -> MarketOffer:
	var offer: MarketOffer = MarketOffer.new()
	var good: GoodsDef = _data.goods(good_id)
	offer.goods_id = good_id
	offer.base_price = base
	offer.available = available and good != null
	if good == null:
		return offer
	offer.category = good.category
	var permit: bool = has_permit(port.id)
	offer.price = TradeRules.buy_price(base, port.market_rates[good.category], permit)
	return offer


## MOD06 services-supplement：普通港进入时更新引用，补给港保留，行情每次现读。
## RC-151 现代化改动（DEC-MODERNIZE）：引用存进存档（WorldState.supply_price_port_id），读档前后同价。
func begin_harbor_supply(port_id: int) -> void:
	if _state.port(port_id) != null:
		_state.world.supply_price_port_id = port_id


func supply_price(kind: StringName) -> int:
	return HarborRules.price(kind, _state.port(_state.world.supply_price_port_id))


## K13设施父菜单应在每条命令返回后立即查询，不再追加249提示。
func should_leave_shipyard() -> bool:
	return not can_enter_shipyard()


## #84批准6209175240：有界港口写回，不抽随机、不改变其他领域。
func apply_world_port(port_id: int, values: Dictionary) -> bool:
	return WorldPortCommit.apply(_state, port_id, values)


## #84 中文1CB29..1CBE8：K10算利息，K08有界提交，不改变现金/重编码余数。
func apply_world_bank(hundreds: int, remainder: int) -> bool:
	if hundreds < -32768 or hundreds > 32767 or remainder < 0 or remainder > 255:
		warn_unwired(&"economy.world_bank_rejected")
		return false
	_state.player.bank_hundreds = hundreds
	_state.player.bank_remainder = remainder
	return true


## 中文1CAA8..1CB29：换季后清20槽中23h..28h；其他物品不动，不取随机。
func expire_world_permits() -> void:
	for slot: int in _state.party.item_ids.size():
		var identifier: int = _state.party.item_ids[slot]
		var key: String = _data.key_of(&"items", identifier)
		if not key.begins_with("original:item:"):
			continue
		var ordinal: int = key.trim_prefix("original:item:").to_int()
		if ordinal >= 0x23 and ordinal <= 0x28:
			_state.party.item_ids[slot] = -1


## 中文1E8FC..1E917：中文+11h是investigation_days，不使用英文+0Eh(port_id)。
func advance_world_investigations() -> void:
	for npc: PubNpc in _state.pub_npcs:
		if npc.investigation_days not in [0, 255]:
			npc.investigation_days -= 1


## #310 契约24：调查读接口与K08唯一提交；-1为模型的原FF选择哨兵。
## A3 招募卡（只读）：同 PubRecruitCrewFlow 的判定与数字，不开新的酒馆会话、不改状态。
## blocked：&"done_today" 今天已招过、&"no_space" 船上没空位、&"no_money" 不到 10 金币、&"" 可招。
## pool 是候选池（121/122 句的人数），limit 是数量框上限（再受空位与现金限制），few 为真时由参谋说。
func pub_recruit_offer(port_id: int) -> Dictionary:
	var mood: int = (
		_pub.atmosphere
		if _pub != null and _pub.port_id == port_id
		else IntOps.div_trunc(hero().charm, 3)
	)
	var space: int = 0
	for desc: FleetShip in SupplyRules.active(_state):
		space += maxi(0, _state.ship(desc.ship_uid).crew_capacity - desc.crew)
	var cash: int = IntOps.s32(get_money())
	var port: PortState = _state.port(port_id)
	var commerce: int = port.commerce if port != null else 0
	var rank: int = hero_rank()
	var blocked: StringName = &""
	if _state.daily.action_condition_1:
		blocked = &"done_today"
	elif space <= 0:
		blocked = &"no_space"
	elif cash < 10:
		blocked = &"no_money"
	var pool: int = PubRules.recruit_pool(mood, commerce, rank)
	return {
		"blocked": blocked,
		"atmosphere": mood,
		"pool": pool,
		"few": pool < 20,
		"price": PubRules.recruit_price(commerce),
		"limit": PubRules.recruit_limit(mood, commerce, rank, space, cash),
		"space": space
	}


## A3 女侍“调查结果”卡（只读）：见 PubInvestigationFlow.snapshot；找不到这位女侍时 state 为 &"none"。
func investigation_report(npc_id: int) -> Dictionary:
	return PubInvestigationFlow.snapshot(_state, investigation_npc(npc_id))


func investigation_npc(npc_id: int) -> PubNpc:
	for npc: PubNpc in _state.pub_npcs:
		if npc.id == npc_id:
			return npc
	return null


func commit_pub_investigation(npc_id: int, target: int, category: int, days: int) -> bool:
	var npc: PubNpc = investigation_npc(npc_id)
	if npc == null or days < 0 or days > 255:
		return false
	if not (
		(target == -1 and category == -1)
		or (target >= 0 and target <= NationDomain.PIRATES and category >= 0 and category < 3)
	):
		return false
	npc.investigation_target = target
	npc.investigation_class = category
	npc.investigation_days = days
	return true


## EC7原访问旗标；K13必须在进入时begin、离开时end；命令内部不重置。
func begin_facility(kind: StringName, port_id: int) -> FacilitySession:
	_facility = FacilitySession.new(kind, port_id)
	return _facility


## #265：仅供表现层只读投影facility/port_id；不创建会话，不发事件或推进随机。
func active_facility() -> FacilitySession:
	return _facility


func end_facility() -> void:
	_facility = null


func facility_session(kind: StringName, port_id: int) -> FacilitySession:
	if _facility == null or _facility.facility != kind or _facility.port_id != port_id:
		warn_unwired(&"economy.facility_begin_missing")
		return begin_facility(kind, port_id)
	return _facility


## 中文2ECFB：每港三普通商品，tick6..11秘密品，FF过滤且不减库存。
func item_shop_offers(port_id: int) -> Array[int]:
	var result: Array[int] = []
	var port: PortState = _state.port(port_id)
	if port == null:
		return result
	var candidates: Array[int] = port.shop_item_ids.duplicate()
	if _state.calendar.tick >= 6 and _state.calendar.tick < 12:
		candidates = [port.secret_item_id]
	for identifier: int in candidates:
		if identifier >= 0 and _data.has_id(&"items", identifier):
			result.append(identifier)
	return result


func bag_items() -> Array[int]:
	var result: Array[int] = []
	for identifier: int in _state.party.item_ids:
		if _data.has_id(&"items", identifier):
			result.append(identifier)
	return result


func item_state(identifier: int) -> ItemState:
	for item: ItemState in _state.items:
		if item.id == identifier:
			return item
	return null


## 返回失败原因，负价边界保留signed购买加钱，不擅自加can_pay非负门。
func item_purchase_failure(identifier: int) -> StringName:
	var definition: ItemDef = _data.item(identifier)
	if definition == null:
		return &"missing"
	if not _state.party.item_ids.has(-1):
		return &"full"
	if definition.category < 7 and _state.party.item_ids.has(identifier):
		return &"duplicate"
	if IntOps.s32(get_money()) < 100 * IntOps.s16(definition.price_hundreds):
		return &"money"
	return &""


## 中文2EDxx：支付→首空槽写入；不是有限货物库存。
func buy_item(port_id: int, identifier: int) -> bool:
	if not item_shop_offers(port_id).has(identifier) or item_purchase_failure(identifier) != &"":
		return false
	var amount: int = 100 * IntOps.s16(_data.item(identifier).price_hundreds)
	add_money(-amount, &"item_shop.buy")
	var added: bool = add_battle_item(identifier)
	if added:
		# 用户 11-26：买成功出“获得 ××”短讯；只通知，不改判定。
		_events.emit(&"economy.item_bought", {"item_id": identifier, "money": amount})
	return added


## 中文2EF74..2EFC8：ADD/ADC→signed高字上限比较→首ID清空。
func sell_item(identifier: int, quote: int) -> bool:
	var item: ItemState = item_state(identifier)
	if item == null or item.equipped or item.rating_or_discovery == 0:
		return false
	var slot: int = _state.party.item_ids.find(identifier)
	if slot < 0:
		return false
	var balance: int = IntOps.u32(get_money() + quote)
	if IntOps.s32(balance) >= 600000000:
		balance = 600000000
	var gained: int = balance - get_money()
	add_money(gained, &"item_shop.sell")
	_state.party.item_ids[slot] = -1
	# 用户 11-26：卖出出“卖出 ××，得 N”短讯；只通知，不改判定。
	_events.emit(&"economy.item_sold", {"item_id": identifier, "money": gained})
	return true
