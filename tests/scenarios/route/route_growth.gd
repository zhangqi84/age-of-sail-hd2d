# gdlint: disable=max-file-lines
# 口径 A“纯自然”抽样（docs/validation/natural-clear-a.md）：路线场景 growth = "natural" 时，
# 推进器不施加 construct，而是像玩家一样去攒到构造的目标值：现金靠两港贸易，冒险名声靠瞭望、
# 发现物与测量报告，海盗名声靠袭击舰队。这里只回答规则提出的问题（菜单、数量），读状态替玩家判断
# （相当于玩家看价格表、海图），不写游戏状态、不抽随机。
class_name RouteGrowth
extends RefCounted

## 每个门槛的游戏内预算（天）；超出即记为没攒到。
const BUDGET_DAYS: int = 3 * 365
## 尚无实测时的航速估计（格/日），与 RouteVoyage.DEFAULT_PACE 相同。
const PACE: int = 10
## 贸易目的港最远多少天航程。
const TRADE_MAX_DAYS: int = 25
## 未知港口在多少天航程内也当作贸易目的港。
const TRADE_UNKNOWN_DAYS: int = 10
## 贸易航段补给的余量天数。
const SUPPLY_MARGIN: int = 4
## 袭击目标离主角最远多少格。
const RAID_RANGE: int = 120
## 袭击前存档用的槽（读档重试）。
const RETRY_SLOT: String = "slot_09"
## 暴风雨沉船的游戏结束码（WorldWeatherFlow.storm）。
const STORM_SUNK: int = 0x18
## 单挑把握：主角剑术加战斗等级至少比对方提督高这么多才去接舷。
const DUEL_EDGE: int = 15
## 附近没有打得过的舰队时在港内等几天再看。
const RAID_WAIT_DAYS: int = 3
## 买船后至少留下的现金（够招水手和补给）。
const SHIP_RESERVE: int = 3000
## 名声门槛允许连续多少轮没涨（签约、问传闻、远航登陆都算一轮）。
const IDLE_ROUNDS_FAME: int = 25
## 探索只去这么多格以内的未知港。
const EXPLORE_RANGE: int = 1200
## 一次登陆最多送几次礼；同一地点累计几次登陆没搜到就不再去。
const MAX_GIFTS: int = 30
const SEARCH_GIVE_UP: int = 3
## 连续多少轮贸易没有赚到钱就放弃。
const IDLE_ROUNDS: int = 6

## 各交互模式接管的菜单。
const MODE_MENUS: Dictionary = {
	&"notable": [&"world.collector", &"world.cartographer", &"world.discovery.report"],
	&"land": [&"world.village", &"world.land"],
	&"equip": [&"facility.item_shop", &"item_shop.buy"],
	&"hire": [&"facility.pub", &"pub.person", &"pub.person.action"],
	&"ship":
	[
		&"facility.shipyard",
		&"shipyard.exchange",
		ShipDetailSpec.MENU,
		&"shipyard.cargo.ship",
		&"shipyard.cargo.item",
	],
	&"buy": [&"facility.market", &"market.buy.goods", &"market.buy.ship"],
	&"sell": [&"facility.market", &"market.sell.ship", &"market.sell.goods"],
}

var driver: RouteDriver
## 每个门槛的记录（进入路线摘要与文档）。
var gates: Array[Dictionary] = []
var trades: Array[Dictionary] = []
var raids: Array[Dictionary] = []
var adventures: Array[Dictionary] = []
## 当前在答的设施交互：&"" 不接管；&"buy"、&"sell"。
var _mode: StringName = &""
var _facility_queue: Array[int] = []
var _buy_goods: int = -1
var _buy_reserve: Dictionary = {}
var _buy_budget: int = 0
var _buy_price: int = 1
var _ships_done: Dictionary = {}
var _sell_port: int = -1
var _sell_ship: int = -1
## 冒险：本次登陆的地点与已下的登陆指令数；各地点搜索失败次数；最近一次问传闻的日子。
var _land_site: int = -1
var _land_commands: int = 0
var _searched: bool = false
var _search_failures: Dictionary = {}
var _asked_rumor_day: int = -1
var _rumor_exhausted: bool = false
## 手动航行靠不上的港口（探索时跳过）。
var _unreachable: Dictionary = {}
var _menu_seen: bool = false
var _blocked_notables: Dictionary = {}
## 扩充船队：已试过聘用的人、正在谈的人；要买的库存槽、换掉的旧船、新船、已分配的货。
var _hire_tried: Dictionary = {}
var _hire_current: int = -1
var _ship_choice: int = -1
## 单件画面已翻过的页数（RC-156）。
var _ship_pages: int = 0
var _exchange_uid: int = -1
var _new_ship_uid: int = -1
var _cargo_items_done: Dictionary = {}
var _ship_tried_day: int = -1
var _raid_tactic: String = "autopilot"
var _lost_targets: Dictionary = {}
var _equip_tried_day: int = -1
var _equip_queue: Array[int] = []


func _init(owner: RouteDriver) -> void:
	driver = owner


func _ctx() -> FlowContext:
	return driver.session.ctx


static func day_number(cal: Calendar) -> int:
	var total: int = cal.year_offset * 365 + cal.day
	for month: int in cal.month:
		total += CalendarRules.MONTH_DAYS[month % 12]
	return total


