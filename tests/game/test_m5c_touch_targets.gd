# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT
# #207：44pt触控目标扫描。逐个界面用真实组件搭起，遍历全部可见的可点控件
# （BaseButton、LineEdit、SpinBox），断言实际矩形宽高都不小于 UiScale.target()（44pt）。
extends GutTest

const PICK_SPEC_ROWS: int = 30

var host: GameUi
var box: GameTextBox
var coordinator: GameUiCoordinator
var original_size: Vector2i
var _touch_panel_shown: bool = false


## 桌面版默认隐藏屏幕按键面板（travel_input.gd）；本文件测触屏按键，整份测试期间显式打开。
func before_all() -> void:
	_touch_panel_shown = TravelInput.show_touch_panel
	TravelInput.show_touch_panel = true
	# C1 第二步：像素皮肤 b 退役，按 HD 跑。


func after_all() -> void:
	TravelInput.show_touch_panel = _touch_panel_shown


func before_each() -> void:
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	host = GameUi.new()
	box = GameTextBox.new()
	add_child_autofree(host)
	add_child_autofree(box)
	coordinator = GameUiCoordinator.new()
	add_child_autofree(coordinator)
	var settings: AppSettings = AppSettings.new(MemorySaveBackend.new())
	coordinator.platform = DesktopPlatformServices.new()
	coordinator.configure(
		host,
		box,
		settings,
		settings.load_settings(),
		"user://missing-m5c-touch-targets",
		ArtResolver.new("user://missing-m5c-touch-targets")
	)


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	get_window().size = original_size
	coordinator._refresh_scale()
	await get_tree().process_frame


## 返回本次扫描到的可点控件数；不合格的写入 failures。
func scan(root: Node, failures: Array[String]) -> int:
	var count: int = 0
	if root is Control:
		var control: Control = root as Control
		var clickable: bool = control is BaseButton or control is LineEdit or control is SpinBox
		if (
			clickable
			and control.is_visible_in_tree()
			and control.mouse_filter != Control.MOUSE_FILTER_IGNORE
		):
			count += 1
			var rect: Rect2 = control.get_global_rect()
			var minimum: float = UiScale.target() - 0.5
			if rect.size.x < minimum or rect.size.y < minimum:
				failures.append("%s %s" % [control.get_path(), rect.size])
	for child: Node in root.get_children():
		count += scan(child, failures)
	return count


func settle() -> void:
	for frame: int in 3:
		await get_tree().process_frame


func assert_targets(root: Node, label: String) -> void:
	await settle()
	var failures: Array[String] = []
	var count: int = scan(root, failures)
	assert_gt(count, 0, "%s 没有扫描到可点控件" % label)
	assert_eq(failures, [] as Array[String], "%s 触控目标小于44pt" % label)


func menu_spec(id: StringName, rows: int) -> MenuSpec:
	var menu: MenuSpec = MenuSpec.make(id)
	for index: int in rows:
		menu.options.append(MenuOption.make(index, TextRef.ui("common.yes"), index != 1))
	return menu


func table_spec(spec: TableMenuSpec) -> TableMenuSpec:
	spec.id = &"test.table"
	spec.title = TextRef.ui("common.confirm")
	spec.columns = [TextRef.ui("common.yes"), TextRef.ui("common.no")]
	for index: int in PICK_SPEC_ROWS:
		spec.options.append(MenuOption.make(index, TextRef.ui("common.yes"), index % 3 != 0))
		spec.cells.append([TextRef.ui("common.yes"), TextRef.ui("common.no")])
	return spec


func test_table_item_info_and_save_lists() -> void:
	host.choose(table_spec(TableMenuSpec.new()))
	await assert_targets(host._root, "表格列表")
	host.cancel()
	var item: ItemMenuSpec = table_spec(ItemMenuSpec.new()) as ItemMenuSpec
	item.fields = [{"label": TextRef.ui("common.yes"), "value": TextRef.ui("common.no")}]
	host.choose(item)
	await assert_targets(host._root, "物品选择")
	host.cancel()
	var info: InfoPanelSpec = InfoPanelSpec.new()
	info.id = &"test.info"
	info.title = TextRef.ui("common.confirm")
	for index: int in PICK_SPEC_ROWS:
		info.fields.append({"label": TextRef.ui("common.yes"), "value": TextRef.ui("common.no")})
	host.choose(info)
	await assert_targets(host._root, "信息窗")
	host.cancel()
	var save: SaveMenuSpec = SaveMenuSpec.new()
	save.id = &"app.save"
	save.title = TextRef.ui("menu.app.save")
	for index: int in SaveEntryFlow.MANUAL_SLOT_COUNT:
		save.options.append(MenuOption.make(index, TextRef.ui("save.slot", [index + 1])))
		save.slots.append(SaveSlotStatus.new())
	host.choose(save)
	await assert_targets(host._root, "存档槽列表")
	host.cancel()


func test_preferences_help_quit_prompt_and_preference_button() -> void:
	await assert_targets(coordinator.preference_button, "偏好按钮")
	coordinator._open_preferences()
	await assert_targets(coordinator.preferences_panel, "偏好面板")
	coordinator.preferences_panel.help_requested.emit()
	await assert_targets(coordinator.help_panel, "帮助")
	coordinator.help_panel.closed.emit()
	coordinator.preferences_panel.closed.emit()
	coordinator._open_quit_prompt()
	await assert_targets(coordinator.quit_prompt, "退出询问")
	await RealInput.press(self, coordinator.quit_prompt.no_button())


func test_dialogue_next_button_and_travel_controls() -> void:
	var line: FormattedText = FormattedText.new()
	line.text = "ASCII test line"
	box.present(line)
	await assert_targets(box._panel, "对话框")
	box.release_for_quit()
	for sea: bool in [false, true]:
		var travel: TravelInput = TravelInput.new()
		travel.sea = sea
		add_child_autofree(travel)
		await assert_targets(travel, "海上方向键" if sea else "城市方向键")
		travel.queue_free()


func test_city_travel_controls_have_no_dead_confirm_or_menu_buttons() -> void:
	var travel: TravelInput = TravelInput.new()
	add_child_autofree(travel)
	await settle()
	assert_null(travel.find_child("confirm", true, false), "城市不接收确认，不应显示✓")
	assert_null(travel.find_child("menu", true, false), "城市侧栏菜单待#189，不应显示☰")
	assert_not_null(travel.find_child("cancel", true, false))
	var sea: TravelInput = TravelInput.new()
	sea.sea = true
	add_child_autofree(sea)
	await settle()
	for action: String in ["confirm", "cancel", "menu"]:
		assert_not_null(sea.find_child(action, true, false), action)
