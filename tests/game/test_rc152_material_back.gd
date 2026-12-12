# 验收：无（RC-152：造船厂选材页点“返回”、按 Esc 都退不出，返回键按了没反应）
# 界面约定：不可取消的菜单不摆“返回”，取消键只给拒绝音、不提交；可取消的设施菜单照常有返回。
# 选材页现按 DEC-SHIPYARD-MATERIAL-BACK 可返回船型选择（见 test_shipyard_purchase）。
extends GutTest

var _hosts: Array[GameUi] = []


func after_each() -> void:
	for host: GameUi in _hosts:
		if is_instance_valid(host):
			host.free()
	_hosts.clear()


func _shipyard_menu(cancellable: bool) -> GameUi:
	var host: GameUi = GameUi.new()
	_hosts.append(host)
	add_child(host)
	var local_theme: Theme = Theme.new()
	local_theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	UiSkin.apply(local_theme, ArtResolver.new())
	host._root.theme = local_theme
	host.text_service = TextService.load_from("res://content/text")
	host.facility_view.open_facility(ArtResolver.new(), &"shipyard", 0, "港口", "造船厂", "", 1)
	var spec: MenuSpec = MenuSpec.make(&"shipyard.material")
	for index: int in 3:
		spec.options.append(MenuOption.make(index, ShipyardNewFlow.material_name(index)))
	spec.cancellable = cancellable
	host.choose(spec)
	return host


func _back_buttons(host: GameUi) -> int:
	var back: String = host.label(TextRef.ui("common.back"))
	var count: int = 0
	for node: Node in host.find_children("*", "Button", true, false):
		var button: Button = node as Button
		if button.text == back and button.is_visible_in_tree():
			count += 1
	return count


func test_uncancellable_menu_has_no_dead_back_button() -> void:
	var host: GameUi = _shipyard_menu(false)
	await wait_process_frames(3)
	assert_eq(_back_buttons(host), 0, "不可取消的选材页不摆返回")
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	host.cancel()
	await wait_process_frames(1)
	assert_eq(answers.size(), 0, "取消键不提交")
	assert_true(host.active, "菜单仍在等选择")


func test_cancellable_menu_keeps_back_button() -> void:
	var host: GameUi = _shipyard_menu(true)
	await wait_process_frames(3)
	assert_eq(_back_buttons(host), 1, "可取消的设施菜单照常有返回")
