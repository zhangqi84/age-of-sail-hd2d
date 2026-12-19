# 单货柜台的小标记：行情三角、读数闪金，以及短讯避让用的柜台范围。只画、只读，不改状态。
# 闪金同港内顶栏（#1480，HdTopBar）：亮暖淡金光斑垫在字下、四边羽化，0.4 秒渐隐，字保持墨色。
class_name TradeDeskMarks
extends RefCounted


## 涨跌三角：rect 为 1920 设计像素（相对 parent），k 为界面倍率；change 为 0 不画。
static func triangle(parent: Control, rect: Rect2, k: float, change: int, color: Color) -> void:
	if change == 0:
		return
	var mark: Control = Control.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.position = rect.position * k
	mark.size = rect.size * k
	parent.add_child(mark)
	mark.draw.connect(
		func() -> void:
			var size: Vector2 = mark.size
			var points: PackedVector2Array = (
				PackedVector2Array([Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x / 2, size.y)])
				if change < 0
				else PackedVector2Array(
					[Vector2(0, size.y), Vector2(size.x, size.y), Vector2(size.x / 2, 0)]
				)
			)
			mark.draw_colored_polygon(points, color)
	)


## 读数刚变：在 label 底下垫一块闪金光斑（排在 label 之前，字画在上面），渐隐后自删；start 为起始强度（接着闪时小于 1）。
static func flash(label: Label, start: float = 1.0) -> Control:
	var glow: Control = Control.new()
	glow.name = "Flash"
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 光斑只盖住字（左对齐读数），两头各留半个字高。
	var font: Font = label.get_theme_font(&"font")
	var em: int = label.get_theme_font_size(&"font_size")
	var wide: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, em).x
	var pad: float = label.size.y * 0.5
	glow.position = label.position - Vector2(pad, 0)
	glow.size = Vector2(minf(label.size.x, wide) + pad * 2, label.size.y)
	var parent: Node = label.get_parent()
	parent.add_child(glow)
	parent.move_child(glow, label.get_index())
	var level: Array[float] = [start]
	glow.draw.connect(
		func() -> void:
			var area: Rect2 = Rect2(Vector2.ZERO, glow.size)
			var feather: float = area.size.y * HdTopBar.FLASH_FEATHER
			var steps: int = HdTopBar.FLASH_FEATHER_STEPS
			var alpha: float = 1.0 - pow(1.0 - HdTopBar.FLASH_ALPHA * level[0], 1.0 / steps)
			for layer: int in steps:
				var inner: Rect2 = area.grow(-feather / steps * layer)
				if inner.size.x <= 0.0 or inner.size.y <= 0.0:
					break
				glow.draw_rect(inner, Color(HdTopBar.FLASH_COLOR, alpha))
	)
	if glow.is_inside_tree():
		var tween: Tween = glow.create_tween()
		tween.tween_method(
			func(value: float) -> void:
				level[0] = value
				glow.queue_redraw(),
			start,
			0.0,
			HdTopBar.FLASH_SECONDS * start
		)
		tween.finished.connect(glow.queue_free)
	return glow


## 短讯要避开的菜单矩形：单货柜台在场取柜台板，否则取菜单面板；都不在为空。
static func menu_rect(ui: GameUi) -> Rect2:
	var desk: TradeDeskView = ui.trade_desk
	if ui.active and is_instance_valid(desk) and desk.visible and is_instance_valid(desk._board):
		var area: Rect2 = Rect2()
		for child: Node in desk._board.get_children():
			if child is Panel:
				var rect: Rect2 = (child as Panel).get_global_rect()
				area = rect if not area.has_area() else area.merge(rect)
		return area
	var panel: bool = ui.active and ui._panel.visible
	return Rect2(ui._panel.position, ui._panel.size) if panel else Rect2()


## 柜台货单行样式：选中行画金底，其余可选行悬停仅高亮预览、不切走当前锁定商品。
static func style_row(row: Button, art: ArtResolver, k: float, chosen: bool, enabled: bool) -> void:
	var clear: StyleBoxEmpty = StyleBoxEmpty.new()
	var bar: StyleBox = UiSkin.box(art, &"hd2d.select.bar")
	var hover: StyleBox = clear
	if enabled and not chosen:
		if HdWidgets.has_cut(art, "list.row.hover"):
			hover = HdPaper.row(art, "list.row.hover", k, 0)
		else:
			var tint: StyleBoxFlat = StyleBoxFlat.new()
			tint.bg_color = Color(ParchmentSkin.LINE, 0.18)
			hover = tint
	for state: StringName in [&"normal", &"pressed", &"focus", &"hover_pressed"]:
		row.add_theme_stylebox_override(state, bar if chosen else clear)
	row.add_theme_stylebox_override(&"hover", bar if chosen else hover)


## 键盘换行或初开时把选中行滚进视野；鼠标点击刷新保留原滚动位置，避免滚轮列表跳回顶部。
static func restore_scroll(
	scroll: ScrollContainer, chosen: Control, list_top: int, ensure_visible: bool
) -> void:
	scroll.scroll_vertical = list_top
	if chosen != null and ensure_visible:
		scroll.ensure_control_visible.call_deferred(chosen)
	elif list_top > 0:
		scroll.set_deferred(&"scroll_vertical", list_top)


## 细框按钮在纸上，字用纸上的褐色。
static func quiet_ink(button: Button) -> void:
	for key: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color"]:
		button.add_theme_color_override(key, ParchmentSkin.MUTED)
	button.add_theme_color_override(&"font_disabled_color", ParchmentSkin.OFF)


## 道具货架：名称与价格同排，次行从缩略图右缘起，避开行尾的所有权标签。
static func equipment_row(
	view: TradeDeskView, row: Button, line: TradeDeskRow, title: String, ink: Color
) -> void:
	var x: float = TradeDeskView.ITEM_NAME_X
	view._label(row, title, Rect2(x, 3, 250, 42), ink, 28, true)
	var info: String = _kind(view, line)
	if line.comparison != null:
		info += "　" + view.host.label(line.comparison)
	view._label(row, info, Rect2(x, 45, 258, 36), ink, 22).name = "ShelfGrade"


static func _kind(view: TradeDeskView, line: TradeDeskRow) -> String:
	var kind: String = view.host.label(line.category)
	if line.grade == null:
		return kind
	return kind + "　" + view._ui("item.grade") + " " + view.host.label(line.grade)


## 详情卡在价格下方的空白处展示同槽装备，保留说明文字的完整高度。
static func item_detail(view: TradeDeskView, line: TradeDeskRow) -> void:
	if line.category == null:
		return
	var board: Control = view._board
	var muted: Color = ParchmentSkin.MUTED
	view._label(board, _kind(view, line), Rect2(922, 234, 328, 38), muted, 26).name = "ItemKind"
	if line.comparison == null:
		return
	var info: String = view.host.label(line.comparison)
	if line.current != null:
		info += "　" + view.host.label(line.current)
	view._label(board, info, Rect2(922, 428, 328, 58), ParchmentSkin.INK, 24).name = "GearCompare"
