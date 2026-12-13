# HD-2D 皮肤下 GameUi 菜单面板的版式（docs/art/ui-hd2d.md §6）。只改位置、尺寸和外观，
# 不改选项、作答与取消语义；非菜单输入不经过这里。
class_name HdMenuLayout
extends RefCounted

## 标题子菜单向上长时的顶边（1920 像素）。
const GROW_TOP: float = 80.0

## 盘点：这两个小窗的“点击选择”和“返回”挤在一起；窗内有按钮，提示不用留。
const NO_HINT: Array[StringName] = [&"city.sidebar.rations", &"fleet.crew.ratio"]

## 港口、海上的一般菜单面板位置（1920×1080 矩形，由协调器按阶段设定；空矩形表示不接管）。
## 海上按 §6.7 子菜单 (1448,104,456,672)。
static var anchor: Rect2 = Rect2()
## 一般菜单行高（1920 像素）：海上子菜单 76。
static var row_height: float = 76.0
## 海上子菜单不放“返回”按钮（用户 2026-10-22），靠右键或取消键关闭；由协调器按阶段设定。
static var hide_back: bool = false
## 港内（L1 乙）子菜单贴右下命令列：面板底边对齐锚点底边，向上长；由协调器按阶段设定。
static var bottom_align: bool = false
## A2 城市 06：港内子菜单顶上卷轴写的根层命令名（情报、人事……）；由港内命令列在按下命令时设定。
static var port_title: String = ""
## 标题阶段：子菜单放不下时底边不动、向上长。
static var grow_up: bool = false
## 标题栏与带框按钮取图用；由 UiSkinHd.apply 设定。
static var art: ArtResolver
## RC-020：标题菜单竖向可放的范围 Vector2(上沿, 下沿)（全局坐标），由 HdTitleScreen.menu_span 给；
## 标志没显示时返回 Vector2.ZERO，照规格摆。
static var title_span: Callable = Callable()


## 设施菜单的标题栏：原版菜单无标题时取对应命令的原版文本（§6.1、§6.4）。
## 确认题按 L2 的 C 条（用户 10-26 定，取代 #416 评审的“提问移到对话框”）：问句写在居中小窗的标题条，
## 对话框没有台词时照常收起（D2）。
static func facility_title(ui: GameUi) -> void:
	if ui._kind != &"menu":
		return
	UiSkinHd.even_icons(ui._buttons)
	_ship_rows(ui)
	var heading: TextRef = UiSkinHd.menu_title(ui.menu_id, ui.facility_view)
	if ui._title.text.is_empty() and heading != null:
		ui._title.text = ui.label(heading)
	# 用户 10-26 定（Q3）：子菜单（申请、势力状况、人物情报等）不带标题条。A3 通-02：根菜单也不带，
	# 设施名已写在顶栏“港名－设施名”里。
	ui._title.visible = false
	var scale: float = ui.facility_view.layout_scale()
	UiSkinHd.style_title(
		ui._title,
		ui.facility_view._art,
		scale,
		UiSkinHd.title_icon_key(ui.menu_id, ui.facility_view)
	)
	UiSkinHd.lift_title(ui._title, ui._menu_column)
	var columns: Array = UiSkinHd.HEADERS.get(String(ui.menu_id), [])
	if not columns.is_empty():
		var texts: Array[String] = []
		for key: String in columns:
			texts.append(ui.label(TextRef.ui(key)))
		UiSkinHd.header(ui._menu_column, texts, scale)
		var head: Node = ui._menu_column.get_node(^"HdHeader")
		for label: Node in head.get_children():
			var color: Color = ParchmentSkin.ink(
				ui.menu_id, UiSkinHd.SECONDARY, ParchmentSkin.MUTED
			)
			(label as Label).add_theme_color_override(&"font_color", color)
	ParchmentSkin.dress_menu(ui, ui.facility_view._art, scale / 1.5)
	FacilityChrome.dress_panel(ui, scale / 1.5)


