# 验收：无（11-02 用户发现：HD 设施顶栏日期与“金块＋金币”叠在一起）
# 刚改过文字或字号时 Label 最小尺寸要等下一帧才更新，顶栏按旧宽度排版就会重叠。
# 同一帧里改成更长的地名、日期、金额，各字段（含图标位）互不重叠，也不压到左侧场景字段。
extends GutTest


func _bar(width: float) -> HdTopBar:
	var bar: HdTopBar = HdTopBar.new()
	add_child_autofree(bar)
	bar.size = Vector2(width, UiScale.px(56))
	return bar


func _assert_apart(bar: HdTopBar, note: String) -> void:
	var labels: Array[Label] = [bar.left_label]
	labels.append_array(bar.right_labels)
	var slots: Array[Rect2] = bar.icon_slots()
	for index: int in range(1, labels.size()):
		var before: Label = labels[index - 1]
		var after: Label = labels[index]
		var gap: float = slots[index].position.x - before.get_rect().end.x
		assert_gt(gap, 0.0, "%s：字段 %d 的图标位压到前一个字段（差 %.1f）" % [note, index, gap])
		var font: Font = after.get_theme_font(&"font")
		var font_size: int = after.get_theme_font_size(&"font_size")
		var width: float = (
			font.get_string_size(after.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		)
		assert_true(after.size.x + 0.5 >= width, "%s：字段 %d 宽度量小了" % [note, index])


func test_fields_never_overlap_after_same_frame_changes() -> void:
	var bar: HdTopBar = _bar(1500.0)
	var keys: Array[String] = ["status.port", "status.date", "status.gold"]
	bar.set_fields("里斯本－酒馆", ["1522年5月2日 08:00", "2,345 金币"], {}, keys)
	_assert_apart(bar, "短文字")
	bar.set_fields("圣多明各－造船厂", ["1522年12月22日 18:40", "12 金块 2,345,678 金币"], {}, keys)
	_assert_apart(bar, "同一帧换长文字")
	await get_tree().process_frame
	_assert_apart(bar, "下一帧")


## 设施顶栏按内容伸长，最多到给定宽度；再放不下时缩字，最后一个字段不出栏。
func test_fit_width_grows_then_shrinks_font() -> void:
	var bar: HdTopBar = _bar(400.0)
	var keys: Array[String] = ["status.port", "status.date", "status.gold"]
	bar.set_fields("圣多明各－造船厂", ["1522年12月22日 18:40", "12 金块 2,345,678 金币"], {}, keys)
	bar.fit_width(400.0, 4000.0)
	assert_gt(bar.size.x, 400.0, "按内容伸长")
	_assert_apart(bar, "伸长后")
	var last: Label = bar.right_labels[1]
	assert_true(last.get_rect().end.x <= bar.size.x, "最后一个字段不出栏")
	var natural: float = bar.size.x
	bar.fit_width(400.0, natural * 0.85)
	_assert_apart(bar, "夹住宽度后缩字")
	assert_true(last.get_rect().end.x <= bar.size.x, "缩字后不出栏")
	assert_lt(
		last.get_theme_font_size(&"font_size"), UiScale.font_size(UiSkinHd.TOPBAR_SIZE), "字号缩小了"
	)


## A2 城市 15（主导 11-20 定）：港内顶栏数值变了那一格闪金一次（约 0.4 秒）；没变的格、海上（不开闪）都不闪。
func test_changed_value_flashes_gold_once() -> void:
	var bar: HdTopBar = _bar(1500.0)
	var keys: Array[String] = ["status.port", "status.date", "status.gold"]
	bar.flash_changes = true
	bar.set_fields("里斯本", ["1522年5月2日 08:00", "2,345 金币"], {}, keys)
	assert_eq(bar.flashing, [] as Array[int], "第一次写入不闪")
	bar.set_fields("里斯本", ["1522年5月2日 08:00", "2,300 金币"], {}, keys)
	assert_eq(bar.flashing, [1] as Array[int], "只闪变了的资金格")
	var label: Label = bar.right_labels[1]
	var ink_color: Color = bar.right_labels[0].get_theme_color(&"font_color")
	assert_eq(label.get_theme_color(&"font_color"), ink_color, "字保持墨色，亮的是底下的金色光斑")
	await get_tree().process_frame
	assert_true(bar._flash_level.has(1), "资金格有光斑")
	assert_gt(bar._flash_level[1], 0.5, "刚闪时光斑最亮")
	var area: Rect2 = bar.flash_area(1)
	var cuts: Array[float] = bar.separators()
	assert_gt(area.position.x, cuts[1], "光斑在资金格左边那道分隔线右侧，不伸进日期格")
	assert_true(Rect2(Vector2.ZERO, bar.size).encloses(area), "光斑收在顶栏以内")
	assert_gt(area.position.y, 0.0, "不盖上边框")
	assert_lt(area.end.y, bar.size.y, "不盖下边框")
	assert_gt(area.size.y, bar.size.y * 0.5, "光斑有实在的高度（11-20 实拍曾算成零高）")
	assert_gt(area.size.x, 0.0)
	# 换羊皮纸切图（城市顶栏）同样有高度。
	bar.set_art(ArtResolver.new())
	bar.parchment = true
	await get_tree().process_frame
	var paper_area: Rect2 = bar.flash_area(1)
	assert_gt(paper_area.size.y, bar.size.y * 0.5, "羊皮纸顶栏光斑也有高度")
	await get_tree().create_timer(HdTopBar.FLASH_SECONDS + 0.2).timeout
	assert_eq(bar.flashing, [] as Array[int], "约 0.4 秒后收")
	assert_true(bar._flash_level.is_empty(), "光斑收掉")
	bar.flash_changes = false
	bar.set_fields("里斯本", ["1522年5月3日 08:00", "2,300 金币"], {}, keys)
	assert_eq(bar.flashing, [] as Array[int], "不开闪时不闪（海上每天都在变）")
