# 中文1E816..1E917午夜归属与恢复；1CBE8..1CC80月度港口经济。
# K10写地理状态，K08提交经济字段；不同港及不同步骤不做整体回滚。
class_name NationCalendarFlow
extends RefCounted


static func daily(ctx: FlowContext, world: WorldService) -> FlowResult:
	if ctx.services.economy == null:
		world.warn_once(&"world.ports_economy_missing")
		return FlowResult.make()
	# 按原顺序结算。只在当前行的 ID 也匹配时直取，乱序或缺行仍按 ID 查找。
	var ids: Array[int] = NationDomain.ports(ctx.data)
	var state: GameState = ctx.state
	for i: int in ids.size():
		var identifier: int = ids[i]
		var port: PortState = state.ports[i] if i < state.ports.size() else null
		if port == null or port.id != identifier:
			port = state.port(identifier)
		var location: PortLocation = (
			state.port_locations[i] if i < state.port_locations.size() else null
		)
		if location == null or location.id != identifier:
			location = NationDomain.location(state, identifier)
		if port == null or location == null:
			continue
		for country: int in range(NationDomain.KINGDOMS):
			if port.support[country] >= 75 and location.nation_id != country:
				world.set_port_owner(identifier, country, &"daily.support")
			elif port.support[country] < 75 and location.nation_id == country:
				world.set_port_owner(identifier, NationDomain.PIRATES, &"daily.support")
			if ctx.state != world.state or ctx.services.world != world:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		var values: Dictionary = {}
		if location.selected and port.commerce >= 150:
			location.selected = false
			var rates: Array[int] = port.market_rates.duplicate()
			for category: int in rates.size():
				rates[category] = IntOps.u8(
					(
						rates[category]
						+ mini(
							IntOps.u16(100 - rates[category]),
							ctx.rng.main.roll(5, &"world.port.recovered_rate") + 10
						)
					)
				)
			values["market_rates"] = rates
		if port.order_days != 255:
			values["order_days"] = port.order_days - mini(port.order_days, 1)
		if not values.is_empty():
			ctx.services.economy.apply_world_port(identifier, values)
	return FlowResult.make()


static func monthly(ctx: FlowContext, world: WorldService) -> FlowResult:
	if ctx.services.economy == null:
		world.warn_once(&"world.ports_economy_missing")
		return FlowResult.make()
	for identifier: int in NationDomain.ports(ctx.data):
		var port: PortState = ctx.state.port(identifier)
		if port != null:
			ctx.services.economy.apply_world_port(
				identifier, NationCalendarRules.monthly_port(port, ctx.rng.main)
			)
	return FlowResult.make()
