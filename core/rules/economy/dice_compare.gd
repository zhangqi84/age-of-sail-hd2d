# MOD06 pub.gamble继承Windows 408310/4088D0；冻结原SHA/512例见gambling.json。
# 传参固定玩家/NPC0/NPC1；保留原不对称返回，不能替换为普通扑克排序。
class_name DiceCompare
extends RefCounted


static func pairs(hand: Array[int]) -> int:
	var result: int = 0
	for i: int in 5:
		for j: int in range(i + 1, 5):
			if hand[i] == hand[j]:
				result += 1
	return result


static func repeated(hand: Array[int], excluded: int = -1) -> int:
	for i: int in 5:
		for j: int in range(i + 1, 5):
			if hand[i] == hand[j] and hand[i] != excluded:
				return hand[i]
	return 0


static func key(kind: int, hand: Array[int]) -> int:
	match kind:
		10:
			return hand[0]
		6, 3:
			return hand[2]
		4:
			return 8 * hand[2] + repeated(hand, hand[2])
		2:
			return 8 * repeated(hand) + repeated(hand, repeated(hand))
		1:
			return repeated(hand)
	return 0


static func two(kind: int, left: Array[int], right: Array[int]) -> int:
	var a: int = key(kind, left)
	var b: int = key(kind, right)
	return 0 if a > b else 1 if a < b else 3


static func top(a: int, b: int, c: int, all_tie: int = 4) -> int:
	if a == b and b == c:
		return all_tie
	var highest: int = maxi(a, maxi(b, c))
	var mask: int = (
		(1 if a == highest else 0) | (2 if b == highest else 0) | (4 if c == highest else 0)
	)
	var codes: Array[int] = [-1, 0, 1, 5, 2, 6, 3, 4]
	return codes[mask]


static func compare(a: Array[int], b: Array[int], c: Array[int]) -> int:
	for hand: Array[int] in [a, b, c]:
		if hand.size() != 5 or hand.min() < 1 or hand.max() > 6:
			Diagnostics.error(&"pub.dice.invalid_hand")
			return -1
	var p: int = pairs(a)
	var q: int = pairs(b)
	var r: int = pairs(c)
	if p > q and p > r:
		return 0
	if p < q or p < r:
		if q != r:
			return 1 if q > r else 2
		var answer: int = two(q, b, c)
		return 3 if answer == 3 else answer + 1
	if p == q and p == r:
		return all_same(p, a, b, c)
	if p == q:
		var answer: int = two(p, a, b)
		return 5 if answer == 3 else answer
	var answer: int = two(p, a, c)
	return 6 if answer == 3 else 2 if answer == 1 else 0


static func all_same(kind: int, a: Array[int], b: Array[int], c: Array[int]) -> int:
	if kind == 0:
		return 0  # 4086A8→408830，三散牌直接玩家胜。
	if kind == 1:
		return top(repeated(a), repeated(b), repeated(c), 2)
	if kind == 2:
		return two_pairs(a, b, c)
	if kind == 3 and a[2] == c[2] and a[2] > b[2]:
		return 3  # 408768回退原q=3，不“修正”为玩家/NPC1分胜6。
	return top(key(kind, a), key(kind, b), key(kind, c))


static func two_pairs(a: Array[int], b: Array[int], c: Array[int]) -> int:
	var x: int = repeated(a)
	var y: int = repeated(b)
	var z: int = repeated(c)
	if x > y and x > z:
		return 0
	if x < y or x < z:
		return 1 if y > z else 2 if y < z else 3  # NPC首对子同高时忽略次对子。
	var u: int = repeated(a, x)
	var v: int = repeated(b, y)
	var w: int = repeated(c, z)
	if x == y and x == z:
		return top(u, v, w)
	if x == y:
		return 0 if u > v else 1 if u < v else 5
	return 0 if u > w else 1 if u < w else 6  # 408667确实返回1，而非2。
