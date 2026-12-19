# 验收：无（A2 海上 05、06 定稿帧 B 版；用户 2026-11-11 选定）
# 海上子菜单换羊皮纸：指令列右侧的根层面板（情报、人事、指令、航海）用港内同一套纸面板、卷轴标题与列表行
# （HdSubPanel）；“航海”面板底部加一行说明（当前项做什么，灰项写原因；用户 2026-11-21 再确认照帧 05 保留）；
# 委任的目的港名单贴在“航海”面板右侧，
# 行内右侧写地域，右沿让开画面中央的旗舰（盘点 11-21：名单面板曾把旗舰整个盖住）。
# 只换外观与位置，选项、作答与取消不变。
class_name SeaSubPanel
extends RefCounted

## 指令列直接打开的根层菜单。
const ROOTS: Array[StringName] = [
	&"fleet.information", &"sea.menu27", &"sea.fleet", &"sea.menu28", &"sea.29", &"sea.46"
]
## 已配好纸面的下一层面板（贴在根层面板右侧）；其余下一层菜单仍是原样式，放在根层面板的位置。
const LEAVES: Array[StringName] = [&"voyage.auto_port"]
const SAIL: Array[StringName] = [&"sea.29", &"sea.46"]
## “航海”各项的说明（与 SeaMenuFlow.ACTIONS 同序）；第二项按锚位分“停船”“出航”。
const NOTES: Array[String] = ["auto", "anchor", "port_call", "landing", "items", "options"]
const NOTE_NODE: String = "SeaNote"
const NOTE_BOX: String = "SeaNoteBox"
const NOTE_SIZE: int = 24
const RULE_NODE: String = "SeaNoteRule"
## 下一层面板与根层面板的间距（1920 像素）。
const GAP: float = 16.0
## 港名单上下在纸面原有内边距之外再留的空（1920 像素）：下沿约半行，末行与翻页铆扣之间不挤；
## 上沿少留一点，铆扣不贴卷轴标题（主导 11-21 实拍核）。
const LEAF_PAD_TOP: float = 12.0
const LEAF_PAD_BOTTOM: float = 28.0
## “航海”面板要翻页时说明行与下铆扣之间的留白（1920 像素，主导 12-07）。
const SAIL_PAD_BOTTOM: float = 10.0
## 港名单一页的行数（定稿帧 06 约 7 行；全游戏统一翻页铆扣，用户 2026-11-21）。
const LEAF_ROWS: int = 7
## 名单右沿离画面中线的最小距离（1920 像素，约旗舰半个船宽加留白）。
const SHIP_CLEAR: float = 60.0
## 名单最多压住根层面板右侧多宽（1920 像素，只到纸边与角花，不压文字）。
const PARENT_OVERLAP: float = 26.0


## 这个菜单此刻按海上纸面板排（海上、HD、不在设施里）。
static func wants(ui: GameUi) -> bool:
	return (
		HdMenuLayout.hide_back
		and not HdMenuLayout.bottom_align
		and not (is_instance_valid(ui.facility_view) and ui.facility_view.visible)
		and (ui.menu_id in ROOTS or ui.menu_id in LEAVES)
	)


## 海上根层菜单正开着（作答时拍快照留在原位用）。
static func root_open(ui: GameUi) -> bool:
	return wants(ui) and ui.menu_id in ROOTS and ui._kind == &"menu" and ui._panel.visible


## 海上根层菜单正处于可按左键退回主命令列的普通列表态（排除整屏、确认卡与必选菜单）。
static func is_root_menu(ui: GameUi) -> bool:
	return (
		is_instance_valid(ui)
		and ui.active
		and ui._cancel
		and not CityMenu.screen_open(ui)
		and root_open(ui)
	)


## 换纸面；切图不全时不动（沿用原样式）。own 为菜单自己的标题。
static func dress(ui: GameUi, art: ArtResolver, k: float, own: String) -> bool:
	var title: String = own
	if ui.menu_id in LEAVES:
		title = ui.label(TextRef.ui("hud.sea.auto_port"))
	else:
		# 回到根层：上一层的快照撤掉（它只陪下一层面板）。
		HdNumberGhost.release_port(ui)
		if ui.menu_id == &"fleet.information":
			# 情报菜单自带的标题是第一项“自舰队情报”（原版写法）；卷轴上写指令名“情报”，与另三块面板一致。
			title = GameHud.command_caption(ui.menu_id, own)
	if not HdSubPanel.dress(ui, art, k, title):
		return false
	if ui.menu_id in SAIL:
		_notes(ui, k)
	if ui.menu_id in LEAVES:
		_leaf_rows(ui, k)
	return true


