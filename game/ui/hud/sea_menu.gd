# 验收：无（A2 海上 01、05 定稿帧 B 版；用户 2026-11-11 选定“平时只留一个菜单钮”）
# 海上“菜单”钮：平时左上资源条下只有这一颗，点开才在它下面展开指令列（情报、人事、指令、航海、停船）；
# 再点一次、右键、Esc 或点海面收起。快捷键直接开子菜单时指令列跟着展开、对应项高亮，子菜单关掉后一起收起。
# 只管外观与位置；指令按钮本身和发命令仍归 GameHud。
class_name SeaMenu
extends RefCounted

## 1920 设计值：菜单钮矩形；指令列首行顶边、行高、行距（定稿帧 05）。
const BUTTON: Rect2 = Rect2(8, 84, 200, 56)
const COLUMN_TOP: float = 154.0
const ROW: float = 56.0
const GAP: float = 6.0
## 舰队栏上沿往上给状态纸签留的高（1920 设计值）：纸签约高 45、压下舰队栏 12（HdFleetBar.TAG_LIFT），再留 8。
## 指令列末行不进这一段（主导 12-07：150% 下“出航”钮压住“停船”纸签）。
const TAG_ROOM: float = 41.0
const FONT: int = 28
const ICON: float = 36.0
## 行内左让：普通行、选中行（金三角之后）。
const LEAD: float = 16.0
const LEAD_ACTIVE: float = 38.0
const ICON_GAP: float = 12.0
const ARROW_SIZE: int = 20
const ARROW_INSET: float = 18.0
const STATES: Array[StringName] = [
	&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"
]
## 定稿帧 21：奇异事件期间 HUD 压暗到约六成亮度（插图与对白框不压，见 SeaOverlay）。
const QUIET_TINT: float = 0.6
const INKS: Array[StringName] = [
	&"font_color",
	&"font_hover_color",
	&"font_pressed_color",
	&"font_focus_color",
	&"font_hover_pressed_color",
]

var button: Button
## 钮右端的开合标记：收起 ▼、展开 ▲。
var arrow: Label
var open: bool = false
## 定稿帧 21：奇异事件插图显示期间收起“菜单”钮、HUD 压暗，收起插图后恢复原样
## （SeaOverlay.picture_toggled 经组合根接入）；GameHud 重排时也按它判断。
var quiet: bool = false:
	set(value):
		if button != null and value != quiet:
			if value:
				_shown_before_quiet = button.visible
			button.visible = false if value else _shown_before_quiet
			_tint_host(QUIET_TINT if value else 1.0)
		quiet = value
var _shown_before_quiet: bool = false
var _host: Node
var _art: ArtResolver
var _k: float = -1.0
## [纸钮, 悬停, 选中]；界面倍率变了重取。
var _styles: Array[StyleBox] = []


func _init(host: Node) -> void:
	_host = host
	button = Button.new()
	button.name = "SeaMenuButton"
	button.focus_mode = Control.FOCUS_NONE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.hide()
	host.add_child(button)
	arrow = Label.new()
	arrow.name = "Arrow"
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	arrow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(arrow)


func set_art(art: ArtResolver) -> void:
	_art = art
	_styles.clear()


## 指令列此刻要不要展开：玩家点开了，或有子菜单开着（active 为所开主命令下标）。
func expanded(active: int) -> bool:
	return open or active >= 0


## 摆菜单钮并换开合外观。caption 为钮上的字（“菜单”）。
func layout(safe: Rect2, k: float, caption: String, shown_open: bool) -> void:
	button.position = safe.position + BUTTON.position * k
	button.size = BUTTON.size * k
	if not caption.is_empty():
		button.text = caption
	button.icon = row_icon("command.sail")
	dress(button, shown_open, k)
	arrow.text = "▲" if shown_open else "▼"
	arrow.offset_right = -ARROW_INSET * k
	ParchmentSkin.text(arrow, ParchmentSkin.MUTED, ceili(ARROW_SIZE * k))


## 指令列第 index 行的矩形（全局坐标）。squeeze 为行高与行距的压缩比（见 squeeze_for）。
func row_rect(index: int, safe: Rect2, k: float, squeeze: float = 1.0) -> Rect2:
	var top: float = COLUMN_TOP + (ROW + GAP) * squeeze * index
	return Rect2(
		safe.position + Vector2(BUTTON.position.x, top) * k,
		Vector2(BUTTON.size.x, ROW * squeeze) * k
	)


