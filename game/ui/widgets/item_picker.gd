class_name ItemPicker
extends ListPanel
# 行元数据由core提供；显示列和禁用条件不在表现层重新推导。
var _details: ScrollContainer


func build(spec: TableMenuSpec, labeler: Callable) -> void:
	_details = null
	super.build(spec, labeler)
	if not spec is ItemMenuSpec:
		return
	var item: ItemMenuSpec = spec as ItemMenuSpec
	if item.fields.is_empty():
		return
	_details = ScrollContainer.new()
	_details.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_details)
	move_child(_details, 0)
	RivetScroll.attach(_details, null)  # 翻页铆扣（UI-15，用户 11-21 再定）。
	var lines: VBoxContainer = VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details.add_child(lines)
	for field: Dictionary in item.fields:
		var line: Label = Label.new()
		var caption: TextRef = field.get("label")
		var value: TextRef = field.get("value")
		line.text = _text(value) if caption == null else _text(caption) + " " + _text(value)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UiScale.control_font(line, 16)
		lines.add_child(line)
	var logical_height: float = minf(120.0, lines.get_combined_minimum_size().y / UiScale.factor)
	UiScale.control_minimum(_details, Vector2(0, logical_height))
	refresh_ui_scale()


func _extra_height() -> float:
	return (
		_details.custom_minimum_size.y + get_theme_constant("separation")
		if _details != null
		else 0.0
	)


func _scroll_contains(point: Vector2) -> bool:
	return (
		super._scroll_contains(point)
		or (
			is_instance_valid(_details)
			and is_instance_valid(_details.get_parent())
			and _details.get_global_rect().has_point(point)
		)
	)
