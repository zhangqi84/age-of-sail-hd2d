# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# #290：显式窗口360×640/720×1280/1080×1920与DPI1/2/3独立组合；不代表真机。
extends HdReleaseTest

var response: Choice


func before_each() -> void:
	await super.before_each()
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))


func after_each() -> void:
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	await get_tree().process_frame
	await super.after_each()


func label(ref: TextRef) -> String:
	var result: String = String(ref.id)
	for argument: Variant in ref.args:
		if argument is TextRef:
			var nested: TextRef = argument
			result += label(nested)
		else:
			result += str(argument)
	return result


func table() -> TableMenuSpec:
	var spec: TableMenuSpec = TableMenuSpec.new()
	spec.title = TextRef.ui("test")
	spec.columns = [TextRef.ui("caption"), TextRef.ui("value")]
	for index: int in 96:
		spec.options.append(MenuOption.make(800 + index, TextRef.ui("item")))
		(
			spec
			. cells
			. append(
				[
					TextRef.of(&"超长人物装备名字与全部技能字段"),
					TextRef.of(&"嵌套参数", [TextRef.of(&"原始稳定文本身份"), 65535]),
				]
			)
		)
	return spec


func open(host: GameUi, spec: MenuSpec) -> void:
	response = await host.choose(spec)


func settle() -> void:
	for frame: int in 4:
		await get_tree().process_frame


## ACC-M13-INPUT-C18
func test_touch_targets_and_long_text_in_all_scale_layout_combinations() -> void:
	for layout: StringName in [&"classic", &"modern"]:
		for window: Vector2i in [Vector2i(360, 640), Vector2i(720, 1280), Vector2i(1080, 1920)]:
			for percent: int in [80, 100, 125, 150]:
				var baseline_rows: int = -1
				for device: float in [1.0, 2.0, 3.0]:
					get_window().size = window
					UiScale.configure(device, percent, Vector2(window))
					var host: GameUi = GameUi.new()
					host.layout = layout
					add_child_autofree(host)
					open(host, table())
					await settle()
					var context: String = (
						"%s window%s dpi%s percent%s" % [layout, window, device, percent]
					)
					var panel: ListPanel = host._table_panel
					assert_not_null(panel, context)
					assert_gt(panel.buttons.size(), 0, context)
					assert_gt(panel.page_count(), 1, context)
					for button: Button in panel.buttons:
						assert_gte(button.size.x / device, 44.0, context + "宽至少44pt")
						assert_gte(button.size.y / device, 44.0, context + "高至少44pt")
					assert_gte(panel._previous.size.y / device, 44.0, context)
					assert_gte(panel._next.size.y / device, 44.0, context)
					var frame: Rect2 = host._panel.get_global_rect()
					assert_gte(frame.position.x, 0.0, context)
					assert_lte(frame.end.x, float(window.x), context + "面板不越过窄窗右边")
					assert_lte(frame.end.y, float(window.y), context + "面板不越过窄窗底边")
					if baseline_rows < 0:
						baseline_rows = panel.rows_per_page
					else:
						assert_lte(panel.rows_per_page, baseline_rows, context + "物理下限可减少页容量")
					panel.buttons[0].grab_focus()
					assert_string_contains(panel.selected_text.text, "超长人物装备名字与全部技能字段")
					host.cancel()
					host.queue_free()
					await settle()


## ACC-M13-INPUT-C19
func test_scale_refresh_recomputes_page_capacity_without_viewport_resize() -> void:
	var panel: ListPanel = ListPanel.new()
	add_child_autofree(panel)
	panel.build(table(), label)
	panel.fit_area(Vector2(400, 600))
	var before: int = panel.rows_per_page
	var previous: float = UiScale.factor
	UiScale.configure(1.0, 150, Vector2(1280, 720))
	UiScale.rescale_controls(panel, UiScale.factor / previous)
	await settle()
	assert_lt(panel.rows_per_page, before, "字号变大而可用区域不变时必须减少每页行数")
	assert_gte(panel.buttons[0].custom_minimum_size.y, 72.0)


## ACC-M13-INPUT-C20
func test_info_window_preserves_long_nested_text_in_narrow_scroll_area() -> void:
	get_window().size = Vector2i(360, 640)
	UiScale.configure(1.0, 100, Vector2(360, 640))
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.new()
	host.text_service._packages = {
		"zh_Hans":
		{
			"nested_long": {"text": "完整信息".repeat(16), "controls": []},
			"outer_value": {"text": "{0:s} {1:d}", "controls": []},
		}
	}
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.title = TextRef.ui("test")
	for index: int in 24:
		(
			spec
			. fields
			. append(
				{
					"label": TextRef.of(StringName("字段" + str(index))),
					"value": TextRef.of(&"outer_value", [TextRef.of(&"nested_long"), 65535]),
				}
			)
		)
	open(host, spec)
	await settle()
	var panel: ListPanel = host._table_panel
	assert_true(panel is InfoWindow)
	assert_gt(panel.page_count(), 1)
	await RealInput.press(self, panel.buttons[0])
	assert_true(host.active)
	assert_string_contains(panel.selected_text.text, "完整信息".repeat(16))
	panel.turn_page(1)
	await settle()
	await RealInput.press(self, panel.buttons[0])
	assert_string_contains(panel.selected_text.text, "完整信息".repeat(16))
	assert_true(host.active)
	assert_string_contains(panel.selected_text.text, "-1")  # 原WORD 65535经%d按有符号显示。
	host.cancel()
