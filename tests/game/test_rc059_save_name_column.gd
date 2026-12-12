# 验收：无（RC-059 余差：RC23 读档列表姓名栏太窄，“奥托ABCD”只显示“奥托A”、“皮耶特”只显示“皮耶”，没有省略号）
# 真实存读档面板（HD 版式，非港内纸面）：姓名栏放得下起名上限六个全角字，五字港名与日期之间留出空白；
# 同列表里有五字港名、两位数月日、“自动存档 1”时也不压日期。三档窗口 × 五档界面倍率都核，字号不缩。
# 放不下的极端情况写省略号，不许静默截断。
extends HdReleaseTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const PERCENTS: Array[int] = [80, 90, 100, 125, 150]
## 起名上限六个全角字（取最宽的汉字）；另有 RC23 截图里的两个名字。
const NAMES: Array[String] = ["皮耶特", "奥托ABCD", "鹰鹰鹰鹰鹰鹰", "若昂"]
const PORTS: Array[String] = ["阿姆斯特丹", "里斯本", "伊斯坦布尔", "伦敦"]

var original_size: Vector2i
var _anchor: Rect2
var _bottom_align: bool
var _art: ArtResolver


func before_each() -> void:
	await super.before_each()
	original_size = get_window().size
	_anchor = HdMenuLayout.anchor
	_bottom_align = HdMenuLayout.bottom_align
	HdMenuLayout.anchor = Rect2()
	HdMenuLayout.bottom_align = false
	_art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()


func after_each() -> void:
	await super.after_each()
	HdMenuLayout.anchor = _anchor
	HdMenuLayout.bottom_align = _bottom_align
	HdMenuLayout.art = _art
	get_window().size = original_size
	UiScale.configure(1.0, 100, Vector2(original_size))


func _status(name: String, port: String, month: int, day: int) -> SaveSlotStatus:
	var info: SaveSlotInfo = SaveSlotInfo.new()
	info.hero_id = 0
	info.hero_name = name
	info.date = GameDate.new()
	info.date.year = 1522
	info.date.month = month
	info.date.day = day
	info.port_id = 1
	info.port_name = port
	var status: SaveSlotStatus = SaveSlotStatus.new()
	status.exists = true
	status.valid = true
	status.info = info
	return status


## 读档列表：自动存档 1（最长编号）在前，后面手动档轮流放长名、五字港名、两位数月日。
func _spec() -> SaveMenuSpec:
	var spec: SaveMenuSpec = SaveMenuSpec.new()
	spec.id = &"app.load"
	spec.title = TextRef.ui("save.tab_load")
	spec.cancellable = true
	for index: int in 8:
		var number: TextRef = (
			TextRef.ui("save.auto_slot", [1]) if index == 0 else TextRef.ui("save.slot", [index])
		)
		var name: String = NAMES[index % NAMES.size()]
		var port: String = PORTS[index % PORTS.size()]
		var month: int = 12 if index % 2 == 0 else 5
		var day: int = 27 if index % 2 == 0 else 7
		var summary: TextRef = TextRef.ui("save.summary", [number, name, 1522, month, day, port])
		spec.options.append(MenuOption.make(index, summary))
		spec.slots.append(_status(name, port, month, day))
	return spec


## 同 GameUiCoordinator：界面根挂 HD 主题（列表框的内边距、行宽都从主题来）。
func _host() -> GameUi:
	var host: GameUi = GameUi.new()
	host.text_service = TextService.load_from("res://content/text")
	add_child_autofree(host)
	var theme: Theme = Theme.new()
	theme.default_font = FontResolver.new().resolve(host.text_service.locale())
	theme.default_font_size = UiScale.font_size(24)
	UiSkin.apply(theme, ArtResolver.new())
	host._root.theme = theme
	UiSkin.prepare_root(host._root)
	return host


func _open(host: GameUi, spec: SaveMenuSpec) -> void:
	var waiter: Callable = func() -> void: await host.choose(spec)
	waiter.call()
	await wait_process_frames(4)


## 一行里的四个文字列（编号、港名、日期、姓名），不含“最新”小牌。
func _cells(row: Button) -> Array[Label]:
	var cells: Array[Label] = []
	var holder: Control = row.get_node_or_null(^"HdRow") as Control
	if holder == null:
		return cells
	for child: Node in holder.get_children():
		if child is Label and child.name != "LatestBadge":
			cells.append(child as Label)
	return cells


func _ink(label: Label) -> float:
	var font: Font = label.get_theme_font(&"font")
	var size: int = label.get_theme_font_size(&"font_size")
	return font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func test_name_column_fits_six_full_width_at_all_sizes() -> void:
	for window: Vector2i in SIZES:
		get_window().size = window
		await get_tree().process_frame
		var viewport: Vector2 = get_viewport().get_visible_rect().size
		for percent: int in PERCENTS:
			UiScale.configure(1.0, percent, viewport)
			var host: GameUi = _host()
			var spec: SaveMenuSpec = _spec()
			await _open(host, spec)
			var tag: String = "%dx%d 倍率 %d%%" % [window.x, window.y, percent]
			var k: float = UiScale.factor / 1.5
			var rows: Array[Button] = host._slot_list._all_buttons
			assert_eq(rows.size(), spec.options.size(), "%s：行数" % tag)
			for index: int in rows.size():
				var cells: Array[Label] = _cells(rows[index])
				assert_eq(cells.size(), 4, "%s 第 %d 行四列" % [tag, index])
				if cells.size() != 4:
					continue
				var name: Label = cells[3]
				var date: Label = cells[2]
				var expected: String = NAMES[index % NAMES.size()]
				if index == 0:
					print(
						(
							"NK2_RC059 %s row=%s port=%s date=%s name=%s ink=%.1f size=%d"
							% [
								tag,
								rows[index].get_global_rect(),
								cells[1].get_global_rect(),
								date.get_global_rect(),
								name.get_global_rect(),
								_ink(name),
								name.get_theme_font_size(&"font_size"),
							]
						)
					)
				assert_eq(name.text, expected, "%s 第 %d 行：姓名写全" % [tag, index])
				assert_lte(_ink(name), name.size.x + 0.5, "%s 第 %d 行：姓名放得下" % [tag, index])
				assert_eq(
					name.get_theme_font_size(&"font_size"), HdSaveRow.font_size(k), "%s：字号不缩" % tag
				)
				# 行内本地坐标比较（RC-452：放不下时面板整块等比缩小，全局坐标带缩放，字宽不带）。
				var date_end: float = date.position.x + _ink(date)
				var name_start: float = name.position.x
				assert_gte(name_start, date_end, "%s 第 %d 行：姓名不压日期" % [tag, index])
				var port_start: float = cells[1].position.x
				assert_gte(
					port_start - date_end,
					(HdSaveRow.PORT_GAP - 1.0) * k,
					"%s 第 %d 行：港名与日期之间留出空白" % [tag, index]
				)
				var row_end: float = rows[index].size.x
				assert_lte(name.position.x + name.size.x, row_end, "%s 第 %d 行：姓名在行内" % [tag, index])
			host.release_for_quit()
			await wait_process_frames(2)
