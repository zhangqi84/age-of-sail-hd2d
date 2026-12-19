# 验收：无（RC-307 P2，RCW-0179：城内情报→舰船情报→选船详情，鼠标点右下“返回”只高亮不关闭）
# HD 羊皮纸情报窗（InfoDossierView）的“返回”钮：鼠标单击（中央、左半）就交回取消，回上一级。
extends GutTest

const TOP_LAYER: int = 100

var host: GameUi
var art: ArtResolver
var window_size: Vector2i
var answers: Array[Choice] = []


func before_each() -> void:
	GameInputActions.register()
	window_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	host.layer = TOP_LAYER
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	answers.clear()


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	host.info_dossier.hide()
	HdMenuLayout.art = art
	get_window().size = window_size
	await get_tree().process_frame


func _spec(id: StringName) -> InfoPanelSpec:
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = id
	spec.title = TextRef.of(&"fixture:ship")
	spec.fields.append(
		InformationText.labeled(
			&"durability", TextRef.of(&"fixture:dur"), TextRef.of(&"fixture:30")
		)
	)
	return spec


func _open(id: StringName) -> Button:
	var ask: Callable = func() -> void: answers.append(await host.choose(_spec(id)))
	ask.call()
	await wait_process_frames(4)
	var back: Button = null
	var label: String = host.label(TextRef.ui("common.back"))
	for node: Node in host.info_dossier.find_children("*", "Button", true, false):
		var button: Button = node as Button
		if button.text == label and button.is_visible_in_tree():
			back = button
	return back


func _click(at: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	Input.parse_input_event(motion)
	await get_tree().process_frame
	for pressed: bool in [true, false]:
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = at
		click.global_position = at
		Input.parse_input_event(click)
		await get_tree().process_frame
	await wait_process_frames(2)


func _check(id: StringName, offset: float, what: String) -> void:
	var back: Button = await _open(id)
	assert_not_null(back, "有返回钮")
	if back == null:
		return
	var rect: Rect2 = back.get_global_rect()
	await _click(rect.position + Vector2(rect.size.x * offset, rect.size.y * 0.5))
	assert_eq(answers.size(), 1, "%s 单击返回就关闭" % what)
	if answers.size() == 1:
		assert_true(answers[0].cancelled, "交回取消，回船名列表")
	assert_false(host.info_dossier.visible, "情报窗收起")


func test_ship_detail_back_center_click_closes() -> void:
	await _check(InfoDossierView.SHIP, 0.5, "舰船情报中央")


func test_ship_detail_back_left_click_closes() -> void:
	await _check(InfoDossierView.SHIP, 0.25, "舰船情报左半")


func test_person_detail_back_click_closes() -> void:
	await _check(InfoDossierView.PERSON, 0.5, "人物情报")


## 实机条件：城内从锚钮命令列打开情报（命令列展开、压暗层在场），详情的“返回”要点得动；
## 点击也不能落到底下的命令列（RCW-0179 伴随：根菜单高亮跳到“随身物”）。
func test_back_click_with_city_menu_open() -> void:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	var coordinator: GameUiCoordinator = GameUiCoordinator.new()
	add_child_autofree(coordinator)
	var settings: AppSettings = AppSettings.new(MemorySaveBackend.new())
	coordinator.platform = DesktopPlatformServices.new()
	host.layer = 10
	coordinator.configure(
		host,
		box,
		settings,
		settings.load_settings(),
		"user://missing-rc307",
		ArtResolver.new("user://missing-rc307")
	)
	var hud: GameHud = coordinator.hud
	assert_not_null(hud)
	if hud == null:
		return
	hud.set_phase(GameFlow.Phase.PORT)
	hud.set_menu_open(true)
	await wait_process_frames(2)
	var requested: Array[StringName] = []
	hud.sidebar_requested.connect(func(action: StringName) -> void: requested.append(action))
	for offset: float in [0.5, 0.25]:
		answers.clear()
		var back: Button = await _open(InfoDossierView.SHIP)
		assert_not_null(back)
		if back == null:
			return
		var rect: Rect2 = back.get_global_rect()
		await _click(rect.position + Vector2(rect.size.x * offset, rect.size.y * 0.5))
		assert_eq(answers.size(), 1, "命令列展开时单击返回就关闭（%s）" % offset)
		if host.active:
			host.cancel()
			await wait_process_frames(2)
	assert_eq(requested, [] as Array[StringName], "点击没落到底下的命令列")


# RC-420：按下“返回”与松开之间来了界面倍率通知（倍率也变了），这次点击照样交回取消。
func test_rc420_back_click_survives_scale_announce() -> void:
	var back: Button = await _open(InfoDossierView.SHIP)
	assert_not_null(back, "有返回钮")
	if back == null:
		return
	await ScaleClick.press_through_announce(self, back, 125)
	await wait_process_frames(2)
	assert_eq(answers.size(), 1, "按着时来的倍率通知不吞点击")
	if answers.size() == 1:
		assert_true(answers[0].cancelled)


func test_switch_keys_on_person_and_ship_detail() -> void:
	for id: StringName in [InfoDossierView.PERSON, InfoDossierView.SHIP]:
		for key: StringName in [&"app_up", &"app_down"]:
			var spec: InfoPanelSpec = _spec(id)
			spec.can_switch = true
			var ask: Callable = func() -> void: answers.append(await host.choose(spec))
			ask.call()
			await wait_process_frames(2)
			assert_true(host.info_dossier.owns_hints())
			var event: InputEventAction = InputEventAction.new()
			event.action = key
			event.pressed = true
			assert_true(host.info_dossier.handle_input(event))
			var response: Choice = answers.back()
			assert_eq(
				response.value, InfoPanelSpec.PREVIOUS if key == &"app_up" else InfoPanelSpec.NEXT
			)