## 构造项 → 自然目标。返回 {"reached": bool, "days": int, "skipped": bool}。
func reach(change: Dictionary) -> Dictionary:
	var field: String = change.get("field", "")
	var raw: Variant = change.get("value", 0)
	var value: int = 0
	if raw is int or raw is float:
		var number_value: float = raw
		value = roundi(number_value)
	var started: int = day_number(_ctx().state.calendar)
	var clock: int = Time.get_ticks_msec()
	var entry: Dictionary = {
		"step": driver._step,
		"field": field,
		"goal": value,
		"start": _ctx().state.calendar.to_dict(),
		"before": _current(field),
	}
	var strategy: Callable
	match field:
		"money":
			strategy = _trade_round
		"hero_fame.piracy":
			strategy = _raid_round
		"hero_fame.adventure":
			strategy = _adventure_round
		_:
			strategy = Callable()
	if field == "hero.equip":
		entry["result"] = "done" if await _equip_up() else "not_done"
	elif field in ["party.hire", "fleet.add_ship"]:
		# 玩家在当前港能做的一次扩充：酒馆雇副官、造船厂买（或换）二手船；做不到就照常往下走。
		var done: bool = false
		if field == "party.hire":
			done = await _try_hire()
		else:
			done = await _try_buy_ship()
		entry["result"] = "done" if done else "not_done"
	elif not strategy.is_valid():
		entry["result"] = "not_grindable"
	elif _current(field) >= value:
		entry["result"] = "already"
	else:
		var idle: int = 0
		while _current(field) < value:
			if driver.status == "failed":
				entry["result"] = "driver_failed"
				break
			if day_number(_ctx().state.calendar) - started > BUDGET_DAYS:
				entry["result"] = "budget_exhausted"
				break
			var before: int = _current(field)
			var ok: bool = await strategy.call(field, value)
			if not ok:
				entry["result"] = "no_move"
				break
			idle = 0 if _current(field) > before else idle + 1
			if idle >= (IDLE_ROUNDS if field == "money" else IDLE_ROUNDS_FAME):
				entry["result"] = "no_progress"
				break
		if not entry.has("result"):
			entry["result"] = "reached"
	entry["after"] = _current(field)
	entry["days"] = day_number(_ctx().state.calendar) - started
	entry["real_ms"] = Time.get_ticks_msec() - clock
	entry["end"] = _ctx().state.calendar.to_dict()
	gates.append(entry)
	driver._action({"op": "growth_gate", "gate": entry})
	print("SCENARIO_GROWTH_GATE " + JSON.stringify(entry))
	return entry


func _current(field: String) -> int:
	var ctx: FlowContext = _ctx()
	match field:
		"money":
			return ctx.services.economy.get_money()
		"hero_fame.trade", "hero_fame.piracy", "hero_fame.adventure":
			var fame: HeroFame = driver._hero_fame()
			if fame == null:
				return 0
			var kind: String = field.get_slice(".", 1)
			if kind == "piracy":
				return fame.piracy
			if kind == "trade":
				return fame.trade
			return fame.adventure
	return 0


# ---- 探索 ----


## 驶往最近的未知普通港（瞭望发现港口有冒险名声，航测也会点亮新格）。
func _explore_trip() -> bool:
	var target: int = _nearest_unknown_port()
	if target < 0:
		return false
	driver._action({"op": "explore_port", "port": target})
	var moved: FlowResult = await _safe_go(target)
	return moved.kind == FlowResult.Kind.OK and driver.status != "failed"


## 推进器自己发起的航行：出发前存档，途中沉船或断粮（游戏结束）就读档。断粮记下这个港去不了；
## 暴风沉船（0x18）是天气运气，港口照样去得了，不记。
## 读档后返回 OK 但船在出发港，不在 port：调用方到港后要做事的，先核对当前港。
func _safe_go(port: int) -> FlowResult:
	var saved: Error = ERR_UNAVAILABLE
	if _ctx().state.world.current_port_id >= 0:
		saved = SaveEntryFlow.write(driver.session, RETRY_SLOT, &"manual", &"port")
	var moved: FlowResult = await driver._go_port(port)
	if moved.kind == FlowResult.Kind.GAME_OVER and saved == OK:
		if await _reload_retry():
			if moved.value != STORM_SUNK:
				_unreachable[port] = true
			driver._action({"op": "voyage_reloaded", "port": port, "game_over": moved.value})
			return FlowResult.make()
	return moved


## 读回出发前的存档，并在港内多待一天再走。存档带着随机状态，读档后马上出港会在同一时刻
## 遇上同一场暴风或同一支舰队，换哪个目的港都一样沉（RC-214：若昂在 65 号港反复沉船）；
## 玩家读档后也会换个日子再出发。
func _reload_retry() -> bool:
	var loaded: SaveLoadResult = driver.session.save_store.load(RETRY_SLOT)
	if not SaveEntryFlow.adopt_loaded(driver.session, loaded):
		return false
	driver._voyage.failure = ""
	var waited: FlowResult = await driver._wait(CalendarRules.TICKS_PER_DAY)
	return waited.kind == FlowResult.Kind.OK


func _nearest_unknown_port() -> int:
	var ctx: FlowContext = _ctx()
	var here: Vector2i = NpcRules.position(ctx.state.player_fleet())
	var best: int = -1
	var best_length: int = 1 << 30
	for port: int in ctx.data.ids(&"ports"):
		if NationDomain.ordinal(ctx.data, port) >= NationDomain.REGULAR_PORTS:
			continue
		if RouteSeaChart.known(ctx, port) or _unreachable.has(port):
			continue
		var length: int = RouteSeaChart.route_length(ctx, here, RouteSeaChart.port_point(ctx, port))
		if length > EXPLORE_RANGE:
			continue
		if length < best_length:
			best_length = length
			best = port
	return best


# ---- 冒险：收藏家传闻、登陆搜索、报告 ----


## 一轮冒险：有已发现未报告的发现物就去签约收藏家处报告；有传闻未发现的地点就去登陆搜索；
## 都没有就到签约收藏家处问传闻；问不到时去未知港口探索。没有签约收藏家时先去最近的收藏家签约。
func _adventure_round(_field: String, _goal: int) -> bool:
	var ctx: FlowContext = _ctx()
	var collector: Notable = _contracted(0)
	if collector == null:
		var nearest: Notable = _nearest_notable(0)
		if nearest == null:
			return await _explore_trip()
		return await _notable_visit(nearest, [0], &"contract")
	if not _unreported_sites().is_empty():
		return await _notable_visit(collector, [1], &"report")
	var site: int = _rumored_site()
	if site >= 0:
		return await _search_site(site)
	if _asked_rumor_day == day_number(ctx.state.calendar) or _rumor_exhausted:
		return await _explore_trip()
	return await _notable_visit(collector, [2], &"rumor")


func _contracted(category: int) -> Notable:
	for notable: Notable in _ctx().state.notables:
		if notable.category == category and notable.contract_condition_4:
			return notable
	return null


func _nearest_notable(category: int) -> Notable:
	var ctx: FlowContext = _ctx()
	var here: Vector2i = NpcRules.position(ctx.state.player_fleet())
	var best: Notable = null
	var best_length: int = 1 << 30
	for notable: Notable in ctx.state.notables:
		if notable.category != category or not RouteSeaChart.known(ctx, notable.port_id):
			continue
		if _blocked_notables.has(notable.id):
			continue
		var length: int = RouteSeaChart.estimate(
			ctx, here, RouteSeaChart.port_point(ctx, notable.port_id)
		)
		if length < best_length:
			best_length = length
			best = notable
	return best


