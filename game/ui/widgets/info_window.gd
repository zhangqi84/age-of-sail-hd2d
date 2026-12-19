class_name InfoWindow
extends ListPanel
## UI-16：发现卡方图 discovery:<id>（512×512，docs/art/discoveries.md 第 7 节）显示的边长（设计单位）。
const PICTURE: float = 160.0
## RC-276：配给行的滑条宽、预设档宽（1920 设计值）。
const SET_SLIDER: float = 140.0
const SET_PRESET: float = 92.0
const SET_FIELD: float = 140.0
## 有加减行时窗口后面的不透明底色（深底面板内底 #221C15）。
const BACKING: Color = Color("221c15")
## 共享美术解析器，由宿主注入；发现卡图片位用。
static var art: ArtResolver
## #698：带 minus / plus 的字段画成“标签 − 数值 +”一行；上次按的选项值，重建后焦点回到它。
static var _last_step: int = -1
## A2 城市 12：刚改过的回答值；重建时改动的那一行闪一次金边，闪过即清。
static var _flash: int = -1
## RC-139：原版文字色表（与文字框同一张），行数值按色号上色；组合根加载内容后注入。
static var palette: Array[Color] = []
var picture: TextureRect
var _active_rows: Array[bool] = []
## RC-139：各行数值的原版文字色号（-1 为常色），与 _active_rows 同序。
var _row_inks: Array[int] = []
## 发现卡说明是整段正文：放进详情区换行显示，不做成一行被截断的只读行。
var _body: TextRef
## A2 城市 12：港内配给面板在羊皮纸上（深墨字、行首图标、预设档用 stepper.preset 切图、不画滑条）。
var _paper: bool = false


## RC-063：要画成按钮的选项。信息面板带的选项（配给加减等）一律出按钮；可取消时默认的
## “取消”项由固定关闭页脚代替，不重复画。其他菜单原样返回。
static func buttons_of(menu: MenuSpec) -> Array[MenuOption]:
	if not menu is InfoPanelSpec:
		return menu.options
	# 加减行自己的按钮已画在窗内，不再列成一排同名按钮（#698）。
	var stepped: Array[int] = []
	for field: Dictionary in (menu as InfoPanelSpec).fields:
		if field.has("minus"):
			stepped.append_array([field["minus"], field["plus"]])
	var result: Array[MenuOption] = []
	for option: MenuOption in menu.options:
		if option.value in stepped:
			continue
		if menu.cancellable and option.label != null and option.label.id == &"ui:common.cancel":
			continue
		result.append(option)
	return result


func build_info(spec: InfoPanelSpec, labeler: Callable) -> void:
	_active_rows.clear()
	_row_inks.clear()
	_body = null
	var table: TableMenuSpec = TableMenuSpec.new()
	table.selectable = false
	table.cancellable = spec.cancellable
	var rows: Array[Dictionary] = []
	var steppers: Array[Dictionary] = []
	for field: Dictionary in spec.fields:
		(steppers if field.has("minus") else rows).append(field)
	for section: Dictionary in spec.sections:
		if section.get("title") is TextRef:
			rows.append({"label": null, "value": section.title})
		for field: Dictionary in section.get("fields", []):
			rows.append(field)
	var texture: Texture2D = discovery_picture(spec.discovery_id)
	if spec.discovery_id >= 0 and texture == null:
		# #312：原版 KAO 图没有已核场景色表，不能借城市色表猜色；现代方卡不受此限（主导 2026-10-22）。
		Diagnostics.warn(
			&"world.discovery_picture_unbound",
			{"id": spec.discovery_id, "reason": "palette_required"}
		)
		rows.append({"label": null, "value": TextRef.ui("world.discovery_image_unbound")})
	if spec.discovery_id >= 0:
		for index: int in rows.size():
			if rows[index].get("key") == &"description" and rows[index].get("label") == null:
				_body = rows[index].get("value")
				rows.remove_at(index)
				break
	for field: Dictionary in rows:
		_active_rows.append(field.get("active", true))
		var ink: Variant = field.get("ink", -1)
		_row_inks.append(ink if ink is int else -1)
		var caption: TextRef = field.get("label")
		var value: TextRef = field.get("value")
		table.options.append(MenuOption.make(table.options.size(), value, false))
		table.cells.append([value] if caption == null else [caption, value])
	build(table, labeler)
	if not steppers.is_empty():
		_build_steppers(spec, steppers, labeler)
	if texture != null:
		picture = TextureRect.new()
		picture.name = "DiscoveryPicture"
		picture.texture = texture
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		UiScale.control_minimum(picture, Vector2.ONE * PICTURE)
		add_child(picture)
		move_child(picture, 0)
	if _body != null:
		# 说明约三四行，详情区按四行留高，手机档不再只露两行加滚动条。
		UiScale.control_minimum(_detail, Vector2(0, 96))
		# RC-275：ListPanel 只给多列表留详情区；发现物的说明摘出来后表格常是空的，详情区被收起，
		# 说明写进去了却看不见。说明在就显示详情区；表格空了就把表头、空框和热区一并收起，不留空框。
		_detail.show()
		if table_is_empty():
			for part: Control in [_header, _top_mechanism_gap, _frame, _bottom_mechanism_gap]:
				part.hide()
		# 详情区按说明折行后的实际高度撑开（1280 档三行也不用滚动）；宽度一变就重算。
		selected_text.resized.connect(_fit_body)
		refresh_ui_scale()


