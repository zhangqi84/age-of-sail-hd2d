# MOD08:DOS:EXPLORE:RULE:water/treasure/repair：逐船选择，数值取消返回选择器。
class_name LandingSupplyFlow
extends RefCounted


static func water(flow: LandingFlow) -> void:
	var ctx: FlowContext = flow.ctx
	var dialog: WorldDialog = flow.dialog
	var site: DiscoveryState = flow.site
	if site != null and site.excluded and site.discovered and not site.rumor and not site.reported:
		# 中文398E6：宝图处431取道具名（5CDE）。
		var item: ItemDef = ctx.data.item(site.content)
		if await dialog.show(431, [item.name if item != null else ""]):
			if ctx.services.economy == null:
				flow.world.warn_once(&"world.treasure_economy_unwired")
				return
			ctx.services.economy.replace_treasure_map(site.content)
			site.reported = true
		return
	if flow.water_kind == 0 and not await dialog.confirm(424):
		return
	if not flow.spring:
		await dialog.show(425)
		return
	if not await dialog.show(426):
		return
	# A2 海上 19（主导 11-21 批，便利功能）：记住本次登陆已找到泉水，菜单此后多一个“补水”指令。
	flow.spring_found = true
	await refill(flow)


## “补水”指令（A2 海上 19，现代便利功能）：本次登陆已找到泉水后，从菜单直接重开补水表；
## 不再重弹 424–426，逐船取水与数值同“搜索”找到泉水后的那段，不改数值、不取随机。
static func refill(flow: LandingFlow) -> void:
	var ctx: FlowContext = flow.ctx
	var dialog: WorldDialog = flow.dialog
	while dialog.valid():
		# A2 海上 19：补水表要各船现有淡水与空位，选船前先报一次。
		ctx.services.fleet.refresh_weather_loads()
		SeaLandingCue.water(ctx)
		var selected: Choice = await dialog.choose(&"world.water.ship", WorldCargoFlow.ships(ctx))
		if selected.cancelled:
			return
		var ship: Ship = ctx.state.ship(selected.value)
		var inventory: ShipInventory = ShipRules.inventory(ctx.state, selected.value)
		var desc: FleetShip = ctx.services.fleet.descriptor(selected.value)
		if ship == null or inventory == null or desc == null or desc.activity != 1:
			continue
		ctx.services.fleet.refresh_weather_loads()
		var space: int = IntOps.u16(ship.cargo_capacity - inventory.load_cache)
		if space == 0:
			await dialog.show(422)
			continue
		# 补水表在一张表里定好各船数量，随选船一起交回（Choice.text 为数量）；没给就照旧另问数量。
		var count: Choice = Choice.answer(selected.text.to_int())
		if not selected.text.is_valid_int():
			count = await dialog.number(423, space, [InformationText.ship_name(ship), space])
		if not count.cancelled and count.value >= 0 and count.value <= space:
			ctx.services.fleet.apply_world_inventory(
				ship.uid, {"water": ExploreRules.water_after(inventory.water, count.value)}
			)
			ctx.services.fleet.refresh_weather_loads()


static func repair(flow: LandingFlow) -> void:
	var ctx: FlowContext = flow.ctx
	var dialog: WorldDialog = flow.dialog
	while dialog.valid():
		var selected: Choice = await dialog.choose(&"world.repair.ship", WorldCargoFlow.ships(ctx))
		if selected.cancelled:
			if dialog.valid():
				ctx.services.fleet.refresh_weather_loads()
				WorldWeatherFlow.refresh_strength(ctx)
			return
		var desc: FleetShip = ctx.services.fleet.descriptor(selected.value)
		var ship: Ship = ctx.state.ship(selected.value)
		if desc == null or ship == null or desc.activity != 1:
			continue
		var model: ShipTypeDef = ctx.data.ship_type(ship.type_id)
		if model == null:
			continue
		var targets: Array[int] = [desc.max_durability, model.base_rudder, model.base_sails]
		var values: Array[int] = [desc.durability, desc.rudder, desc.sails]
		if values == targets:
			await dialog.show(418)
			continue
		var materials: int = total_materials(ctx)
		if materials == 0:
			await dialog.show(419)
			continue
		var options: Array[MenuOption] = []
		for index: int in 3:
			options.append(MenuOption.make(index, TextRef.ui("world.repair.component", [index])))
		var parts: MenuSpec = MenuSpec.make(&"world.repair.component", options)
		parts.context["ship_uid"] = ship.uid
		var component: Choice = await ctx.ui.choose(parts)
		if not dialog.valid():
			return
		if component.cancelled or component.value < 0 or component.value >= 3:
			continue
		var index: int = component.value
		var missing: int = targets[index] - values[index]
		if missing == 0:
			await dialog.show(420)
			continue
		var limit: int = ExploreRules.repair_limit(missing, materials)
		var count: Choice = await dialog.number(421, limit, [limit])
		if count.cancelled or count.value < 0 or count.value > limit:
			continue
		take_materials(ctx, count.value)
		var keys: Array[StringName] = [&"durability", &"rudder", &"sails"]
		ctx.services.fleet.apply_ship_condition(
			ship.uid, {keys[index]: mini(targets[index], values[index] + 5 * count.value)}
		)


static func total_materials(ctx: FlowContext) -> int:
	var value: int = 0
	for desc: FleetShip in SupplyRules.active(ctx.state):
		var inventory: ShipInventory = ShipRules.inventory(ctx.state, desc.ship_uid)
		if inventory != null:
			value = IntOps.u16(value + inventory.materials)
	return value


static func take_materials(ctx: FlowContext, amount: int) -> void:
	for desc: FleetShip in SupplyRules.active(ctx.state):
		var inventory: ShipInventory = ShipRules.inventory(ctx.state, desc.ship_uid)
		if inventory != null:
			var count: int = mini(amount, inventory.materials)
			ctx.services.fleet.apply_world_inventory(
				desc.ship_uid, {"materials": inventory.materials - count}
			)
			amount -= count