func _unreported_sites() -> Array[int]:
	var result: Array[int] = []
	for site: DiscoveryState in _ctx().state.discoveries:
		if not site.excluded and site.discovered and not site.reported:
			result.append(site.id)
	return result


## 有传闻、尚未发现、也没搜失败太多次的地点里离主角最近的一个。
func _rumored_site() -> int:
	var ctx: FlowContext = _ctx()
	var here: Vector2i = NpcRules.position(ctx.state.player_fleet())
	var best: int = -1
	var best_length: int = 1 << 30
	var told: int = _collector_target() if _asked_rumor_day >= 0 else -1
	for site: DiscoveryState in ctx.state.discoveries:
		if site.excluded or site.discovered or not (site.rumor or site.id == told):
			continue
		if _search_failures.get(site.id, 0) >= SEARCH_GIVE_UP:
			continue
		var definition: DiscoveryDef = ctx.data.discovery(site.id)
		if definition == null:
			continue
		var length: int = RouteSeaChart.estimate(
			ctx, here, Vector2i(definition.world_x, definition.world_y)
		)
		if length < best_length:
			best_length = length
			best = site.id
	return best


## 收藏家“传闻”说的地点（CollectorFlow.rumor 同一规则：原版池前 50 个里第一个未排除、无传闻位的地点）。
## 原版不给它置传闻位（中文 328DC..328EE 只读），玩家按告知的经纬度去找；推进器直接取真坐标。
func _collector_target() -> int:
	var ctx: FlowContext = _ctx()
	for identifier: int in ctx.data.pool(&"discoveries", &"original"):
		var key: String = ctx.data.key_of(&"discoveries", identifier)
		if key.get_slice(":", 2).to_int() >= 50:
			continue
		var site: DiscoveryState = (ctx.services.world as WorldService).discovery(identifier)
		if site != null and not site.excluded and not site.rumor:
			return identifier
	return -1


## 去名士所在港进建筑 7，菜单依次选 queue；purpose 只用于记录。
func _notable_visit(notable: Notable, queue: Array[int], purpose: StringName) -> bool:
	var moved: FlowResult = await _safe_go(notable.port_id)
	if moved.kind != FlowResult.Kind.OK or driver.status == "failed":
		return false
	if _ctx().state.world.current_port_id != notable.port_id:
		# 途中沉船读档：船回到出发港，这一轮不拜访，下一轮重新选目标（RC-469）。
		return true
	var fame_before: int = _current("hero_fame.adventure")
	_mode = &"notable"
	_facility_queue = queue.duplicate()
	_menu_seen = false
	var result: FlowResult = await driver._visit(notable.port_id, 7)
	_mode = &""
	if not _menu_seen:
		# 建筑 7 被剧情入口占住（如里斯本开局教学），这位名士暂时用不了，换下一位。
		_blocked_notables[notable.id] = true
	if purpose == &"rumor":
		_asked_rumor_day = day_number(_ctx().state.calendar)
		_rumor_exhausted = _rumored_site() < 0
	var row: Dictionary = {
		"op": "notable",
		"purpose": purpose,
		"port": notable.port_id,
		"resident": notable.id,
		"fame_before": fame_before,
		"fame_after": _current("hero_fame.adventure"),
		"money": _ctx().services.economy.get_money(),
		"calendar": _ctx().state.calendar.to_dict(),
	}
	adventures.append(row)
	print("SCENARIO_GROWTH_ADVENTURE " + JSON.stringify(row))
	return result.kind == FlowResult.Kind.OK and driver.status != "failed"


## 登陆搜索：驶到地点旁登陆，送礼到够再搜索，然后起航回最近的港口。
func _search_site(site: int) -> bool:
	var ctx: FlowContext = _ctx()
	var back: int = RouteSeaChart.nearest_port(ctx, {}, -1, ctx.state.world.current_port_id)
	_mode = &"land"
	_land_site = site
	_land_commands = 0
	_searched = false
	var problems_before: int = driver.problems.size()
	# 远航前存档；途中沉船（暴风等，游戏结束）就读档，放弃这处。
	var saved: Error = SaveEntryFlow.write(driver.session, RETRY_SLOT, &"manual", &"port")
	var result: FlowResult = await driver._voyage.land(site, back)
	_mode = &""
	if result.kind == FlowResult.Kind.GAME_OVER and saved == OK:
		if await _reload_retry():
			_search_failures[site] = SEARCH_GIVE_UP
			driver._action({"op": "search_reloaded", "site": site})
			result = FlowResult.make()
	if driver.status == "failed" and result.kind != FlowResult.Kind.GAME_OVER:
		# 推进器自己靠不上这个地点（如站位格走不到）：玩家会放弃这处，路线照常往下走。
		var reason: Array[String] = driver.problems.slice(problems_before)
		driver.problems.resize(problems_before)
		driver.status = "running"
		driver._voyage.failure = ""
		_search_failures[site] = SEARCH_GIVE_UP
		driver._action({"op": "search_abandoned", "site": site, "reason": reason})
		result = FlowResult.make()
	ctx = _ctx()
	var state: DiscoveryState = (ctx.services.world as WorldService).discovery(site)
	if state != null and not state.discovered:
		_search_failures[site] = _search_failures.get(site, 0) + 1
	var row: Dictionary = {
		"op": "search",
		"site": site,
		"discovered": state != null and state.discovered,
		"calendar": ctx.state.calendar.to_dict(),
	}
	adventures.append(row)
	print("SCENARIO_GROWTH_ADVENTURE " + JSON.stringify(row))
	return result.kind == FlowResult.Kind.OK and driver.status != "failed"


# ---- 扩充船队 ----


## 在当前港酒馆逐个结识在场的人并聘用（工资报价直接接受）；雇到一人即止。
func _try_hire() -> bool:
	var ctx: FlowContext = _ctx()
	var here: int = ctx.state.world.current_port_id
	if here < 0 or NationDomain.ordinal(ctx.data, here) >= NationDomain.REGULAR_PORTS:
		return false
	var before: int = _party_size()
	_mode = &"hire"
	_facility_queue = [3]
	_hire_tried = {}
	_hire_current = -1
	await driver._visit(here, 1)
	_mode = &""
	var row: Dictionary = {
		"op": "hire", "port": here, "hired": _party_size() - before, "tried": _hire_tried.keys()
	}
	adventures.append(row)
	print("SCENARIO_GROWTH_FLEET " + JSON.stringify(row))
	return _party_size() > before


