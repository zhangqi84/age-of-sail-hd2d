# REQ-M13-NAME：只负责现代排版及输入，控件语义由NameSelector集中处理。
class_name NameEntry
extends VBoxContainer
signal answered(choice: Choice)
signal direct_requested
var model: NameSelector
var caption: Callable
var _display: Label
var _grid: GridContainer
var _buttons: Dictionary = {}
var _original_source: OriginalNameTables
var _responsive_grids: Array[GridContainer] = []


func build(
	cells: int,
	tables: Dictionary,
	translate: Callable,
	initial: String = "",
	original_source: OriginalNameTables = null
) -> void:
	model = NameSelector.new(cells, tables)
	model.text = initial.left(cells)
	model.cursor = mini(model.text.length(), cells - 1)
	caption = translate
	_original_source = original_source
	_display = Label.new()
	_display.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_display)
	var notice: Label = Label.new()
	notice.text = caption.call(
		"name.original_notice" if model.is_original() else "name.synthetic_notice"
	)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(notice)
	var controls: GridContainer = GridContainer.new()
	controls.columns = 4
	_register_grid(controls, 4)
	add_child(controls)
	for pair: Array in [
		[0, "cancel"],
		[1, "range"],
		[2, "commit"],
		[5, "left"],
		[6, "right"],
		[7, "blank"],
		[90, "previous"],
		[91, "next"]
	]:
		var value: int = pair[0]
		var key: String = pair[1]
		var title: String = caption.call("name." + key)
		_add_button(controls, value, title)
	var classes: GridContainer = GridContainer.new()
	classes.columns = 5
	_register_grid(classes, 5)
	add_child(classes)
	for index: int in range(10, 30):
		_add_button(classes, index, str(index - 9))
	_grid = GridContainer.new()
	_grid.columns = 6
	_register_grid(_grid, 6)
	add_child(_grid)
	for index: int in range(30, 90):
		_add_button(_grid, index, "")
	var direct: Button = Button.new()
	direct.text = caption.call("name.direct")
	direct.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiScale.touch_minimum(direct)
	direct.focus_entered.connect(func() -> void: model.selector = -1)
	direct.pressed.connect(func() -> void: direct_requested.emit())
	add_child(direct)
	resized.connect(_fit_columns)
	_fit_columns.call_deferred()
	refresh()


func _add_button(parent: Control, value: int, title: String) -> void:
	var button: Button = Button.new()
	button.text = title
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiScale.touch_minimum(button)
	button.focus_entered.connect(func() -> void: model.selector = value)
	button.pressed.connect(func() -> void: activate(value))
	parent.add_child(button)
	_buttons[value] = button


func _register_grid(grid: GridContainer, maximum_columns: int) -> void:
	grid.set_meta(&"maximum_columns", maximum_columns)
	UiScale.control_constant(grid, &"h_separation", UiSkin.SELECTION_SPACING)
	UiScale.control_constant(grid, &"v_separation", 4)
	_responsive_grids.append(grid)


func _fit_columns() -> void:
	if not is_inside_tree():
		return
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var available: float = maxf(UiScale.target(), safe.size.x - UiScale.px(64))
	var ancestor: Node = get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer:
			var scroll: ScrollContainer = ancestor as ScrollContainer
			if scroll.size.x > 0:
				var padding: float = scroll.get_theme_stylebox(&"panel").get_minimum_size().x
				available = minf(available, scroll.size.x - padding - UiScale.px(8))
			break
		ancestor = ancestor.get_parent()
	for grid: GridContainer in _responsive_grids:
		var minimum: float = UiScale.target()
		for child: Node in grid.get_children():
			if child is Control:
				minimum = maxf(minimum, (child as Control).get_combined_minimum_size().x)
		var separation: int = grid.get_theme_constant(&"h_separation")
		var maximum_columns: int = grid.get_meta(&"maximum_columns")
		grid.columns = clampi(
			floori((available + separation) / (minimum + separation)), 1, maximum_columns
		)
	_refresh_horizontal_neighbors()


## 同行控件按可见列设置原生焦点邻居，避免自动近邻跳到另一片宽度不同的网格。
## 每次先清旧路径；边缘仍用原生跨区规则，禁用项不成为显式邻居。
func _refresh_horizontal_neighbors() -> void:
	for grid: GridContainer in _responsive_grids:
		for index: int in grid.get_child_count():
			var button: Button = grid.get_child(index) as Button
			button.focus_neighbor_left = NodePath()
			button.focus_neighbor_right = NodePath()
			if button.disabled or button.focus_mode == Control.FOCUS_NONE:
				continue
			var row_start: int = index - index % grid.columns
			var row_end: int = mini(row_start + grid.columns, grid.get_child_count())
			for side: int in [SIDE_LEFT, SIDE_RIGHT]:
				var step: int = -1 if side == SIDE_LEFT else 1
				var candidate: int = index + step
				while candidate >= row_start and candidate < row_end:
					var neighbor: Button = grid.get_child(candidate) as Button
					if not neighbor.disabled and neighbor.focus_mode != Control.FOCUS_NONE:
						button.set_focus_neighbor(side, button.get_path_to(neighbor))
						break
					candidate += step


func refresh_ui_scale() -> void:
	_fit_columns.call_deferred()


func activate(value: int) -> void:
	var answer: Choice = model.activate(value)
	if answer != null:
		answered.emit(answer)
	else:
		refresh()


func refresh() -> void:
	_display.text = "%s  [%d/%d]" % [model.text, model.cursor + 1, model.capacity]
	var values: String = model.page_text()
	for index: int in NameSelector.PAGE_SIZE:
		var button: Button = _buttons[30 + index]
		button.icon = null
		button.tooltip_text = ""
		button.text = values.substr(index, 1)
		button.disabled = index >= values.length()
		if model.is_original():
			var items: Array = model.page_items()
			if index < items.size():
				var item: Dictionary = items[index]
				button.disabled = not model.candidate_selectable(index)
				if button.disabled:
					button.tooltip_text = caption.call("name.unmapped")
					if _original_source != null and not _original_source.use_modern_glyphs:
						var font_key: String = item.get("font_key", "")
						button.icon = _original_source.glyph_texture(font_key)
					if button.icon != null:
						button.text = ""
						button.expand_icon = true
						UiScale.control_constant(button, &"icon_max_width", 32)
						button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
					else:
						var missing: String = caption.call("name.preview_unavailable")
						button.tooltip_text += " · " + missing
	_refresh_horizontal_neighbors()
	focus_selector()


func focus_selector() -> void:
	if _buttons.has(model.selector):
		var button: Button = _buttons[model.selector]
		if not button.disabled:
			button.grab_focus()


func handle_event(event: InputEvent) -> bool:
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
		return false
	# 键位全部来自 GameInputActions：取消=Esc/0/手柄B，确认=Enter/空格/手柄A。
	# 按住产生的重复键吞掉，不重复切区或选字。
	if event is InputEventKey and (event as InputEventKey).echo:
		if (
			GameInputActions.matches(event, &"app_cancel")
			or GameInputActions.matches(event, &"app_confirm")
		):
			return true
	if GameInputActions.pressed(event, &"app_cancel"):
		model.switch_region()
		focus_selector()
		return true
	if GameInputActions.pressed(event, &"app_confirm") and model.selector >= 0:
		activate(model.selector)
		return true
	return false
