# 需求：DEC-DUEL-CARDS docs/design/duel-cards.md §8、§12   验收：无（重做稿规格待用户确认，尚未编验收族）
# 定稿基准上的开关对照：起手动作的读出率（满分 / 七成玩家各取几档）、先手权（开 / 关）；看对等、差一档与平局率。
extends GutTest


func before_each() -> void:
	DuelClashBench.recommended()


func after_all() -> void:
	DuelClashBench.reset()


func tier(name: StringName) -> Callable:
	return func() -> DuelClashSim.Fighter: return DuelClashBench.make(name)


func show(label: String, a: Callable, b: Callable, policy: StringName, skill: int) -> void:
	var data: Array[int] = DuelClashBench.cell(a, b, policy, skill, 0x5eed)
	gut.p(DuelClashBench.line(label, data))


func summary(tag: String) -> void:
	for t: StringName in DuelClashBench.FOUR:
		show("扫 %s 对等%s 满分" % [tag, t], tier(t), tier(t), DuelClashSim.BEST, 100)
		show("扫 %s 对等%s 七成" % [tag, t], tier(t), tier(t), DuelClashSim.BEST, 70)
	var ladder: Array[StringName] = DuelClashBench.LADDER
	for index: int in ladder.size() - 1:
		show(
			"扫 %s 差一档%s 七成弱" % [tag, ladder[index]],
			tier(ladder[index]),
			tier(ladder[index + 1]),
			DuelClashSim.BEST,
			70
		)


## 读出率：[满分玩家, 七成玩家]。0 等于没有起手动作；100 等于每次都看懂。
func test_read_rates() -> void:
	for rates: Vector2i in [
		Vector2i(0, 0), Vector2i(60, 30), Vector2i(100, 60), Vector2i(100, 100)
	]:
		DuelClashBench.read_best = rates.x
		DuelClashBench.read_casual = rates.y
		summary("读出%d-%d" % [rates.x, rates.y])
	assert_true(true)


func test_initiative_on_off() -> void:
	DuelClashSim.initiative = false
	summary("先手关")
	assert_true(true)
