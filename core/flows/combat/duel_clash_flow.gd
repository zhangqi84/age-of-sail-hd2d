# DEC-DUEL-CARDS 重做稿（docs/design/duel-cards.md §1、§7、§12）：暗牌交锋流程，与 DuelFlow.run 同签名。
# 每回合三次交锋：对手扣牌并做起手动作 → 玩家扣牌 → 同时亮牌结算。先手权每回合轮流。
# 对外仍是原版余额 0–200（§7 换算）：结果码、奖励、get_duel_balance 照旧；单挑只从主随机流取一次种子。
class_name DuelClashFlow
extends RefCounted

const MAX_BALANCE: int = 200


class Table:
	extends RefCounted
	var catalog: DuelClashCatalog
	var rng: GameRng
	var player: DuelClashSide
	var opponent: DuelClashSide
	var player_side: int = 0
	var round_number: int = 0
	var clash: int = 0
	var max_hp: int = 200


static func run(
	session: BattleSession,
	setup: DuelSetup,
	player: DuelFighter,
	opponent: DuelFighter,
	outcome: DuelOutcome,
	catalog: DuelClashCatalog = null
) -> DuelOutcome:
	var table: Table = open(session, setup, player, opponent, catalog)
	open_hp(table, outcome.balance)
	if setup.naval and setup.mode == 0:
		await DuelChallengeFlow.announce(session, setup)
	var max_rounds: int = table.catalog.int_param("max_rounds")
	# §1 先手权：开局剑术高的一方先拿（相同时玩家先），之后每回合轮流。
	var player_first: bool = table.player.swordplay >= table.opponent.swordplay
	for round_number: int in range(1, max_rounds + 1):
		if not session.owns() or decided(table):
			break
		table.round_number = round_number
		table.player.priority = player_first == (round_number % 2 == 1)
		table.opponent.priority = not table.player.priority
		_begin_round(session, table, outcome)
		for clash: int in table.catalog.int_param("clashes"):
			if not session.owns() or decided(table):
				break
			table.clash = clash
			await _clash(session, table, outcome)
		if not session.owns():
			break
		DuelClashRules.end_round(table.catalog, table.player)
		DuelClashRules.end_round(table.catalog, table.opponent)
		outcome.exchanges = round_number
	await DuelFlow.finish(session, setup, opponent, outcome)
	return outcome


static func open(
	session: BattleSession,
	setup: DuelSetup,
	player: DuelFighter,
	opponent: DuelFighter,
	catalog: DuelClashCatalog = null
) -> Table:
	var table: Table = Table.new()
	table.catalog = catalog if catalog != null else DuelClashCatalog.standard()
	# §4：主随机流只消耗这一次，单挑打几回合都不影响之后的海战、剧情随机序列。
	var card_seed: int = session.ctx.rng.main.roll(0xffff, &"duel.card.seed")
	table.rng = GameRng.create_ext(card_seed * 0x10001 + 1)
	table.player_side = setup.player_side()
	var data: GameData = session.ctx.data
	var player_key: StringName = data.key_of(&"persons", player.person_id)
	var opponent_key: StringName = data.key_of(&"persons", opponent.person_id)
	# §6.2：普通对手的名器只按数值折算；BOSS 按 duel_boss 配。
	var boss_key: StringName = &""
	if setup.pirate_leader:
		boss_key = DuelClashCatalog.PIRATE_LORD
	elif table.catalog.bosses.has(opponent_key):
		boss_key = opponent_key
	table.player = DuelClashRules.build(table.catalog, player, player_key, player.item_keys)
	var none: Array[StringName] = []
	table.opponent = DuelClashRules.build(table.catalog, opponent, opponent_key, none, boss_key)
	DuelClashRules.open(table.catalog, table.player, table.rng)
	DuelClashRules.open(table.catalog, table.opponent, table.rng)
	return table


static func decided(table: Table) -> bool:
	return table.player.hp <= 0 or table.opponent.hp <= 0


## §7：余额（玩家视角 v，100 为均势）换成开局血量：领先的一方满血，落后的一方少掉差值。
## 平常初值 100 即双方满血；海战接舷续用上次余额时照此还原。
static func open_hp(table: Table, balance: int) -> void:
	table.max_hp = table.catalog.int_param("max_hp")
	var lead: int = IntOps.div_trunc((_player_view(table, balance) - 100) * table.max_hp, 100)
	table.player.hp = table.max_hp + mini(lead, 0)
	table.opponent.hp = table.max_hp - maxi(lead, 0)


## 原版余额 → 玩家视角（mode 1 玩家在边 0，余额向 200 走是玩家占优）。
static func _player_view(table: Table, balance: int) -> int:
	return balance if table.player_side == 0 else MAX_BALANCE - balance