## 加减行替代只读表格：每行标签、带框“−”、数值、带框“+”，按钮回答原选项值（配给 0..3）。
func _build_steppers(spec: InfoPanelSpec, steppers: Array[Dictionary], labeler: Callable) -> void:
	if table_is_empty():
		for part: Control in [_header, _top_mechanism_gap, _frame, _bottom_mechanism_gap, _detail]:
			part.hide()
	if art == null:
		art = ArtResolver.new()
	_paper = HdSubPanel.leaf(spec.id, art)
	var tips: Dictionary = {}
	for option: MenuOption in spec.options:
		tips[option.value] = option.label
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Steppers"
	# A2 城市 12：港内纸面配给面板底边写一行说明（加在各行之后）。
	column.ready.connect(
		func() -> void:
			if _paper:
				HdRationRow.footer(column, labeler)
	)
	UiScale.control_constant(column, &"separation", 12)
	add_child(column)
	var focus: Button = null
	for field: Dictionary in steppers:
		var row: HBoxContainer = HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		UiScale.control_constant(row, &"separation", 16)
		column.add_child(row)
		var caption: Label = Label.new()
		var caption_text: String = labeler.call(field.get("label"))
		caption.text = caption_text
		UiScale.control_minimum(caption, Vector2(72, 0))
		if _paper:
			HdRationRow.caption(row, caption, field, art, labeler)
		row.add_child(caption)
		if field.has("set"):
			var held: Button = _build_set_row(row, field, tips, labeler)
			if held != null and (focus == null or _last_step in [field["minus"], field["plus"]]):
				focus = held
			continue
		for key: String in ["minus", "value", "plus"]:
			if key == "value":
				var value: Label = Label.new()
				var value_text: String = labeler.call(field.get("value"))
				value.text = value_text.strip_edges()
				value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				UiScale.control_minimum(value, Vector2(72, 0))
				row.add_child(value)
				_follow_ink(caption, value)
				continue
			var answer: int = field[key]
			var button: Button = Button.new()
			button.name = "%s_%d" % [key, answer]
			# RC-264：比例这类左右调的行用酒馆分配面板的 ◁ ▷ 箭头；配给仍是 − / +。
			if field.get("arrows", false):
				button.text = "◁" if key == "minus" else "▷"
			else:
				button.text = "−" if key == "minus" else "+"
			UiSkinHd.style_back(button, UiScale.factor)
			UiScale.touch_minimum(button, Vector2(64, 44))
			if tips.has(answer):
				var tip: String = labeler.call(tips[answer])
				button.tooltip_text = tip
			button.pressed.connect(
				func() -> void:
					_last_step = answer
					answered.emit(Choice.answer(answer))
			)
			row.add_child(button)
			if answer == _last_step or focus == null:
				focus = button
	if focus != null:
		focus.grab_focus.call_deferred()