## §6.6：选船菜单旁显示船只信息面板，随焦点行切换；其他设施菜单收起（确认题沿用上一艘）。
static func _ship_rows(ui: GameUi) -> void:
	var view: FacilityView = ui.facility_view
	if String(ui.menu_id) not in UiSkinHd.SHIP_MENUS:
		view.ship_info.hide()
		return
	var menu_id: StringName = ui.menu_id
	var current: int = -1
	for button: Button in ui._buttons:
		if not button.has_meta(&"option"):
			continue
		var option: MenuOption = button.get_meta(&"option")
		if not button.has_meta(&"ship_info"):
			button.set_meta(&"ship_info", true)
			button.focus_entered.connect(func() -> void: view.show_ship(option.value, menu_id))
			# RC-239 复测：鼠标点不移焦点，点下就切详情；否则满耐久船提示“没有毛病”时右侧还是上一艘。
			button.pressed.connect(
				func() -> void:
					view.picked_ship = option.value
					view.show_ship(option.value, menu_id)
			)
			# RC-239：点过的船回到列表时还选着它；否则菜单重建后回到第一行，详情也跟回去，鼠标却还停在点的行。
			if option.value == view.picked_ship and not button.disabled:
				button.grab_focus.call_deferred()
		if current < 0 or button.has_focus():
			current = option.value
	if current >= 0:
		view.show_ship(current, menu_id)


## 一般菜单按 anchor 放置：标题栏、等高行、按键提示隐藏，“返回”为右下角带框按钮。返回是否接管。
## 按内容收高的小窗（城市侧栏、数量框）要容下的高度：列表，加上列里滚动区以外的部分
## （提到列外的标题、固定“返回”）及其间距（#698）。
static func content_height(ui: GameUi) -> float:
	var height: float = ui._list.get_combined_minimum_size().y
	var separation: int = ui._menu_column.get_theme_constant(&"separation")
	for child: Node in ui._menu_column.get_children():
		var part: Control = child as Control
		if part == null or not part.visible or part.is_ancestor_of(ui._list):
			continue
		height += part.get_combined_minimum_size().y + separation
	return height


## 按内容收高的面板高度：内容加面板框体，向上取整再留 1 像素。
## 框体按缩放可能是小数；正好等高时滚动区会少 1 像素而冒出竖滚动条（RC-074 #708）。
static func fit_height(ui: GameUi) -> float:
	if is_instance_valid(ui._table_panel):
		# 盘点 #13：表格按选项数定高。按内容收高会沿用上一次的一行容量，1920 下只露一行。
		return TableLayout.exact_height(ui)
	var border: float = ui._panel.get_theme_stylebox(&"panel").get_minimum_size().y
	return ceilf(content_height(ui) + border) + 1.0


static func hide_hint(ui: GameUi) -> void:
	if is_instance_valid(ui._hint):
		ui._hint.hide()


