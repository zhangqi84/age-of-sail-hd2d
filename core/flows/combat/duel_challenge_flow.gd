# #82 中文FDEF/13B5E：主动对面两head；敌方自身head且目标玩家fleet head。
# 接受（包括20交换超时）返回true，调用方跳过普通接舷；失败不消耗引擎随机。
class_name DuelChallengeFlow
extends RefCounted


static func attempt(
	session: BattleSession, unit: BattleUnit, target: BattleUnit, player_command: bool = false
) -> bool:
	if not session.services.combat is CombatService:
		session.warn_once(&"combat.duel_unwired")
		return false
	var own: BattleSide = session.battle.sides[unit.side]
	var other: BattleSide = session.battle.sides[target.side]
	var hero: Person = session.state.person(session.state.player.hero_id)
	var enemy: Person = session.state.person(unit.captain_id)
	if hero == null or enemy == null:
		return false
	# 中文1005B仅玩家指令链；13B5E的玩家僚舰AI不能进入此门。
	var active: bool = (
		player_command and own.is_player and not own.units.is_empty() and own.units[0] == unit
	)
	if active:
		if other.units.is_empty() or other.units[0] != target or unit.side % 2 == target.side % 2:
			return false
		# A2 第 13、14 帧（用户 11-11 选 B）：HD 皮肤改用单挑卡，作答与取随机照旧。
		var foe: Person = session.state.person(target.captain_id)
		var card: DuelChallengeCard = DuelChallengeCard.offer(hero, foe, unit.crew, target.crew)
		if not await session.confirm_ref(CombatText.message(770), card):
			return false
		if not DuelRules.player_gate(hero, unit.crew, target.crew, session.ctx.rng.main):
			var refused: TextRef = CombatText.message(771)
			await session.message(refused, DuelChallengeCard.blocked(hero, foe, refused))
			return false
	else:
		if (
			own.units.is_empty()
			or own.units[0] != unit
			or other.units.is_empty()
			or other.units[0] != target
			or session.state.player_fleet() == null
			or other.fleet_uid != session.state.player_fleet().uid
		):
			return false
		if not DuelRules.enemy_gate(enemy, hero, target.crew, session.ctx.rng.main):
			return false
	var setup: DuelSetup = DuelSetup.new()
	setup.mode = 1 if active else 0
	setup.naval = true
	setup.battle = session.battle
	setup.target = target
	setup.player_id = unit.captain_id if active else target.captain_id
	setup.opponent_id = target.captain_id if active else unit.captain_id
	# DEC-DUEL-CARDS §11.4：海盗舰队的旗舰（原槽 0）船长是海盗首领。
	var enemy_side: BattleSide = other if active else own
	var enemy_fleet: Fleet = session.state.fleet(enemy_side.fleet_uid)
	setup.pirate_leader = (
		enemy_fleet != null
		and BattleFleetRoles.pirate(enemy_fleet.slot)
		and (target if active else unit).original_slot == 0
	)
	if not active:
		session.battle.duel_balance = IntOps.u8(200 - session.battle.duel_balance)
	var outcome: DuelOutcome = await (session.services.combat as CombatService).run_duel(
		session.ctx, setup
	)
	if not session.owns():
		return true
	session.result = outcome.flow_result
	# 中文13BE9：以返回后的新余额再反向，不恢复调用前旧值。
	if not active:
		session.battle.duel_balance = IntOps.u8(200 - session.battle.duel_balance)
	return true


## 敌方发起的单挑开场（A2 第 15 帧）：原文 MAIN 4747E；HD 皮肤改用单挑卡，只有“应战”。三种单挑规则共用。
static func announce(session: BattleSession, setup: DuelSetup) -> void:
	var ref: TextRef = TextRef.of(&"dos-zh:MAIN.EXE:byte:0004747E")
	var hero: Person = session.state.person(setup.player_id)
	var foe: Person = session.state.person(setup.opponent_id)
	var card: DuelChallengeCard = (
		DuelChallengeCard.challenged(hero, foe) if hero != null and foe != null else null
	)
	await session.message(ref, card)
