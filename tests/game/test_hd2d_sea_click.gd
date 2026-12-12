# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-056（Codex RCW-0013，主导 2026-10-27 定修法）：海上点到任意点航行选框外的海面或名牌时，
# 按点击方向收到选框边上那一格；船不在选框里时把点击格夹进选框。
extends GutTest

const BOX: Rect2i = Rect2i(Vector2i(10, 10), Vector2i(23, 23))


func test_inside_box_is_kept() -> void:
	assert_eq(Hd2dSeaClick.toward_box(Vector2i(20, 20), Vector2i(12, 30), BOX), Vector2i(12, 30))


func test_outside_goes_to_box_edge_toward_click() -> void:
	var ship: Vector2i = Vector2i(20, 20)
	var west: Vector2i = Hd2dSeaClick.toward_box(ship, Vector2i(-30, 20), BOX)
	assert_eq(west, Vector2i(10, 20), "正西收到西边")
	var corner: Vector2i = Hd2dSeaClick.toward_box(ship, Vector2i(60, 60), BOX)
	assert_true(BOX.has_point(corner), "落在选框里")
	assert_eq(corner, Vector2i(32, 32), "东南对角收到东南角")
	var steep: Vector2i = Hd2dSeaClick.toward_box(ship, Vector2i(24, 0), BOX)
	assert_eq(steep.y, 10, "偏北收到北边")
	assert_between(steep.x, 20, 24, "沿着点击方向")


func test_ship_outside_box_clamps_click() -> void:
	assert_eq(Hd2dSeaClick.toward_box(Vector2i(0, 0), Vector2i(-5, 50), BOX), Vector2i(10, 32))
