# 验收：无（RC-059 缺陷回归，RCW-0012；RCW-0040 编号列放得下两位数）
# 存读档行：右端主角名不越过日期列，放不下时省略号截断，日期与姓名不再互相覆盖。
extends GutTest


func test_name_column_starts_after_date_on_narrow_row() -> void:
	var button: Button = Button.new()
	add_child_autofree(button)
	button.size = Vector2(900, 72)
	var status: SaveSlotStatus = SaveSlotStatus.new()
	status.valid = true
	status.info = SaveSlotInfo.new()
	status.info.hero_id = 2
	status.info.date = GameDate.new()
	var summary: TextRef = TextRef.ui("save.summary", ["存档 1", "奥托ABCDEF", "", "", "", "伦敦"])
	var option: MenuOption = MenuOption.make(0, summary)
	var labeler: Callable = func(ref: TextRef) -> String: return String(ref.id)
	HdSaveRow.dress(button, option, status, labeler, null, 1.0)
	await get_tree().process_frame
	var labels: Array[Node] = button.get_node(^"HdRow").find_children("*", "Label", false, false)
	assert_eq(labels.size(), 4)
	var date: Label = labels[2]
	var name_label: Label = labels[3]
	# RC-059 余差：姓名列左缘让到本行日期文字右端（不再按日期列框宽 DATE_WIDTH 让位）。
	var font: Font = date.get_theme_font(&"font")
	var ink: float = (
		font
		. get_string_size(
			date.text, HORIZONTAL_ALIGNMENT_LEFT, -1, date.get_theme_font_size(&"font_size")
		)
		. x
	)
	assert_gte(name_label.position.x, date.position.x + ink, "姓名列不压到日期")
	assert_eq(name_label.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS)


## RCW-0040：第十档“存档 10”在编号列里完整显示，不被截成“存档 1”。
func test_number_column_fits_two_digit_slot() -> void:
	for k: float in [1.0, 2.0 / 3.0]:
		var button: Button = Button.new()
		add_child_autofree(button)
		button.size = Vector2(800, 72) * k
		var status: SaveSlotStatus = SaveSlotStatus.new()
		status.valid = true
		status.info = SaveSlotInfo.new()
		status.info.hero_id = 2
		status.info.date = GameDate.new()
		var summary: TextRef = TextRef.ui("save.summary", ["存档 10", "若昂·法雷尔", "", "", "", "亚历山大"])
		var labeler: Callable = func(ref: TextRef) -> String: return String(ref.id)
		HdSaveRow.dress(button, MenuOption.make(9, summary), status, labeler, null, k)
		await get_tree().process_frame
		var labels: Array[Node] = button.get_node(^"HdRow").find_children(
			"*", "Label", false, false
		)
		var number: Label = labels[0]
		var font: Font = number.get_theme_font(&"font")
		var size: int = number.get_theme_font_size(&"font_size")
		var width: float = font.get_string_size("存档 10", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var port: Label = labels[1]
		# 分给编号列的宽度（到港名列左缘为止）；不量标签尺寸，不截断时标签会自己撑到文字宽。
		assert_gte(port.position.x - number.position.x, width, "编号列放得下“存档 10”（k=%s）" % k)
		assert_eq(number.text_overrun_behavior, TextServer.OVERRUN_NO_TRIMMING, "编号列不截断")
		var port_width: float = font.get_string_size("亚历山大港", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		assert_gte(port.size.x, port_width, "港名列仍放得下五个字（k=%s）" % k)


## RC-258：“自动存档1”比编号列宽，原先压到港名“里斯本（最新）”上；空槽“自动存档2”也压到“空存档”上。
## 列表按最宽的编号整列右移，各行港名列左缘对齐；HD 行不挂原生悬停提示（浮字停在列表外面）。
func test_long_autosave_number_shifts_columns_for_all_rows() -> void:
	var labeler: Callable = func(ref: TextRef) -> String: return String(ref.id)
	var status: SaveSlotStatus = SaveSlotStatus.new()
	status.valid = true
	status.info = SaveSlotInfo.new()
	status.info.hero_id = 0
	status.info.date = GameDate.new()
	var empty: SaveSlotStatus = SaveSlotStatus.new()
	var options: Array[MenuOption] = [
		MenuOption.make(0, TextRef.ui("save.summary", ["自动存档1", "若昂", "", "", "", "里斯本（最新）"])),
		MenuOption.make(1, TextRef.ui("save.empty_slot", ["自动存档2"])),
	]
	var plain: Callable = func(value: Variant) -> String: return str(value)
	var texts: Array[String] = []
	for option: MenuOption in options:
		texts.append(HdSaveRow.number_text(option, plain))
	assert_eq(texts, ["自动存档1", "自动存档2"] as Array[String])
	var k: float = 1.0
	var width: float = HdSaveRow.number_width(texts, k)
	var ports: Array[float] = []
	for index: int in options.size():
		var button: Button = Button.new()
		add_child_autofree(button)
		button.size = Vector2(900, 72)
		button.text = "原文"
		var row_status: SaveSlotStatus = status if index == 0 else empty
		HdSaveRow.dress(button, options[index], row_status, labeler, null, k, width)
		await get_tree().process_frame
		var labels: Array[Node] = button.get_node(^"HdRow").find_children(
			"*", "Label", false, false
		)
		var number: Label = labels[0]
		var port: Label = labels[1]
		assert_gte(port.position.x - number.position.x, width, "编号不压到港名列")
		ports.append(port.position.x)
		assert_eq(button.tooltip_text, "", "不挂悬停提示")
	assert_eq(ports[0], ports[1], "各行港名列对齐")


## RC-258（用户 11-09）：最新的自动档编号只写“自动存档 1”，头像下沿压金色“最新”小牌，不折行；
## 其他档不出小牌，右端主角名栏照常留得下。
func test_latest_autosave_shows_badge_without_wrapping() -> void:
	var labeler: Callable = func(ref: TextRef) -> String: return String(ref.id)
	var status: SaveSlotStatus = SaveSlotStatus.new()
	status.valid = true
	status.info = SaveSlotInfo.new()
	status.info.hero_id = 0
	status.info.date = GameDate.new()
	var latest: TextRef = TextRef.ui("save.auto_latest", [1])
	var plain: TextRef = TextRef.ui("save.auto_slot", [2])
	var rows: Array[Node] = []
	for number: TextRef in [latest, plain]:
		var option: MenuOption = MenuOption.make(
			0, TextRef.ui("save.summary", [number, "若昂", "", "", "", "里斯本"])
		)
		assert_eq(HdSaveRow.number_text(option, labeler), "ui:save.auto_slot", "编号不带“最新”")
		var button: Button = Button.new()
		add_child_autofree(button)
		button.size = Vector2(800, 72)
		HdSaveRow.dress(button, option, status, labeler, null, 1.0, 150.0)
		rows.append(button.get_node(^"HdRow"))
	await get_tree().process_frame
	var badge: Label = rows[0].get_node_or_null(^"LatestBadge") as Label
	assert_not_null(badge, "最新档有小牌")
	if badge != null:
		assert_eq(badge.text, "ui:save.latest_badge")
	assert_null(rows[1].get_node_or_null(^"LatestBadge"), "其他档没有小牌")
	var labels: Array = rows[0].find_children("*", "Label", false, false).filter(
		func(node: Node) -> bool: return node.name != "LatestBadge"
	)
	var head: Label = labels[0]
	assert_eq(head.autowrap_mode, TextServer.AUTOWRAP_OFF, "编号不折行")
	var name_label: Label = labels[3]
	assert_gt(name_label.size.x, 60.0, "主角名栏还留得下名字")