static func fit(ui: GameUi) -> bool:
	if ui.menu_id in NO_HINT:
		hide_hint(ui)
	if HdSaveLayout.fit(ui):
		return true
	if (
		ui._kind != &"menu"
		or not anchor.has_area()
		or is_instance_valid(ui._table_panel)
		or is_instance_valid(ui._slot_list)
	):
		return false
	var k: float = UiScale.factor / 1.5
	var safe: Rect2 = DisplayLayout.safe_rect(ui.get_viewport().get_visible_rect().size)
	# 右半边的矩形按到右缘的距离换算，非 16:9 时贴右边（§5.4）。
	var x: float = (
		safe.end.x - (1920.0 - anchor.position.x) * k
		if anchor.get_center().x > 960.0
		else safe.position.x + anchor.position.x * k
	)
	ui._panel.theme = null
	ui._list.add_theme_constant_override(&"separation", 0)
	ui._menu_column.add_theme_constant_override(&"separation", roundi(8 * k))
	hide_hint(ui)
	# 港内叶子菜单（选船、选人）的卷轴写它自己的标题；先记下再按规格清掉标题条。
	var own: String = ui._title.text
	if ui.menu_id == &"app.title" or bottom_align:
		# §6.2：游戏名写在标题画面的牌匾上，菜单面板不再重复。
		# 港内子菜单的标题由 HdSubPanel 换成卷轴（A2 城市 06，取代 Q3）。
		ui._title.text = ""
		ui._title.hide()
	if art != null and not ui._title.text.is_empty():
		UiSkinHd.style_title(ui._title, art, UiScale.factor)
		UiSkinHd.lift_title(ui._title, ui._menu_column)
	var back: Button = null
	for child: Node in ui._list.get_children():
		var button: Button = child as Button
		if button == null:
			continue
		button.custom_minimum_size.y = row_height * k
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		# 一行一项，不折行（原版文字带字间空格，折行会把一项拆成两行）。
		button.autowrap_mode = TextServer.AUTOWRAP_OFF
		button.text = UiSkinHd.tighten(button.text)
		if button in ui._buttons:
			if button == ui._settings_button:
				button.icon = UiSkinHd.icon_or_blank(art, "verb.settings")
			elif button == ui._gallery_button:
				button.icon = UiSkinHd.icon_or_blank(art, "verb.recollection")
			else:
				button.icon = UiSkinHd.row_icon(art, ui.menu_id, button)
			button.add_theme_constant_override(
				&"h_separation", roundi(UiScale.px(UiSkinHd.ICON_GAP))
			)
		else:
			back = button
	# 港内羊皮纸子菜单缺图的行只留空位，不把整列图标清掉（A2 城市 06 的“当前委托”暂无图标）。
	if not (bottom_align and not ui.facility_view.visible):
		UiSkinHd.even_icons(ui._buttons)
	if HdMenuCenter.applies(ui):
		HdMenuCenter.drop_blank_icons(ui._buttons)
	var leaf: bool = bottom_align and not ui.facility_view.visible and HdSubPanel.is_leaf(ui)
	var paper: bool = false
	if bottom_align and not ui.facility_view.visible:
		if not leaf:
			# 又回到根层子菜单：上一层的快照撤掉（它只陪叶子面板）。
			HdNumberGhost.release_port(ui)
		paper = HdSubPanel.dress(ui, art, k, own if leaf else port_title)
	# A2 海上 05、06：指令列右侧的根层面板与委任港名单换羊皮纸。
	var sea_paper: bool = SeaSubPanel.wants(ui) and SeaSubPanel.dress(ui, art, k, own)
	# A4 新-01：标题菜单换羊皮纸竖排小面板（行靠左带图标，不再居中）。
	var title_paper: bool = TitleMenu.wants(ui) and TitleMenu.dress(ui, art, k)
	paper = paper or sea_paper or title_paper
	if back != null:
		# 记为页脚返回：下一次建菜单时由 GameUi._begin 一并回收。
		back.reparent(ui._menu_column)
		ui._facility_back = back
		UiSkinHd.style_back(back, UiScale.factor)
		# F2：海上收起返回只限海上；设施菜单始终显示（静态开关可能残留上一阶段的值）。
		# A2 城市 06/09：港内羊皮纸子菜单与海上一样不放“返回”，右键、Esc 逐级返回。
		back.visible = (not hide_back and not paper) or ui.facility_view.visible
	var frame: float = ui._panel.get_theme_stylebox(&"panel").get_minimum_size().y
	ui._scroll.custom_minimum_size.y = 0
	var chrome: float = frame + ui._menu_column.get_combined_minimum_size().y
	# 滚动区按选项行撑开，放不下时在面板内滚动。
	var rows: float = ui._list.get_combined_minimum_size().y
	# 盘点 #6：标题的子菜单（环境设定五项）可以向上长，不用滚动；标题菜单本身照规格。
	var tall: float = anchor.size.y * k
	if grow_up and ui.menu_id != &"app.title":
		tall = (anchor.end.y - GROW_TOP) * k
	if sea_paper:
		# 主导 12-07：海上子菜单放不下时 ① 面板顶上移，最高与“菜单”钮顶对齐（在指令列右侧，不挡菜单钮）；
		# ② 下沿不越过舰队栏（sea_bottom），仍放不下少露整行、翻页；③ 一行都放不下才由 PanelFit 整块缩。
		# “航海”的说明行在列表外，不随翻页走。100% 下放得下，位置不变。
		var limit: float = sea_bottom(safe, k, x) - sea_top(safe, k)
		tall = minf(tall, maxf(0.0, limit))
	ui._scroll.custom_minimum_size.y = minf(rows, maxf(0.0, tall - chrome))
	if sea_paper:
		SeaSubPanel.cap_rows(ui)
		SeaSubPanel.pad_rivets(ui, k)
	whole_rows(ui)
	# pad_rivets 把铆扣留白加进了纸面边距、同时从滚动区扣掉：面板高按加过留白的边距重算，
	# 否则面板实际最小高比算出来的高出留白那一截（主导 12-07：海上面板贴舰队栏时会被整块缩小）。
	chrome += ui._panel.get_theme_stylebox(&"panel").get_minimum_size().y - frame
	var height: float = minf(tall, chrome + ui._scroll.custom_minimum_size.y)
	var top: float = safe.position.y + anchor.position.y * k
	# 底边不动，放不下时向上长。
	top -= maxf(0.0, height - anchor.size.y * k)
	if sea_paper:
		top = maxf(sea_top(safe, k), minf(top, sea_bottom(safe, k, x) - height))
	if bottom_align:
		top = safe.end.y - (1080.0 - anchor.end.y) * k - height
	ui._panel.position = Vector2(x, top)
	ui._panel.size = Vector2(anchor.size.x * k, height)
	if ui.menu_id == &"app.title":
		ui._panel.position.y = _title_top(Rect2(ui._panel.position, ui._panel.size))
	if leaf:
		ui._panel.set_meta(&"hd_port_leaf", true)
		var rect: Rect2 = HdSubPanel.beside_sub(ui, Rect2(ui._panel.position, ui._panel.size), safe)
		ui._panel.position = rect.position
	else:
		ui._panel.remove_meta(&"hd_port_leaf")
	if ui.menu_id == &"app.title" and not title_paper:
		center_rows(ui)
	if sea_paper:
		SeaSubPanel.place(ui, safe, k)
	hold_right(ui)
	if SeaSubPanel.wants(ui):
		# RC-452（用户 12-05）：海上子菜单 150% 时底边出屏；放不下就整块等比缩小，左上角不动（贴着指令列）。
		var left: float = ui._panel.global_position.x
		var shown: Vector2 = ui._panel.size.max(ui._panel.get_combined_minimum_size())
		var area: Rect2 = PanelFit.bounds(ui.get_viewport().get_visible_rect().size)
		# 可用区从面板顶边算起：不往上挪去压顶栏与指令列，只按剩下的高度缩。
		# 主导 12-07：下沿也不越过舰队栏上沿（少露行数之后仍放不下，或“航海”面板，就整块缩）。
		var from_y: float = maxf(area.position.y, ui._panel.global_position.y)
		var to_y: float = minf(area.end.y, sea_bottom(safe, k, left))
		area = Rect2(area.position.x, from_y, area.size.x, maxf(1.0, to_y - from_y))
		if PanelFit.fit(ui._panel, Rect2(Vector2.ZERO, shown), area, true) < 1.0:
			ui._panel.global_position.x = left
	elif bottom_align and not ui.facility_view.visible:
		_fit_port(ui)
	return true


