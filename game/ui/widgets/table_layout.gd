# 表格类复合菜单（王宫势力状况、主公情报等）的外框尺寸（主导 10-26 派单）：
# 按选项数撑开，至少 MIN_ROWS 行；不再因设施子菜单区或主角保护区被压成一行。
class_name TableLayout
extends RefCounted

const MIN_ROWS: int = 8


## 面板里表格以外部分（边框、标题、表头、提示、页脚返回与间距）占的高度。
static func overhead(ui: GameUi) -> float:
	var content: Control = ui._table_panel if is_instance_valid(ui._table_panel) else ui._slot_list
	var result: float = ui._panel.get_theme_stylebox(&"panel").get_minimum_size().y
	# RC-130：滚动区外的菜单列成员（移出的标题、表头、页脚“返回”）都要预算，否则表格分到的高度
	# 多出标题那一截，列表底部的按键说明被滚动区裁掉、看着像压在“返回”下面。
	for child: Node in ui._menu_column.get_children():
		if child != ui._scroll and child is Control and (child as Control).visible:
			result += (child as Control).get_combined_minimum_size().y
			result += ui._menu_column.get_theme_constant(&"separation")
	var visible_children: int = 0
	for child: Node in ui._list.get_children():
		if child is Control and (child as Control).visible:
			visible_children += 1
			if child != content:
				result += (child as Control).get_combined_minimum_size().y
	return result + maxi(0, visible_children - 1) * ui._list.get_theme_constant(&"separation")


## 复合内容保自己的分页，外层按真实标题/提示/固定返回及主题边距预算。
static func fit_rows(ui: GameUi) -> void:
	var border: Vector2 = ui._panel.get_theme_stylebox(&"panel").get_minimum_size()
	var available: Vector2 = Vector2(ui._panel.size.x - border.x, ui._panel.size.y - overhead(ui))
	if is_instance_valid(ui._table_panel):
		ui._table_panel.fit_area(available.max(Vector2.ONE))
	else:
		ui._slot_list.fit_area(available.max(Vector2.ONE))


## 放下 max(MIN_ROWS, 选项数) 行所需的面板高度；不是表格时返回 0。
static func wanted_height(ui: GameUi) -> float:
	if not is_instance_valid(ui._table_panel):
		return 0.0
	var rows: int = maxi(MIN_ROWS, ui._table_panel._spec.options.size())
	return overhead(ui) + ui._table_panel.height_for_rows(rows)


## 正好放下全部选项的面板高度（选项少的小窗用，不补到 MIN_ROWS）；不是表格时返回 0。
static func exact_height(ui: GameUi) -> float:
	if not is_instance_valid(ui._table_panel):
		return 0.0
	return overhead(ui) + ui._table_panel.height_for_rows(ui._table_panel._spec.options.size())


## 设施里的表格：HD 皮肤从子菜单区左上向下撑开，最多到安全区底边。
static func facility_size(ui: GameUi, area: Rect2) -> Vector2:
	var safe: Rect2 = DisplayLayout.safe_rect(ui.get_viewport().get_visible_rect().size)
	var limit: float = maxf(area.size.y, safe.end.y - area.position.y - UiScale.px(16))
	return Vector2(area.size.x, clampf(wanted_height(ui), area.size.y, limit))


## 设施外的表格：高度收到所需；会压住主角时先挪到主角右侧或左侧，两边都放不下才压低高度。
static func place(ui: GameUi, rect: Rect2, safe: Rect2) -> Rect2:
	# A2 城市 12：港内的配给等叶子面板换羊皮纸，摆在子菜单快照左侧。
	if HdMenuLayout.bottom_align and HdMenuLayout.anchor.has_area():
		if HdSubPanel.dress_leaf(ui, HdMenuLayout.art, UiScale.factor / 1.5):
			return HdSubPanel.place_leaf(ui, rect, safe)
	var margin: float = UiScale.px(16)
	rect.size.y = minf(rect.size.y, maxf(44.0, wanted_height(ui)))
	var avoid: Rect2 = ui.avoid_rect
	if not avoid.has_area() or not rect.intersects(avoid):
		return rect
	if safe.end.x - margin - (avoid.end.x + margin) >= rect.size.x:
		rect.position.x = avoid.end.x + margin
		return rect
	if avoid.position.x - margin - (safe.position.x + margin) >= rect.size.x:
		rect.position.x = avoid.position.x - margin - rect.size.x
		return rect
	rect.position.y = safe.position.y + margin
	rect.size.y = maxf(44.0, minf(rect.size.y, avoid.position.y - rect.position.y - margin))
	return rect