func _party_size() -> int:
	var count: int = 0
	for identifier: int in _ctx().state.party.person_ids:
		if identifier >= 0:
			count += 1
	return count


## 在当前港造船厂买二手船：有闲置副官就加一艘，否则用旗舰换一艘载重更大的；只买付得起
## （留出 SHIP_RESERVE 现金）的最大载重船型。
func _try_buy_ship(exchange_only: bool = false) -> bool:
	var ctx: FlowContext = _ctx()
	var here: int = ctx.state.world.current_port_id
	if here < 0 or NationDomain.ordinal(ctx.data, here) >= NationDomain.REGULAR_PORTS:
		return false
	var stock: UsedShipStock = ctx.services.fleet.visit_shipyard(here)
	if stock == null:
		return false
	var flagship: FleetShip = _flagship()
	var exchange: bool = ShipyardPurchaseGate.idle_captain(ctx.state) < 0
	if exchange_only and not exchange:
		# 有闲置副官时造船厂只会加船（ShipyardPurchaseGate.current），换不了旗舰。
		return false
	var floor_capacity: int = 0
	var credit: int = 0
	if exchange and flagship != null:
		var current: ShipTypeDef = ctx.data.ship_type(ctx.state.ship(flagship.ship_uid).type_id)
		floor_capacity = current.capacity if current != null else 0
		credit = ShipyardUi.credit_for(ctx, flagship.ship_uid, here)
	var mean: int = ShipyardRules.market_mean(ctx.state.port(here))
	var budget: int = ctx.services.economy.get_money() + credit - SHIP_RESERVE
	_ship_choice = -1
	var best_capacity: int = floor_capacity
	for index: int in stock.ship_type_ids.size():
		var type_id: int = stock.ship_type_ids[index]
		if type_id < 0:
			continue
		var definition: ShipTypeDef = ctx.data.ship_type(type_id)
		var price: int = ShipyardRules.quote(definition.base_price_units, 0, mean, false)
		if price <= budget and definition.capacity > best_capacity:
			best_capacity = definition.capacity
			_ship_choice = index
	if _ship_choice < 0:
		return false
	var ships_before: int = SupplyRules.active(ctx.state).size()
	var old_uid: int = flagship.ship_uid if flagship != null else -1
	_mode = &"ship"
	_facility_queue = [1]
	_exchange_uid = old_uid if exchange else -1
	_new_ship_uid = -1
	_cargo_items_done = {}
	await driver._visit(here, 2)
	_mode = &""
	var bought: bool = (
		SupplyRules.active(ctx.state).size() > ships_before
		or (exchange and ctx.state.ship(old_uid) == null)
		or (exchange and _flagship() != null and _flagship().ship_uid != old_uid)
	)
	var row: Dictionary = {
		"op": "buy_ship",
		"port": here,
		"exchange": exchange,
		"bought": bought,
		"capacity": best_capacity,
		"money": ctx.services.economy.get_money(),
		"hulls": RouteSeaChart.hulls(ctx),
	}
	adventures.append(row)
	print("SCENARIO_GROWTH_FLEET " + JSON.stringify(row))
	return bought


func fleet_snapshot() -> Array[String]:
	var rows: Array[String] = []
	for desc: FleetShip in SupplyRules.active(_ctx().state):
		var ship: Ship = _ctx().state.ship(desc.ship_uid)
		var floor_crew: int = 0
		if ship != null and _ctx().data.ship_type(ship.type_id) != null:
			floor_crew = _ctx().data.ship_type(ship.type_id).min_crew
		rows.append(
			"%d:crew %d/min %d:hull %d" % [desc.ship_uid, desc.crew, floor_crew, desc.durability]
		)
	return rows


func _flagship() -> FleetShip:
	var ctx: FlowContext = _ctx()
	for desc: FleetShip in SupplyRules.active(ctx.state):
		var inventory: ShipInventory = ctx.services.economy.inventory_for(desc.ship_uid)
		if inventory != null and inventory.captain_id == ctx.state.player.hero_id:
			return desc
	return null


# ---- 装备 ----


## 在当前港道具店买比身上更好的武器（类别 0..3）与护甲（类别 6），留出 SHIP_RESERVE 现金；
## 买到即装备。NPC 提督按等级自带武器护甲（DuelEquipment），主角不买就是空手单挑。
## 装备一步直接调 FleetService.equip_item，等同玩家在道具菜单里装上（推进器不走该菜单）。
func _equip_up() -> bool:
	var ctx: FlowContext = _ctx()
	var here: int = ctx.state.world.current_port_id
	if here < 0 or NationDomain.ordinal(ctx.data, here) >= NationDomain.REGULAR_PORTS:
		return false
	var economy: EconomyService = ctx.services.economy
	var wanted: Array[int] = []
	for kind: String in ["weapon", "armor"]:
		var best: int = -1
		var best_rating: int = _equipped_rating(kind)
		var budget: int = economy.get_money() - SHIP_RESERVE
		for identifier: int in economy.item_shop_offers(here):
			var definition: ItemDef = ctx.data.item(identifier)
			var item: ItemState = ItemUseRules.item_state(ctx.state, identifier)
			if definition == null or item == null or _kind_of(definition) != kind:
				continue
			var price: int = IntOps.s16(definition.price_hundreds) * 100
			if price <= budget and item.rating_or_discovery > best_rating:
				best_rating = item.rating_or_discovery
				best = identifier
		if best >= 0:
			wanted.append(best)
	if wanted.is_empty():
		return false
	_mode = &"equip"
	_facility_queue = [0]
	_equip_queue = wanted.duplicate()
	await driver._visit(here, 9)
	_mode = &""
	var equipped: Array[int] = []
	for identifier: int in wanted:
		if ctx.state.party.item_ids.has(identifier) and ctx.services.fleet.equip_item(identifier):
			equipped.append(identifier)
	var row: Dictionary = {
		"op": "equip", "port": here, "items": equipped, "money": economy.get_money()
	}
	adventures.append(row)
	print("SCENARIO_GROWTH_FLEET " + JSON.stringify(row))
	return not equipped.is_empty()


