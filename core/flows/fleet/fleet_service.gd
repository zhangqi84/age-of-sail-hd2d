# gdlint: disable=max-public-methods
# 对外领域接口集中，数值规则委托独立规则类。
class_name FleetService
extends RefCounted

## 补给不足警告门槛（天）：降到这个天数及以下时发一次 fleet.supplies_low。
const SUPPLY_LOW_DAYS: int = 3

var state: GameState
var data: GameData
var events: EventBus
var cargo: FleetCargoService
var _warned: Dictionary[StringName, bool] = {}


## #310 契约24：调查报告由K09只读投影，PubNpc提交仍经K08。
func run_pub_investigation(ctx: FlowContext, npc_id: int) -> FlowResult:
	return await PubInvestigationFlow.run(ctx, npc_id)


## STORY-27：女侍“工作的情报”mode 4/12直接进委托（中文2fd9:6e4c），跳过好感门。
func request_pub_investigation(ctx: FlowContext, npc_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	var npc: PubNpc = d.services.economy.investigation_npc(npc_id)
	if npc == null:
		return d.result(true)
	return await PubInvestigationFlow.request(d, npc)


## CH38539→376E7/AF36：EE逐active描述符，实例容量减占用，WORD累计；只读无随机。
func get_story_free_cargo() -> int:
	var fleet: Fleet = state.player_fleet()
	if fleet == null:
		return 0
	var total: int = 0
	var ordered: Array[FleetShip] = fleet.ships.duplicate()
	ordered.sort_custom(ShipSlotRules._slot_less)
	for desc: FleetShip in ordered:
		if desc.activity != 1:
			continue
		var ship: Ship = state.ship(desc.ship_uid)
		var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		if ship == null or inventory == null:
			Diagnostics.warn(&"story.free_cargo_reference_missing")
			return 0
		var source: ShipInventory = ShipInventory.from_dict(inventory.to_dict())
		source.water = IntOps.s16(source.water)
		source.food = IntOps.s16(source.food)
		var used: int = TradeRules.used_space(source)
		if used > ship.cargo_capacity or source.water < 0 or source.food < 0:
			# TODO(needs-research): 原减法已核，现代异常库存生命周期未证；不修正或写回库存。
			Diagnostics.warn(&"story.free_cargo_abnormal_inventory")
		total = IntOps.u16(total + IntOps.u16(ship.cargo_capacity - used))
	return total


## #76批准6207376700：战斗提交只验证身份/边界，公式在K12。
func commit_battle_ship(
	fleet_uid: int, descriptor_uid: int, ship_uid: int, values: Dictionary
) -> bool:
	return BattleFleetCommit.ship(state, fleet_uid, descriptor_uid, ship_uid, values)


func commit_battle_inventory(ship_uid: int, values: Dictionary) -> bool:
	return BattleFleetCommit.inventory(state, ship_uid, values)


func commit_battle_person(person_id: int, values: Dictionary) -> bool:
	return BattleFleetCommit.person(state, person_id, values)


func capture_battle_ship(
	source_uid: int,
	slot: int,
	captain_id: int,
	condition: Dictionary,
	supplies: Dictionary,
	source_desc_uid: int = -1
) -> int:
	var uid: int = BattleFleetCommit.capture(
		state, source_uid, slot, captain_id, condition, supplies, source_desc_uid
	)
	if uid >= 0:
		_ship_acquired(uid, &"capture")
	return uid


func commit_battle_disband(fleet_uid: int) -> bool:
	return BattleFleetCommit.disband(state, fleet_uid)


func release_battle_ship(ship_uid: int) -> bool:
	return BattleFleetCommit.release(state, ship_uid)


## 本批批准的有界提交：K12给出投降后的五商品槽，K09仅校验并提交。
func commit_battle_goods(ship_uid: int, ids: Array[int], amounts: Array[int]) -> bool:
	var inventory: ShipInventory = ShipRules.inventory(state, ship_uid)
	if inventory == null or ids.size() != 5 or amounts.size() != 5:
		return BattleFleetCommit.reject()
	for index: int in 5:
		if (
			(ids[index] != -1 and not data.has_id(&"goods", ids[index]))
			or amounts[index] < 0
			or amounts[index] > 65535
		):
			return BattleFleetCommit.reject()
	inventory.cargo_goods_ids.assign(ids)
	inventory.cargo_amounts.assign(amounts)
	return true


## 通知卡片（11-03）：得船事件带船型，界面不必再查。source：shipyard/used/capture/story/palace 等。
func _ship_acquired(uid: int, source: StringName) -> void:
	var ship: Ship = state.ship(uid)
	events.emit(
		&"fleet.ship_acquired",
		{"ship_uid": uid, "type_id": ship.type_id if ship != null else -1, "source": source}
	)


func _init(game_state: GameState, game_data: GameData, event_bus: EventBus) -> void:
	state = game_state
	data = game_data
	events = event_bus
	cargo = FleetCargoService.new(state, events)


func list_crew_members() -> Array[Person]:
	return RosterRules.members(state)


func can_recruit() -> bool:
	return RosterRules.free_slot(state.party) >= 0


## MOD07人物服务：K08请客付款后委托K09写忠诚。
func pub_drink(person_id: int) -> void:
	var person: Person = state.person(person_id)
	var hero: Person = state.person(state.player.hero_id)
	if person != null and hero != null:
		person.loyalty = RosterRules.drink_loyalty(
			person.loyalty, hero.affinity_group, person.affinity_group, person.treat_bonus
		)
		events.emit(&"fleet.loyalty_changed", {"id": person_id})


## 工资是上层已确认报价，不能在提交层重新抽R3；报价/付款属后续FL2/设施。
func recruit(person_id: int, wage_tens: int) -> bool:
	if not RosterRules.recruit(state, person_id, wage_tens):
		return false
	events.emit(&"fleet.person_joined", {"id": person_id, "source": "pub"})
	return true


func dismiss(person_id: int) -> bool:
	if not RosterRules.dismiss(state, person_id):
		return false
	events.emit(&"fleet.person_left", {"id": person_id})
	return true


## MOD07-A:harbor-departure：两次确认均接受后按名册槽提工资一档、忠诚置30。
func retain_departing(slot: int) -> bool:
	if not RosterRules.retain(state, slot):
		return false
	events.emit(&"fleet.loyalty_changed", {"id": state.party.person_ids[slot]})
	return true


func acquire_ship(type_id: int, source: StringName) -> int:
	var uid: int = ShipRules.acquire(state, data, type_id)
	if uid >= 0:
		_ship_acquired(uid, source)
	return uid


func release_ship(ship_uid: int) -> bool:
	if not ShipRules.release(state, ship_uid):
		return false
	events.emit(&"fleet.ship_released", {"ship_uid": ship_uid})
	return true


## #67 comment6204925237；MOD08 storm-effects。K10已完成数值运算，此处只校验写入。
func apply_ship_condition(ship_uid: int, values: Dictionary) -> bool:
	var desc: FleetShip = descriptor(ship_uid)
	if desc == null or state.ship(ship_uid) == null or values.is_empty():
		return false
	for key: Variant in values:
		if key not in ["durability", "max_durability", "rudder", "sails"] or not values[key] is int:
			return false
		var value: int = values[key]
		if value < 0 or value > 255:
			return false
	for key: String in values:
		desc.set(key, values[key])
	events.emit(&"fleet.equipment_changed", {"ship_uid": ship_uid})
	return true


## MOD08 storm EN1EF68..1EFD2：具名船长在两条提示期间暂离roster，随后复位。
## 调用方保存槽号；读档中断时不回滚已经提交的暂离状态。
func set_weather_roster(slot: int, person_id: int) -> bool:
	if slot < 0 or slot >= state.party.person_ids.size():
		return false
	if person_id != -1 and state.person(person_id) == null:
		return false
	state.party.person_ids[slot] = person_id
	return true


## MOD08 ship-loss EN1EA8F/storm EN1EFCA：具名先恢复roster再释放，generic先永久移除。
## 保留具名船长与否由K10决定；这里不能重判肖像或取随机。
func release_weather_ship(ship_uid: int, keep_captain: bool) -> bool:
	var inventory: ShipInventory = ShipRules.inventory(state, ship_uid)
	if inventory == null or descriptor(ship_uid) == null or state.ship(ship_uid) == null:
		return false
	var captain: Person = state.person(inventory.captain_id)
	if captain == null or captain.id == state.player.hero_id:
		return false
	if keep_captain:
		return release_ship(ship_uid)
	var slot: int = state.party.person_ids.find(captain.id)
	var old_post: Person.Post = captain.post
	if slot >= 0:
		state.party.person_ids[slot] = -1
		captain.port_id = -1
		captain.fleet_interaction_eligible = false
	var released: bool = release_ship(ship_uid)
	captain.post = old_post  # 已移出roster；通用release的在册改派不适用于generic。
	return released


## #67批准复用既有载荷公式；活动船顺序与天气前置刷新一致，不取随机。
func refresh_weather_loads() -> void:
	for desc: FleetShip in SupplyRules.active(state):
		var weight: int = data.gun_cargo_weight(desc.cannon_type)
		if weight >= 0:
			var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
			inventory.load_cache = ShipLoadRules.calculate(inventory, desc, weight)


## MOD08 fleet-strength EN1D40F：K10传已算强度与零耐久门，不在写入接口重算。
func set_weather_strength(value: int, empty: bool) -> bool:
	var fleet: Fleet = state.player_fleet()
	if fleet == null or value < 0 or value > 255:
		Diagnostics.warn(&"fleet.weather_strength_invalid")
		return false
	fleet.strength = value
	if empty:
		fleet.status_condition_0 = false
	return true


## #67批准；MOD08 crew-percentage/crew-arithmetic：伤亡写crew，不触碰健康。
func set_casualty_crew(ship_uid: int, value: int) -> bool:
	var desc: FleetShip = descriptor(ship_uid)
	if desc == null or value < 0 or value > 65535:
		return false
	desc.crew = value
	# RC-280：写完就发事件，界面当场重画舰队栏（以前要等下一张卡才刷新）。
	events.emit(&"fleet.crew_changed", {"ship_uid": ship_uid})
	return true


## MOD08 TYPE4/7、gift/water/repair：K10传已计算值，先全部校验再写入。
func apply_world_inventory(ship_uid: int, values: Dictionary) -> bool:
	var inventory: ShipInventory = ShipRules.inventory(state, ship_uid)
	if inventory == null or values.is_empty():
		return false
	for key: String in values:
		if key not in ["crew_health", "food", "water", "materials"] or not values[key] is int:
			return false
		var value: int = values[key]
		if value < 0 or value > (255 if key == "crew_health" else 65535):
			return false
	for key: String in values:
		inventory.set(key, values[key])
	# RC-280：赠礼、补水、修理、海上事件改水粮资材健康后发事件，顶栏当场等于模型。
	events.emit(&"economy.cargo_changed", {"ship_uid": ship_uid})
	return true


## MOD08 TYPE2：保留实例和库存，只清活动/船长并使该人物待命，不能复用release。
func deactivate_event_ship(ship_uid: int) -> bool:
	var desc: FleetShip = descriptor(ship_uid)
	var inventory: ShipInventory = ShipRules.inventory(state, ship_uid)
	if desc == null or inventory == null:
		return false
	var captain: Person = state.person(inventory.captain_id)
	if captain == null or captain.id == state.player.hero_id:
		return false
	desc.activity &= ~1
	inventory.captain_id = -1
	captain.post = Person.Post.UNASSIGNED
	return true


## MOD08 TYPE6：仅清五商品槽；水粮木弹保留，随后由K10请求刷新载荷。
func clear_event_goods(ship_uid: int) -> bool:
	var inventory: ShipInventory = ShipRules.inventory(state, ship_uid)
	if inventory == null:
		return false
	inventory.cargo_goods_ids.fill(-1)
	inventory.cargo_amounts.fill(0)
	return true


## MOD08 TYPE1/9与plunder：字段和值由K10给定，不在K09决定增减或取随机。
func apply_world_person(person_id: int, values: Dictionary) -> bool:
	var person: Person = state.person(person_id)
	if person == null or values.is_empty():
		return false
	for key: String in values:
		if key not in ["courage", "luck", "charm"] or not values[key] is int:
			return false
		var value: int = values[key]
		# #86裁定6209957711 / 中文39D74..39E53：魅力保留BYTE下溢。
		if value < 0 or value > (255 if key == "charm" else 100):
			Diagnostics.warn(&"fleet.world_person_patch_rejected", {"field": key})
			return false
	for key: String in values:
		person.set(key, values[key])
	return true


func commit_world_person(person_id: int, values: Dictionary) -> bool:
	return WorldFleetCommit.person(state, person_id, values)


func commit_world_ship(fleet_uid: int, descriptor_uid: int, values: Dictionary) -> bool:
	return WorldFleetCommit.descriptor(state, fleet_uid, descriptor_uid, values)


func commit_world_admiral(fleet_uid: int, person_id: int) -> bool:
	return WorldFleetCommit.admiral(state, fleet_uid, person_id)


func fill_world_ship(fleet_uid: int, slot: int, template_slot: int, cannon_type: int) -> bool:
	return ShipRules.fill_npc_template(state, data, fleet_uid, slot, template_slot, cannon_type)


func acquire_ship_at(
	type_id: int, slot: int, replace: bool = false, source: StringName = &"shipyard"
) -> int:
	var uid: int = ShipRules.acquire_at(state, data, type_id, slot, replace)
	if uid >= 0:
		_ship_acquired(uid, source)
	return uid


## MOD06 used/new writer，港口计时和付款仍由K08独立提交。
func prepare_ship(ship_uid: int, material: int, durability: int, pending_port: int = -1) -> bool:
	var ship: Ship = state.ship(ship_uid)
	var desc: FleetShip = descriptor(ship_uid)
	var inventory: ShipInventory = ShipRules.inventory(state, ship_uid)
	if ship == null or desc == null or inventory == null:
		return false
	ship.material = material
	desc.durability = IntOps.u8(durability)
	desc.max_durability = IntOps.u8(durability)
	desc.activity = 1 if pending_port < 0 else 2
	inventory.delivery_port_id = pending_port
	return true


func activate_order(ship_uid: int) -> bool:
	var desc: FleetShip = descriptor(ship_uid)
	var inventory: ShipInventory = ShipRules.inventory(state, ship_uid)
	if desc == null or desc.activity != 2 or inventory == null:
		return false
	desc.activity = 1
	inventory.delivery_port_id = -1
	return true


func visit_shipyard(port_id: int) -> UsedShipStock:
	return ShipyardStockRules.visit(state, data, port_id, state.rng.main)


func consume_shipyard_stock(stock: UsedShipStock, index: int) -> void:
	if state.used_ship_stock.has(stock) and index >= 0 and index < stock.ship_type_ids.size():
		stock.ship_type_ids[index] = -1


func extract_cargo(uid: int) -> ShipCargoPool:
	return ShipCargoPool.read_inventory(ShipRules.inventory(state, uid), false)


func assign_cargo_pool(
	uid: int, pool: ShipCargoPool, aboard: ShipCargoPool, item: ShipCargoAmount, count: int
) -> bool:
	var ship: Ship = state.ship(uid)
	var inventory: ShipInventory = ShipRules.inventory(state, uid)
	var desc: FleetShip = descriptor(uid)
	if desc == null:
		return false
	var weight: int = data.gun_cargo_weight(desc.cannon_type)
	if weight < 0:
		return false  # 缺表不做半次清单写入。
	if (
		ship == null
		or inventory == null
		or not pool.assign(aboard, item, count, ship.cargo_capacity)
	):
		return false
	aboard.write_inventory(inventory)
	inventory.load_cache = ShipLoadRules.calculate(inventory, desc, weight)
	events.emit(&"economy.cargo_changed", {"ship_uid": uid})
	return true


## #317 中文24A51：选行后无论是否成交都把船行写回（水粮按份，个位保留，RC-222）并按5DB1重算载重缓存。
func rewrite_cargo(uid: int, aboard: ShipCargoPool) -> bool:
	var inventory: ShipInventory = ShipRules.inventory(state, uid)
	var desc: FleetShip = descriptor(uid)
	if inventory == null or desc == null:
		return false
	var weight: int = data.gun_cargo_weight(desc.cannon_type)
	if weight < 0:
		return false
	aboard.write_inventory(inventory)
	inventory.load_cache = ShipLoadRules.calculate(inventory, desc, weight)
	events.emit(&"economy.cargo_changed", {"ship_uid": uid})
	return true


## #317 中文2571B/25668：按选定顺序逐位交换当前槽，再压缩。order须是当前活动船槽的排列。
func apply_formation(order: Array[int]) -> bool:
	var original: Array[int] = []
	for desc: FleetShip in SupplyRules.active(state):
		original.append(desc.slot)
	var sorted_order: Array[int] = order.duplicate()
	sorted_order.sort()
	var sorted_original: Array[int] = original.duplicate()
	sorted_original.sort()
	if sorted_order != sorted_original:
		return false
	for pair: Vector2i in FormationRules.swap_plan(original, order):
		ShipSlotRules.swap(state, pair.x, pair.y)
	ShipSlotRules.compact(state)
	events.emit(&"fleet.slots_changed")
	return true


## #317 中文25AE1..25B0F：水、粮食消耗比例各0..100。
func set_rations(water: int, food: int) -> bool:
	if water < 0 or water > 100 or food < 0 or food > 100:
		return false
	state.party.water_percent = water
	state.party.food_percent = food
	events.emit(&"fleet.rations_changed", {"water": water, "food": food})
	return true


## #317 中文25C2A..25C5E：写忠诚与名册槽薪（十金币单位）。
func set_wage(person_id: int, slot: int, wage_tens: int, loyalty: int) -> bool:
	var person: Person = state.person(person_id)
	if (
		person == null
		or slot < 0
		or slot >= state.party.wages_tens.size()
		or wage_tens < 0
		or wage_tens > 255
		or loyalty < 0
		or loyalty > 100
	):
		return false
	person.loyalty = loyalty
	state.party.wages_tens[slot] = wage_tens
	events.emit(&"fleet.wage_changed", {"person_id": person_id, "slot": slot})
	return true


## B06 mode1：容量相等可直接搬，比例/船长/健康/船首像保留目的值。
func transfer_for_delivery(old_uid: int, new_uid: int) -> ShipCargoPool:
	var old: ShipInventory = ShipRules.inventory(state, old_uid)
	var target: ShipInventory = ShipRules.inventory(state, new_uid)
	var previous: FleetShip = descriptor(old_uid)
	var next: FleetShip = descriptor(new_uid)
	var ship: Ship = state.ship(new_uid)
	if old == null or target == null or previous == null or next == null or ship == null:
		return ShipCargoPool.new()
	next.crew = mini(previous.crew, ship.crew_capacity)
	next.cannons = mini(previous.cannons, ship.cannon_capacity)
	next.cannon_type = previous.cannon_type if next.cannons > 0 else 0
	if IntOps.s16(TradeRules.used_space(old)) <= IntOps.s16(ship.cargo_capacity):
		for field: StringName in ShipCargoPool.SUPPLIES:
			target.set(field, old.get(field))
		target.cargo_goods_ids = old.cargo_goods_ids.duplicate()
		target.cargo_amounts = old.cargo_amounts.duplicate()
		return ShipCargoPool.new()
	return extract_cargo(old_uid)


func descriptor(ship_uid: int) -> FleetShip:
	return ShipRules.descriptor(state, ship_uid)


func set_cannon(ship_uid: int, cannon_type: int, count: int) -> bool:
	if not ShipRules.set_cannon(state, ship_uid, cannon_type, count):
		return false
	events.emit(&"fleet.equipment_changed", {"ship_uid": ship_uid})
	return true


func assign_post(person_id: int, post: Person.Post, ship_uid: int = -1) -> bool:
	var changed: bool
	if post == Person.Post.CAPTAIN:
		changed = ShipSlotRules.assign_captain(state, person_id, ship_uid)
	else:
		changed = RosterRules.assign_officer(state, person_id, post)
	if changed:
		events.emit(&"fleet.post_changed", {"id": person_id, "post": post, "ship_uid": ship_uid})
	return changed


func rename_ship(ship_uid: int, ship_name: String) -> bool:
	var ship: Ship = state.ship(ship_uid)
	if ship == null or not ShipRules.valid_name(ship_name):
		return false
	ship.custom_name = ship_name
	events.emit(&"fleet.ship_renamed", {"ship_uid": ship_uid})
	return true


func swap_slots(first: int, second: int) -> bool:
	if not ShipSlotRules.swap(state, first, second):
		return false
	events.emit(&"fleet.slots_changed")
	return true


func compact_slots() -> void:
	ShipSlotRules.compact(state)
	events.emit(&"fleet.slots_changed")


func script_join(person_id: int) -> bool:
	if not ScriptFleetRules.join(state, person_id):
		return false
	events.emit(&"fleet.person_joined", {"id": person_id, "source": "story"})
	return true


func reserve_gift(type_id: int) -> int:
	var uid: int = ScriptFleetRules.reserve(state, data, type_id)
	if uid >= 0:
		events.emit(&"fleet.ship_reserved", {"ship_uid": uid})
	return uid


func activate_gift(ship_name: String, name_text_id: String = "") -> bool:
	var uid: int = ScriptFleetRules.activate(state, ship_name, name_text_id)
	if uid < 0:
		Diagnostics.warn(&"fleet.gift_activation_rejected")
		return false
	_ship_acquired(uid, &"story")
	return true


## MOD07-A:growth-reuse；扩展人物奖励不改变原版main随机序列。
## raised 透传 GrowthRules.add：航海升级后三项增量（入港升级消息用）。
func add_experience(
	person_id: int, kind: StringName, amount: int, raised: Array[int] = []
) -> Array[TextRef]:
	var messages: Array[TextRef] = []
	var rng: GameRng = state.rng.main
	if not data.pool(&"persons", &"original").has(person_id):
		rng = state.rng.ext
		state.rng.persist_ext = true
	var person: Person = state.person(person_id)
	var before: Dictionary = GrowthRules.snapshot(person)
	var gained: int = GrowthRules.add(person, kind, amount, rng, raised)
	if gained > 0:
		# 通知卡片（11-03）：带新等级与各属性增量，界面不必解析对话文字。
		(
			events
			. emit(
				&"fleet.level_up",
				{
					"id": person_id,
					"kind": kind,
					"levels": gained,
					"level": person.nav_level if kind == &"navigation" else person.battle_level,
					"abilities": GrowthRules.raised_since(person, before),
				}
			)
		)
		messages.append(TextRef.ui("fleet.level_up", [person_id, kind, gained]))
	return messages


## #144 中文 MAIN.EXE SHA5854c3fc…：1B326/1B34D，全人物年龄BYTE递增。
## 无随机/事件；年结调度在退休判断前执行本步骤及酒馆递增。
func persons_yearly(_ctx: FlowContext) -> FlowResult:
	PersonAgingRules.yearly(state.persons)
	return FlowResult.make()


## #145 中文2E6D5..2E829：已装备只取下；否则清随身装备并重建三组。
## 异常同组多装备按槽序留最后一件；未知20/40/80位及非随身物原样保留。
func equip_item(item_id: int) -> bool:
	var item: ItemState = ItemUseRules.item_state(state, item_id)
	var definition: ItemDef = data.item(item_id)
	if (
		item == null
		or definition == null
		or not state.party.item_ids.has(item_id)
		or ItemUseRules.equipment_group(definition.category) < 0
	):
		return false
	if item.equipped:
		item.equipped = false
		return true
	var equipped: Array[int] = ItemUseRules.equipment_after_equip(state, data, item_id)
	for id: int in state.party.item_ids:
		var carried: ItemState = ItemUseRules.item_state(state, id)
		if carried != null:
			carried.equipped = equipped.has(id)
	return true


## MOD07-A:payroll；资金经K08写入，不足不部分支付，随后仍更新全部忠诚。
func pay_wages(ctx: FlowContext) -> FlowResult:
	if ctx.services.economy == null:
		_warn_once(&"fleet.payroll_economy_unwired")
		return FlowResult.make()
	var amount: int = WageRules.total(state.party)
	var paid: bool = ctx.services.economy.can_pay(amount)
	if paid and amount > 0:
		ctx.services.economy.add_money(-amount, &"fleet.wages")
	WageRules.apply_personnel(state, paid)
	if amount > 0 and state.world.current_port_id == -1 and state.voyage.anomaly == 0:
		# 契约 29（portrait-callsites.md 1E1B3）：月薪报告由参谋（会计优先）说，1E1CE 关窗。
		DialogPortrait.show_advisor(ctx, DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST)
		await ctx.ui.show_text(TextRef.ui("fleet.payroll", [574 if paid else 572, amount]))
		DialogPortrait.close(ctx)
	return FlowResult.make()


## MOD07:C:daily-health：只执行食水；疾病发生/施效调度属于K10。
func daily_consumption(_rng: GameRng, departure: bool = false) -> Array[TextRef]:
	var messages: Array[TextRef] = []
	if state.world.current_port_id != -1 and not departure:
		return messages
	var on_land: bool = state.voyage.landing_kind != 0
	var had_food: bool = SupplyRules.has_resource(state, &"food")
	var had_water: bool = SupplyRules.has_resource(state, &"water")
	var rations: Dictionary = {
		&"food": state.party.food_percent, &"water": state.party.water_percent
	}
	var days_before: Dictionary = {}
	for kind: StringName in rations:
		var ration: int = rations[kind]
		days_before[kind] = SupplyRules.days_left(state, kind, ration, on_land)
	SupplyRules.consume_resource(state, &"food", state.party.food_percent, on_land)
	SupplyRules.consume_resource(state, &"water", state.party.water_percent, on_land)
	var food_empty: bool = not SupplyRules.has_resource(state, &"food")
	var water_empty: bool = not SupplyRules.has_resource(state, &"water")
	var food_new: bool = had_food and food_empty
	var water_new: bool = had_water and water_empty
	# 英文版此处显示 MESSAGE2.DAT 146..148；中文 MAIN.EXE 日结链 1FEA:9716（水 9348、粮 9401、
	# 鼠患/坏血病 9587、9688 全员丧失）只显示 473/474/442/577，食水耗尽不显示提示，照中文原版。
	# 现代化改动（通知卡片 11-03）：只发事件，由界面给警告——剩余天数降到 SUPPLY_LOW_DAYS 以下时一次，
	# 耗尽时一次。{kind, days, empty}。
	var emptied: Dictionary = {&"food": food_new, &"water": water_new}
	for kind: StringName in rations:
		var ration: int = rations[kind]
		var days: int = SupplyRules.days_left(state, kind, ration, on_land)
		var was: int = days_before[kind]
		var empty: bool = emptied[kind]
		if empty or (days <= SUPPLY_LOW_DAYS and was > SUPPLY_LOW_DAYS):
			events.emit(&"fleet.supplies_low", {"kind": kind, "days": days, "empty": empty})
	return messages


## 周期适配返回FlowResult；食水完成后K10挂点再检查无人，不在此生成疾病。
func run_daily_consumption(ctx: FlowContext) -> FlowResult:
	var owner_services: Services = ctx.services
	var owner_clock: Calendar = state.calendar
	var owner_calendar: CalendarService = owner_services.calendar
	for message: TextRef in daily_consumption(ctx.rng.main):
		await ctx.ui.show_text(message)
		if not _daily_context_owned(ctx, owner_services, owner_clock, owner_calendar):
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	if state.world.current_port_id != -1:
		return FlowResult.make()
	var disease_result: FlowResult = await _run_daily_disease(
		ctx, owner_services, owner_clock, owner_calendar
	)
	if disease_result.kind != FlowResult.Kind.OK:
		return disease_result
	var message_id: int = SupplyRules.end_message(state)
	if message_id != 0:
		await ctx.ui.show_text(TextRef.ui("fleet.crew_empty", [message_id]))
		if not _daily_context_owned(ctx, owner_services, owner_clock, owner_calendar):
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		var ended: FlowResult = FlowResult.make(FlowResult.Kind.GAME_OVER, 0x19)
		ended.data["message"] = message_id
		ended.data["defeat_reason"] = &"supply_crew" if message_id == 442 else &"no_ships"
		return ended
	return FlowResult.make()


func _run_daily_disease(
	ctx: FlowContext,
	owner_services: Services,
	owner_clock: Calendar,
	owner_calendar: CalendarService
) -> FlowResult:
	# MOD08 rats-scurvy：发生判定与施效必须由K10统一排序，已有flag也不能提前R2。
	if ctx.services.world != null and ctx.services.world.has_method("run_daily_disease"):
		var result: FlowResult = await Callable(ctx.services.world, "run_daily_disease").call(ctx)
		if not _daily_context_owned(ctx, owner_services, owner_clock, owner_calendar):
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if result == null:
			Diagnostics.error(&"fleet.invalid_disease_result")
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		if result.kind != FlowResult.Kind.OK:
			return result
	else:
		_warn_once(&"fleet.disease_generation_unwired")
	return FlowResult.make()


func _daily_context_owned(
	ctx: FlowContext,
	owner_services: Services,
	owner_clock: Calendar,
	owner_calendar: CalendarService
) -> bool:
	return (
		ctx.state == state
		and ctx.services == owner_services
		and state.calendar == owner_clock
		and ctx.services.calendar == owner_calendar
	)


func apply_disease(kind: StringName, rng: GameRng) -> void:
	SupplyRules.apply_disease(state, kind, rng)


func adjust_crew_ratio(ship_uid: int, selected: int, direction: int) -> bool:
	var inventory: ShipInventory = ShipRules.inventory(state, ship_uid)
	if inventory == null or not CrewRules.adjust_ratio(inventory, selected, direction):
		return false
	events.emit(&"fleet.crew_changed", {"ship_uid": ship_uid})
	return true


func set_crew_ratio(ship_uid: int, selected: int, target: int) -> bool:
	var inventory: ShipInventory = ShipRules.inventory(state, ship_uid)
	if inventory == null or not CrewRules.set_ratio(inventory, selected, target):
		return false
	events.emit(&"fleet.crew_changed", {"ship_uid": ship_uid})
	return true


func reassign_crew(ship_uid: int, count: int, pool: CrewRules) -> bool:
	var desc: FleetShip = descriptor(ship_uid)
	var inventory: ShipInventory = ShipRules.inventory(state, ship_uid)
	var ship: Ship = state.ship(ship_uid)
	if desc == null or desc.activity != 1 or inventory == null or ship == null:
		return false
	if not pool.assign(desc, inventory, count, ship.crew_capacity):
		return false
	events.emit(&"fleet.crew_changed", {"ship_uid": ship_uid})
	return true


## 人数直接赋值只供已结算的战斗/伤亡结果；有健康混合的招募改派走reassign_crew。
func set_crew(ship_uid: int, sailors: int) -> bool:
	var desc: FleetShip = descriptor(ship_uid)
	var ship: Ship = state.ship(ship_uid)
	var inventory: ShipInventory = ShipRules.inventory(state, ship_uid)
	if (
		desc == null
		or ship == null
		or inventory == null
		or sailors < 0
		or sailors > ship.crew_capacity
	):
		return false
	desc.crew = sailors
	if sailors == 0:
		inventory.crew_health = 0
	events.emit(&"fleet.crew_changed", {"ship_uid": ship_uid})
	return true


func _warn_once(code: StringName) -> void:
	if not _warned.has(code):
		Diagnostics.warn(code)
		_warned[code] = true


## MOD06:SHIPYARD:repair经K09写船；只补当前耐久、舵帆，不改变最大耐久。
func repair_full(ship_uid: int) -> bool:
	var ship: Ship = state.ship(ship_uid)
	var desc: FleetShip = descriptor(ship_uid)
	if ship == null or desc == null:
		return false
	var definition: ShipTypeDef = data.ship_type(ship.type_id)
	if definition == null:
		return false
	desc.durability = desc.max_durability
	desc.rudder = definition.base_rudder
	desc.sails = definition.base_sails
	events.emit(&"fleet.equipment_changed", {"ship_uid": ship_uid})
	return true


func set_figurehead(ship_uid: int, kind: int) -> bool:
	var inventory: ShipInventory = ShipRules.inventory(state, ship_uid)
	if inventory == null or kind < 1 or kind > 10:
		return false
	inventory.figurehead = kind
	events.emit(&"fleet.equipment_changed", {"ship_uid": ship_uid})
	return true


## MOD06:SHIPYARD:capacity；所有输入确认且未超载才一次写舱室，付款归K08。
func remodel_capacity(ship_uid: int, crew_capacity: int, gun_capacity: int) -> bool:
	var ship: Ship = state.ship(ship_uid)
	var desc: FleetShip = descriptor(ship_uid)
	var inventory: ShipInventory = ShipRules.inventory(state, ship_uid)
	if ship == null or desc == null or inventory == null:
		return false
	var definition: ShipTypeDef = data.ship_type(ship.type_id)
	if definition == null:
		return false
	if crew_capacity < definition.min_crew or crew_capacity > definition.max_crew_count():
		return false
	if gun_capacity < 0 or gun_capacity > definition.cannon_slots:
		return false
	var capacity: int = IntOps.u16(definition.capacity - crew_capacity - gun_capacity)
	if IntOps.s16(TradeRules.used_space(inventory)) > IntOps.s16(capacity):
		return false
	ship.crew_capacity = IntOps.u16(crew_capacity)
	ship.cannon_capacity = IntOps.u8(gun_capacity)
	ship.cargo_capacity = capacity
	desc.crew = mini(desc.crew, crew_capacity)
	desc.cannons = mini(desc.cannons, gun_capacity)
	events.emit(&"fleet.equipment_changed", {"ship_uid": ship_uid})
	return true


## #67 comment6205942085：K08先报价，本入口只校验并写水粮木弹；无资金随机。
func set_supply(uid: int, kind: StringName, value: int) -> bool:
	var inventory: ShipInventory = ShipRules.inventory(state, uid)
	var desc: FleetShip = descriptor(uid)
	if inventory == null or desc == null or desc.activity != 1 or value < 0 or value > 65535:
		return false
	if (
		not state.player_fleet().ships.has(desc)
		or kind not in [&"water", &"food", &"materials", &"ammunition"]
	):
		return false
	var ship: Ship = state.ship(uid)
	if ship == null:
		return false
	var old: int = inventory.get(kind)
	var unit: int = 10 if kind in [&"water", &"food"] else 1
	var used: int = TradeRules.used_space(inventory)
	used += IntOps.div_trunc(value, unit) - IntOps.div_trunc(old, unit)
	if value > old and used > ship.cargo_capacity:
		return false
	inventory.set(kind, value)
	refresh_weather_loads()
	return true


## #67批准：三个寄泊入口保留身份与货舱，不分配/释放船实例。
func moor_store(uid: int, port_id: int) -> bool:
	return MoorRules.store(state, uid, port_id)


func moor_restore(uid: int, port_id: int) -> bool:
	return MoorRules.restore(state, uid, port_id)


func moor_exchange(uid: int, parked_uid: int, port_id: int) -> bool:
	return MoorRules.exchange(state, uid, parked_uid, port_id)


## #98 / FL-5：只读汇总，不抽随机、不刷新或写入货舱缓存。
func get_fleet_summary() -> FleetSummary:
	_warn_once(&"fleet.summary_battles_research_pending")
	return SummaryRules.evaluate(state, data)


## #106 中文1BB5F..1BB68，人物+23一次R101；调用顺序由应用层保持。
func initialize_new_game_luck(rng: GameRng) -> void:
	var hero: Person = state.person(state.player.hero_id)
	if hero != null:
		hero.luck = rng.roll(101, &"app.new_game.luck")


## #106 中文1B6B7/1B706，单字段提交与两字段恢复共用有界写入。
func set_new_game_names(first: String, last: String) -> void:
	var hero: Person = state.person(state.player.hero_id)
	if hero == null or first.length() > 6 or last.length() > 6:
		return
	for character: String in first + last:
		var code: int = character.unicode_at(0)
		if code < 32 or (code >= 127 and code <= 159):
			return
	hero.custom_first_name = first
	hero.custom_last_name = last
	# 单串仅兼容既有显示；原名未覆盖部分仍由Text ID解析，不猜字间空格。
	if first.is_empty() and last.is_empty():
		hero.custom_name = ""
	else:
		hero.custom_name = (
			(first if not first.is_empty() else data.original_name(hero.first_name_text_id))
			+ (last if not last.is_empty() else data.original_name(hero.last_name_text_id))
		)


## #143/#146 中文17F8C..17FBA：主角第一，其后名册非FF项；不按职位筛选。
func list_information_people() -> Array[int]:
	var result: Array[int] = []
	if state.person(state.player.hero_id) != null:
		result.append(state.player.hero_id)
	for id: int in state.party.person_ids:
		if id != -1 and state.person(id) != null:
			result.append(id)
	return result


## #143 中文213A3..21851/AF36/AF8B：己船字段，只读、不刷新load_cache。
func get_ship_info(ship_uid: int) -> Dictionary:
	return InformationProjection.ship(self, ship_uid)


## #143 中文21A39..21E10：own对应原BX=1/0；不按现代面板扩字段。
func get_person_info(person_id: int, own: bool = true) -> Dictionary:
	return InformationProjection.person(self, person_id, own)


## #143 中文21F6C..22044：单船有效货槽；空货舱不构造虚假提示。
func get_cargo_info(ship_uid: int) -> Dictionary:
	return InformationProjection.cargo(self, ship_uid)


## #143 中文21E11..21F6B：主公金钱、三名望及六国贡献度。
func get_lord_info() -> Dictionary:
	return InformationProjection.lord(self)


## #143/#146 中文222E8..22806：六项汇总，敌队采用原25/50默认分工。
func get_fleet_info(fleet_uid: int) -> Dictionary:
	return InformationProjection.fleet(self, fleet_uid)


## #143/#146：两个信息入口共用只读面板投影；不产生等待或业务写入。
func build_information_panel(id: StringName, info: Dictionary) -> InfoPanelSpec:
	var valid: bool = info.get("valid", false)
	if not valid:
		return null
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = id
	spec.title = info.get("title")
	spec.person = info.get("person")
	spec.picture = info.get("picture", &"")
	var fields: Array = info.get("fields", [])
	spec.fields.assign(fields)
	return spec
