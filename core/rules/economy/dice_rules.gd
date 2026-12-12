# MOD06 pub.gamble：408E80议价及回合结算；扣初注由流程先提交。
class_name DiceRules
extends RefCounted


static func proposal(bet: int, rng: GameRng) -> int:
	if bet >= 200 or rng.roll(4, &"pub.dice.raise_gate") == 0:
		return bet
	var increment: int = rng.roll(10 if bet < 100 else 5, &"pub.dice.raise") + 1
	return bet + IntOps.div_trunc(increment * bet, 10)


static func negotiate(bet: int, proposed: int, accepted: bool, maximum: int, rng: GameRng) -> int:
	var value: int = bet
	if proposed != bet:
		if accepted:
			value = proposed
		elif rng.roll(3, &"pub.dice.refuse") != 0:
			value = (
				proposed
				if rng.roll(2, &"pub.dice.counter") == 1
				else IntOps.div_trunc(bet + proposed, 2)
			)
	return mini(value, maximum)


static func settle(cash_after_stake: int, bet: int, result: int, order: int) -> Dictionary:
	var refund: int = 0
	match result:
		0:
			refund = 3 * bet
			order = 2
		1:
			order = 0
		2:
			order = 1
		3:
			if order == 2:
				order = 0
		4:
			refund = bet
		5:
			refund = IntOps.div_trunc(3 * bet, 2)
			if order == 1:
				order = 2
		6:
			refund = IntOps.div_trunc(3 * bet, 2)
			if order == 0:
				order = 1
	return {"cash": mini(600000000, cash_after_stake + refund), "order": order}