## 舰队栏上沿（全局 y）：按设计与倍率算，海上舰队栏实际在场且更高时取真实顶边（避免大字号下压住纸签）。
static func fleet_top(safe: Rect2, k: float) -> float:
	var planned: float = safe.end.y - (1080.0 - GameHud.FLEET_BAR.position.y) * k
	return minf(planned, HdFleetBar.bar_top) if HdFleetBar.bar_top < INF else planned


## 指令列 count 行排在舰队栏之上、给纸签留出 TAG_ROOM 时，行高与行距要压到几成。
## 放得下为 1（100%、125% 不变）；只压行高行距，字号与图标不变，最多压到 0.75。
func squeeze_for(count: int, safe: Rect2, k: float) -> float:
	if count <= 0:
		return 1.0
	var top: float = row_rect(0, safe, k).position.y
	var bottom: float = row_rect(count - 1, safe, k).end.y
	var limit: float = fleet_top(safe, k) - TAG_ROOM * k
	if bottom <= limit or bottom <= top:
		return 1.0
	return clampf((limit - top) / (bottom - top), 0.75, 1.0)


## 行图标：有大号图标（96 源像素）用大号，缩小更干净；没有时用 48 的命令图标，再没有留透明位。
func row_icon(key: String) -> Texture2D:
	var large: Texture2D = UiSkinHd.icon(_art, key, "icon_lg")
	return large if large != null else UiSkinHd.icon_or_blank(_art, key)


## 羊皮纸小钮：普通是一块细边纸面，悬停浅纸金边，按下与选中（active）金底加左侧金三角；字一律深墨。
func dress(target: Button, active: bool, k: float) -> void:
	_prepare(k)
	# RC-411：同一颗钮外观依据没变就不再重设十几项主题覆盖（每项都触发一次主题变更与重算最小尺寸）。
	var basis: Array = [active, k, _styles[0], UiSkinHd.font(true)]
	if target.get_meta(&"sea_menu_dress", []) == basis:
		return
	target.set_meta(&"sea_menu_dress", basis)
	target.theme_type_variation = &""
	target.alignment = HORIZONTAL_ALIGNMENT_LEFT
	# 行宽是定的：字再长也不把钮撑宽，放不下加省略号。
	target.clip_text = true
	target.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for state: StringName in STATES:
		var style: StyleBox = _styles[0]
		if active or state in [&"pressed", &"hover_pressed"]:
			style = _styles[2]
		elif state == &"hover":
			style = _styles[1]
		target.add_theme_stylebox_override(state, style)
	for ink: StringName in INKS:
		target.add_theme_color_override(ink, ParchmentSkin.INK)
	target.add_theme_color_override(&"font_disabled_color", ParchmentSkin.OFF)
	target.add_theme_font_override(&"font", UiSkinHd.font(true))
	target.add_theme_font_size_override(&"font_size", TextFit.font_size(FONT, k))
	target.add_theme_constant_override(&"h_separation", roundi(ICON_GAP * k))
	target.add_theme_constant_override(&"icon_max_width", roundi(ICON * k))


## 点在菜单钮或展开的指令行上（全局坐标）。
func covers(point: Vector2, rows: Array[Button]) -> bool:
	if button.get_global_rect().has_point(point):
		return true
	for row: Button in rows:
		if row.visible and row.get_global_rect().has_point(point):
			return true
	return false


func _prepare(k: float) -> void:
	if not _styles.is_empty() and is_equal_approx(_k, k):
		return
	_k = k
	var plain: StyleBox = StyleBoxEmpty.new()
	if HdWidgets.has_cut(_art, "panel.s"):
		plain = HdPaper.panel(_art, k, Vector2.ZERO)
	plain.content_margin_left = LEAD * k
	var hover: StyleBox = _row("list.row.hover", plain, LEAD, k)
	_styles = [plain, hover, _row("list.row.selected", hover, LEAD_ACTIVE, k)]


func _row(key: String, fallback: StyleBox, lead: float, k: float) -> StyleBox:
	if not HdWidgets.has_cut(_art, key):
		return fallback
	return HdPaper.row(_art, key, k, lead)


## HUD 各部件只乘亮度、不动透明度（按键提示条靠透明度淡入淡出）。
func _tint_host(level: float) -> void:
	if not is_instance_valid(_host):
		return
	for child: Node in _host.get_children():
		if child is CanvasItem:
			var item: CanvasItem = child as CanvasItem
			item.modulate = Color(level, level, level, item.modulate.a)
