# 需求：REQ-M13-PRESENT   验收：无（A2 海上对账第二批：定稿帧 01 舰队栏、帧 03 “点击驶往”纸签）
extends GutTest


func test_values_keep_clear_of_compass_even_with_four_digits() -> void:
	for pair: Vector2i in [Vector2i(20, 20), Vector2i(150, 150), Vector2i(1200, 1200)]:
		var bar: HdFleetBar = _bar(Vector2i(80, 80), pair)
		await wait_process_frames(3)
		var gap: float = 1.0e6
		for each: HdProgressBar in bar.bars:
			gap = minf(gap, _left(bar.compass) - each.value_label.get_global_rect().end.x)
		assert_gte(gap, HdFleetBar.DIAL_GAP * bar._k - 1.0, "%s 离罗盘" % pair)
		assert_lte(bar.size.x, HdFleetBar.WIDTH * bar._k + 0.5, "%s 没把栏撑宽" % pair)
		assert_almost_eq(
			bar.bars[0]._bar.get_global_rect().end.x,
			bar.bars[1]._bar.get_global_rect().end.x,
			0.5,
			"两条右端对齐"
		)


func test_chart_icon_and_word_sit_together() -> void:
	var bar: HdFleetBar = _bar(Vector2i(80, 80), Vector2i(60, 80))
	var style: StyleBoxTexture = StyleBoxTexture.new()
	bar.chart_button.add_theme_stylebox_override(&"normal", style)
	bar.set_chart_caption("海图")
	assert_eq(bar.chart_button.alignment, HORIZONTAL_ALIGNMENT_LEFT)
	var font: Font = bar.chart_button.get_theme_font(&"font")
	var px: int = bar.chart_button.get_theme_font_size(&"font_size")
	var word: float = font.get_string_size("海图", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var group: float = (HdFleetBar.CHART_ICON + HdFleetBar.CHART_GAP) * bar._k + word
	var expected: float = maxf(0.0, (HdFleetBar.CHART_SIZE.x * bar._k - group) * 0.5)
	assert_almost_eq(style.content_margin_left, expected, 0.01, "整组居中")


func test_tip_spot_flips_at_screen_edge() -> void:
	var safe: Rect2 = Rect2(0, 0, 1920, 1080)
	var tip: Vector2 = Vector2(250, 50)
	var right: Vector2 = SeaQuickLink.tip_spot(Rect2(900, 300, 130, 80), tip, safe, 18)
	assert_eq(right, Vector2(1048, 315), "名牌右侧、上下居中")
	var left: Vector2 = SeaQuickLink.tip_spot(Rect2(1700, 300, 130, 80), tip, safe, 18)
	assert_eq(left, Vector2(1432, 315), "右侧放不下换左侧")


func test_tip_hidden_without_wayfinding_or_hover() -> void:
	var link: SeaQuickLink = autofree(SeaQuickLink.new())
	for part: Node in [link.ring, link.dock, link._board]:
		autofree(part)
	assert_eq(link.tip_port(), -1, "指引层没挂")
	link._place_tip()
	assert_null(link._tip)


func _left(control: Control) -> float:
	return control.get_global_rect().position.x


func _bar(durability: Vector2i, crew: Vector2i) -> HdFleetBar:
	HdFleetBar.reset_collapsed()
	var bar: HdFleetBar = HdFleetBar.new()
	add_child_autofree(bar)
	bar.fit(1.0)
	bar.size = Vector2(HdFleetBar.WIDTH, HdFleetBar.HEIGHT)
	bar.show_ship(null, "圣克鲁斯号", [durability, crew], ["耐久", "水手"])
	return bar
