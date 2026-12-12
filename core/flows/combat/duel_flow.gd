# #82 中文17B98/17C93/17DBA：20交换→海战经验→结果；剧情仅共用20交换。
# DEC-DUEL-CARDS（Q7-B）：玩家默认走 DuelClashFlow；本经典三按钮规则作为开关保留（CombatService.duel_rules = classic）。
# 输入取消重试同一AI，不撤回已交换余额；读档替换立刻退出且不写旧状态。
class_name DuelFlow
extends RefCounted
const MAX_EXCHANGES: int = 20
const MAX_BALANCE: int = 200
const ATTACK_TEXT: Array[int] = [0x473a8, 0x473af, 0x473b6]
const DEFENSE_TEXT: Array[int] = [0x473dc, 0x473e3, 0x473ea]


static func run(
	session: BattleSession,
	setup: DuelSetup,
	player: DuelFighter,
	opponent: DuelFighter,
	outcome: DuelOutcome
) -> DuelOutcome:
	var player_side: int = setup.player_side()
	var fighters: Array[DuelFighter] = []
	fighters.assign([player, opponent] if player_side == 0 else [opponent, player])
	var history: Array[int] = [1, 1]
	if setup.naval and setup.mode == 0:
		await DuelChallengeFlow.announce(session, setup)
	for turn: int in MAX_EXCHANGES:
		if not session.owns() or outcome.balance in [0, MAX_BALANCE]:
			break
		var actor: int = turn & 1
		var enemy_choice: int = DuelRules.ai(opponent, actor != player_side, session.ctx.rng.main)
		var selected: int = await _input(session, actor == player_side)
		if not session.owns():
			break
		var moves: Array[int] = []
		moves.assign([selected, enemy_choice] if player_side == 0 else [enemy_choice, selected])
		for side: int in 2:
			history[side] = IntOps.u8((history[side] << 2) | moves[side])
		var amount: int = DuelRules.damage(
			fighters[actor],
			fighters[1 - actor],
			history[actor] & 3,
			history[1 - actor] & 3,
			(history[actor] >> 2) & 3,
			(history[1 - actor] >> 2) & 3,
			session.ctx.rng.main
		)
		outcome.balance += (
			mini(amount, MAX_BALANCE - outcome.balance)
			if actor == 0
			else -mini(amount, outcome.balance)
		)
		outcome.exchanges += 1
		# 中文17376/174F1：第4帧发音；前3帧由表现回调完成，不在规则层定秒数。
		await AudioCues.combat_phase(
			session.ctx, &"duel_lead_in", {"actor": actor, "actions": moves, "frame_count": 3}
		)
		if not session.owns():
			break
		AudioCues.sfx(session.ctx, 2 if amount == 0 else 3)
		session.ctx.events.emit(
			&"combat.duel_round",
			{
				"exchange": turn,
				"actor": actor,
				"actions": moves,
				"damage": amount,
				"balance": outcome.balance
			}
		)
		# 挡格6帧、命中4帧；第4帧及其后余帧交给同一表现适配。
		await AudioCues.combat_phase(
			session.ctx,
			&"duel_follow_through",
			{"actor": actor, "damage": amount, "frame_count": 3 if amount == 0 else 1}
		)
		if not session.owns():
			break
	await finish(session, setup, opponent, outcome)
	return outcome


## 战后收尾（经典与卡牌规则共用，DEC-DUEL-CARDS §5）：海战经验与成长、结果码 6/7、援军清员、中点布尔。
static func finish(
	session: BattleSession, setup: DuelSetup, opponent: DuelFighter, outcome: DuelOutcome
) -> void:
	if session.owns() and setup.naval:
		await _reward(session, setup.mode, outcome.balance, opponent.person_id)
		if session.owns():
			outcome.result_code = DuelRules.result(outcome.balance, setup.mode, setup.target.role)
			if outcome.result_code != 0:
				setup.battle.result_code = outcome.result_code
			elif (
				setup.mode == 1 and setup.target.role & 0xc0 and outcome.balance in [0, MAX_BALANCE]
			):
				setup.target.crew = 0
				session.persist(setup.target)
	outcome.midpoint_success = outcome.balance > 100 if setup.mode == 1 else outcome.balance < 100
	outcome.flow_result = session.result


static func _input(session: BattleSession, attacks: bool) -> int:
	var spec: DuelInputSpec = DuelInputSpec.new()
	spec.id = &"duel.attack" if attacks else &"duel.defend"
	var offsets: Array[int] = ATTACK_TEXT if attacks else DEFENSE_TEXT
	for index: int in 3:
		spec.options.append(
			MenuOption.make(
				index, TextRef.of(StringName("dos-zh:MAIN.EXE:byte:%08X" % offsets[index]))
			)
		)
	while session.owns():
		var answer: DuelCommand = await session.ctx.ui.duel_input(spec)
		if not session.owns():
			return -1
		if not answer.cancelled and answer.value in [0, 1, 2]:
			return answer.value
	return -1


static func _reward(session: BattleSession, mode: int, balance: int, opponent_id: int) -> void:
	var hero: Person = session.state.person(session.state.player.hero_id)
	var enemy: Person = session.state.person(opponent_id)
	var won: bool = balance == (0 if mode == 0 else MAX_BALANCE)
	var level: int = hero.battle_level
	var messages: Array[TextRef] = session.services.fleet.add_experience(
		hero.id, &"battle", enemy.battle_level * (10 if won else 3)
	)
	if not session.owns():
		return
	# 中文17CF0分支：共享成长非零，或对手剑技不低于主角，才额外两次R3。
	if hero.battle_level > level or enemy.swordplay >= hero.swordplay:
		var sword: int = mini(
			100, hero.swordplay + session.ctx.rng.main.roll(3, &"duel.reward.sword")
		)
		var courage: int = mini(
			100, hero.courage + session.ctx.rng.main.roll(3, &"duel.reward.courage")
		)
		if not session.services.fleet.commit_battle_person(
			hero.id, {"swordplay": sword, "courage": courage}
		):
			session.result = FlowResult.make(FlowResult.Kind.CANCELLED)
			return
	for ref: TextRef in messages:
		if not await session.message(ref):
			return
