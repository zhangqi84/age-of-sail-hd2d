# 需求：REQ-M05-CITY   验收：ACC-M05-CITY、ACC-M13-INPUT
# #326：港内侧栏四行（中文20B3D城市选择器第8..11行）点击入口经 coordinator 转到城市视图。
extends GutTest


class RecordingCityView:
	extends CityViewBase
	var actions: Array[StringName] = []

	func request_sidebar(action: StringName) -> void:
		actions.append(action)


func test_port_sidebar_buttons_route_to_city_view() -> void:
	var host: GameUi = GameUi.new()
	var box: GameTextBox = GameTextBox.new()
	var coordinator: GameUiCoordinator = GameUiCoordinator.new()
	var view: RecordingCityView = RecordingCityView.new()
	add_child_autofree(host)
	add_child_autofree(box)
	add_child_autofree(coordinator)
	add_child_autofree(view)
	coordinator.ui = host
	coordinator.text_box = box
	coordinator.view = view
	coordinator._request_information()
	for action: StringName in [&"organization", &"command", &"menu"]:
		coordinator._request_sidebar(action)
	assert_eq(view.actions, [&"info", &"organization", &"command", &"menu"] as Array[StringName])
	host.active = true
	coordinator._request_sidebar(&"command")
	assert_eq(view.actions.size(), 4, "菜单打开时不再接侧栏点击")


## 10-21 产品决定港内开放情报：港内海上情报按钮都可点，其余三行港内可点。
func test_port_information_button_opens_in_port_and_at_sea() -> void:
	var host: GameUi = GameUi.new()
	var coordinator: GameUiCoordinator = GameUiCoordinator.new()
	add_child_autofree(host)
	add_child_autofree(coordinator)
	coordinator.ui = host
	coordinator.overlay = SeaOverlay.new()
	add_child_autofree(coordinator.overlay)
	coordinator._label_sidebar(GameFlow.Phase.PORT)
	assert_false(coordinator.overlay.info_button.disabled)
	for index: int in range(1, 4):
		assert_false(coordinator.overlay.sidebar_buttons[index].disabled)
	coordinator._label_sidebar(GameFlow.Phase.SEA)
	assert_false(coordinator.overlay.info_button.disabled)
