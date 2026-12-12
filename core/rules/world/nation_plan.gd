# MOD08中文1CE19..1D1BC：依次目标、策略、目的港；目的港无候选才换临时策略。
class_name NationPlan
extends RefCounted


static func update(state: GameState, data: GameData, rng: GameRng) -> void:
	var fame: HeroFame = NationDomain.fame(state)
	var hero: Person = state.person(state.player.hero_id)
	var profits: Array[int] = []
	for identifier: int in range(NationDomain.KINGDOMS + 1):
		var nation: NationState = NationDomain.nation(state, identifier)
		if nation == null or fame == null or hero == null:
			Diagnostics.warn(&"world.nation_plan_missing")
			return
		profits.append(nation.guild_profit)
	for identifier: int in range(NationDomain.KINGDOMS + 1):
		var nation: NationState = NationDomain.nation(state, identifier)
		nation.target_nation = NationMath.target(nation, profits, fame.relations[identifier], rng)
	for identifier: int in range(NationDomain.KINGDOMS + 1):
		var nation: NationState = NationDomain.nation(state, identifier)
		var target: int = hero.nation_id if nation.target_nation >= 7 else nation.target_nation
		if target < 0 or target >= profits.size():
			# TODO(needs-research): 损坏的主角国籍会原码越界；不夹成普通国家。
			Diagnostics.warn(&"world.nation_target_outside")
			continue
		nation.strategy_mode = NationMath.strategy(nation, profits[target], rng)
	for identifier: int in range(NationDomain.KINGDOMS):
		var nation: NationState = NationDomain.nation(state, identifier)
		var selected: int = destination(state, data, nation, rng)
		if selected >= 0:
			nation.merchant_port_id = selected


static func destination(state: GameState, data: GameData, nation: NationState, rng: GameRng) -> int:
	var mode: int = nation.strategy_mode
	if mode < 0 or mode > 6:
		Diagnostics.warn(&"world.destination_mode_outside", {"mode": mode})
		return -1
	var candidates: Array[int] = []
	var tried: Array[int] = []
	while candidates.is_empty():
		if tried.has(mode):
			# TODO(needs-research): 缺普通港的坏包避免死循环；正常75..92总有候选。
			Diagnostics.warn(&"world.destination_no_ports")
			return -1
		tried.append(mode)
		candidates = eligible_ports(state, data, nation, mode)
		if candidates.is_empty():
			mode = 1 if mode in [0, 6] else (2 if mode == 1 else 0)
	while true:
		for identifier: int in candidates:
			if rng.roll(5, &"world.nation.destination") == 0:
				return identifier
	return -1


static func eligible_ports(
	state: GameState, data: GameData, nation: NationState, mode: int
) -> Array[int]:
	var result: Array[int] = []
	var owner: int = NationDomain.PIRATES
	if mode == 1:
		owner = nation.id
	elif mode == 3 or mode in [4, 5]:
		owner = nation.target_nation if mode in [4, 5] else 7
		if owner >= 7:
			var hero: Person = state.person(state.player.hero_id)
			if hero == null:
				return result
			owner = (hero.nation_id & 7) if mode == 3 else hero.nation_id
	var country: NationState = NationDomain.nation(state, owner)
	for identifier: int in NationDomain.ports(data):
		var ordinal: int = NationDomain.ordinal(data, identifier)
		if mode == 2:
			if ordinal >= 75 and ordinal <= 92:
				result.append(identifier)
			continue
		var location: PortLocation = NationDomain.location(state, identifier)
		if location == null or location.nation_id != owner:
			continue
		if mode not in [0, 6] and (country == null or identifier == country.capital_port_id):
			continue
		result.append(identifier)
	return result