## 海上子菜单下沿可到的最低处（全局 y，主导 12-07）：平时只让开舰队栏（上沿再留 PanelFit.MARGIN）；
## 状态纸签实际伸到面板左边 left 以内时（暴风雨＋停船两张），再让出纸签那一段（SeaMenu.TAG_ROOM，与指令列同口径）。
static func sea_bottom(safe: Rect2, k: float, left: float) -> float:
	var top: float = SeaMenu.fleet_top(safe, k)
	if HdFleetBar.tags_right > left:
		var by_room: float = top - SeaMenu.TAG_ROOM * k
		var by_live: float = HdFleetBar.tags_top - PanelFit.MARGIN * k
		return minf(by_room, by_live) if HdFleetBar.tags_top < INF else by_room
	return top - PanelFit.MARGIN * k


## 海上子菜单放不下时面板顶可上移到的最高处：与“菜单”钮顶对齐（主导 12-07）。
static func sea_top(safe: Rect2, k: float) -> float:
	return safe.position.y + SeaMenu.BUTTON.position.y * k


## RC-452（RC25 实机 12-06）：港内船锚钮的子菜单（情报九项等）底边贴死往上长，150% 时标题与首项越出窗口上沿。
## 放不下就整块等比缩小，底边与右缘不动（仍贴着命令列与底边）；放得下不缩。可重复调用（排版后、settle 时
## 列表尺寸定下来再核一次）：按当前缩放后的右下角重算。
static func _fit_port(ui: GameUi) -> void:
	var panel: Control = ui._panel
	var shown: Vector2 = panel.size.max(panel.get_combined_minimum_size())
	var viewport: Vector2 = ui.get_viewport().get_visible_rect().size
	var area: Rect2 = PanelFit.bounds(viewport)
	# 也不往上压顶栏（同随身物 _fit）：可用区从顶栏下沿留一道边距算起。
	var k: float = UiScale.factor / 1.5
	var top: float = (
		DisplayLayout.safe_rect(viewport).position.y + (GameHud.TOP_BAR.end.y + PanelFit.MARGIN) * k
	)
	area = Rect2(area.position.x, top, area.size.x, maxf(1.0, area.end.y - top))
	var corner: Vector2 = panel.global_position + shown * panel.scale.x
	corner = Vector2(minf(corner.x, area.end.x), minf(corner.y, area.end.y))
	# 底边、右缘不动：能用的是可用区左上角到这一角之间。
	var room: Vector2 = corner - area.position
	var scale: float = minf(1.0, minf(room.x / shown.x, room.y / shown.y))
	if scale >= 1.0 and is_equal_approx(panel.scale.x, 1.0):
		return
	if not panel.has_meta(PanelFit.HOME):
		panel.set_meta(PanelFit.HOME, panel.position)
	panel.scale = Vector2.ONE * scale
	panel.global_position = corner - shown * scale


