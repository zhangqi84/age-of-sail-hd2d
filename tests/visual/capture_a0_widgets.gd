# 验收：无（A0 界面规范共用组件的控件陈列页；用户 2026-11-10 选 A）
# 一页摆出各部件与各状态，
# 供主导与用户核对样式；可切“现有木钮｜提亮木钮”（主导 11-11：提亮一档要先给用户看）。
# 用法：godot --path . --resolution 1920x1080 -s res://tests/visual/capture_a0_widgets.gd -- \
#   --outpath <目录> --data <内容目录> --size 1920x1080 [--wood current|bright --bright-dir <美术样张目录>]
# 提亮样张取美术 local/ui-spec/cuts/out/step_{normal,hover,pressed,disabled}.png（未入库）。
extends SceneTree

const BACKDROP: Color = Color("3a3127")
const LABEL: Color = Color("e9dcc0")

var _art: ArtResolver
var _k: float = 1.0


func _initialize() -> void:
	_run.call_deferred()


func _arg(key: String, fallback: String) -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = args.find(key)
	return args[index + 1] if index >= 0 and index + 1 < args.size() else fallback


func _run() -> void:
	var parts: PackedStringArray = _arg("--size", "1920x1080").split("x")
	var size: Vector2i = Vector2i(int(parts[0]), int(parts[1]))
	DisplayServer.window_set_size(size)
	root.size = size
	UiScale.configure(1.0, 100, Vector2(size))
	_k = minf(size.x / 1920.0, size.y / 1080.0)
	_art = ArtResolver.new(_arg("--data", "res://data"))
	var wood: String = _arg("--wood", "current")
	if wood == "bright":
		_load_bright(_arg("--bright-dir", ""))
	var page: Control = _page(wood)
	root.add_child(page)
	for frame: int in 20:
		await process_frame
	var out: String = _arg("--outpath", "user://a0")
	DirAccess.make_dir_recursive_absolute(out)
	var image: Image = root.get_texture().get_image()
	var path: String = out.path_join("a0_widgets_%s_%dx%d.png" % [wood, size.x, size.y])
	image.save_png(path)
	print("NK2_A0_SHOT %s" % path)
	HdWidgets.wood_override.clear()
	quit(0)


func _load_bright(directory: String) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var file: String = directory.path_join("step_%s.png" % state)
		var image: Image = Image.load_from_file(file)
		if image == null or image.is_empty():
			push_error("提亮木钮样张缺 %s" % file)
			continue
		HdWidgets.wood_override[state] = ImageTexture.create_from_image(image)


func _page(wood: String) -> Control:
	var page: ColorRect = ColorRect.new()
	page.color = BACKDROP
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, roundi(28 * _k))
	page.add_child(margin)
	var outer: VBoxContainer = VBoxContainer.new()
	outer.add_theme_constant_override(&"separation", roundi(14 * _k))
	margin.add_child(outer)
	var head: String = "A0 共用组件陈列　木色次按钮：%s" % ("提亮一档（美术样张）" if wood == "bright" else "现有")
	HdWidgets.line(outer, head, 30, LABEL, _k, true)
	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", roundi(24 * _k))
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(columns)
	_column_buttons(columns)
	_column_lists(columns)
	_column_dialogs(columns)
	return page


func _column(parent: Control, width: float) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size.x = width * _k
	column.add_theme_constant_override(&"separation", roundi(12 * _k))
	parent.add_child(column)
	return column


func _caption(parent: Control, text: String) -> void:
	HdWidgets.line(parent, text, 22, LABEL, _k)


