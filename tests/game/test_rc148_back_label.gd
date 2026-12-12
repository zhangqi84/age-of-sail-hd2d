# 验收：无（RC-148：设施菜单底部返回键只显示“返”，“回”字被挤掉）
# 返回键先在列表里被配了图标位、开了裁字或带着默认自动换行，迁成页脚带框按钮后要全部撤掉，两个字完整显示。
extends GutTest


func after_each() -> void:
	UiScale.configure(1.0, 100)


func test_footer_back_drops_row_icon_clip_and_wrap() -> void:
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var back: Button = Button.new()
	back.text = "返回"
	# 与 GameUi._button 相同：新建按钮默认自动换行；在设施列表里时还会配图标位、开裁字。
	back.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiSkinHd.dress_row(back, &"facility.lodge", null)
	back.clip_text = true
	assert_not_null(back.icon, "列表行带透明图标位")
	add_child_autofree(back)
	UiSkinHd.style_back(back, 1.5)
	assert_null(back.icon, "带框按钮不配图标")
	assert_false(back.clip_text, "不裁字")
	assert_eq(back.autowrap_mode, TextServer.AUTOWRAP_OFF, "不折行")
	await wait_process_frames(2)
	var font: Font = back.get_theme_font(&"font")
	var size: int = back.get_theme_font_size(&"font_size")
	var text_width: float = font.get_string_size("返回", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	assert_gt(back.size.x, text_width, "按钮宽度装得下两个字")
	assert_lte(font.get_height(size), back.size.y, "一行文字高度在按钮里，“回”不会折到第二行被挤出框外")
