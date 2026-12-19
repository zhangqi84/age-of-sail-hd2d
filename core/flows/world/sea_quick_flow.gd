# 需求：TIME-7、FLEET-4（海上侦察、交涉与战斗）   验收：ACC-M05-NAV
# A2 海上 08：点船快捷环的入口（还原计划第 4 节入口 2）——目标已由玩家点选，跳过名单，
# 其余步骤、文字、确认与取随机同“指令”菜单的侦察（250AE）、交涉（25327）、战斗（1626B 起）。
class_name SeaQuickFlow
extends RefCounted

enum Kind { SCOUT, NEGOTIATE, ATTACK }

const KINDS: int = 4
## 环上置灰的原因：夜间不能开战（781）、不在 5×5 范围内（交涉、战斗同一候选范围 1819C）。
const NIGHT: StringName = &"night"
const DOCKED: StringName = &"docked"
const FAR: StringName = &"far"


static func docked(fleet: Fleet, map: WorldMapDef) -> bool:
	if fleet.status_condition_4:
		return true
	var tile: int = map.tile(NpcRules.position(fleet)) if map != null else -1
	return tile >= 0x74 and tile <= 0x7b


## 航行输入的 value：舰队 uid 与动作合成一个数。
static func encode(fleet_uid: int, kind: Kind) -> int:
	return fleet_uid * KINDS + kind


## 这支舰队现在能不能做这件事：能为空，不能给原因键。舰队不在或是自己时都不能（FAR）。
static func blocked(
	state: GameState, fleet_uid: int, kind: Kind, map: WorldMapDef = null
) -> StringName:
	var fleet: Fleet = state.fleet(fleet_uid)
	if fleet == null or fleet == state.player_fleet() or state.person(fleet.admiral_id) == null:
		return FAR
	if kind == Kind.SCOUT:
		return &""
	if docked(fleet, map):
		return DOCKED
	if kind == Kind.ATTACK and not SeaAttackRules.daytime(state.calendar):
		return NIGHT
	return &"" if fleet in SeaAttackRules.candidates(state) else FAR


static func run(ctx: FlowContext, value: int) -> FlowResult:
	var owner: GameState = ctx.state
	var kind: Kind = posmod(value, KINDS) as Kind
	var uid: int = IntOps.div_trunc(value, KINDS)
	if blocked(owner, uid, kind, ctx.data.world_map()) != &"":
		return FlowResult.make()
	var fleet: Fleet = owner.fleet(uid)
	var result: FlowResult = FlowResult.make()
	match kind:
		Kind.SCOUT:
			await SeaScoutFlow.inspect(ctx, fleet)
		Kind.NEGOTIATE:
			result = await SeaNegotiateFlow.talk(ctx, fleet)
		Kind.ATTACK:
			result = await SeaAttackFlow.engage(ctx, fleet)
	if ctx.state != owner:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	return result
