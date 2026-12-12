# MOD06 pub.gamble；继承407280/4073E0/407610，原SHA及冻结48例见gambling.json。
class_name BlackjackRules
extends RefCounted


static func shuffle(rng: GameRng) -> Array[int]:
	var cards: Array[int] = []
	for index: int in 52:
		cards.append(index)
	for index: int in 208:
		var position: int = index % 52
		var other: int = rng.roll(52, &"pub.blackjack.shuffle")
		var old: int = cards[position]
		cards[position] = cards[other]
		cards[other] = old
	return cards.slice(0, 24)


static func total(cards: Array[int]) -> int:
	var value: int = 0
	var ace: bool = false
	for identifier: int in cards:
		var rank: int = IntOps.u8(identifier) % 13 + 1
		ace = ace or rank == 1
		value += mini(rank, 10)
	if ace and value < 12:
		value += 10
	return value


static func score(cards: Array[int]) -> int:
	var value: int = total(cards)
	return value if value <= 21 else 0


static func triple(cards: Array[int]) -> bool:
	if cards.size() != 3:
		return false
	var sorted: Array[int] = cards.duplicate()
	sorted.sort()
	return (
		(sorted[0] % 13 == sorted[1] % 13 and sorted[1] % 13 == sorted[2] % 13)
		or (sorted[0] + 1 == sorted[1] and sorted[1] + 1 == sorted[2])
	)


static func special(cards: Array[int]) -> bool:
	return cards.size() == 2 and cards.has(0) and cards.has(10)


## 中文 33627..338A4：结算时显示的消息号，分支与 settle 的倍数一一对应。
## 玩家胜 966..971（五番二十一点/二十一点/你赢了/三个同点/同花顺三张/五张），
## 庄家胜或平局 972..977（同上，庄家口吻；没有牌型时 974）。
static func message(
	player: Array[int], dealer: Array[int], player_score: int, dealer_score: int
) -> int:
	if player_score > dealer_score:
		if player_score == 21 and player.size() == 2:
			if special(player):
				return 966
			return 968 if player[0] % 13 < 10 and player[1] % 13 < 10 else 967
		if player_score == 21 and triple(player):
			return 969 if _same_rank(player) else 970
		return 971 if player.size() >= 5 else 968
	if dealer_score == 21 and dealer.size() == 2:
		if special(dealer):
			return 972
		return 974 if dealer[0] % 13 < 10 and dealer[1] % 13 < 10 else 973
	if dealer_score == 21 and triple(dealer):
		return 975 if _same_rank(dealer) else 976
	return 977 if dealer.size() >= 5 and dealer_score != 0 else 974


static func _same_rank(cards: Array[int]) -> bool:
	return cards[0] % 13 == cards[1] % 13 and cards[1] % 13 == cards[2] % 13


## 分数显式输入以回放原结算核；实际流程从手牌score传入，不保存牌库。
static func settle(
	cash: int,
	bet: int,
	player: Array[int],
	dealer: Array[int],
	player_score: int,
	dealer_score: int
) -> int:
	var win: int = 0
	var loss: int = 0
	if player_score > dealer_score:
		win = 2 if player.size() < 5 else 4
		if player_score == 21:
			if special(player):
				win = 6
			elif player.size() == 2:
				win = 2 if player[0] % 13 < 10 and player[1] % 13 < 10 else 3
			elif triple(player):
				win = 4
	else:
		if dealer_score == 21:
			if special(dealer):
				loss = 4
			elif dealer.size() == 2 and (dealer[0] % 13 >= 10 or dealer[1] % 13 >= 10):
				loss = 1
			elif triple(dealer):
				loss = 2
		if dealer.size() >= 5 and dealer_score != 0:
			loss = 2
	return 0 if cash < loss * bet else mini(600000000, cash + (win - loss) * bet)