static func _kind_of(definition: ItemDef) -> String:
	if definition.category < 4:
		return "weapon"
	return "armor" if definition.category == 6 else ""


func _equipped_rating(kind: String) -> int:
	var ctx: FlowContext = _ctx()
	var best: int = 0
	for identifier: int in ctx.state.party.item_ids:
		var item: ItemState = ItemUseRules.item_state(ctx.state, identifier)
		var definition: ItemDef = ctx.data.item(identifier) if identifier >= 0 else null
		if item != null and definition != null and item.equipped and _kind_of(definition) == kind:
			best = maxi(best, item.rating_or_discovery)
	return best


# ---- 袭击舰队 ----


## 一轮袭击：挑附近最弱（船数最少，同数取近）的可攻击舰队，出港主动开战（autopilot），打完回本港。
func _raid_round(_field: String, _goal: int) -> bool:
	var ctx: FlowContext = _ctx()
	var here: int = ctx.state.world.current_port_id
	if here < 0:
		return false
	if (
		ctx.services.economy.get_money() > 3 * SHIP_RESERVE
		and _ship_tried_day != day_number(ctx.state.calendar)
	):
		# 手头有钱先把旗舰换成更大的船再出去打；不加第二艘（接舷战减员后人手不足的船会拖住整支船队）。
		_ship_tried_day = day_number(ctx.state.calendar)
		await _try_buy_ship(true)
	if _equip_tried_day != day_number(ctx.state.calendar):
		_equip_tried_day = day_number(ctx.state.calendar)
		await _equip_up()
	var slot: int = _raid_target()
	if slot < 0:
		driver._action({"op": "raid_none", "near": _raid_survey()})
		var waited: FlowResult = await driver._wait(CalendarRules.TICKS_PER_DAY * RAID_WAIT_DAYS)
		return waited.kind == FlowResult.Kind.OK
	driver.input.tactic = _raid_tactic
	driver._step_tactic = _raid_tactic
	var fought_before: int = driver.battles.size()
	var fame_before: int = _current("hero_fame.piracy")
	# 玩家打没把握的仗前先存档；旗舰沉没或单挑落败（游戏结束）就读档，记下这支舰队打不过。
	var saved: Error = SaveEntryFlow.write(driver.session, RETRY_SLOT, &"manual", &"port")
	# 打完回离目标最近的港口卖货、修船（缴获的船会拖慢航速，回出发港可能断粮）。
	var back: int = _port_near(_fleet_position(slot), here)
	var result: FlowResult = await driver._voyage.intercept(slot, back, true)
	var reloaded: bool = false
	var load_error: int = -1
	if result.kind == FlowResult.Kind.GAME_OVER and saved == OK:
		var loaded: SaveLoadResult = driver.session.save_store.load(RETRY_SLOT)
		load_error = loaded.error
		reloaded = SaveEntryFlow.adopt_loaded(driver.session, loaded)
		if reloaded:
			_lost_targets[slot] = true
			driver._voyage.failure = ""
			# 同 _reload_retry：换个日子再出港，免得同一时刻再遇同一场风暴。
			result = await driver._wait(CalendarRules.TICKS_PER_DAY)
	var row: Dictionary = {
		"slot": slot,
		"tactic": _raid_tactic,
		"battles": driver.battles.slice(fought_before),
		"fame_before": fame_before,
		"fame_after": _current("hero_fame.piracy"),
		"kind": result.kind,
		"reloaded": reloaded,
		"save_error": saved,
		"load_error": load_error,
		"calendar": _ctx().state.calendar.to_dict(),
	}
	ctx = _ctx()
	if result.kind == FlowResult.Kind.OK and ctx.state.world.current_port_id >= 0:
		# 劫来的货在回到的港口卖掉。
		if not ctx.services.economy.list_cargo().is_empty():
			await _sell(ctx.state.world.current_port_id)
	row["money_after"] = ctx.services.economy.get_money()
	raids.append(row)
	driver._action({"op": "raid", "raid": row})
	print("SCENARIO_GROWTH_RAID " + JSON.stringify(row))
	return result.kind == FlowResult.Kind.OK and driver.status != "failed"


func _fleet_position(slot: int) -> Vector2i:
	for fleet: Fleet in _ctx().state.fleets:
		if fleet.slot == slot:
			return NpcRules.position(fleet)
	return NpcRules.position(_ctx().state.player_fleet())


## 离 point 最近（海路图航程）的已知普通港；没有时用 fallback。
func _port_near(point: Vector2i, fallback: int) -> int:
	var ctx: FlowContext = _ctx()
	var best: int = fallback
	var best_length: int = 1 << 30
	for port: int in ctx.data.ids(&"ports"):
		if NationDomain.ordinal(ctx.data, port) >= NationDomain.REGULAR_PORTS:
			continue
		if not RouteSeaChart.known(ctx, port):
			continue
		var length: int = RouteSeaChart.route_length(
			ctx, point, RouteSeaChart.port_point(ctx, port)
		)
		if length < best_length:
			best_length = length
			best = port
	return best


func _raid_target() -> int:
	var state: GameState = _ctx().state
	var hero: Fleet = state.player_fleet()
	var here: Vector2i = NpcRules.position(hero)
	var width: int = _ctx().data.world_map().width
	var best: int = -1
	var best_key: int = 1 << 30
	# 来回都要靠现有食水：目标不超过可撑天数一半的航程（没钱补给时尤其要紧）。
	var reach: int = IntOps.div_trunc(_supply_days() * PACE, 2)
	var here_port: int = state.world.current_port_id
	if (
		here_port >= 0
		and _ctx().services.economy.get_money() >= _reserve(here_port, 2 * SUPPLY_MARGIN + 12)
	):
		# 在港且付得起补给：出港前会补够食水，不受现有存量限制。
		reach = RAID_RANGE
	for fleet: Fleet in NpcRules.ordered(state):
		if (
			fleet == hero
			or _lost_targets.has(fleet.slot)
			or not fleet.status_condition_0
			or fleet.status_condition_4
			or fleet.ships.is_empty()
			or fleet.admiral_id == state.player.hero_id
			or state.person(fleet.admiral_id) == null
		):
			continue
		var distance: int = RouteSeaChart.gap(width, here, NpcRules.position(fleet))
		if distance > mini(RAID_RANGE, reach):
			continue
		# 玩家看情报面板：船员加耐久合计不到我方三分之二的舰队正面打（autopilot）；打不过的，
		# 提督剑术加战斗等级比主角低 DUEL_EDGE 以上时直取旗舰接舷单挑（duel）。同等时挑离得近的。
		var theirs: int = _power(fleet)
		var tactic: String = "autopilot"
		if theirs * 3 > _power(hero) * 2:
			# 只对商船编组（BattleFleetRoles.merchant：随从船撤离，只有旗舰接敌）硬上。
			if not BattleFleetRoles.merchant(fleet.slot) or BattleFleetRoles.pirate(fleet.slot):
				continue
			if _duel_score(state.player.hero_id) < _duel_score(fleet.admiral_id) + DUEL_EDGE:
				continue
			tactic = "duel"
		var key: int = theirs * 4 + distance
		if key < best_key:
			best_key = key
			best = fleet.slot
			_raid_tactic = tactic
	return best


