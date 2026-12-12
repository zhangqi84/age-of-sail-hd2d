# 验收：无（RC-068 DEC-MODERNIZE 名单附注，界面显示回归）
# 旅馆闲聊名单里已在船队的人名后附注“已在船队”。
# MenuOption.note 由界面另画：HD 设施行靠右用次要色、选中时随选中字色，名字本身不变；经典皮肤接在名字后。
extends GutTest


func _option() -> MenuOption:
	var option: MenuOption = MenuOption.make(1, TextRef.ui("common.yes"))
	option.note = TextRef.ui("lodge.in_fleet")
	return option


func _host() -> GameUi:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	return host


func test_hd_row_draws_note_in_secondary_color_without_touching_name() -> void:
	var host: GameUi = _host()
	var button: Button = Button.new()
	add_child_autofree(button)
	button.text = host.label(TextRef.ui("common.yes"))
	DisabledHint.watch(button, _option(), host)
	UiSkinHd.dress_row(button, &"lodge.person", ArtResolver.new())
	assert_eq(button.text, host.label(TextRef.ui("common.yes")), "名字不变")
	var note: Label = button.get_node_or_null(^"Note") as Label
	assert_not_null(note, "附注另画")
	if note == null:
		return
	assert_eq(note.text, host.label(TextRef.ui("lodge.in_fleet")))
	assert_eq(note.horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT, "靠右，不挤掉名字")
	assert_eq(note.get_theme_color(&"font_color"), UiSkinHd.SECONDARY, "次要色")
	button.grab_focus()
	assert_eq(note.get_theme_color(&"font_color"), UiSkinHd.SELECTED, "选中时随选中字色")