## §7：血量 → 原版余额。只有一方清零给端点；否则 100 + 剩血差 × 100 ÷ 血量上限，裁到 1–199（同时清零为 100）。
static func balance_of(table: Table) -> int:
	var mine: int = maxi(table.player.hp, 0)
	var theirs: int = maxi(table.opponent.hp, 0)
	var view: int = 0
	if theirs <= 0 and mine > 0:
		view = MAX_BALANCE
	elif mine > 0 or theirs <= 0:
		view = clampi(
			100 + IntOps.div_trunc((mine - theirs) * 100, table.max_hp), 1, MAX_BALANCE - 1
		)
	return _player_view(table, view)


static func _begin_round(session: BattleSession, table: Table, outcome: DuelOutcome) -> void:
	DuelClashRules.begin_round(table.catalog, table.player, table.rng)
	DuelClashRules.begin_round(table.catalog, table.opponent, table.rng)
	outcome.balance = balance_of(table)
	(
		session
		. ctx
		. events
		. emit(
			&"combat.duel_clash_round",
			{
				"round": table.round_number,
				"player_priority": table.player.priority,
				"player_hp": table.player.hp,
				"opponent_hp": table.opponent.hp,
				"player_block": table.player.block,
				"opponent_block": table.opponent.block,
				"energy": table.player.energy,
				"balance": outcome.balance,
			}
		)
	)


## 一次交锋：双方扣牌 → 同时亮牌结算。
static func _clash(session: BattleSession, table: Table, outcome: DuelOutcome) -> void:
	var catalog: DuelClashCatalog = table.catalog
	var opponent_card: StringName = DuelClashCatalog.PASS
	var player_card: StringName = DuelClashCatalog.PASS
	# 对手有“先看后出”而玩家没有：玩家先扣，对手看了再扣。
	var opponent_peeks: bool = table.opponent.reveal and not table.player.reveal
	if opponent_peeks:
		player_card = await _ask(session, table, outcome, &"", false, DuelClashCatalog.PASS)
		if not session.owns():
			return
		opponent_card = _opponent_choice(table, true, player_card)
		_tell(session, table, opponent_card)
	else:
		opponent_card = _opponent_choice(table, false, DuelClashCatalog.PASS)
		var tell: StringName = _tell(session, table, opponent_card)
		player_card = await _ask(session, table, outcome, tell, table.player.reveal, opponent_card)
		if not session.owns():
			return
	var result: DuelClashRules.Clash = DuelClashRules.resolve(
		catalog, table.player, table.opponent, player_card, opponent_card, table.rng
	)
	table.player.this_round[table.clash] = player_card
	table.opponent.this_round[table.clash] = opponent_card
	outcome.balance = balance_of(table)
	# §9.1 结算演出：逐条明细先发，表现层按条弹字；随后的汇总刷新交锋槽与血条。
	# closeups 按玩家、对手给本次打出的奥义特写键（不是奥义为空），表现层先放特写再弹字。
	var closeups: Array[StringName] = [
		catalog.closeup_of(result.final[0]), catalog.closeup_of(result.final[1])
	]
	(
		session
		. ctx
		. events
		. emit(
			&"combat.duel_clash_steps",
			{
				"round": table.round_number,
				"clash": table.clash,
				"steps": result.steps.duplicate(true),
				"closeups": closeups,
				"final": result.final.duplicate(),
			}
		)
	)
	var report: Dictionary = {
		"round": table.round_number,
		"clash": table.clash,
		"lead": result.lead,
		"picked": result.picked.duplicate(),
		"final": result.final.duplicate(),
		"stolen": result.stolen.duplicate(),
		"predicted": result.predicted.duplicate(),
		"lost": result.lost.duplicate(),
		"player_hp": table.player.hp,
		"opponent_hp": table.opponent.hp,
		"player_block": table.player.block,
		"opponent_block": table.opponent.block,
		"balance": outcome.balance,
	}
	session.ctx.events.emit(&"combat.duel_clash", report)
	# 现有单挑视图按 combat.duel_round 刷新余额与血条。
	(
		session
		. ctx
		. events
		. emit(
			&"combat.duel_round",
			{
				"exchange": (table.round_number - 1) * catalog.int_param("clashes") + table.clash,
				"actor": result.lead,
				"actions": [],
				"damage": result.lost[1],
				"balance": outcome.balance,
				"player_hp": table.player.hp,
				"opponent_hp": table.opponent.hp,
			}
		)
	)
	if result.lost[0] > 0 or result.lost[1] > 0:
		AudioCues.sfx(session.ctx, 3)
	await AudioCues.combat_phase(session.ctx, &"duel_clash", report.duplicate())


static func _opponent_choice(table: Table, knows: bool, known: StringName) -> StringName:
	var card: StringName = DuelClashAi.choose(
		table.catalog,
		table.opponent,
		table.player,
		table.clash,
		table.round_number,
		table.rng,
		knows,
		known
	)
	# 对手出“推演”时总猜攻（§11.3；对手不读玩家）。
	table.opponent.predict_kind = DuelClashCatalog.ATTACK
	return card


