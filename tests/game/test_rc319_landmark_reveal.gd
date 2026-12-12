# 验收：无（RC-319：名胜首次发现的全屏演出——有全幅图的发现物铺满全屏，其余照旧出羊皮纸卡）
extends GutTest

var host: GameUi
var art: ArtResolver
var info_art: ArtResolver
var _size: Vector2i


func before_each() -> void:
	GameInputActions.register()
	_size = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	UiScale.configure(1.5, 100, Vector2(1920, 1080))
	art = HdMenuLayout.art
	info_art = InfoWindow.art
	HdMenuLayout.art = ArtResolver.new()
	InfoWindow.art = HdMenuLayout.art
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	await get_tree().process_frame


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	InfoWindow.art = info_art
	get_tree().root.size = _size
	await get_tree().process_frame


func _spec(identifier: int) -> InfoPanelSpec:
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = &"world.discovery_card"
	spec.title = TextRef.ui("menu.world.village")
	var fields: Array[Dictionary] = [
		{"key": &"description", "label": null, "value": TextRef.ui("sea.landing.land")}
	]
	spec.fields.assign(fields)
	spec.discovery_id = identifier
	return spec


## 名单里的 15 处都有全幅图；名单外的没有。
func test_wide_pictures_exist_for_the_listed_landmarks_only() -> void:
	for identifier: int in [0, 2, 23, 28, 33, 34, 44, 47, 60, 61, 67, 72, 77, 88, 97]:
		assert_not_null(
			HdLandmarkReveal.picture_for(InfoWindow.art, identifier),
			"discovery:%d:wide" % identifier
		)
	assert_null(HdLandmarkReveal.picture_for(InfoWindow.art, 1))
	assert_null(HdLandmarkReveal.picture_for(InfoWindow.art, -1))
	assert_null(HdLandmarkReveal.picture_for(null, 0))


## 名胜：全幅图铺满，名称与说明在下方文字带；不出羊皮纸卡；确认键收起并作答。
func test_landmark_fills_the_screen_and_answers_on_confirm() -> void:
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	host.choose(_spec(0))
	await wait_process_frames(3)
	var view: SeaLandingView = host.sea_landing
	assert_true(view.visible and view.reveal.visible)
	assert_false(view.card.visible, "不再出卡")
	assert_not_null(view.reveal.picture.texture)
	var screen: Vector2 = get_viewport().get_visible_rect().size
	assert_eq(view.reveal.picture.size, screen, "图铺满画面")
	assert_eq(view.reveal.name_label.text, "村落")
	assert_eq(view.reveal.body.text, "无人陆地")
	assert_gte(
		view.reveal.name_label.get_global_rect().position.y,
		screen.y * (1.0 - HdLandmarkReveal.BAND) - 1.0,
		"文字在下方 28% 的带里"
	)
	assert_lte(view.reveal.body.get_global_rect().end.y, screen.y, "文字不出屏")
	var press: InputEventAction = InputEventAction.new()
	press.action = &"app_confirm"
	press.pressed = true
	view.handle_input(press)
	assert_eq(answers.size(), 1)
	assert_false(view.visible)


## 普通发现物照旧出卡，不出全屏演出。
func test_ordinary_discovery_still_uses_the_card() -> void:
	host.choose(_spec(1))
	await wait_process_frames(3)
	var view: SeaLandingView = host.sea_landing
	assert_true(view.card.visible)
	assert_false(view.reveal.visible)
	host.submit(Choice.answer(0))


## 原文句尾垫着一串空格（巨石阵有 25 个），留着会把“力。”挤成孤字行：去掉后一行放得下就只占一行。
func test_reveal_body_drops_padding_and_stays_on_one_line() -> void:
	var reveal: HdLandmarkReveal = HdLandmarkReveal.new()
	add_child_autofree(reveal)
	var line: String = "中央部位并排着环状列石的古代巨石建筑物，由巨大的直立石柱和其上部水平排列的石梁构成，把它看成天文台的说法最为有力。"
	var texts: Dictionary = {"kicker": "发现物", "name": "巨石阵", "body": line + " ".repeat(25)}
	reveal.show_reveal(texts, null, 1.0, true)
	await wait_process_frames(2)
	assert_eq(reveal.body.text, line)
	assert_eq(reveal.body.get_line_count(), 1, "1920 宽下一行放得下")
