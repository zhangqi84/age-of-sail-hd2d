# 单挑甲板读招（docs/design/duel-deck.md §1、§9）的一局流程，与 DuelFlow.run 同签名。
# 发牌 → 每次交锋：对手出牌并摆起手动作 → 问玩家（DeckDuelSpec）→ 结算 → 发事件给表现层。
# 对外仍是原版余额 0–200 与 DuelFlow.finish 的结果码、奖励；单挑只从主随机流取一次种子。
class_name DeckDuelFlow
extends RefCounted

const MAX_BALANCE: int = 200
const PIRATE_LEADER: StringName = &"pirate_leader"


class Table:
	extends RefCounted
	var catalog: DeckDuelCatalog
	var rng: GameRng
	var game: DeckDuelMatch
	var player_side: int = 0


static func run(
	session: BattleSession,
	setup: DuelSetup,
	player: DuelFighter,
	opponent: DuelFighter,
	outcome: DuelOutcome,
	catalog: DeckDuelCatalog = null
) -> DuelOutcome:
	var table: Table = open(session, setup, player, opponent, outcome.balance, catalog)
	if setup.naval and setup.mode == 0:
		await DuelChallengeFlow.announce(session, setup)
	deal(session, table)
	while session.owns() and not table.game.finished():
		await _exchange(session, table, outcome)
	if session.owns():
		await _confirm_end(session, table)
	if session.owns():
		outcome.balance = original_balance(table, table.game.balance)
		outcome.exchanges = table.game.exchange
		await DuelFlow.finish(session, setup, opponent, outcome)
	return outcome


## 建一局：两方属性、主角、名器、BOSS；balance 为原版余额（海战接舷续用上次余额）。
static func open(
	session: BattleSession,
	setup: DuelSetup,
	player: DuelFighter,
	opponent: DuelFighter,
	balance: int,
	catalog: DeckDuelCatalog = null
) -> Table:
	var table: Table = Table.new()
	table.catalog = catalog if catalog != null else DeckDuelCatalog.load_default()
	var seed: int = session.ctx.rng.main.roll(0xffff, &"duel.deck.seed")
	table.rng = GameRng.create_ext(seed * 0x10001 + 1)
	table.player_side = setup.player_side()
	var data: GameData = session.ctx.data
	var me: DeckDuelSide = side_of(table.catalog, player)
	me.set_hero(data.key_of(&"persons", player.person_id))
	for item: StringName in player.item_keys:
		me.equip(item)
	var foe: DeckDuelSide = side_of(table.catalog, opponent)
	var opponent_key: StringName = data.key_of(&"persons", opponent.person_id)
	if setup.pirate_leader:
		foe.apply_boss(PIRATE_LEADER)
	elif not foe.apply_boss(opponent_key):
		foe.set_hero(opponent_key)
	table.game = DeckDuelMatch.new(table.catalog, me, foe)
	table.game.balance = _player_view(table, balance)
	if setup.debug_balance >= 0:
		table.game.balance = setup.debug_balance
	me.momentum = maxi(me.momentum, setup.debug_momentum)
	return table


static func side_of(catalog: DeckDuelCatalog, fighter: DuelFighter) -> DeckDuelSide:
	return DeckDuelSide.make(
		catalog, fighter.swordplay, fighter.battle_level, fighter.weapon, fighter.armor
	)


## 洗牌发牌，并把整副牌、双方手牌张数与额外牌告诉表现层（玩家手牌只给玩家）。arranged 为真时手牌已理好
## （新手引导），不洗不发，界面跳过摊牌动画。
static func deal(session: BattleSession, table: Table, arranged: bool = false) -> void:
	var game: DeckDuelMatch = table.game
	if not arranged:
		game.deal(table.rng)
	var extra_names: Array[String] = []
	for key: StringName in game.player.extras:
		extra_names.append(str(game.player.card(key).get("name", key)))
	(
		session
		. ctx
		. events
		. emit(
			&"combat.duel_deck_deal",
			{
				"deck": table.catalog.deck(),
				"player_hand": game.player.hand.duplicate(),
				"player_extras": game.player.extras.duplicate(),
				"player_extra_names": extra_names,
				"enemy_extras": game.enemy.extras.duplicate(),
				"enemy_count": game.enemy.hand.size(),
				"balance": original_balance(table, game.balance),
				"arranged": arranged,
			}
		)
	)


