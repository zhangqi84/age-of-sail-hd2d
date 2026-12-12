# DEC-DUEL-CARDS 重做稿 §8：表驱动模拟的公用部分（档位、打一格、打印）。
class_name DuelClashBench
extends RefCounted

const GAMES: int = 100
## 档：剑术、战斗等级、武器系、武器值、护具值（沿用旧稿六档）。
const TIERS: Dictionary = {
	&"novice": [30, 3, 2, 10, 10],
	&"junior": [45, 6, 2, 15, 15],
	&"middle": [60, 10, 2, 20, 20],
	&"upper": [75, 15, 1, 30, 35],
	&"strong": [85, 22, 1, 40, 55],
	&"top": [100, 30, 3, 40, 70],
}
const LADDER: Array[StringName] = [&"novice", &"junior", &"middle", &"upper", &"strong", &"top"]
const FOUR: Array[StringName] = [&"novice", &"middle", &"strong", &"top"]
const NAMED_WEAPONS: Array[StringName] = [
	&"",
	&"original:item:76",
	&"original:item:74",
	&"original:item:96",
	&"original:item:73",
	&"original:item:77",
	&"original:item:11",
	&"original:item:26",
]
const NAMED_ARMORS: Array[StringName] = [&"", &"original:item:75", &"original:item:78"]
## 名器武器的原版武器系与武器值（items 表 category 与 rating）；破坏神宝剑原版不是武器（category 13），按无系 40 算。
const WEAPON_STATS: Dictionary = {
	&"original:item:76": Vector2i(1, 40),
	&"original:item:74": Vector2i(0, 40),
	&"original:item:96": Vector2i(0, 40),
	&"original:item:73": Vector2i(2, 40),
	&"original:item:77": Vector2i(2, 30),
	&"original:item:11": Vector2i(3, 30),
	&"original:item:26": Vector2i(3, 25),
}

## 玩家读出对手起手动作的概率（%）：满分玩家、七成玩家；AI 一方不读。扫描时可改。
static var read_best: int = 60
static var read_casual: int = 30


static func make(
	tier: StringName,
	gear: Array[StringName] = [],
	personality: StringName = &"balanced",
	weapon_override: Vector2i = Vector2i(-1, -1)
) -> DuelClashSim.Fighter:
	var row: Array = TIERS[tier]
	var swordplay: int = row[0]
	var level: int = row[1]
	var family: int = row[2]
	var weapon: int = row[3]
	var armor: int = row[4]
	if weapon_override.x >= 0:
		family = weapon_override.x
		weapon = weapon_override.y
	return DuelClashSim.fighter(swordplay, level, family, weapon, armor, personality, gear)


## 某档人物换上名器武器（空为普通）与名器护具（空为普通）。
static func armed(tier: StringName, weapon: StringName, armor: StringName) -> Callable:
	return func() -> DuelClashSim.Fighter:
		var gear: Array[StringName] = []
		var stats: Vector2i = Vector2i(-1, -1)
		if weapon != &"":
			gear.append(weapon)
			stats = WEAPON_STATS[weapon]
		if armor != &"":
			gear.append(armor)
		return make(tier, gear, &"balanced", stats)


static func label(key: StringName) -> String:
	if key == &"":
		return "普通"
	var entry: Dictionary = DuelClashSim.GEAR[key]
	var name: String = entry["name"]
	return name


## 打一格：每局用工厂新建双方；返回 [玩家胜 %, 平局 %, 平均回合 ×10, 玩家平均剩血]。
static func cell(
	make_player: Callable, make_opponent: Callable, policy: StringName, skill: int, seed: int
) -> Array[int]:
	var wins: int = 0
	var draws: int = 0
	var rounds: int = 0
	var hp: int = 0
	for game: int in GAMES:
		var player: DuelClashSim.Fighter = make_player.call()
		var opponent: DuelClashSim.Fighter = make_opponent.call()
		player.policy = policy
		player.skill_percent = skill
		if policy != DuelClashSim.AI:
			player.read_percent = read_best if skill >= 100 else read_casual
		var sim: DuelClashSim = DuelClashSim.new(seed + game * 7919)
		var result: DuelClashSim.Result = sim.play(player, opponent)
		wins += 1 if result.winner == 0 else 0
		draws += 1 if result.winner < 0 else 0
		rounds += result.rounds
		hp += result.player_hp
	return [wins * 100 / GAMES, draws * 100 / GAMES, rounds * 10 / GAMES, hp / GAMES]


static func line(label: String, data: Array[int]) -> String:
	return (
		"CLASH %s 胜 %d%% 平 %d%% %.1f 回 剩血 %d" % [label, data[0], data[1], data[2] / 10.0, data[3]]
	)


## 定稿基准（用户 2026-11-02 定 §10）：血量 200；先手权轮流；守招格挡与化解反击只在本次交锋有效；
## 每 15 级加一张牌（第二轮定稿）；属性折算减半；武器值每段都加、同系只加第一段；圣骑士甲上限对谁都管；
## 起手动作永远是真的，玩家按读出率读。
static func recommended() -> void:
	DuelClashSim.max_hp = 200
	DuelClashSim.simultaneous_tiebreak = false
	DuelClashSim.family_once = true
	DuelClashSim.weapon_once = false
	DuelClashSim.pierce_ignores_cap = false
	DuelClashSim.cap_single_only = false
	DuelClashSim.tiger_converts = false
	DuelClashSim.initiative = true
	DuelClashSim.clash_block = true
	DuelClashSim.swap_every = 15
	DuelClashSim.family_lead = false
	DuelClashSim.strength_div = 50
	DuelClashSim.weapon_div = 10
	DuelClashSim.armor_div = 10
	DuelClashSim.tells = true
	DuelClashSim.deck_add = true
	read_best = 60
	read_casual = 30


static func reset() -> void:
	DuelClashSim.max_hp = DuelClashSim.MAX_HP
	DuelClashSim.simultaneous_tiebreak = false
	DuelClashSim.family_once = false
	DuelClashSim.weapon_once = false
	DuelClashSim.pierce_ignores_cap = false
	DuelClashSim.cap_single_only = false
	DuelClashSim.tiger_converts = false
	DuelClashSim.initiative = false
	DuelClashSim.clash_block = false
	DuelClashSim.swap_every = 10
	DuelClashSim.family_lead = true
	DuelClashSim.strength_div = 25
	DuelClashSim.weapon_div = 5
	DuelClashSim.armor_div = 5
	DuelClashSim.armor_per_card = false
	DuelClashSim.tells = false
	DuelClashSim.deck_add = false
	read_best = 60
	read_casual = 30
