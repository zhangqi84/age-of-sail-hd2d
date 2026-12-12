# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 海战选格的方向键走法（共用件 BattleGridNavigation，HD 海战视图与点选移动都用它）：
# 原版的绕回与世界坐标奇偶。C1 第二步从 test_classic_combat 挪来。
extends GutTest


func test_grid_navigation_uses_original_wrap_and_world_parity() -> void:
	assert_eq(BattleGridNavigation.next_cursor(0, 0x1c, 0), 1)
	assert_eq(BattleGridNavigation.next_cursor(0, 0x1d, 0), 12)
	assert_eq(BattleGridNavigation.next_cursor(0, 0x1e, 0), 143)
	assert_eq(BattleGridNavigation.next_cell(Vector2i(4, 8), 0x1f, Vector2i(4, 8)), Vector2i(4, 9))
