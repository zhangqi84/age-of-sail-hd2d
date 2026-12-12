# 验收：无（A2 海上定稿帧 14：确认卡里放了参谋头像时，右下对白头像不重复画）
extends HdReleaseTest

var host: GameUi
var art: ArtResolver


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	await get_tree().process_frame
	await super.after_each()


func _open(spec: ConfirmCardSpec) -> void:
	var ui: GameUi = host
	var ask: Callable = func() -> void: await ui.choose(spec)
	ask.call()
	await wait_process_frames(2)


func _person() -> Person:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	return state.person(state.player.hero_id)


func test_card_with_a_face_mutes_the_dialog_portrait() -> void:
	var person: Person = _person()
	await _open(ConfirmCardSpec.question(TextRef.ui("confirm.ask"), &"", person))
	var view: ConfirmCardView = host.confirm_card
	assert_true(view.visible)
	assert_not_null(view.find_child("Badge", true, false), "卡左有参谋头像")
	assert_true(view.shows_face(), "卡里有头像：右下对白头像让位")
	await RealInput.press(self, view._no)
	await wait_process_frames(2)
	assert_false(view.shows_face(), "卡收起后不再静音")


func test_card_without_a_face_leaves_the_dialog_portrait() -> void:
	await _open(ConfirmCardSpec.question(TextRef.ui("confirm.ask"), &"icon.status.food"))
	assert_false(host.confirm_card.shows_face(), "物品图标卡不挡对白头像")
