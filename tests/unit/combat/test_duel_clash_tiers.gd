# 需求：DEC-DUEL-CARDS docs/design/duel-cards.md §8   验收：无（重做稿规格待用户确认，尚未编验收族）
# 重做稿分档模拟（定稿基准，见 DuelClashBench.recommended）：对等、相邻一档、悬殊；玩家按 AI 同款、满分、七成三种水平打，gut.p 打印整张表。
extends GutTest

var _cells: Dictionary = {}


func before_all() -> void:
	DuelClashBench.recommended()


func after_all() -> void:
	DuelClashBench.reset()


func tier(name: StringName) -> Callable:
	return func() -> DuelClashSim.Fighter: return DuelClashBench.make(name)


func run_cell(a: StringName, b: StringName, policy: StringName, skill: int) -> Array[int]:
	var key: String = "%s:%s:%s:%d" % [a, b, policy, skill]
	if _cells.has(key):
		var cached: Array[int] = _cells[key]
		return cached
	var data: Array[int] = DuelClashBench.cell(tier(a), tier(b), policy, skill, 0x5eed)
	_cells[key] = data
	gut.p(DuelClashBench.line("%s 对 %s %s%d" % [a, b, policy, skill], data))
	return data


func test_even_matches() -> void:
	for name: StringName in DuelClashBench.FOUR:
		var mirror: Array[int] = run_cell(name, name, DuelClashSim.AI, 100)
		var best: Array[int] = run_cell(name, name, DuelClashSim.BEST, 100)
		var casual: Array[int] = run_cell(name, name, DuelClashSim.BEST, 70)
		for data: Array[int] in [mirror, best, casual]:
			assert_between(data[0], 0, 100)


func test_adjacent_tiers() -> void:
	var ladder: Array[StringName] = DuelClashBench.LADDER
	for index: int in ladder.size() - 1:
		var weak: StringName = ladder[index]
		var strong: StringName = ladder[index + 1]
		run_cell(weak, strong, DuelClashSim.BEST, 70)
		run_cell(weak, strong, DuelClashSim.BEST, 100)
		run_cell(weak, strong, DuelClashSim.AI, 100)
		run_cell(strong, weak, DuelClashSim.BEST, 70)
	assert_true(true)


func test_wide_gaps() -> void:
	var four: Array[StringName] = DuelClashBench.FOUR
	for a: int in four.size():
		for b: int in four.size():
			if absi(a - b) >= 1 and a != b:
				run_cell(four[a], four[b], DuelClashSim.BEST, 70)
	assert_true(true)
