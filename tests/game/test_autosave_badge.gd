# 验收：无（11-02 审计 B2，现代化改进，用户批准：自动存档成功时右下角短时角标）
# 进港自动存档写成功（app.autosaved）→ 右下角显示缩小的存档短讯“已自动存档”（乙级短讯，用户 2026-11-03），
# 不挡输入，淡出后收起；
# 写失败不显示角标（照旧弹失败提示）。
extends UiWalkTest


func test_badge_fades_out_and_ignores_mouse() -> void:
	var badge: AutosaveBadge = AutosaveBadge.new()
	add_child_autofree(badge)
	badge.time_scale = 0.05
	badge.show_badge(NoteCardPainter.make("已自动存档", [["里斯本", false]], "save", false, true))
	assert_true(badge.panel.visible)
	assert_gt(badge.panel.size.x, 0.0, "按小卡尺寸排")
	assert_eq(badge.panel.mouse_filter, Control.MOUSE_FILTER_IGNORE, "不挡输入")
	var view: Vector2 = badge.get_viewport().get_visible_rect().size
	var rect: Rect2 = badge.panel.get_global_rect()
	assert_gt(rect.position.x, view.x * 0.5, "在右侧")
	assert_gt(rect.position.y, view.y * 0.5, "在下方")
	assert_true(rect.end.x <= view.x and rect.end.y <= view.y, "不出屏")
	for frame: int in 60:
		await get_tree().process_frame
		if not badge.panel.visible:
			break
	assert_false(badge.panel.visible, "淡出后收起")


func test_autosave_event_shows_badge_with_text() -> void:
	if not ready_to_walk():
		return
	var badge: AutosaveBadge = main.autosave_badge
	badge.time_scale = 0.0
	badge.panel.hide()
	await SaveEntryFlow.autosave(session)
	assert_true(badge.panel.visible, "自动存档成功后显示角标")
	var title: String = badge.content.get("title", "")
	assert_eq(title, main.ui.label(TextRef.ui("save.autosaved")))
	var detail: Array = badge.content.get("detail", [])
	var where: String = detail[0][0]
	assert_false(where.begins_with("ui:"), "文案键已入数据：%s" % where)