## 放不下要翻页时，滚动区高度向下取整到整行，面板随之缩短（主导 12-07，A2 海上帧 23 实拍核对）：
## 露不全的行会被翻页控制器整行淡出（FrameScrollController.refresh），不取整就在末行与下沿铆扣之间
## 留出一截空白。行不等高（例如“航海”面板的说明行）或放得下时不动。
static func whole_rows(ui: GameUi) -> void:
	var room: float = ui._scroll.custom_minimum_size.y
	if ui._buttons.is_empty() or ui._list.get_combined_minimum_size().y <= room + 0.5:
		return
	var pitch: float = 0.0
	for child: Node in ui._list.get_children():
		var row: Control = child as Control
		if row == null or not row.visible:
			continue
		var height: float = row.get_combined_minimum_size().y
		if not row is Button or (pitch > 0.0 and absf(height - pitch) > 0.5):
			return
		pitch = height
	# 盒子容器按整像素排子项（37.33 的行实排 38），按向上取整的行距算，末行才不会又露不全。
	pitch = ceilf(pitch - 0.01) + ui._list.get_theme_constant(&"separation")
	if pitch <= 0.0:
		return
	ui._scroll.custom_minimum_size.y = maxf(pitch, floorf((room + 0.5) / pitch) * pitch)


