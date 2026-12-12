# 验收：无（RC-114：设置“恢复默认”确认框太高，RCW-0057）
# RC-114（RCW-0057）：确认小窗的高度只容得下问句和“是 / 否”，不留大块空白。
# 问句标签自动换行，第一次排版时还没有宽度，会按逐字换行算出很高的最小尺寸。
extends GutTest

const AREAS: Array[Rect2] = [Rect2(0, 0, 1280, 686), Rect2(0, 0, 1920, 1080)]


func test_restore_prompt_hugs_question_on_first_open() -> void:
	for area: Rect2 in AREAS:
		var prompt: QuitPrompt = QuitPrompt.new()
		prompt.top_level = true
		add_child_autofree(prompt)
		prompt.open(
			TextService.load_from("res://content/text"), TextRef.ui("preferences.restore_confirm")
		)
		prompt.fit_area(area)
		await wait_process_frames(1)
		_assert_compact(prompt, area, "打开后第一帧")
		await wait_process_frames(3)
		_assert_compact(prompt, area, "排版之后")


func test_quit_prompt_hugs_question_on_first_open() -> void:
	var area: Rect2 = AREAS[0]
	var prompt: QuitPrompt = QuitPrompt.new()
	add_child_autofree(prompt)
	prompt.open(TextService.load_from("res://content/text"))
	prompt.fit_area(area)
	await wait_process_frames(3)
	_assert_compact(prompt, area, "退出游戏")


func _assert_compact(prompt: QuitPrompt, area: Rect2, label: String) -> void:
	var button: float = prompt.yes_button().get_combined_minimum_size().y
	var line: float = prompt.get_theme_font_size(&"font_size", &"Label")
	# 问句最多两行，加上按钮和上下边距，不超过按钮高度的 4 倍。
	assert_lt(
		prompt.size.y,
		button * 4.0,
		"%s %s：小窗高 %.0f，按钮高 %.0f" % [area.size, label, prompt.size.y, button]
	)
	assert_lt(prompt.size.y, area.size.y * 0.5, "%s %s：不得占半屏以上" % [area.size, label])
	assert_true(area.encloses(prompt.get_rect()), "%s %s：在可用区内" % [area.size, label])
	assert_gt(line, 0.0)
