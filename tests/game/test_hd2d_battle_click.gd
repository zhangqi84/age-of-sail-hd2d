# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：用户 2026-11-05 定海战移动：鼠标点目的地、键盘手柄光标选目的地。路线取 core 的 MovePlan.reach，走到底才算；
# 点船所在格：走过是确定，没走是原地转向；到不了不动。
extends GutTest


func test_plan_follows_core_route() -> void:
	var clicks: Hd2dBattleClickMove = Hd2dBattleClickMove.new()
	var here: Vector2i = Vector2i(10, 10)
	var route: PackedByteArray = PackedByteArray([0, 1, 1])
	var target: Vector2i = here
	for direction: int in route:
		target = CombatGeometry.neighbor(target, direction)
	clicks.on_preview({"reach": {target: route}})
	assert_eq(clicks.plan(here, target, false), 0, "第一步")
	var next: Vector2i = CombatGeometry.neighbor(here, 0)
	assert_eq(clicks._pop(next), 1)
	assert_eq(clicks._steps, [1] as Array[int], "剩下的留到下一次输入")


func test_plan_refuses_unreachable_and_handles_own_cell() -> void:
	var clicks: Hd2dBattleClickMove = Hd2dBattleClickMove.new()
	var here: Vector2i = Vector2i(10, 10)
	assert_eq(clicks.plan(here, Vector2i(20, 10), false), -1, "到不了不走")
	assert_eq(clicks.plan(here, here, false), Hd2dBattleClickMove.TURN, "没走时点自己是原地转向")
	assert_eq(clicks.plan(here, here, true), Hd2dBattleClickMove.COMMIT, "走过之后点船所在格为确定")
