# 需求：单挑甲板读招（用户 2026-11-09 定 v3）   验收：无（规格 docs/design/duel-deck.md §8 的模拟夹具）
# 玩家水平模型与批量对局：乱出、算期望、读准三成/五成/七成、照习惯；对手用 DeckDuelAi。
class_name DeckDuelSim
extends RefCounted

const RANDOM: int = 0
## 算期望：对对手每种可出的行动等权平均，取得失最高的一手（与 AI 打分同一公式），不读招。
const EXPECT: int = 1
## 读准 N 成：每手先猜对手出什么，N 成猜中，猜错时猜成另一种可出的行动；按猜的结果出最佳应对。
const READ_30: int = 2
const READ_50: int = 3
const READ_70: int = 4
## 照习惯：有够得着的攻击牌就出推动最大的，否则架、闪，再否则进步。
const HABIT: int = 5
const SKILL_NAMES: Array[String] = ["乱出", "算期望", "读准三成", "读准五成", "读准七成", "照习惯"]
const READ_RATES: Dictionary = {READ_30: 30, READ_50: 50, READ_70: 70}

## 六档人物：剑术、战斗等级、武器值、护具值（沿用 duel-cards.md §8.1）。
const TIERS: Dictionary = {
	&"novice": [30, 3, 10, 10],
	&"junior": [45, 6, 15, 15],
	&"middle": [60, 10, 20, 20],
	&"upper": [75, 15, 30, 35],
	&"strong": [85, 22, 40, 55],
	&"top": [100, 30, 40, 70],
}
const LADDER: Array[StringName] = [&"novice", &"junior", &"middle", &"upper", &"strong", &"top"]
const TIER_NAMES: Dictionary = {
	&"novice": "新手",
	&"junior": "初级",
	&"middle": "中等",
	&"upper": "中上",
	&"strong": "强者",
	&"top": "顶尖",
}


static func side(
	catalog: DeckDuelCatalog, tier: StringName, hero: StringName = &"", gear: StringName = &""
) -> DeckDuelSide:
	var stats: Array = TIERS[tier]
	var sword: int = stats[0]
	var level: int = stats[1]
	var weapon: int = stats[2]
	var armor: int = stats[3]
	var made: DeckDuelSide = DeckDuelSide.make(catalog, sword, level, weapon, armor)
	if hero != &"":
		made.set_hero(hero)
	if gear != &"":
		made.equip(gear)
	return made


## 打一局：返回 [结果 1/-1/0, 交锋数]。
static func play(game: DeckDuelMatch, skill: int, rng: GameRng) -> Array[int]:
	game.deal(rng)
	var accuracy: int = game.catalog.param("tell_accuracy", 70)
	while not game.finished():
		var enemy_key: StringName = DeckDuelAi.choose(game, game.enemy, rng)
		DeckDuelAi.tell(game.enemy.card(enemy_key), accuracy, rng)
		var player_key: StringName = _player_key(game, skill, enemy_key, rng)
		game.play(player_key, enemy_key)
	return [game.result(), game.exchange]


## 打 games 局：返回 [胜 %, 负 %, 平 %, 平均交锋 ×10]。make 返回 [玩家 DeckDuelSide, 对手 DeckDuelSide]。
static func rate(make: Callable, skill: int, games: int, seed: int) -> Array[int]:
	var rng: GameRng = GameRng.create_main(seed)
	var tally: Array[int] = [0, 0, 0, 0]
	for _index: int in games:
		var pair: Array = make.call()
		var player: DeckDuelSide = pair[0]
		var enemy: DeckDuelSide = pair[1]
		var game: DeckDuelMatch = DeckDuelMatch.new(player.catalog, player, enemy)
		var row: Array[int] = play(game, skill, rng)
		tally[0 if row[0] == 1 else (1 if row[0] == -1 else 2)] += 1
		tally[3] += row[1]
	return [
		tally[0] * 100 / games,
		tally[1] * 100 / games,
		tally[2] * 100 / games,
		tally[3] * 10 / games
	]


static func line(label: String, data: Array[int]) -> String:
	return (
		"%s：胜 %d%% · 负 %d%% · 平 %d%% · 平均 %d.%d 次交锋"
		% [label, data[0], data[1], data[2], data[3] / 10, data[3] % 10]
	)


