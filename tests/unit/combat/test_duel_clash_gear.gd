# 需求：DEC-DUEL-CARDS docs/design/duel-cards.md §5、§8   验收：无（重做稿规格待用户确认，尚未编验收族）
# 重做稿名器模拟（定稿基准，见 DuelClashBench.recommended）：带一件名器打同档普通对手；名器武器对名器护具的克制表。
# 双方都按 AI 打，只看装备差。
extends GutTest


func before_all() -> void:
	DuelClashBench.recommended()


func after_all() -> void:
	DuelClashBench.reset()


func test_single_gear_vs_plain() -> void:
	for tier: StringName in [&"middle", &"strong"]:
		for armor: StringName in DuelClashBench.NAMED_ARMORS:
			var data: Array[int] = DuelClashBench.cell(
				DuelClashBench.armed(tier, &"", armor),
				DuelClashBench.armed(tier, &"", &""),
				DuelClashSim.AI,
				100,
				0xbeef
			)
			gut.p(DuelClashBench.line("单件 %s 带%s 对普通" % [tier, DuelClashBench.label(armor)], data))
		for weapon: StringName in DuelClashBench.NAMED_WEAPONS:
			var data: Array[int] = DuelClashBench.cell(
				DuelClashBench.armed(tier, weapon, &""),
				DuelClashBench.armed(tier, &"", &""),
				DuelClashSim.AI,
				100,
				0xbeef
			)
			gut.p(DuelClashBench.line("单件 %s 带%s 对普通" % [tier, DuelClashBench.label(weapon)], data))
	var casual: Array[int] = DuelClashBench.cell(
		DuelClashBench.armed(&"middle", &"", &"original:item:75"),
		DuelClashBench.armed(&"strong", &"", &""),
		DuelClashSim.BEST,
		70,
		0xbeef
	)
	gut.p(DuelClashBench.line("单件 中等七成带圣骑士甲 对强者普通", casual))
	assert_true(true)


## 行：玩家的名器武器（护具普通）；列：对手的名器护具（武器普通）。强者档。
func test_weapon_vs_armor_matrix() -> void:
	for weapon: StringName in DuelClashBench.NAMED_WEAPONS:
		for armor: StringName in DuelClashBench.NAMED_ARMORS:
			var data: Array[int] = DuelClashBench.cell(
				DuelClashBench.armed(&"strong", weapon, &""),
				DuelClashBench.armed(&"strong", &"", armor),
				DuelClashSim.AI,
				100,
				0xface
			)
			gut.p(
				DuelClashBench.line(
					"矩阵 %s 对 %s" % [DuelClashBench.label(weapon), DuelClashBench.label(armor)], data
				)
			)
	assert_true(true)
