# MOD08中文1D2D0..1D438：a/b有向原位更新；高标志保留，分派比较整个BYTE。
class_name NationDiplomacy
extends RefCounted


static func flags(nation: NationState, other: int) -> int:
	return (
		nation.relation_modes[other]
		| (32 if nation.allied[other] else 0)
		| (16 if nation.blockaded[other] else 0)
		| (64 if nation.relation_condition_64[other] else 0)
		| (128 if nation.relation_condition_128[other] else 0)
	)


static func run(ctx: FlowContext, world: WorldService, rng: GameRng = null) -> void:
	if rng == null:
		rng = ctx.rng.main
	if ctx.services.economy == null:
		world.warn_once(&"world.relations_economy_missing")
		return
	for a: int in range(NationDomain.KINGDOMS):
		var left: NationState = BattleWorldCommit.nation(ctx.state, a)
		if left == null:
			continue
		for b: int in range(NationDomain.KINGDOMS):
			var right: NationState = BattleWorldCommit.nation(ctx.state, b)
			if right == null:
				continue
			if a == b:
				left.relation_modes[b] = 0
				left.allied[b] = false
				left.blockaded[b] = false
				left.relation_condition_64[b] = false
				left.relation_condition_128[b] = false
				continue
			var mode: int = NationMath.classify(
				left.guild_profit, right.guild_profit, left.relations[b], flags(left, b), rng
			)
			if mode < 0:
				continue
			left.relation_modes[b] = mode
			match flags(left, b):
				1:
					var value: int = IntOps.u8(
						right.relations[a] + rng.roll(5, &"world.relation.improve") + 3
					)
					left.relations[b] = value
					right.relations[a] = value
				4:
					var other: int = IntOps.s16(right.guild_profit)
					var threshold: int = (
						50
						if other == 0
						else mini(
							50,
							IntOps.u16(IntOps.div_trunc(10 * IntOps.s16(left.guild_profit), other))
						)
					)
					if rng.roll(50, &"world.relation.transfer") < threshold:
						transfer(ctx, world, left, right, rng)


static func transfer(
	ctx: FlowContext,
	world: WorldService,
	left: NationState,
	right: NationState,
	rng: GameRng = null
) -> bool:
	if rng == null:
		rng = ctx.rng.main
	var ports: Array[int] = NationDomain.ports(ctx.data)
	ports.reverse()
	for identifier: int in ports:
		if world.get_port_owner(identifier) != right.id or identifier == right.capital_port_id:
			continue
		var port: PortState = ctx.state.port(identifier)
		if port == null:
			continue
		var support: Array[int] = port.support.duplicate()
		support[left.id] = 80 + rng.roll(10, &"world.relation.port_support")
		# 中文直接地理low3写回，不经过午夜置selected附带行为。
		var location: PortLocation = NationDomain.location(ctx.state, identifier)
		if (
			location == null
			or not ctx.services.economy.apply_world_port(identifier, {"support": support})
		):
			Diagnostics.warn(&"world.port_transfer_rejected")
			return false
		var previous: int = location.nation_id
		location.nation_id = left.id
		left.event_port_ids[left.id] = NationDomain.ordinal(ctx.data, identifier)
		ctx.events.emit(
			&"world.port_owner_changed",
			{
				"port": identifier,
				"nation": left.id,
				"previous": previous,
				"ally": left.id == NationDomain.hero_nation(ctx.state),
				"cause": &"diplomacy"
			}
		)
		return true
	return false
