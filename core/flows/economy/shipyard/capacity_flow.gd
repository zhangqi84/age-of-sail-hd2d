# MOD06:SHIPYARD:capacity：先报价确认；船员取消返回、炮舱取消回船员、设计拒绝重输。
# 超载直接返回选船且不收费；合法时先提交舱室/裁人数火炮，后扣改装费。
# 新订单调用charge=false：此前付款和默认舱室在取消时保留。
# DEC-REMODEL-PREFILL（RC-083）：两个输入框预填当前值；炮舱缩小会拆掉已装火炮时，确认句前写明拆几门。
# 规则不变：超出的炮照原版丢弃，不退钱。
class_name ShipyardCapacityFlow
extends RefCounted


static func configure(ctx: FlowContext, uid: int, charge: bool) -> bool:
	var ship: Ship = ctx.state.ship(uid)
	if ship == null:
		return false
	var definition: ShipTypeDef = ctx.data.ship_type(ship.type_id)
	if definition == null:
		return false
	var fee: int = definition.base_price_units if charge else 0
	ctx.ui.offer_cabins(_cabins(ctx, uid, ship, definition, charge))
	var card: ConfirmCardSpec = ConfirmCardSpec.quote(ctx.services.economy, "remodel", fee)
	if charge and not await ShipyardUi.confirm(ctx, 274, [fee], null, card):
		return false
	if not ctx.services.economy.can_pay(fee):
		await ShipyardUi.message(ctx, 239)
		return false
	while true:
		var crew: Choice = await ctx.ui.input_number(
			TextRef.ui("shipyard.crew_capacity"),
			definition.min_crew,
			definition.max_crew_count(),
			0,
			clampi(ship.crew_capacity, definition.min_crew, definition.max_crew_count())
		)
		if crew.cancelled:
			return false
		var guns: Choice = await ctx.ui.input_number(
			TextRef.ui("shipyard.gun_capacity"),
			0,
			definition.cannon_slots,
			0,
			clampi(ship.cannon_capacity, 0, definition.cannon_slots)
		)
		if guns.cancelled:
			continue
		if not await ShipyardUi.confirm(
			ctx, 260, [crew.value, guns.value], _removed_note(ctx, uid, guns.value)
		):
			continue
		if not ctx.services.fleet.remodel_capacity(uid, crew.value, guns.value):
			await ShipyardUi.message(ctx, 20)
			return false
		if fee != 0:
			ctx.services.economy.add_money(-fee, &"shipyard.capacity")
		if charge:
			# 用户 11-26 成交卡铺开：改造才出卡（只通知）；订造新船配舱不出。
			ctx.events.emit(
				&"shipyard.cabins_refit", {"name": InformationText.ship_name(ship), "money": fee}
			)
		return true
	return false


## A3 改造舱室一屏（只读）：按这组船员舱、炮舱算出载货量、是否超载、要拆的炮与要裁的水手、改造费与付后现金，
## 与 FleetService.remodel_capacity 同一判定（超载时不能改，规则不变）。charge 为假是新船订单（不收费）。
static func preview(
	ctx: FlowContext, uid: int, crew_capacity: int, gun_capacity: int, charge: bool = true
) -> Dictionary:
	var ship: Ship = ctx.state.ship(uid)
	var desc: FleetShip = ctx.services.fleet.descriptor(uid)
	var inventory: ShipInventory = ShipRules.inventory(ctx.state, uid)
	if ship == null or desc == null or inventory == null:
		return {"valid": false}
	var definition: ShipTypeDef = ctx.data.ship_type(ship.type_id)
	if definition == null:
		return {"valid": false}
	var cargo: int = IntOps.u16(definition.capacity - crew_capacity - gun_capacity)
	var used: int = IntOps.s16(TradeRules.used_space(inventory))
	var fee: int = definition.base_price_units if charge else 0
	var cash: int = IntOps.s32(ctx.services.economy.get_money())
	return {
		"valid": true,
		"min_crew": definition.min_crew,
		"max_crew": definition.max_crew_count(),
		"gun_slots": definition.cannon_slots,
		"crew_capacity": ship.crew_capacity,
		"gun_capacity": ship.cannon_capacity,
		"in_range":
		(
			crew_capacity >= definition.min_crew
			and crew_capacity <= definition.max_crew_count()
			and gun_capacity >= 0
			and gun_capacity <= definition.cannon_slots
		),
		"cargo_capacity": cargo,
		"used_space": used,
		"overload": used > IntOps.s16(cargo),
		"guns_removed": maxi(0, desc.cannons - gun_capacity),
		"crew_dismissed": maxi(0, desc.crew - crew_capacity),
		"fee": fee,
		"cash_after": cash - fee
	}


## 定稿帧 12 改造舱室一屏的说明：范围、预填值与即时预览（同 preview）。
static func _cabins(
	ctx: FlowContext, uid: int, ship: Ship, definition: ShipTypeDef, charge: bool
) -> CabinSpec:
	var spec: CabinSpec = CabinSpec.make_cabins(TextRef.ui("shipyard.cabins.title"))
	spec.ship_type = ship.type_id
	spec.ship_name = TextRef.ui("fleet.ship", [uid])
	# 没取名的船，船名就是船型，标题只写一次。
	if not ship.custom_name.is_empty():
		spec.type_name = TextRef.of(StringName(definition.name_text_id))
	spec.crew_min = definition.min_crew
	spec.crew_max = definition.max_crew_count()
	spec.gun_slots = definition.cannon_slots
	spec.crew = clampi(ship.crew_capacity, spec.crew_min, spec.crew_max)
	spec.guns = clampi(ship.cannon_capacity, 0, spec.gun_slots)
	spec.charge = charge
	spec.preview = func(crew: int, guns: int) -> Dictionary:
		return preview(ctx, uid, crew, guns, charge)
	return spec


## 炮舱改小后装不下的火炮门数（remodel_capacity 按 min 截掉）；不拆炮时为 null。
static func _removed_note(ctx: FlowContext, uid: int, gun_capacity: int) -> TextRef:
	var desc: FleetShip = ctx.services.fleet.descriptor(uid)
	if desc == null or desc.cannons <= gun_capacity:
		return null
	return TextRef.ui("shipyard.guns_removed", [desc.cannons - gun_capacity])