static func _exchange(session: BattleSession, table: Table, outcome: DuelOutcome) -> void:
	var game: DeckDuelMatch = table.game
	var enemy_key: StringName = DeckDuelAi.choose(game, game.enemy, table.rng)
	var accuracy: int = table.catalog.param("tell_accuracy", 70)
	var tell: StringName = DeckDuelAi.tell(game.enemy.card(enemy_key), accuracy, table.rng)
	session.ctx.events.emit(&"combat.duel_tell", {"exchange": game.exchange, "kind": tell})
	var player_key: StringName = await _ask(session, table, tell, enemy_key)
	if not session.owns():
		return
	await settle(session, table, player_key, enemy_key)
	outcome.balance = original_balance(table, game.balance)
	outcome.exchanges = game.exchange


## 结算一次交锋并发给表现层（亮牌、攻防动作、音效），等表现播完。返回交锋汇报（新手引导也用）。
static func settle(
	session: BattleSession, table: Table, player_key: StringName, enemy_key: StringName
) -> Dictionary:
	var game: DeckDuelMatch = table.game
	var before: int = game.distance
	var result: Dictionary = game.play(player_key, enemy_key)
	var balance: int = original_balance(table, game.balance)
	var report: Dictionary = report_of(table, result, before)
	session.ctx.events.emit(&"combat.duel_deck_exchange", report)
	session.ctx.events.emit(&"combat.duel_round", _round_event(table, result, balance))
	var push_enemy: int = result["push_enemy"]
	var push_player: int = result["push_player"]
	var pushed: bool = push_enemy > 0 or push_player > 0
	AudioCues.sfx(session.ctx, 3 if pushed else 2)
	await AudioCues.combat_phase(session.ctx, &"duel_deck_exchange", report.duplicate())
	return report


## 问玩家出什么；用主动特技时补上看破/推演结果再问。
static func _ask(
	session: BattleSession, table: Table, tell: StringName, enemy_key: StringName
) -> StringName:
	var revealed: Array[StringName] = []
	while session.owns():
		var spec: DeckDuelSpec = turn_spec(table, tell)
		spec.revealed = revealed
		for key: StringName in revealed:
			spec.revealed_names.append(str(table.game.enemy.card(key).get("name", key)))
		var answer: DuelCommand = await session.ctx.ui.duel_input(spec)
		if not session.owns():
			break
		if answer == null or answer.cancelled:
			continue
		if answer.action == DeckDuelSpec.SKILL and revealed.is_empty():
			revealed = _use_skill(table, enemy_key)
			continue
		if answer.action == DeckDuelSpec.PLAY:
			if answer.value >= 0 and answer.value < spec.actions.size():
				return spec.actions[answer.value]
	return DeckDuelSide.FORWARD


## 若昂看破：亮出真实类别（攻、守、步）下对手所有可出的行动；恩斯特推演：真招加另一种可能，顺序打乱。
## 没有次数返回空。
static func _use_skill(table: Table, enemy_key: StringName) -> Array[StringName]:
	var me: DeckDuelSide = table.game.player
	var active: String = str(me.unlocked(&"skill").get("active", ""))
	var result: Array[StringName] = []
	if me.skill_uses <= 0 or active.is_empty():
		return result
	me.skill_uses -= 1
	if active == "reveal":
		return DeckDuelAi.same_category(table.game, table.game.enemy, enemy_key)
	result.append(enemy_key)
	if active == "narrow":
		var others: Array[StringName] = []
		for key: StringName in table.game.options(table.game.enemy):
			if key != enemy_key:
				others.append(key)
		if not others.is_empty():
			var other: StringName = others[table.rng.roll(others.size(), &"duel.deck.narrow")]
			result.insert(table.rng.roll(2, &"duel.deck.narrow_order"), other)
	return result