## RC-276：可直接设值的行（配给）用 A0 数量调节组件：“−”“＋”每次 1、滑条拖到任意值、预设档一点即到。
## −、＋ 仍回答原选项值；滑条松手和预设档回答 set 基数加目标值。返回该行要拿焦点的按钮。
func _build_set_row(
	row: HBoxContainer, field: Dictionary, tips: Dictionary, labeler: Callable
) -> Button:
	var k: float = UiScale.factor / 1.5
	# 协调器换场景时才设 art；还没设（标题等）时用默认目录，不出空白。
	if art == null:
		art = ArtResolver.new()
	var base: int = field["set"]
	var current: int = field.get("current", 0)
	var stepper: HdStepper = HdStepper.make(art, k, 0, 100, current, true)
	# 深底信息窗上数量用奶油色字才看得清；港内配给已换羊皮纸，用深墨。
	stepper.set_ink(ParchmentSkin.INK if _paper else UiSkinHd.CREAM)
	# 数量框照原版写成“100%”，和预设档同一格式。
	var format: StringName = field.get("format", &"")
	if format != &"":
		stepper.set_format(
			func(amount: int) -> String:
				return str(labeler.call(TextRef.of(format, [amount]))).strip_edges()
		)
	# A2 城市 12 定稿帧没有滑条，但 RC-276 要能直接拖到任意值，港内羊皮纸上也保留滑条。
	if not _paper:
		_opaque_backing()
		# 海上信息窗要避开主角的船：整行收窄到能放进船的一侧（滑条 140、预设档 84，1920 设计值）。
		stepper.slider.custom_minimum_size.x = SET_SLIDER * k
		# 数量框按“100%”定宽，两行的钮、滑条上下对齐。
		var box: Control = stepper.find_child("HdStepperField", true, false) as Control
		if box != null:
			box.custom_minimum_size.x = SET_FIELD * k
	else:
		HdRationRow.square_steps(stepper, art, k)
		HdRationRow.compact(stepper, art, k)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	stepper.name = "Stepper_%d" % base
	row.add_child(stepper)
	for pair: Array in [[stepper.minus, "minus"], [stepper.plus, "plus"]]:
		var button: Button = pair[0]
		var answer: int = field[pair[1]]
		button.name = "%s_%d" % [pair[1], answer]
		if tips.has(answer):
			var tip: String = labeler.call(tips[answer])
			button.tooltip_text = tip
		button.pressed.connect(_answer.bind(answer))
		HdHoldRepeat.watch(button, _answer.bind(answer))
	stepper.set_meta(&"answer_base", base)
	stepper._amount.text_submitted.connect(
		func(_raw: String) -> void:
			if stepper.box.get_meta(&"blur_corrected_frame", -1) != Engine.get_process_frames():
				_answer(base + stepper.value)
	)
	stepper.slider.drag_ended.connect(func(_moved: bool) -> void: _answer(base + stepper.value))
	var presets: Array = field.get("presets", [])
	for preset: Variant in presets:
		var value: int = preset
		var text: String = (
			str(value) if format == &"" else str(labeler.call(TextRef.of(format, [value])))
		)
		var button: Button = (
			HdRationRow.preset(row, art, value, current, labeler, k)
			if _paper
			else HdWidgets.button(
				row, art, text.strip_edges(), &"secondary", k, Vector2(SET_PRESET, 56)
			)
		)
		button.name = "preset_%d" % (base + value)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.pressed.connect(stepper.set_value.bind(value))
		button.pressed.connect(_answer.bind(base + value))
	var base_hit: bool = _flash >= base and _flash <= base + stepper.maximum
	if _flash in [field["minus"], field["plus"]] or base_hit:
		_flash = -1
		HdRationRow.flash(row, k)
	return stepper.minus if _last_step == field["minus"] else stepper.plus


## RC-311：加减行的数值与同行标题同色。纸面上标题换成深墨后数值还是原色，看着像不可选。
static func _follow_ink(caption: Label, value: Label) -> void:
	var sync: Callable = func() -> void:
		value.add_theme_color_override(&"font_color", caption.get_theme_color(&"font_color"))
	caption.theme_changed.connect(sync)
	caption.ready.connect(sync)


## 只有加减行、表格为空时（配给）：外框高度就是加减行这一列，不按“至少几行表格”留空白，
## 也不让新数量调节被滚动区裁掉。
func height_for_rows(rows: int) -> float:
	var column: Control = get_node_or_null(^"Steppers") as Control
	if column == null or not table_is_empty():
		return super.height_for_rows(rows)
	return column.get_combined_minimum_size().y + 2 * get_theme_constant(&"separation")


