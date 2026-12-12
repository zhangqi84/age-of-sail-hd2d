# 验收：无（用户 11-15：羊皮纸卡上的按钮不许白字；未选中细框钮深墨字，禁用淡墨，按亮度阈值防回退）
extends GutTest

## 深墨 #3b2416 的亮度约 0.16；奶油色木钮字约 0.88。纸上按钮字色不得高于此值。
const MAX_LUMINANCE: float = 0.35
const KEYS: Array[StringName] = [
	&"font_color",
	&"font_hover_color",
	&"font_focus_color",
	&"font_pressed_color",
	&"font_hover_pressed_color",
	&"font_disabled_color",
]

var art: ArtResolver


func before_each() -> void:
	GameInputActions.register()
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()


func after_each() -> void:
	HdMenuLayout.art = art
	await get_tree().process_frame


func _assert_dark(button: Button, what: String) -> void:
	for key: StringName in KEYS:
		var color: Color = button.get_theme_color(key)
		assert_lt(color.get_luminance(), MAX_LUMINANCE, "%s 的 %s 不能是浅色字" % [what, key])


func test_paper_button_kinds_use_dark_ink_in_every_state() -> void:
	for kind: String in ["primary", "quiet"]:
		var button: Button = autofree(Button.new())
		ParchmentSkin.button(button, HdMenuLayout.art, kind, 24)
		_assert_dark(button, kind)


func test_wood_buttons_keep_cream_text() -> void:
	var button: Button = autofree(Button.new())
	ParchmentSkin.button(button, HdMenuLayout.art, "step", 24)
	assert_gt(button.get_theme_color(&"font_color").get_luminance(), 0.6, "木钮仍是奶油字")


func test_confirm_card_unfocused_no_is_dark() -> void:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	var spec: ConfirmCardSpec = ConfirmCardSpec.question(TextRef.ui("confirm.ask"))
	var ask: Callable = func() -> void: await host.choose(spec)
	ask.call()
	await wait_process_frames(2)
	var view: ConfirmCardView = host.confirm_card
	assert_eq(get_viewport().gui_get_focus_owner(), view._yes)
	_assert_dark(view._no, "问句卡未选中的“否”")
	host.release_for_quit()


func test_pick_card_unfocused_action_is_dark() -> void:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	var entries: Array[MenuOption] = [MenuOption.make(1, TextRef.ui("common.yes"))]
	var spec: PickListSpec = PickListSpec.make_pick(&"test.pick", entries)
	spec.actions = [
		MenuOption.make(0, TextRef.ui("common.yes")), MenuOption.make(1, TextRef.ui("common.no"))
	]
	var ask: Callable = func() -> void: await host.choose(spec)
	ask.call()
	await wait_process_frames(3)
	var buttons: Array[Button] = A3Screens.of(host).pick_list.action_buttons()
	_assert_dark(buttons[1], "名单卡未选中的动作钮")
	host.release_for_quit()