## 终局确认：界面显示谁赢了、怎么赢的，玩家点继续后再收尾。
static func _confirm_end(session: BattleSession, table: Table) -> void:
	while session.owns():
		var spec: DeckDuelSpec = turn_spec(table, &"")
		spec.actions.clear()
		spec.finished = table.game.result()
		spec.end_reason = end_reason(table.game)
		var answer: DuelCommand = await session.ctx.ui.duel_input(spec)
		if answer != null and not answer.cancelled:
			return


## 终局原因：余额到端点是逼下船舷；否则双方牌打完或交锋满上限，按站位判。
static func end_reason(game: DeckDuelMatch) -> StringName:
	if game.balance <= 0 or game.balance >= game.catalog.param("max_balance", 200):
		return &"rail"
	if game.player.hand.is_empty() and game.enemy.hand.is_empty():
		return &"cards"
	return &"limit"


## 当下的出牌询问（界面与测试都用它）。
static func turn_spec(table: Table, tell: StringName) -> DeckDuelSpec:
	var game: DeckDuelMatch = table.game
	var me: DeckDuelSide = game.player
	var foe: DeckDuelSide = game.enemy
	var spec: DeckDuelSpec = DeckDuelSpec.new()
	spec.catalog = table.catalog
	spec.actions = game.options(me)
	spec.hand = me.hand.duplicate()
	# 够不着的手牌也带上修正后的牌面，界面悬停时照样能看数字。
	for key: StringName in spec.actions + spec.hand:
		if not spec.cards.has(key):
			spec.cards[key] = me.card(key).duplicate()
	spec.extras = me.extras.duplicate()
	spec.enemy_extras = foe.extras.duplicate()
	for key: StringName in me.used:
		spec.player_used.append(str(me.card(key).get("name", key)))
	for key: StringName in foe.used:
		spec.enemy_used.append(str(foe.card(key).get("name", key)))
	spec.enemy_hand_count = foe.hand.size()
	spec.history = game.history.duplicate(true)
	spec.specials = specials_of(game)
	spec.balance = game.balance
	spec.max_balance = table.catalog.param("max_balance", 200)
	spec.rail_zone = table.catalog.param("rail_zone", 40)
	spec.distance = game.distance
	spec.exchange = game.exchange
	spec.max_exchanges = table.catalog.param("max_exchanges", 30)
	spec.momentum = [me.momentum, foe.momentum]
	spec.ultimate_need = [me.ultimate_need(), foe.ultimate_need()]
	spec.advantage = [me.advantage, foe.advantage]
	spec.tell = tell
	var skill: Dictionary = me.unlocked(&"skill")
	spec.skill_active = StringName(str(skill.get("active", "")))
	spec.skill_name = str(skill.get("name", ""))
	spec.skill_uses = me.skill_uses
	return spec


## 双方的专属牌与主角奥义（解锁了才有；通用奥义是圆钮不是牌，不列），标出是否已经打出。
static func specials_of(game: DeckDuelMatch) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var sides: Array[DeckDuelSide] = [game.player, game.enemy]
	for index: int in 2:
		var side: DeckDuelSide = sides[index]
		var keys: Array[StringName] = []
		if not side.unlocked(&"exclusive").is_empty():
			keys.append(DeckDuelSide.EXCLUSIVE)
		if not side.unlocked(&"secret").is_empty():
			keys.append(DeckDuelSide.ULTIMATE)
		for key: StringName in keys:
			var row: Dictionary = side.card(key)
			var used: bool = key in side.used
			# 主角奥义打出后牌换回通用奥义，这里仍按主角奥义列出、标已出。
			if key == DeckDuelSide.ULTIMATE:
				row = side.unlocked(&"secret")
				used = side.secret_used
			var entry: Dictionary = {"side": index, "key": key, "used": used}
			entry["name"] = str(row.get("name", key))
			entry["art"] = str(row.get("art", ""))
			result.append(entry)
	return result