## 深底面板的底图与木框带一点透明；配给窗口较宽，压在海上港名牌上时字会透出来。
## 有加减行时在外框后面垫一块同大的不透明面板内底色，木框照常画在上面
## （过渡样式，A2 换羊皮纸时一并换掉）。窗口关掉时一起删除。
func _opaque_backing() -> void:
	if has_meta(&"opaque_backing"):
		return
	var node: Node = get_parent()
	while node != null and not node is PanelContainer:
		node = node.get_parent()
	var panel: PanelContainer = node as PanelContainer
	if panel == null or panel.get_parent() == null:
		return
	set_meta(&"opaque_backing", true)
	var back: ColorRect = ColorRect.new()
	back.name = "InfoBacking"
	back.color = BACKING
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var host: Node = panel.get_parent()
	host.add_child(back)
	host.move_child(back, panel.get_index())
	var inset: float = UiScale.px(4)
	var follow: Callable = func() -> void:
		if is_instance_valid(back) and is_instance_valid(panel):
			back.position = panel.position + Vector2.ONE * inset
			back.size = (panel.size - Vector2.ONE * inset * 2).max(Vector2.ZERO)
			back.visible = panel.visible
	panel.item_rect_changed.connect(follow)
	panel.visibility_changed.connect(follow)
	follow.call()
	tree_exiting.connect(
		func() -> void:
			if is_instance_valid(panel):
				panel.item_rect_changed.disconnect(follow)
				panel.visibility_changed.disconnect(follow)
			back.queue_free()
	)


func _answer(value: int) -> void:
	_last_step = value
	_flash = value
	answered.emit(Choice.answer(value))


## 说明全文放得下：详情区最小高度跟着说明折行后的高度走，只增不减，避免与布局互相触发。
func _fit_body() -> void:
	if _body == null or not is_instance_valid(selected_text):
		return
	var need: float = selected_text.get_combined_minimum_size().y
	if need > _detail.custom_minimum_size.y + 0.5:
		_detail.custom_minimum_size.y = need


func table_is_empty() -> bool:
	return _spec == null or _spec.options.is_empty()


func _render_page() -> void:
	super._render_page()
	if _body != null:
		# 焦点、悬停、点按都只更新详情区；卡上唯一正文始终是说明全文。
		# 原版说明正文尾部带一长串空格（巨石阵 COLONY.DAT:00000010），会粘在最后一个词上，把“力。”挤到单独一行。
		var body: String = _text(_body).strip_edges()
		for button: Button in _all_buttons:
			button.tooltip_text = body
		selected_text.text = body
	for index: int in _all_buttons.size():
		if index < _active_rows.size() and not _active_rows[index]:
			# 原人物窗区分未拥有技能；只弱化文字，不改变只读行焦点或等待。
			var cells: Control = _all_buttons[index].get_child(0) as Control
			ListPanel.dim_cells(cells)
		elif index < _row_inks.size() and _row_inks[index] >= 0:
			_ink_value(_all_buttons[index].get_child(0) as Control, _row_inks[index])


## RC-139：按原版色表给一行的数值格（最后一格）上色；色表没装好或色号超出时不改。
static func _ink_value(cells: Control, ink: int) -> void:
	if cells == null or ink >= palette.size():
		return
	var value: Label = null
	for cell: Node in cells.get_children():
		if cell is Label:
			value = cell as Label
	if value != null:
		value.set_meta(&"ink", ink)
		value.add_theme_color_override(&"font_color", palette[ink])


## 现代发现卡方图：discovery:<id> 已登记才解析（缺图不进严格模式报错），否则返回空。
static func discovery_picture(identifier: int) -> Texture2D:
	if identifier < 0 or art == null:
		return null
	var key: StringName = StringName("discovery:%d" % identifier)
	if not FacilityView.indexed(art, key):
		return null
	return art.resolve(key, &"shared") as Texture2D


## 菜单动作早于 LineEdit 接收回车，先提交正在编辑的配给行。
func handle_event(event: InputEvent) -> bool:
	if event is InputEventKey and GameInputActions.pressed(event, &"app_confirm"):
		var focus: Control = get_viewport().gui_get_focus_owner()
		if focus is LineEdit and is_ancestor_of(focus):
			var stepper: HdStepper = focus.find_parent("Stepper_*") as HdStepper
			if stepper != null:
				var base: int = stepper.get_meta(&"answer_base")
				if not stepper.corrected():
					_answer(base + stepper.value)
				return true
	return super.handle_event(event)