## §12：对手扣牌后做起手动作，永远与扣下的牌一致；不消耗随机数。
static func _tell(session: BattleSession, table: Table, card: StringName) -> StringName:
	var kind: StringName = table.catalog.tell_of(card)
	session.ctx.events.emit(
		&"combat.duel_tell", {"round": table.round_number, "clash": table.clash, "kind": kind}
	)
	return kind


## 问玩家扣哪张；出“推演”时再问猜哪类，取消则退回扣牌。
static func _ask(
	session: BattleSession,
	table: Table,
	outcome: DuelOutcome,
	tell: StringName,
	revealed: bool,
	opponent_card: StringName
) -> StringName:
	while session.owns():
		var spec: DuelClashSpec = turn_spec(table, outcome)
		spec.tell = tell
		spec.revealed = revealed
		spec.revealed_card = opponent_card if revealed else &""
		var answer: DuelCommand = await session.ctx.ui.duel_input(spec)
		if not session.owns():
			return DuelClashCatalog.PASS
		if answer == null or answer.cancelled:
			continue
		if answer.action == DuelClashSpec.PASS:
			return DuelClashCatalog.PASS
		if answer.action != DuelClashSpec.PLAY:
			continue
		var index: int = answer.value
		if index < 0 or index >= spec.hand.size() or not spec.playable[index]:
			continue
		var id: StringName = spec.hand[index]
		if table.catalog.card(id).get("predict", false):
			var kind: Variant = await _ask_predict(session, table, outcome, id)
			if kind == null:
				continue
			table.player.predict_kind = kind
		return id
	return DuelClashCatalog.PASS


## 推演四选一（§11.3 Q17 A）。返回猜的类别；取消返回 null。
static func _ask_predict(
	session: BattleSession, table: Table, outcome: DuelOutcome, card: StringName
) -> Variant:
	var spec: DuelClashSpec = turn_spec(table, outcome)
	spec.asking = DuelClashSpec.ASK_PREDICT
	spec.predict_card = card
	while session.owns():
		var answer: DuelCommand = await session.ctx.ui.duel_input(spec)
		if not session.owns() or answer == null or answer.cancelled:
			return null
		if answer.action == DuelClashSpec.PREDICT:
			if answer.value >= 0 and answer.value < DuelClashSpec.PREDICT_KINDS.size():
				return DuelClashSpec.PREDICT_KINDS[answer.value]
	return null


## 当下的扣牌询问（界面与测试都用它预告推进）。
static func turn_spec(table: Table, outcome: DuelOutcome) -> DuelClashSpec:
	var catalog: DuelClashCatalog = table.catalog
	var me: DuelClashSide = table.player
	var foe: DuelClashSide = table.opponent
	var spec: DuelClashSpec = DuelClashSpec.new()
	spec.round_number = table.round_number
	spec.max_rounds = catalog.int_param("max_rounds")
	spec.clash = table.clash
	spec.clashes = catalog.int_param("clashes")
	spec.player_side = table.player_side
	spec.player_priority = me.priority
	spec.hand = me.hand.duplicate()
	for id: StringName in me.hand:
		spec.playable.append(DuelClashRules.playable(catalog, me, id))
		var card: Dictionary = catalog.card(id)
		var hits: int = DuelClashRules.hits_of(catalog, me, id)
		var block: int = card.get("block", 0)
		spec.kinds.append(catalog.kind_of(id))
		spec.costs.append(DuelClashRules.cost_of(catalog, me, id))
		spec.hits.append(hits)
		spec.blocks.append(block)
		spec.ults.append(catalog.is_ult(id))
		spec.damage_first.append(
			DuelClashRules.hit_damage(catalog, me, foe, id, true) if hits > 0 else 0
		)
		spec.damage_rest.append(
			DuelClashRules.hit_damage(catalog, me, foe, id, false) if hits > 1 else 0
		)
	spec.draw_count = me.draw.size()
	spec.discard_count = me.discard.size()
	spec.energy = me.energy
	spec.max_hp = table.max_hp
	spec.player_hp = me.hp
	spec.opponent_hp = foe.hp
	spec.balance = outcome.balance
	spec.player_block = me.block
	spec.player_clash_block = me.clash_block
	spec.player_strength = me.strength + me.strength_temp
	spec.player_weak = me.weak
	spec.player_vulnerable = me.vulnerable
	spec.opponent_block = foe.block
	spec.opponent_strength = foe.strength + foe.strength_temp
	spec.opponent_weak = foe.weak
	spec.opponent_vulnerable = foe.vulnerable
	spec.opponent_hand_count = foe.hand.size()
	spec.opponent_draw_count = foe.draw.size()
	spec.opponent_discard_count = foe.discard.size()
	return spec