## 现有食水可撑的天数（HarborRules.departure 同口径：水、粮较小者）。
func _supply_days() -> int:
	var info: Dictionary = HarborRules.departure(_ctx().state)
	var days: int = info.get("days", 0)
	return days


func _duel_score(person_id: int) -> int:
	var person: Person = _ctx().state.person(person_id)
	return person.swordplay + person.battle_level if person != null else 0


## 没有可打目标时记下附近舰队的实力，供文档判定。
func _raid_survey() -> Array[Dictionary]:
	var state: GameState = _ctx().state
	var hero: Fleet = state.player_fleet()
	var here: Vector2i = NpcRules.position(hero)
	var width: int = _ctx().data.world_map().width
	var rows: Array[Dictionary] = [
		{"slot": hero.slot, "power": _power(hero), "ships": hero.ships.size()}
	]
	for fleet: Fleet in NpcRules.ordered(state):
		if fleet == hero or fleet.ships.is_empty() or not fleet.status_condition_0:
			continue
		var distance: int = RouteSeaChart.gap(width, here, NpcRules.position(fleet))
		if distance <= RAID_RANGE:
			(
				rows
				. append(
					{
						"slot": fleet.slot,
						"power": _power(fleet),
						"ships": fleet.ships.size(),
						"distance": distance,
						"hidden": fleet.status_condition_4,
					}
				)
			)
	return rows


static func _power(fleet: Fleet) -> int:
	var total: int = 0
	for ship: FleetShip in fleet.ships:
		total += ship.crew + ship.durability
	return total


# ---- 贸易 ----


## 一轮贸易：在本港买进最赚钱的货，驶到目的港卖掉；本港没有可赚的货时空船去最有利的港口。
func _trade_round(_field: String, _goal: int) -> bool:
	var ctx: FlowContext = _ctx()
	var here: int = ctx.state.world.current_port_id
	if here < 0:
		return false
	if _has_sellable(here):
		# 船上已有能在本港卖的货（卡塔丽娜开局现金 0，货舱里却有货）：先卖掉。
		await _sell_stock(here)
		return true
	# 先招够水手（舱位预留按船员算），买货时留出本段食粮与修船的钱。
	await driver._voyage._crew_up()
	var plan: Dictionary = _best_trade(here, ctx.services.economy.get_money())
	if plan.is_empty():
		return await _relocate_trip(here)
	var goods: int = plan["goods"]
	var dest: int = plan["dest"]
	var days: int = plan["days"]
	var money_before: int = ctx.services.economy.get_money()
	await _buy(here, plan)
	var bought: int = _cargo_total(goods)
	if bought <= 0:
		# 没买成（行情变了或舱位不够）：换个港口再看。
		return await _relocate_trip(here)
	var saved_days: int = driver._voyage.supply_days
	driver._voyage.supply_days = days + SUPPLY_MARGIN
	var arrived: FlowResult = await _safe_go(dest)
	driver._voyage.supply_days = saved_days
	var ok: bool = arrived.kind == FlowResult.Kind.OK and driver.status != "failed"
	if not ok or _ctx().state.world.current_port_id != dest:
		# 途中沉船读档（返回 OK）：货还在船上、人在出发港，这一轮不在目的港卖，下一轮按船上货重新打算（RC-469）。
		return ok
	await _sell(dest)
	var row: Dictionary = {
		"from": here,
		"to": dest,
		"goods": goods,
		"units": bought,
		"money_before": money_before,
		"money_after": ctx.services.economy.get_money(),
		"calendar": ctx.state.calendar.to_dict(),
	}
	trades.append(row)
	driver._action({"op": "trade", "trade": row})
	print("SCENARIO_GROWTH_TRADE " + JSON.stringify(row))
	return true


func _relocate_trip(here: int) -> bool:
	var move: int = _relocate(here)
	if move < 0:
		if _ctx().services.economy.get_money() < _reserve(here, SUPPLY_MARGIN):
			# 没本钱做买卖（卡塔丽娜开局现金 0）：去劫掠商船，卖掉战利品。
			return await _raid_round("money", 0)
		# 已知港口里没有可做的买卖：去最近的未知港口看看（玩家开拓新港）。
		return await _explore_trip()
	driver._action({"op": "trade_relocate", "from": here, "to": move})
	var moved: FlowResult = await _safe_go(move)
	return moved.kind == FlowResult.Kind.OK and driver.status != "failed"


## 本港可买、目的港能卖的货里，按“预计利润 ÷ 航程天数”挑最好的一宗。
func _best_trade(here: int, money: int) -> Dictionary:
	var ctx: FlowContext = _ctx()
	var economy: EconomyService = ctx.services.economy
	if NationDomain.ordinal(ctx.data, here) >= NationDomain.REGULAR_PORTS:
		return {}
	var origin: Vector2i = RouteSeaChart.port_point(ctx, here)
	var best: Dictionary = {}
	var best_score: int = 0
	var offers: Array[MarketOffer] = economy.offers(here)
	for dest: int in _trade_ports(here):
		var days: int = _days(origin, RouteSeaChart.port_point(ctx, dest))
		if days > TRADE_MAX_DAYS:
			continue
		var space: int = _cargo_room(days + SUPPLY_MARGIN)
		var budget: int = money - _reserve(here, days + SUPPLY_MARGIN)
		for offer: MarketOffer in offers:
			if offer.price <= 0:
				continue
			var sell: int = economy.get_price(dest, offer.goods_id)
			var margin: int = sell - offer.price
			if margin <= 0:
				continue
			var units: int = mini(space, IntOps.div_trunc(maxi(0, budget), offer.price))
			if units <= 0:
				continue
			var score: int = IntOps.div_trunc(margin * units, days + 1)
			if score > best_score:
				best_score = score
				best = {
					"goods": offer.goods_id,
					"dest": dest,
					"days": days,
					"buy": offer.price,
					"sell": sell,
					"units": units,
					"budget": budget,
				}
	return best


