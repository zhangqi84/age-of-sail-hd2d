# 需求：REQ-M06-SERVICE   验收：ACC-M06-SERVICE、ACC-X-STAGED-CANCEL
extends GutTest


func oracle(key: String) -> Variant:
	var document: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/economy/gambling.json")
	)
	return document[key]["cases"]


## ACC-M06-SERVICE-C12
func test_blackjack_48_frozen_settlements() -> void:
	var rows: Array = oracle("blackjack-settlement-probes")
	for row: Dictionary in rows:
		var cards: Array[int] = []
		var raw_cards: Array = row["cards"]
		cards.assign(raw_cards)
		var count: int = row["player_count"]
		var last: int = row["last_dealer_index"]
		var player: Array[int] = [cards[0]]
		player.append_array(cards.slice(2, count + 1))
		var dealer: Array[int] = [cards[1]]
		dealer.append_array(cards.slice(count + 1, last + 1))
		assert_eq(
			BlackjackRules.settle(
				number(row["post_stake_cash"]),
				number(row["bet"]),
				player,
				dealer,
				number(row["player"]),
				number(row["dealer"])
			),
			number(row["after"]),
			str(row["case"])
		)


## ACC-M06-SERVICE-C12
func test_shuffle_four_seeds_card_ids_and_rng_sequence() -> void:
	var rows: Array = oracle("shuffle-probes")
	for row: Dictionary in rows:
		var rng: GameRng = GameRng.create_main(number(row["seed"]))
		rng.set_trace(true)
		var cards: Array[int] = BlackjackRules.shuffle(rng)
		var bytes: PackedByteArray = PackedByteArray(cards)
		assert_eq(bytes.hex_encode(), str(row["cards_hex"]))
		assert_eq(rng.trace().size(), 208)
		var trace: Array = row["rng"]
		for index: int in trace.size():
			assert_eq(rng.trace()[index].bound, number(trace[index]["bound"]))
			assert_eq(rng.trace()[index].before_state, number(trace[index]["seed_before"]))


## ACC-M06-SERVICE-C13
func test_dice_settlement_and_raise_frozen_kernels() -> void:
	var settlements: Array = oracle("dice-settlement-probes")
	for row: Dictionary in settlements:
		var value: Dictionary = DiceRules.settle(
			number(row["cash_before"]) - number(row["bet"]),
			number(row["bet"]),
			number(row["result"]),
			number(row["starting_turn"])
		)
		assert_eq(number(value["cash"]), number(row["cash_after"]))
		assert_eq(number(value["order"]), number(row["next_turn"]))
	var raises: Array = oracle("bet-negotiation-probes")
	for row: Dictionary in raises:
		var rng: GameRng = GameRng.create_main(number(row["seed"]))
		var proposed: int = DiceRules.proposal(number(row["initial"]), rng)
		assert_eq(
			DiceRules.negotiate(
				number(row["initial"]),
				proposed,
				number(row["answer"]) == 1,
				number(row["max"]),
				rng
			),
			number(row["after"])
		)
		assert_eq(rng.seed_state, number(row["final_seed"]))


func number(value: Variant) -> int:
	var converted: int = value
	return converted


## ACC-M06-SERVICE-C13
func test_dice_512_frozen_comparisons_preserve_original_participant_order() -> void:
	var data: Dictionary = oracle("dice-compare-probes")
	var rows: Array = data["rows"]
	var hands: Array = data["hands"]
	for row: Dictionary in rows:
		var indices: Array = row["hand_ids"]
		var a: Array[int] = []
		var b: Array[int] = []
		var c: Array[int] = []
		var aa: Array = hands[indices[0]]
		var bb: Array = hands[indices[1]]
		var cc: Array = hands[indices[2]]
		a.assign(aa)
		b.assign(bb)
		c.assign(cc)
		assert_eq(DiceCompare.compare(a, b, c), number(row["result"]), str(indices))


## ACC-M06-SERVICE-C13
func test_dice_static_contract_asymmetric_ties_not_covered_by_512() -> void:
	# 原408667：玩家/NPC1第一对子同高，次对子输，仍返回NPC0码1。
	assert_eq(DiceCompare.compare([6, 6, 1, 1, 3], [1, 1, 2, 2, 3], [6, 6, 2, 2, 3]), 1)
	# 原408768：三同的玩家/NPC1最高同点，返回3而不是6。
	assert_eq(DiceCompare.compare([2, 2, 2, 3, 4], [1, 1, 1, 2, 3], [2, 2, 2, 4, 5]), 3)
	# 两NPC第一对子并列，忽略第二对子不同，直接3。
	assert_eq(DiceCompare.compare([1, 1, 2, 2, 3], [6, 6, 1, 1, 3], [6, 6, 2, 2, 3]), 3)