static func _player_key(
	game: DeckDuelMatch, skill: int, enemy_key: StringName, rng: GameRng
) -> StringName:
	var options: Array[StringName] = game.options(game.player)
	match skill:
		RANDOM:
			return options[rng.roll(options.size(), &"sim.random")]
		HABIT:
			return _habit(game, options)
		EXPECT:
			return _active_skill(game, enemy_key, rng)
	# 读招玩家有主动特技（看破、推演）时，等到两步以内（招式够得着）再用。
	if game.player.skill_uses > 0 and game.distance <= 2:
		return _active_skill(game, enemy_key, rng)
	var guess: StringName = enemy_key
	if rng.roll(100, &"sim.read") >= READ_RATES[skill]:
		var others: Array[StringName] = []
		for key: StringName in game.options(game.enemy):
			if key != enemy_key:
				others.append(key)
		if not others.is_empty():
			guess = others[rng.roll(others.size(), &"sim.guess")]
	return best_against(game, guess)


## 对对手某一手的最佳应对。
static func best_against(game: DeckDuelMatch, enemy_key: StringName) -> StringName:
	var best: StringName = DeckDuelSide.FORWARD
	var best_score: int = -1000000
	for key: StringName in game.options(game.player):
		var outcome: Dictionary = game.preview(key, enemy_key)
		var score: int = DeckDuelMatch.score_for(outcome, true)
		if score > best_score or (score == best_score and _keeps(game, key, best)):
			best_score = score
			best = key
	return best


## 打分相同时：先留牌（走步不耗牌），再出张数多的牌，专属牌这类单张留到最后。
static func _keeps(game: DeckDuelMatch, key: StringName, best: StringName) -> bool:
	return _spare(game, key) > _spare(game, best)


static func _spare(game: DeckDuelMatch, key: StringName) -> int:
	if key in [DeckDuelSide.FORWARD, DeckDuelSide.BACK]:
		return 100
	return game.player.hand.count(key)


## 用主动特技：若昂看破、恩斯特推演有次数就在这手用掉（算期望与读招玩家都用）；没有时按算期望出。
static func _active_skill(game: DeckDuelMatch, enemy_key: StringName, rng: GameRng) -> StringName:
	var player: DeckDuelSide = game.player
	var active: String = str(player.unlocked(&"skill").get("active", ""))
	if game.distance > 2:
		active = ""
	if player.skill_uses > 0 and active == "reveal":
		player.skill_uses -= 1
		return _best_mean(game, DeckDuelAi.same_category(game, game.enemy, enemy_key))
	if player.skill_uses > 0 and active == "narrow":
		player.skill_uses -= 1
		var others: Array[StringName] = []
		for key: StringName in game.options(game.enemy):
			if key != enemy_key:
				others.append(key)
		var pair: Array[StringName] = [enemy_key]
		if not others.is_empty():
			pair.append(others[rng.roll(others.size(), &"sim.narrow")])
		return _best_mean(game, pair)
	var table: Dictionary = DeckDuelAi.scores(game, player)
	var best: StringName = DeckDuelSide.FORWARD
	var best_score: int = -1000000
	for key: StringName in table:
		var value: int = table[key]
		if value > best_score:
			best_score = value
			best = key
	return best


static func _best_mean(game: DeckDuelMatch, enemy_keys: Array[StringName]) -> StringName:
	var best: StringName = DeckDuelSide.FORWARD
	var best_score: int = -1000000
	for key: StringName in game.options(game.player):
		var total: int = 0
		for answer: StringName in enemy_keys:
			var outcome: Dictionary = game.preview(key, answer)
			total += DeckDuelMatch.score_for(outcome, true)
		if total > best_score or (total == best_score and _keeps(game, key, best)):
			best_score = total
			best = key
	return best


static func _habit(game: DeckDuelMatch, options: Array[StringName]) -> StringName:
	var best: StringName = &""
	var best_push: int = -1
	for key: StringName in options:
		var card_row: Dictionary = game.player.card(key)
		if DeckDuelRules.kind(card_row) != DeckDuelRules.ATTACK:
			continue
		if DeckDuelCatalog.number(card_row, "reach") < game.distance:
			continue
		var push: int = DeckDuelCatalog.number(card_row, "push")
		if push > best_push:
			best_push = push
			best = key
	if best != &"":
		return best
	for key: StringName in [&"parry", &"dodge"]:
		if key in options:
			return key
	return DeckDuelSide.FORWARD