## 本港无货可赚：去一个出发后能赚最多的已知港（扣掉空船过去的天数）。
func _relocate(here: int) -> int:
	var ctx: FlowContext = _ctx()
	var money: int = ctx.services.economy.get_money()
	var origin: Vector2i = RouteSeaChart.port_point(ctx, here)
	var best: int = -1
	var best_score: int = 0
	for port: int in _trade_ports(here):
		var days: int = _days(origin, RouteSeaChart.port_point(ctx, port))
		if days > TRADE_MAX_DAYS:
			continue
		var plan: Dictionary = _best_trade(port, money)
		if plan.is_empty():
			continue
		var sell: int = plan["sell"]
		var buy: int = plan["buy"]
		var units: int = plan["units"]
		var leg: int = plan["days"]
		var score: int = IntOps.div_trunc((sell - buy) * units, days + leg + 2)
		if score > best_score:
			best_score = score
			best = port
	return best


## 贸易目的港：已知普通港，以及 TRADE_UNKNOWN_DAYS 天内的未知普通港（有经验的玩家知道近海港口卖什么；
## 开局若昂只认得里斯本，不这样就无处可卖）。
func _trade_ports(here: int) -> Array[int]:
	var ctx: FlowContext = _ctx()
	var origin: Vector2i = RouteSeaChart.port_point(ctx, here)
	var result: Array[int] = []
	for port: int in ctx.data.ids(&"ports"):
		if port == here or NationDomain.ordinal(ctx.data, port) >= NationDomain.REGULAR_PORTS:
			continue
		if _unreachable.has(port):
			continue
		if (
			RouteSeaChart.known(ctx, port)
			or _days(origin, RouteSeaChart.port_point(ctx, port)) <= TRADE_UNKNOWN_DAYS
		):
			result.append(port)
	return result


func _days(from: Vector2i, to: Vector2i) -> int:
	return IntOps.div_trunc(RouteSeaChart.estimate(_ctx(), from, to) + PACE - 1, PACE)


## 现役船的空舱合计，扣掉 days 天食水要占的舱位（每人每天水、粮各 1 份，10 份占 1 单位）。
func _cargo_room(days: int) -> int:
	var total: int = 0
	for desc: FleetShip in SupplyRules.active(_ctx().state):
		total += _ship_room(desc, days)
	return total


func _ship_room(desc: FleetShip, days: int) -> int:
	var ctx: FlowContext = _ctx()
	var inventory: ShipInventory = ShipRules.inventory(ctx.state, desc.ship_uid)
	if inventory == null:
		return 0
	var need: int = 0
	for kind: StringName in [&"water", &"food"]:
		var stock: int = inventory.get(kind)
		need += IntOps.div_trunc(maxi(0, days * desc.crew - stock) + 9, 10)
	return maxi(0, ctx.services.economy.free_space(desc.ship_uid) - need)


## 本段要留的钱：days 天食粮（每人每天 1 份，10 份 1 单位，按本港港务所价）加修船费。
func _reserve(port: int, days: int) -> int:
	var ctx: FlowContext = _ctx()
	var food: int = HarborRules.price(&"food", ctx.state.port(port))
	var total: int = 50
	for desc: FleetShip in SupplyRules.active(ctx.state):
		total += IntOps.div_trunc(days * desc.crew + 9, 10) * food
		total += RouteSeaChart.repair_cost(ctx, desc.ship_uid)
	return total


func _cargo_total(goods: int) -> int:
	var total: int = 0
	for entry: CargoEntry in _ctx().services.economy.list_cargo():
		if entry.goods_id == goods:
			total += entry.amount
	return total


func _buy(port: int, plan: Dictionary) -> void:
	_mode = &"buy"
	_facility_queue = [0]
	_buy_goods = plan["goods"]
	_buy_budget = plan["budget"]
	_ships_done = {}
	_buy_reserve = {}
	var days: int = plan["days"]
	for desc: FleetShip in SupplyRules.active(_ctx().state):
		_buy_reserve[desc.ship_uid] = _ship_room(desc, days + SUPPLY_MARGIN)
	await driver._visit(port, 0)
	_mode = &""


func _sell(port: int) -> void:
	_mode = &"sell"
	_facility_queue = [1]
	_sell_port = port
	await driver._visit(port, 0)
	_mode = &""


func answers_menu(menu: MenuSpec) -> bool:
	var menus: Array = MODE_MENUS.get(_mode, [])
	return menus.has(menu.id)


func choose(menu: MenuSpec) -> int:
	var picked: int = -1
	match menu.id:
		&"world.collector", &"world.cartographer":
			_menu_seen = true
			picked = _facility_queue.pop_front() if not _facility_queue.is_empty() else -1
		&"facility.market", &"facility.pub", &"facility.shipyard", &"facility.item_shop":
			picked = _facility_queue.pop_front() if not _facility_queue.is_empty() else -1
		&"world.discovery.report":
			picked = menu.options[0].value if not menu.options.is_empty() else -1
		&"world.village":
			picked = _land_command(true)
		&"world.land":
			picked = _land_command(false)
		&"market.buy.goods":
			picked = _buy_offer()
		&"market.buy.ship":
			picked = _buy_target_ship()
		&"market.sell.ship":
			for option: MenuOption in menu.options:
				if picked < 0 and _sellable(option.value):
					picked = option.value
		&"market.sell.goods":
			picked = _sell_index()
		&"pub.person":
			for option: MenuOption in menu.options:
				if picked < 0 and not _hire_tried.has(option.value):
					picked = option.value
			_hire_current = picked
			if picked >= 0:
				_hire_tried[picked] = true
		&"pub.person.action":
			# 每人只谈一次聘用（2）；谈过（被拒或已雇）就退回人物列表。
			picked = 2 if _hire_current >= 0 else -1
			_hire_current = -1
		&"item_shop.buy":
			picked = _equip_queue.pop_front() if not _equip_queue.is_empty() else -1
		&"shipyard.exchange":
			picked = _exchange_uid
		ShipDetailSpec.MENU:
			# RC-156：二手单件画面按库存原槽翻页，翻到选定那条再答“是”；一圈没找到就退出。
			var detail: ShipDetailSpec = menu as ShipDetailSpec
			if _ship_choice < 0 or _ship_pages >= detail.pages:
				picked = -1
				_ship_choice = -1
				_ship_pages = 0
			elif detail.stock_no - 1 == _ship_choice:
				picked = ShipDetailSpec.YES
				_ship_choice = -1
				_ship_pages = 0
			else:
				picked = ShipDetailSpec.NEXT
				_ship_pages += 1
		&"shipyard.cargo.ship":
			picked = _cargo_ship()
		&"shipyard.cargo.item":
			picked = _cargo_item(menu)
	return picked