## RC-020（主导 12-04）：标题菜单锚点按倍率整体放大，125% 起下沿 1004×k 掉出屏幕。标志显示时与确认框同一规则：
## 规格位置放得下就不动（100% 画面不变）；超出下沿就上移到贴下沿；仍不能压卷轴（上沿不高于卷轴下沿＋间距）。
## 两头都顾不上时（按现有尺寸不会出现）保卷轴、记诊断。
static func _title_top(rect: Rect2) -> float:
	if not title_span.is_valid():
		return rect.position.y
	var span: Vector2 = title_span.call(rect)
	if span == Vector2.ZERO:
		return rect.position.y
	var top: float = minf(rect.position.y, span.y - rect.size.y)
	if top < span.x:
		Diagnostics.warn(&"ui.title_menu_no_room", {"short": span.x - top})
		top = span.x
	return top


## 列表排好之后调用：字体和图标此时才定下来，再居中行内容、把超宽的贴右菜单向左长。
static func settle(ui: GameUi) -> void:
	HdMenuCenter.apply(ui)
	if bottom_align and ui._kind == &"menu" and not ui.facility_view.visible:
		_fit_port(ui)
	hold_right(ui)
	var view: FacilityView = ui.facility_view
	if is_instance_valid(view) and view.visible and ui._kind == &"menu":
		view.ship_info.follow(ui._panel.position.x + ui._panel.size.x, view.layout_scale() / 1.5)


## 盘点 #4、#5：内容比锚定宽时面板会向右撑开，压住右侧命令列；贴右的面板改成右缘不动，居中的保持居中。
static func hold_right(ui: GameUi) -> void:
	if (
		ui._kind != &"menu"
		or (is_instance_valid(ui.facility_view) and ui.facility_view.visible)
		or not anchor.has_area()
		or anchor.get_center().x < 960.0
		or is_instance_valid(ui._table_panel)
		or is_instance_valid(ui._slot_list)
	):
		return
	var k: float = UiScale.factor / 1.5
	var safe: Rect2 = DisplayLayout.safe_rect(ui.get_viewport().get_visible_rect().size)
	# RC-452：港内子菜单放不下时整块缩小过（_fit_port），右缘按缩小后的宽度对齐。
	var width: float = (
		maxf(ui._panel.size.x, ui._panel.get_combined_minimum_size().x) * ui._panel.scale.x
	)
	if ui._panel.has_meta(&"hd_port_leaf"):
		var rect: Rect2 = Rect2(ui._panel.position, Vector2(width, ui._panel.size.y))
		ui._panel.position.x = HdSubPanel.beside_sub(ui, rect, safe).position.x
		return
	if is_equal_approx(anchor.get_center().x, 960.0):
		ui._panel.position.x = safe.get_center().x - width * 0.5
	else:
		ui._panel.position.x = safe.end.x - (1920.0 - anchor.end.x) * k - width


## 标题菜单（#424 用户验收）：选项行收窄到最宽一项，在面板里左右居中；
## 两侧留白至少容得下选中小三角。其余菜单沿用主题的右侧箭头边栏（GameUi._begin 会撤掉这里的覆盖）。
## 行宽在字体、焦点样式生效后还会变，所以列表最小尺寸一变就按锚定宽度重算，面板不跟着撑宽。
static func center_rows(ui: GameUi) -> void:
	if not ui._list.has_meta(&"hd_center_rows"):
		ui._list.set_meta(&"hd_center_rows", true)
		ui._list.minimum_size_changed.connect(
			func() -> void:
				if ui.menu_id == &"app.title" and anchor.has_area():
					center_rows(ui),
			CONNECT_DEFERRED
		)
	var widest: float = 0.0
	for button: Button in ui._buttons:
		widest = maxf(widest, button.get_combined_minimum_size().x)
	var width: float = anchor.size.x * UiScale.factor / 1.5
	var inner: float = width - ui._panel.get_theme_stylebox(&"panel").get_minimum_size().x
	var side: float = maxf((inner - widest) * 0.5, 0.0)
	var margins: StyleBoxEmpty = StyleBoxEmpty.new()
	margins.set_content_margin(SIDE_LEFT, side)
	margins.set_content_margin(SIDE_RIGHT, side)
	ui._scroll.add_theme_stylebox_override(&"panel", margins)
	ui._panel.size.x = width
