# 验收：无（信息窗版式 B 评审：城市里的水手比例窗回退成只露“航海”一行，盘点 #13 要三行全露）
# 窗内收起按键提示后，表格仍按选项数定高：三行不翻页、不靠滚动。
extends GutTest

var original_size: Vector2i


func before_each() -> void:
	original_size = get_window().size


func after_each() -> void:
	get_window().size = original_size
	UiScale.configure(1.0, 100)
	await get_tree().process_frame


func _ratio() -> InfoPanelSpec:
	var info: InfoPanelSpec = InfoPanelSpec.new()
	info.id = &"fleet.crew.ratio"
	info.title = TextRef.ui("common.confirm")
	info.cancellable = true
	for index: int in 3:
		info.fields.append({"label": TextRef.ui("common.yes"), "value": TextRef.ui("common.no")})
	return info


func test_ratio_window_shows_all_three_rows() -> void:
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = size
		UiScale.configure(1.0, 100, Vector2(size))
		var host: GameUi = GameUi.new()
		add_child_autofree(host)
		host.text_service = TextService.load_from("res://content/text")
		host.choose(_ratio())
		await wait_process_frames(4)
		var panel: ListPanel = host._table_panel
		print(
			"RATIO ",
			size,
			" panel=",
			host._panel.size,
			" overhead=",
			TableLayout.overhead(host),
			" exact=",
			TableLayout.exact_height(host),
			" fixed=",
			panel._fixed_height(),
			" rows=",
			panel.rows_per_page,
			" avail=",
			panel._available_size,
			" hint=",
			host._hint.visible
		)
		assert_false(host._hint.visible, "%s：按键提示收起" % size)
		assert_gte(panel.rows_per_page, 3, "%s：三行全露" % size)
		assert_eq(panel.page_count(), 1, "%s：不用翻页" % size)
		host.queue_free()
		await get_tree().process_frame


## RC-311（RC11）：水手比例的数值与同行标题同色；标题换成纸面深墨后，数值不能还留原色而像不可选。
func test_stepper_value_follows_caption_ink() -> void:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	var info: InfoPanelSpec = InfoPanelSpec.new()
	info.id = &"fleet.crew.ratio"
	info.title = TextRef.ui("common.confirm")
	info.cancellable = true
	info.fields.append(
		{
			"label": TextRef.ui("common.yes"),
			"value": TextRef.ui("common.no"),
			"minus": 0,
			"plus": 1,
			"arrows": true
		}
	)
	host.choose(info)
	await wait_process_frames(3)
	var row: HBoxContainer = host.find_child("Steppers", true, false).get_child(0) as HBoxContainer
	var labels: Array[Node] = row.find_children("*", "Label", false, false)
	assert_eq(labels.size(), 2, "标题与数值两个标签")
	if labels.size() != 2:
		return
	var caption: Label = labels[0]
	var value: Label = labels[1]
	caption.add_theme_color_override(&"font_color", ParchmentSkin.INK)
	assert_eq(value.get_theme_color(&"font_color"), ParchmentSkin.INK, "数值跟着标题换深墨")


## RC-311（RC13 RCW-0191）：港内子菜单换成纸面后，加减行的行名与数值都要深墨，不能留深底用的浅字。
func test_paper_sub_panel_inks_stepper_rows() -> void:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	var info: InfoPanelSpec = InfoPanelSpec.new()
	info.id = &"fleet.crew.ratio"
	info.title = TextRef.ui("common.confirm")
	info.cancellable = true
	info.fields.append(
		{
			"label": TextRef.ui("common.yes"),
			"value": TextRef.ui("common.no"),
			"minus": 0,
			"plus": 1,
			"arrows": true
		}
	)
	host.choose(info)
	await wait_process_frames(3)
	HdSubPanel._ink_steppers(host)
	var steppers: Node = host.find_child("Steppers", true, false)
	var labels: Array[Node] = steppers.find_children("*", "Label", true, false)
	assert_gte(labels.size(), 2, "行名与数值")
	for label: Node in labels:
		assert_eq(
			(label as Label).get_theme_color(&"font_color"),
			ParchmentSkin.INK,
			(label as Label).text
		)


func _ratio_rows(port: bool) -> Array[Label]:
	var saved: Array = [HdMenuLayout.art, HdMenuLayout.anchor, HdMenuLayout.bottom_align]
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.anchor = Rect2(1200, 128, 360, 800) if port else Rect2()
	HdMenuLayout.bottom_align = port
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	var task: Callable = func() -> void: await host.choose(_ratio_steppers())
	task.call()
	await wait_process_frames(3)
	HdMenuLayout.art = saved[0]
	HdMenuLayout.anchor = saved[1]
	HdMenuLayout.bottom_align = saved[2]
	var labels: Array[Label] = []
	var steppers: Node = A3Screens.of(host).duty.sheet
	for label: Node in steppers.find_children("Duty*", "Label", true, false):
		labels.append(label as Label)
	return labels


func _ratio_steppers() -> InfoPanelSpec:
	var info: InfoPanelSpec = InfoPanelSpec.new()
	info.id = &"fleet.crew.ratio"
	info.title = TextRef.ui("common.confirm")
	info.cancellable = true
	for group: int in 3:
		info.fields.append(
			{
				"label": TextRef.ui("common.yes"),
				"value": TextRef.ui("common.no"),
				"minus": 2 * group + 1,
				"plus": 2 * group,
				"arrows": true
			}
		)
	return info


## RC-311（RC14 RCW-0206）：走真实路径（港内排版先换纸、后建信息窗），三行行名与数值都是深墨。
func test_port_ratio_rows_are_ink_through_real_layout() -> void:
	var labels: Array[Label] = await _ratio_rows(true)
	assert_eq(labels.size(), 6, "三行，各有行名与数值")
	for label: Label in labels:
		var ink: Color = label.get_theme_color(&"font_color")
		assert_eq(ink, ParchmentSkin.INK, label.text)


## 港外也采用统一纸面，保留字号和行数。
func test_sea_ratio_rows_use_dark_ink() -> void:
	var labels: Array[Label] = await _ratio_rows(false)
	assert_eq(labels.size(), 6, "海上三行行名与数值")
	for label: Label in labels:
		var ink: Color = label.get_theme_color(&"font_color")
		assert_eq(ink, ParchmentSkin.INK, label.text)
