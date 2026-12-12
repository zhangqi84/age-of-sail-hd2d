# 中文2F99B：次数/容量/船长/同港订单门→预留pending→扣次数→命名。
# 命名取消重试而非退款/撤销；读档中断保留旧档订单，不触碰新状态；OK(uid)。
class_name PalaceShipFlow
extends RefCounted


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	var world: WorldService = ctx.services.world
	var nation: NationState = world.palace_nation(port_id)
	if nation == null:
		await d.show(461)
		return d.result()
	match blocked(ctx, nation, port_id):
		&"none", &"pending":
			await d.show(461)
			return d.result()
		&"no_room":
			await d.show(531)
			return d.result()
		&"no_captain":
			await d.show(532)
			return d.result()
	var definition: ShipTypeDef = ctx.data.ship_type(nation.aid_ship_type_id)
	var slot: int = _free_slot(ctx)
	# 中文2FA26..2FA44：464只带船型名；显示等待先于预留和次数扣减。
	if not await d.show(464, [TextRef.of(StringName(definition.name_text_id))]):
		return d.result()
	var uid: int = ctx.services.fleet.acquire_ship_at(definition.id, slot, false, &"palace")
	# acquire同步发布事件；订阅者可能已读入新档，后续写回必须仍属于旧会话。
	if not d.valid():
		return d.result()
	if uid < 0:
		return d.result(true)
	if not ctx.services.fleet.prepare_ship(
		uid, definition.template_material, definition.base_durability, port_id
	):
		Diagnostics.warn(&"economy.palace_ship_prepare_failed")
		return d.result(true)
	ctx.services.economy.set_order_days(port_id, 0)
	world.consume_palace_ship(nation.id)
	# A3 ⑥ 王-13：船交付后、命名之前出船舶援助卡（结果展示，不加确认）。
	await PalaceAidCard.present(d, PalaceAidCard.ship(definition))
	if not d.valid():
		return d.result()
	# RC-353（DEC-SHIP-NAME-DEFAULT，同 RC-305 俘获船与购船）：命名框预填船型默认名；没改就确认（空提交）
	# 或“返回”即沿用默认名放行，custom_name 不写。原版中文 555 强制命名重问，只用鼠标出不去（只剩无预填名时保留）。
	var initial: TextRef = RenameShipFlow.current_name(ctx.state.ship(uid), ctx.data)
	while d.valid():
		var answer: Choice = await ctx.ui.input_name(
			FacilityText.message(555), ShipRules.NAME_CELLS, initial
		)
		if not d.valid():
			return d.result()
		var keep_default: bool = (
			initial != null
			and (
				answer.cancelled
				or (answer.value == RenameShipFlow.EMPTY_SUBMIT and answer.text.is_empty())
			)
		)
		if (
			keep_default
			or (not answer.cancelled and ctx.services.fleet.rename_ship(uid, answer.text))
		):
			if not await d.show(552) or not await d.show(463):
				return d.result()
			var result: FlowResult = d.result()
			result.value = uid
			return result
	return d.result()


## 领赠船的门（原版顺序）：&"none" 没有赠船（461）、&"no_room" 船位或实例满（531）、&"no_captain" 没有空闲船长（532）、
## &"pending" 本港已有待交付的船（461）、&"" 可领。
static func blocked(ctx: FlowContext, nation: NationState, port_id: int) -> StringName:
	if nation.aid_ship_count == 0:
		return &"none"
	if (
		ctx.data.ship_type(nation.aid_ship_type_id) == null
		or ShipRules.free_instance(ctx.state) < 0
		or ShipRules.free_current(ctx.state.player_fleet()) < 0
	):
		return &"no_room"
	if ShipyardPurchaseGate.idle_captain(ctx.state) < 0:
		return &"no_captain"
	for inventory: ShipInventory in ctx.state.inventories:
		if inventory.delivery_port_id == port_id:
			return &"pending"
	if _free_slot(ctx) < 0:
		return &"no_room"
	return &""


static func _free_slot(ctx: FlowContext) -> int:
	for index: int in range(ShipRules.ACTIVE_CAPACITY, ShipRules.INSTANCE_CAPACITY):
		var desc: FleetShip = ShipSlotRules.at_slot(ctx.state, index)
		if desc == null or desc.activity not in [1, 2]:
			return index
	return -1
