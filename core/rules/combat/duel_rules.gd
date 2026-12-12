# #82 中文MAIN SHA5854c3fc；文件1751F..17690，不能套Windows32位中间值。
class_name DuelRules
extends RefCounted


static func damage(
	a: DuelFighter,
	d: DuelFighter,
	action: int,
	defense_action: int,
	previous: int,
	defense_previous: int,
	rng: GameRng
) -> int:
	var base: int = (
		IntOps.div_trunc(a.swordplay, 2)
		+ IntOps.div_trunc(IntOps.s16(a.swordplay * a.battle_level), 50)
	)
	var scale: int = 25 * action + (50 if a.weapon >= 1 else 0)
	if a.family == action + 1:
		scale = IntOps.u16(scale + a.weapon)
	var attack: int = IntOps.u16(IntOps.u16(base + a.weapon) * (4 - previous)) >> 2
	attack = IntOps.div_trunc(IntOps.u16(attack * scale), 100)
	var negation: int = IntOps.u16(
		(2 * defense_action + 5) * 2 * (4 - defense_previous) - (d.armor >> 1)
	)
	var defense: int = IntOps.u16(5 * (2 - defense_action) + d.armor + mini(d.battle_level, 20))
	var bonus: int = rng.roll(a.battle_level >> 1, &"duel.bonus")
	var ordinary: int = IntOps.div_trunc(IntOps.s16((100 - defense) * attack), 100)
	var amount: int = IntOps.u16(mini(ordinary, 50) + bonus)
	return 0 if negation >= rng.roll(100, &"duel.negation") else amount


# 中文164B2..16594：只一次R10，两个门为 <low 和 >high。
## tag 默认沿用原版 duel.ai；卡牌意图的架势另用 duel.ai.guard（DEC-DUEL-CARDS §3）。
static func ai(
	fighter: DuelFighter, attacks: bool, rng: GameRng, tag: StringName = &"duel.ai"
) -> int:
	var gates: Vector2i = Vector2i(3, 6)
	if attacks:
		match fighter.family:
			1:
				gates = Vector2i(6, 7)
			2:
				gates = Vector2i(2, 7)
			3:
				gates = Vector2i(2, 3)
	else:
		var armor: int = IntOps.s16(fighter.armor)
		gates = (
			Vector2i(6, 7) if armor >= 60 else (Vector2i(2, 7) if armor >= 20 else Vector2i(2, 3))
		)
	var roll: int = rng.roll(10, tag)
	return 0 if roll < gates.x else (2 if roll > gates.y else 1)


# 中文13B5E：短路不能预取第二个随机；单挑用人物自身剑技，不合并大副。
static func enemy_gate(enemy: Person, hero: Person, player_crew: int, rng: GameRng) -> bool:
	if rng.roll(15, &"duel.enemy.sword") + enemy.swordplay < hero.swordplay:
		return false
	return enemy.luck >= rng.roll(IntOps.u16(player_crew), &"duel.enemy.crew")


# 中文FE28..FE49，原crew word加法低16位。
static func player_gate(hero: Person, crew: int, target_crew: int, rng: GameRng) -> bool:
	return IntOps.u16(crew + rng.roll(hero.luck, &"duel.player.luck")) >= IntOps.u16(target_crew)


# 中文17E3B..17E89：援军端点单独清crew；timeout不产生6/7。
static func result(balance: int, mode: int, target_role: int) -> int:
	if balance not in [0, 200] or (mode != 0 and target_role & 0xc0):
		return 0
	return 6 if balance == (0 if mode == 0 else 200) else 7
