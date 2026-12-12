# MOD08中文1F9A8..1FC79：NPC互战，不构造玩家BattleSession、不发UI事件。
# 入口快照预算→目标降序槽/逐沉船战利品→目标退场→反击→攻击者退场→外交。
class_name NpcAutoBattle
extends RefCounted


static func run(
	ctx: FlowContext,
	world: WorldService,
	attacker: Fleet,
	target: Fleet,
	remote: bool = false,
	rng: GameRng = null
) -> void:
	if ctx.services.fleet == null:
		world.warn_once(&"world.npc_auto_writer_missing")
		return
	if rng == null:
		rng = NpcFlow.stream(ctx, attacker)
	var attack_budget: int = IntOps.div_trunc(IntOps.u8(attacker.strength), 10)
	var counter_budget: int = IntOps.div_trunc(IntOps.u8(target.strength), 10)
	var sailor: Person = ctx.state.person(target.admiral_id)
	if sailor == null or ctx.state.calendar.tick < 18 or ctx.state.calendar.tick >= 54:
		return
	if remote and rng.roll(150, &"world.npc.escape") < sailor.seamanship:
		if attacker.objective != 7:
			NpcMissionRules.home(ctx.state, ctx.data, attacker)
		return
	if attacker.objective != 7:
		NpcMissionRules.home(ctx.state, ctx.data, attacker)
	if not NpcRules.eligible_target(target):
		return
	damage(ctx, target, attack_budget, attacker)
	NationRebuild.refresh(target)  # 复用K12 PreBattleRules强度的有符号截断。
	if not target.status_condition_0:
		retire(ctx, target, rng)
		NpcMissionRules.home(ctx.state, ctx.data, attacker)
	damage(ctx, attacker, counter_budget)
	NationRebuild.refresh(attacker)
	if not attacker.status_condition_0:
		retire(ctx, attacker, rng)
	diplomacy(ctx, world, sailor, rng)


static func damage(ctx: FlowContext, fleet: Fleet, budget: int, looter: Fleet = null) -> void:
	for slot: int in range(ShipRules.ACTIVE_CAPACITY - 1, -1, -1):
		var ship: FleetShip = NationDomain.ship_at(fleet, slot)
		if ship == null or ship.activity != 1:
			continue
		if budget < ship.durability:
			ctx.services.fleet.commit_world_ship(
				fleet.uid, ship.uid, {"durability": ship.durability - budget}
			)
			break
		budget = IntOps.u16(budget - ship.durability)
		ctx.services.fleet.commit_world_ship(fleet.uid, ship.uid, {"activity": 0})
		if looter != null:
			loot(looter, fleet)


## 中文1FABD..1FB45：min是无符号WORD；对来源扣足，接收容量不足的余数消失。
static func loot(attacker: Fleet, target: Fleet) -> void:
	var cargo: int = IntOps.div_trunc(IntOps.s16(target.goods_amount), 5)
	target.goods_amount = IntOps.s16(target.goods_amount - cargo)
	attacker.goods_amount = IntOps.s16(
		attacker.goods_amount + mini(IntOps.u16(cargo), IntOps.u16(1000 - attacker.goods_amount))
	)
	attacker.goods_id = target.goods_id
	var money: int = IntOps.div_trunc(IntOps.u16(target.money_hundreds), 5)
	target.money_hundreds = IntOps.u16(target.money_hundreds - money)
	attacker.money_hundreds = IntOps.u16(
		attacker.money_hundreds + mini(money, IntOps.u16(60000 - attacker.money_hundreds))
	)


## 中文1F95A..1F9A8：通用人像短路R10；不释放船实例、不抹残余耐久船员。
static func retire(ctx: FlowContext, fleet: Fleet, rng: GameRng) -> void:
	var person: Person = ctx.state.person(fleet.admiral_id)
	if person == null:
		return
	var patch: Dictionary = {
		"post": "unemployed", "fleet_link": "none", "raw_fleet_index": 255, "fleet_uid": -1
	}
	if (person.portrait_selector & 0xc000) != 0 or rng.roll(10, &"world.npc.retire") == 0:
		patch.port_id = -1
		patch.fleet_interaction_eligible = false
	else:
		patch.port_id = ctx.data.id_of(
			StringName("original:port:%d" % rng.roll(42, &"world.npc.retire_port"))
		)
	ctx.services.fleet.commit_world_person(person.id, patch)
	ctx.services.fleet.commit_world_admiral(fleet.uid, -1)


## 中文1FBCB..1FC79：共享上次分派组a；退场后重读人物，FF/10=25别名下一国+04。
static func diplomacy(ctx: FlowContext, world: WorldService, sailor: Person, rng: GameRng) -> void:
	var a: int = world.last_dispatch_nation
	if a < 0 or a > NationDomain.PIRATES:
		# TODO(needs-research): 原全局初值未核；不能把现代-1回绕成原BYTE255。
		world.warn_once(&"world.npc_diplomacy_context_unknown")
		return
	var fleet: Fleet = ctx.state.fleet(sailor.fleet_uid)
	var raw: int = 255 if sailor.fleet_link == Person.FleetLink.NONE else sailor.raw_fleet_index
	if fleet != null and sailor.fleet_link == Person.FleetLink.FLEET:
		raw = fleet.slot
	var b: int = IntOps.div_trunc(IntOps.u8(raw), NationDomain.FLEETS_PER_NATION)
	if b > NationDomain.PIRATES and b != 25:
		world.warn_once(&"world.npc_diplomacy_target_alias_unknown")
		return
	if a < NationDomain.KINGDOMS:
		var decrease: int = rng.roll(2, &"world.npc.diplomacy") + 2
		if b == 25:
			var next: NationState = BattleWorldCommit.nation(ctx.state, a + 1)
			if next != null:
				var old: int = (
					255
					if next.merchant_port_id == -1
					else NationDomain.ordinal(ctx.data, next.merchant_port_id)
				)
				var new_id: int = ctx.data.id_of(
					StringName("original:port:%d" % maxi(0, old - decrease))
				)
				if new_id >= 0:
					next.merchant_port_id = new_id
				else:
					# TODO(needs-research): 原BYTE别名产生无港号时缺raw表示，保留旧字段并诊断。
					world.warn_once(&"world.npc_diplomacy_port_alias_unmapped")
			return
		var left: NationState = BattleWorldCommit.nation(ctx.state, a)
		left.relations[b] -= mini(left.relations[b], decrease)
		if b < NationDomain.KINGDOMS:
			BattleWorldCommit.nation(ctx.state, b).relations[a] = left.relations[b]
	elif b < NationDomain.KINGDOMS:
		var right: NationState = BattleWorldCommit.nation(ctx.state, b)
		right.relations[a] -= mini(right.relations[a], rng.roll(2, &"world.npc.diplomacy") + 2)
