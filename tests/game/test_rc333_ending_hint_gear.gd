# 验收：无（RC-333 RCW-0184/0192：结局尾声与制作名单右上的“跳过”压在齿轮钮下）
# 齿轮钮常驻安全区右上角（56 宽、右边距 16，1920 设计值）；片尾滚动的提示条与对白段同位，右端让开齿轮。
extends GutTest

const GEAR_SPAN: float = 56.0 + 16.0


func after_each() -> void:
	UiScale.configure(1.0, 100)


func test_scrolling_hints_clear_gear_like_story() -> void:
	for viewport: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080)]:
		UiScale.configure(1.0, 100, viewport)
		var k: float = UiScale.factor / 1.5
		var ends: Array[float] = []
		for scrolling: bool in [false, true]:
			var hints: EndingHints = EndingHints.new(func() -> void: pass)
			add_child_autofree(hints.strip)
			add_child_autofree(hints.skip)
			if scrolling:
				hints.scrolling()
			else:
				hints.story()
			hints.layout(viewport, Vector2.ZERO, k, true)
			var right: float = hints.strip.position.x + hints.strip.size.x
			assert_lte(right, viewport.x - GEAR_SPAN * k, "%s 提示条右端让开齿轮" % viewport)
			ends.append(right)
		assert_almost_eq(ends[1], ends[0], 1.0, "%s 片尾与对白段同位" % viewport)
