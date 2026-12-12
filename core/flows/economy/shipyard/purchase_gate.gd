# MOD07 B03/B04：先选当前空槽和首个岗位>=3伙伴，未付款不改任何船/人物。
# 满船或无人走换购；主角船额外确认，取消回选船/退出均无持久副作用。
class_name ShipyardPurchaseGate
extends RefCounted

var slot: int = -1
var old_uid: int = -1
var captain_id: int = -1


static func idle_captain(state: GameState) -> int:
	for identifier: int in state.party.person_ids:
		var person: Person = state.person(identifier)
		if person != null and person.post >= Person.Post.FIRST_MATE:
			return identifier
	return -1


static func current(ctx: FlowContext, force_exchange: bool = false) -> ShipyardPurchaseGate:
	var result: ShipyardPurchaseGate = ShipyardPurchaseGate.new()
	result.captain_id = idle_captain(ctx.state)
	var fleet: Fleet = ctx.state.player_fleet()
	if fleet == null:
		return result
	var free: int = ShipRules.free_current(fleet)
	if result.captain_id >= 0 and free >= 0 and not force_exchange:
		result.slot = free
		return result
	if result.captain_id < 0:
		await ShipyardUi.message(ctx, 166)
	await ShipyardUi.message(ctx, 167)
	while true:
		var choice: Choice = await ShipyardUi.pick_ship(ctx, &"shipyard.exchange")
		if choice.cancelled:
			return result
		# A3 船-02：换购的两次确认用羊皮纸问句卡（同码-03 那套），作答仍是是／否。
		var which: TextRef = TextRef.ui("shipyard.confirm", [201, choice.value])
		if not await ShipyardUi.confirm(
			ctx, 201, [choice.value], null, ConfirmCardSpec.question(which)
		):
			continue
		var inventory: ShipInventory = ctx.services.economy.inventory_for(choice.value)
		if inventory == null:
			continue
		if inventory.captain_id == ctx.state.player.hero_id:
			var swap: TextRef = TextRef.ui("shipyard.exchange_flagship")
			var swap_card: ConfirmCardSpec = ConfirmCardSpec.question(swap)
			# 换掉旗舰不可逆，默认焦点落在“否”。
			swap_card.default_no = true
			var answer: Choice = await ctx.ui.confirm(swap, swap_card)
			if answer.value != 1:
				continue
		result.captain_id = inventory.captain_id
		result.old_uid = choice.value
		result.slot = inventory.slot
		return result
	return result


static func reserve(ctx: FlowContext) -> ShipyardPurchaseGate:
	var result: ShipyardPurchaseGate = ShipyardPurchaseGate.new()
	for slot_index: int in range(ShipRules.ACTIVE_CAPACITY, ShipRules.INSTANCE_CAPACITY):
		var desc: FleetShip = ShipSlotRules.at_slot(ctx.state, slot_index)
		if desc == null or desc.activity not in [1, 2]:
			result.slot = slot_index
			return result
	if ShipRules.free_current(ctx.state.player_fleet()) >= 0:
		await ShipyardUi.message(ctx, 377)
		return result
	return await current(ctx, true)