## 村落：搜索得分（ExploreRules.search_score：7/20 直觉 + 3/20 运气 + 友好度，u8）要大于地点难度；
## 先送礼（1，每次 20 份粮食换友好度 +5）送够再搜索（0），发现后或搜过一次仍不够就起航（3）。
## 非村落地点只能取水，直接起航（0）。
func _land_command(village: bool) -> int:
	_land_commands += 1
	if not village:
		return 0
	var ctx: FlowContext = _ctx()
	var site: DiscoveryState = (ctx.services.world as WorldService).discovery(_land_site)
	var definition: DiscoveryDef = ctx.data.discovery(_land_site)
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	if site == null or definition == null or hero == null or site.discovered or _searched:
		return 3
	var base: int = IntOps.div_trunc(7 * hero.intuition, 20) + IntOps.div_trunc(3 * hero.luck, 20)
	var needed: int = maxi(0, definition.difficulty + 1 - base)
	var gifts: int = IntOps.div_trunc(needed + 4, 5)
	if base + gifts * 5 > 255 or gifts > MAX_GIFTS:
		return 3
	if _land_commands <= gifts:
		return 1
	_searched = true
	return 0


## 换船后的货物分配：只往新船（旗舰）装一遍，每项装满即退出。
func _cargo_ship() -> int:
	if _new_ship_uid >= 0:
		return -1
	var flagship: FleetShip = _flagship()
	_new_ship_uid = flagship.ship_uid if flagship != null else -1
	return _new_ship_uid


func _cargo_item(menu: MenuSpec) -> int:
	for option: MenuOption in menu.options:
		if not _cargo_items_done.has(option.value):
			_cargo_items_done[option.value] = true
			return option.value
	return -1


func _buy_offer() -> int:
	var ctx: FlowContext = _ctx()
	if _buy_target_ship() < 0:
		return -1
	var offers: Array[MarketOffer] = ctx.services.economy.offers(ctx.state.world.current_port_id)
	for index: int in offers.size():
		var offer: MarketOffer = offers[index]
		if offer.goods_id == _buy_goods and offer.price <= _buy_budget:
			_buy_price = offer.price
			return index
	return -1


func _sell_index() -> int:
	var cargo: Array[CargoEntry] = _ship_cargo(_sell_ship)
	for index: int in cargo.size():
		if _ctx().services.economy.get_price(_sell_port, cargo[index].goods_id) > 0:
			return index
	return -1


func _sell_stock(here: int) -> void:
	var before_sale: int = _ctx().services.economy.get_money()
	await _sell(here)
	(
		driver
		. _action(
			{
				"op": "sell_cargo",
				"port": here,
				"money_before": before_sale,
				"money_after": _ctx().services.economy.get_money(),
			}
		)
	)


func _has_sellable(port: int) -> bool:
	if NationDomain.ordinal(_ctx().data, port) >= NationDomain.REGULAR_PORTS:
		return false
	for entry: CargoEntry in _ctx().services.economy.list_cargo():
		if _ctx().services.economy.get_price(port, entry.goods_id) > 0:
			return true
	return false


func _sellable(uid: int) -> bool:
	for entry: CargoEntry in _ship_cargo(uid):
		if _ctx().services.economy.get_price(_sell_port, entry.goods_id) > 0:
			_sell_ship = uid
			return true
	return false


func _ship_cargo(uid: int) -> Array[CargoEntry]:
	var result: Array[CargoEntry] = []
	for entry: CargoEntry in _ctx().services.economy.list_cargo():
		if entry.ship_uid == uid:
			result.append(entry)
	return result


## 下一艘还能装、本次还没装过的船；装满或钱不够时返回 -1。
func _buy_target_ship() -> int:
	var economy: EconomyService = _ctx().services.economy
	for desc: FleetShip in SupplyRules.active(_ctx().state):
		if _ships_done.has(desc.ship_uid):
			continue
		var inventory: ShipInventory = economy.inventory_for(desc.ship_uid)
		if inventory == null or economy.purchase_flags(inventory) != 3:
			continue
		if _buy_reserve.get(desc.ship_uid, 0) <= 0:
			continue
		return desc.ship_uid
	return -1


func answers_name(prompt: TextRef) -> bool:
	return _mode == &"ship" and prompt.id == &"ui:fleet.ship_name"


func ship_name() -> String:
	return "Nova"


func answers_confirm(question: TextRef) -> bool:
	return _mode == &"buy" and question.id == &"ui:market.price"


## 成交价直接接受（1），不议价。
func confirm(_question: TextRef) -> int:
	return 1


func answers_number(prompt: TextRef) -> bool:
	if _mode == &"ship":
		return prompt.id in [&"ui:shipyard.cargo.quantity", &"ui:shipyard.cargo.quantity_supply"]
	if _mode == &"buy":
		return prompt.id == &"ui:market.quantity"
	if _mode == &"sell":
		return prompt.id == &"ui:market.sell_quantity"
	return false


func number(prompt: TextRef, max_v: int) -> int:
	if prompt.id == &"ui:market.quantity":
		var uid: int = _buy_target_ship()
		if uid < 0:
			return 0
		_ships_done[uid] = true
		var reserve: int = _buy_reserve.get(uid, 0)
		var amount: int = mini(
			mini(max_v, reserve), IntOps.div_trunc(maxi(0, _buy_budget), _buy_price)
		)
		_buy_budget -= amount * _buy_price
		return amount
	return max_v