## 交锋汇报（表现层弹大字、标签、刷新牌区）：余额按玩家视角。
static func report_of(table: Table, result: Dictionary, before: int) -> Dictionary:
	var game: DeckDuelMatch = table.game
	var player_card: Dictionary = result["player_card"]
	var enemy_card: Dictionary = result["enemy_card"]
	var effects: Array = result["effects"]
	return {
		"exchange": game.exchange,
		"player_action": result["player_action"],
		"enemy_action": result["enemy_action"],
		"player_name": str(player_card.get("name", "")),
		"enemy_name": str(enemy_card.get("name", "")),
		"player_shown": result.get("player_shown", ""),
		"enemy_shown": result.get("enemy_shown", ""),
		"player_kind": DeckDuelRules.kind(player_card),
		"enemy_kind": DeckDuelRules.kind(enemy_card),
		# RC-096：双方各自的攻击动作号与防御动作号，视图按结算类型分派演出（DeckExchange）。
		"player_move": attack_move(player_card),
		"enemy_move": attack_move(enemy_card),
		"player_guard": defense_move(player_card),
		"enemy_guard": defense_move(enemy_card),
		"note": result["note"],
		"push_enemy": result["push_enemy"],
		"push_player": result["push_player"],
		"balance": game.balance,
		"from_distance": before,
		"reach_distance": result["reach_distance"],
		"distance": game.distance,
		"effects": effects.duplicate(true),
		"momentum": [game.player.momentum, game.enemy.momentum],
		"advantage": [game.player.advantage, game.enemy.advantage],
		"result": game.result(),
		"end_reason": end_reason(game) if game.finished() else &"",
	}


## 借原版的 combat.duel_round 让视图播攻防动作：出手的一方按牌类映射到三种攻击，守方映射到三种防御。
## 双方都没出攻击时 actions 为空，只刷新余额。
static func _round_event(table: Table, result: Dictionary, balance: int) -> Dictionary:
	var cards: Array[Dictionary] = [result["player_card"], result["enemy_card"]]
	var pushes: Array[int] = [result["push_enemy"], result["push_player"]]
	var attacks: Array[bool] = [
		DeckDuelRules.kind(cards[0]) == DeckDuelRules.ATTACK,
		DeckDuelRules.kind(cards[1]) == DeckDuelRules.ATTACK
	]
	var data: Dictionary = {
		"exchange": table.game.exchange - 1,
		"actor": table.player_side,
		"actions": [],
		"damage": 0,
		"balance": balance,
	}
	if not attacks[0] and not attacks[1]:
		return data
	var striker: int = 0 if attacks[0] else 1
	if attacks[0] and attacks[1] and pushes[1] > pushes[0]:
		striker = 1
	var moves: Array[int] = [0, 0]
	moves[table.player_side if striker == 0 else 1 - table.player_side] = attack_move(
		cards[striker]
	)
	moves[table.player_side if striker == 1 else 1 - table.player_side] = defense_move(
		cards[1 - striker]
	)
	data["actor"] = table.player_side if striker == 0 else 1 - table.player_side
	data["actions"] = moves
	data["damage"] = pushes[striker]
	return data


## 攻击动作：刺类 0（劈刺）、踹 3（前蹬，美术 attack_kick；用户 11-10 同意补）、破防类 2（力劈）、其余 1（横斩）。
static func attack_move(card_row: Dictionary) -> int:
	if DeckDuelSide.flag(card_row, "kick"):
		return 3
	if DeckDuelSide.flag(card_row, "stab"):
		return 0
	return 2 if DeckDuelSide.flag(card_row, "break") else 1


## 防御动作：架 0（化解）、闪 2（闪躲）、其余 1（力敌）。
static func defense_move(card_row: Dictionary) -> int:
	match DeckDuelRules.kind(card_row):
		DeckDuelRules.GUARD:
			return 0
		DeckDuelRules.DODGE:
			return 2
	return 1


## 原版余额 ↔ 玩家视角（mode 1 玩家在边 0，余额向 200 走是玩家占优）。
static func original_balance(table: Table, view: int) -> int:
	return view if table.player_side == 0 else MAX_BALANCE - view


static func _player_view(table: Table, balance: int) -> int:
	return balance if table.player_side == 0 else MAX_BALANCE - balance
