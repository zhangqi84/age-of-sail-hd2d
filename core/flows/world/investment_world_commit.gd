# MOD06 FACILITY00/02共享控制国/奖励：EN32783..3298E；contracts.json。
# TODO(needs-research): 中文入口锚点未唯一命中，公式与提交顺序复用已核DOS合同。
class_name InvestmentWorldCommit
extends RefCounted


static func apply(state: GameState, events: EventBus, port_id: int, controller: int) -> bool:
	var location: PortLocation = NationDomain.location(state, port_id)
	var port: PortState = state.port(port_id)
	var hero: Person = state.person(state.player.hero_id)
	var fame: HeroFame = BattleWorldCommit.fame(state)
	if location == null or port == null or hero == null or fame == null:
		return false
	if controller < 0 or controller > NationDomain.PIRATES:
		return false
	var home: int = hero.nation_id
	if home < 0 or home > NationDomain.PIRATES or fame.relations.size() < 6:
		return false
	var old: int = location.nation_id
	location.nation_id = controller
	# PortLocation各显示标志独立字段；保留原packed BYTE的高位语义。
	if old != home and controller == home:
		var trade_before: int = fame.trade
		fame.trade = IntOps.u16(
			fame.trade + InvestmentRules.reward(fame.trade, port.commerce, port.industry)
		)
		FameEvents.emit(events, &"trade", trade_before, fame.trade, &"investment")
		if home < fame.relations.size():
			fame.relations[home] = mini(200, fame.relations[home] + 5)
		if old >= 0 and old < fame.relations.size():
			fame.relations[old] = maxi(0, fame.relations[old] - 5)
	if old != controller:
		(
			events
			. emit(
				&"world.port_owner_changed",
				{
					"port": port_id,
					"nation": controller,
					"previous": old,
					"ally": controller == home,
					"cause": &"investment",
				}
			)
		)
	return true
