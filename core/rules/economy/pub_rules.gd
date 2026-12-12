# MOD06 pub.recruit/treat + MOD07:C:recruit-refund；每个整数阶段独立截断。
class_name PubRules
extends RefCounted


static func atmosphere(previous: int, bottles: int, commerce: int, charm: int) -> int:
	if commerce <= 0:
		# TODO(needs-research): 原零发展除零无正常合同；保留已付款、不增加气氛。
		Diagnostics.warn(&"pub.zero_commerce")
		return previous
	return mini(
		100, previous + IntOps.div_trunc(IntOps.div_trunc(bottles * 200, commerce) * charm, 10)
	)


static func recruit_limit(mood: int, commerce: int, rank: int, space: int, cash: int) -> int:
	var available: int = recruit_pool(mood, commerce, rank)
	return maxi(0, mini(mini(available, space), IntOps.div_trunc(cash, recruit_price(commerce))))


## buildings.md Recruit Crew：提示取候选池，之后才按容量/现金限制数字上界。
static func recruit_pool(mood: int, commerce: int, rank: int) -> int:
	return mini(IntOps.div_trunc(mood * commerce, 500), (rank + 1) * mood)


static func recruit_price(commerce: int) -> int:
	return IntOps.div_trunc(commerce, 20) + 5


static func recruit_payment(count: int, price: int) -> int:
	return IntOps.s16(count * price)


static func recruit_refund(purchased: int, remaining: int, price: int) -> int:
	return IntOps.s16(mini(purchased, remaining) * price)