## RC-452（主导 12-05）：根层面板（情报九项）放不下要翻页时，下沿铆扣钉在外框线上、压住末行；纸面上下各多留
## 港名单同样的空，滚动区让出等高。之后 HdMenuLayout.whole_rows 再把滚动区取整到整行，面板随之缩短，
## 末行下面不留半行空白（主导 12-07）。放得下（不出铆扣）时版面不动。
static func pad_rivets(ui: GameUi, k: float) -> void:
	if ui.menu_id not in ROOTS:
		return
	var rows: float = ui._list.get_combined_minimum_size().y
	if rows <= ui._scroll.custom_minimum_size.y + 0.5:
		return
	# “航海”的说明行在滚动区与下沿之间，末行本来就不挨铆扣，下沿只给说明行与铆扣之间留 SAIL_PAD_BOTTOM
	# （主导 12-07：150% 下省出一行，又不贴铆扣；多出的高度由面板顶上移来拿）。
	var bottom: float = SAIL_PAD_BOTTOM if ui.menu_id in SAIL else LEAF_PAD_BOTTOM
	var paper: StyleBox = ui._panel.get_theme_stylebox(&"panel").duplicate()
	paper.content_margin_top = paper.get_margin(SIDE_TOP) + LEAF_PAD_TOP * k
	paper.content_margin_bottom = paper.get_margin(SIDE_BOTTOM) + bottom * k
	ui._panel.add_theme_stylebox_override(&"panel", paper)
	var room: float = ui._scroll.custom_minimum_size.y - (LEAF_PAD_TOP + bottom) * k
	ui._scroll.custom_minimum_size.y = maxf(0.0, room)


## 港名单一页最多 LEAF_ROWS 行（排版算出滚动区高度之后调用）；其余在面板内翻页。
static func cap_rows(ui: GameUi) -> void:
	if ui.menu_id not in LEAVES or ui._buttons.size() <= LEAF_ROWS:
		return
	var gap: float = ui._list.get_theme_constant(&"separation")
	var row: float = ui._buttons[0].get_combined_minimum_size().y + gap
	ui._scroll.custom_minimum_size.y = minf(ui._scroll.custom_minimum_size.y, row * LEAF_ROWS - gap)


## RC-337：委任港名单作答或返回后，“航海”面板的快照不再陪着它；留着会在指令列收起后独自冒出来。
static func leaf_closed(ui: GameUi) -> void:
	if wants(ui) and ui.menu_id in LEAVES:
		HdNumberGhost.release_port(ui)


## 下一层纸面板的位置：贴根层面板快照右侧、顶边对齐；没有快照（无头运行拍不到）时贴锚定矩形右侧。
static func place(ui: GameUi, safe: Rect2, k: float) -> void:
	if ui.menu_id not in LEAVES:
		return
	var anchor: Rect2 = HdMenuLayout.anchor
	var x: float = safe.position.x + (anchor.end.x + GAP) * k
	var ghost: Control = HdNumberGhost.port_ghost(ui)
	if ghost != null:
		# 快照平时跟着面板显隐；下一层面板摆好这一刻按面板显隐再对一次（RC-337：面板没出来时不单独露出）。
		ghost.visible = ui._panel.visible
		x = ghost.position.x + ghost.size.x + GAP * k
	# 镜头跟着旗舰，旗舰在画面正中：名单右沿尽量不越过中线左侧 SHIP_CLEAR（让开旗舰）；
	# 但最多只压到根层面板右侧的纸边（PARENT_OVERLAP），不压父面板文字，仍放不下宁可盖住旗舰一点（主导 11-21）。
	var parent_end: float = x - GAP * k
	var clear: float = safe.get_center().x - SHIP_CLEAR * k - ui._panel.size.x
	var floor_x: float = parent_end - PARENT_OVERLAP * k
	ui._panel.position.x = maxf(
		maxf(minf(minf(x, safe.end.x - ui._panel.size.x), clear), floor_x), safe.position.x
	)