## 第一列：按钮四款与各状态、页签、数量调节、提示标签。
func _column_buttons(parent: Control) -> void:
	var column: VBoxContainer = _column(parent, 540)
	_caption(column, "按钮：主（金）／次（木）／圆钮／文字钮；下排为禁用")
	var panel: PanelContainer = HdWidgets.panel(_art, &"l", _k, true)
	column.add_child(panel)
	var body: VBoxContainer = VBoxContainer.new()
	body.add_theme_constant_override(&"separation", roundi(14 * _k))
	panel.add_child(body)
	for disabled: bool in [false, true]:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override(&"separation", roundi(14 * _k))
		body.add_child(row)
		HdWidgets.button(row, _art, "确定", &"primary", _k, Vector2(150, 62)).disabled = disabled
		HdWidgets.button(row, _art, "取消", &"secondary", _k, Vector2(150, 62)).disabled = disabled
		HdWidgets.button(row, _art, "+", &"round", _k, Vector2(62, 62)).disabled = disabled
		HdWidgets.button(row, _art, "说明", &"quiet", _k, Vector2(110, 62)).disabled = disabled
	HdWidgets.section(body, _art, "页签", _k)
	var tabs: PackedStringArray = ["买入", "卖出", "存货"]
	body.add_child(HdTabs.make(_art, tabs, _k, 0))
	HdWidgets.section(body, _art, "数量调节", _k)
	body.add_child(HdStepper.make(_art, _k, 0, 38, 8))
	HdWidgets.section(body, _art, "提示标签", _k)
	var tags: HBoxContainer = HBoxContainer.new()
	tags.add_theme_constant_override(&"separation", roundi(12 * _k))
	body.add_child(tags)
	HdWidgets.tag(tags, _art, "先手", &"paper", _k)
	HdWidgets.tag(tags, _art, "格挡＋2", &"effect", _k)
	HdWidgets.tag(tags, _art, "补给不足", &"warn", _k)


## 第二列：面板标题、列表行四态、分列表格、说明栏。
func _column_lists(parent: Control) -> void:
	var column: VBoxContainer = _column(parent, 620)
	_caption(column, "面板（大）＋卷轴标题、列表行、分列表格、说明栏")
	var panel: PanelContainer = HdWidgets.panel(_art, &"l", _k, true)
	column.add_child(panel)
	var body: VBoxContainer = VBoxContainer.new()
	body.add_theme_constant_override(&"separation", roundi(8 * _k))
	panel.add_child(body)
	HdWidgets.title(body, _art, "道具店", _k)
	var rows: Array = [
		["佩剑", "1,200", false, false],
		["刺剑（选中）", "2,400", true, false],
		["一个特别长、放不下会以省略号结尾的道具名字", "980", false, false],
		["短剑（禁用）", "500", false, true],
	]
	for spec: Array in rows:
		var text: String = spec[0]
		var trail: String = spec[1]
		var chosen: bool = spec[2]
		var off: bool = spec[3]
		var row: HdListRow = HdListRow.make(_art, text, _k, trail)
		row.selected = chosen
		row.disabled = off
		body.add_child(row)
	HdWidgets.section(body, _art, "分列表格", _k)
	var headers: PackedStringArray = ["炮型", "射程", "", "", "威力", "", ""]
	var cells: Array[PackedStringArray] = [
		PackedStringArray(["加农炮", "3", "▲", "1", "20", "▲", "6"]),
		PackedStringArray(["轻加农炮", "2", "", "", "14", "", ""]),
		PackedStringArray(["轻曲射炮", "5", "▲", "3", "4", "▼", "10"]),
	]
	body.add_child(HdTable.make(_art, headers, cells, _k))
	HdWidgets.note(body, _art, "↑↓ 选择　Enter 确认　Esc 返回。说明栏按词折行，不裁字。", _k)


## 第三列：中、小面板与羊皮纸确认卡（系统确认框由 GameUi 自建）。
func _column_dialogs(parent: Control) -> void:
	var column: VBoxContainer = _column(parent, 470)
	_caption(column, "确认框：羊皮纸确认卡（游戏内问句）")
	var items: PackedStringArray = ["轻木帆船", "西班牙大帆船"]
	var card: Array = HdConfirm.card(_art, "不再俘获？剩下的敌船将放弃。", items, "是", "否", _k, 470)
	var card_box: PanelContainer = card[0]
	column.add_child(card_box)
	_caption(column, "面板：中／小")
	var sizes: HBoxContainer = HBoxContainer.new()
	sizes.add_theme_constant_override(&"separation", roundi(16 * _k))
	column.add_child(sizes)
	for size: StringName in [&"m", &"s"]:
		var panel: PanelContainer = HdWidgets.panel(_art, size, _k)
		panel.custom_minimum_size = Vector2(225, 150) * _k
		sizes.add_child(panel)
		HdWidgets.line(panel, "中面板" if size == &"m" else "小面板", 26, ParchmentSkin.INK, _k)