## “航海”面板底部的说明行：跟着焦点或悬停的那一项换；灰项写不能用的原因。
static func _notes(ui: GameUi, k: float) -> void:
	# 主导 12-07：说明行挂在滚动区下面（列外），不随行翻页；面板放不下时“航海”也能少露几行、说明行常在。
	# 换菜单时由 UiSkinHd.drop_title 回收。
	if ui._menu_column.has_node(NOTE_BOX):
		return
	var note: Label = Label.new()
	note.name = NOTE_NODE
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ParchmentSkin.text(note, ParchmentSkin.MUTED, TextFit.font_size(NOTE_SIZE, k))
	note.custom_minimum_size.y = roundf(52 * k)
	TextFit.apply(note, TextFit.Mode.SHRINK)
	var rule: ColorRect = ColorRect.new()
	rule.name = RULE_NODE
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.color = Color(ParchmentSkin.MUTED, 0.45)
	rule.custom_minimum_size.y = maxf(1.0, roundf(2 * k))
	# 右侧留白（主导 11-21 实拍核）：与左侧同宽的内边距，再加委任名单压住的纸边宽 PARENT_OVERLAP，
	# 这段里不放字；放不下按宽度缩字（TextFit.SHRINK）。
	var box: MarginContainer = MarginContainer.new()
	box.name = NOTE_BOX
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var edge: float = ui._panel.get_theme_stylebox(&"panel").get_margin(SIDE_RIGHT)
	var inset: float = ui._panel.get_theme_stylebox(&"panel").get_margin(SIDE_LEFT)
	box.add_theme_constant_override(
		&"margin_right", roundi(maxf(0.0, inset + PARENT_OVERLAP * k - edge))
	)
	box.add_child(note)
	ui._menu_column.add_child(rule)
	ui._menu_column.add_child(box)
	var first: bool = true
	for button: Button in ui._buttons:
		if not button.has_meta(&"option"):
			continue
		var option: MenuOption = button.get_meta(&"option")
		var text: String = _note_text(ui, option)
		var show: Callable = func() -> void:
			if is_instance_valid(note):
				note.text = text
				TextFit.refresh(note)
		button.focus_entered.connect(show)
		button.mouse_entered.connect(show)
		if first or button.has_focus():
			show.call()
		first = false


static func _note_text(ui: GameUi, option: MenuOption) -> String:
	if option.value < 0 or option.value >= NOTES.size():
		return ""
	var key: String = NOTES[option.value]
	if key == "anchor" and ui.menu_id == &"sea.46":
		key = "depart"
	if not option.enabled:
		# 灰项写原因：没有随身物（复用道具面板的同一句），其余是登陆待机。
		if key == "items":
			return ui.label(TextRef.ui("item.none"))
		key = "waiting"
	return ui.label(TextRef.ui("hud.sea.note." + key))


## 港名单：选中行用金线框；面板下沿多留一截给翻页铆扣。
## 名单长了沿用全局的翻页箭头（FrameScrollController），不显示引擎滑轨。
static func _leaf_rows(ui: GameUi, k: float) -> void:
	var paper: StyleBox = ui._panel.get_theme_stylebox(&"panel").duplicate()
	paper.content_margin_top = paper.get_margin(SIDE_TOP) + LEAF_PAD_TOP * k
	paper.content_margin_bottom = paper.get_margin(SIDE_BOTTOM) + LEAF_PAD_BOTTOM * k
	ui._panel.add_theme_stylebox_override(&"panel", paper)
	# 选中行同定稿帧 06：浅纸面加金线框（list.row.hover），不带实心金底与小三角，港名不被压住。
	for button: Button in ui._buttons:
		var framed: StyleBox = button.get_theme_stylebox(&"hover")
		for state: StringName in [&"pressed", &"hover_pressed", &"focus"]:
			button.add_theme_stylebox_override(state, framed)
		# 地域（附注）同定稿帧 06：行内靠右的纯文字，不画纸签底。
		for tag: Node in button.find_children("HdTag", "PanelContainer", true, false):
			(tag as PanelContainer).add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
			for node: Node in tag.find_children("*", "Label", true, false):
				(node as Label).add_theme_color_override(&"font_color", ParchmentSkin.INK)
