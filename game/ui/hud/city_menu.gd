# 港内主命令的入口（用户 10-26 选 L1 乙，docs/art/ui-hd2d.md §6.3）：走路时只留状态条、齿轮和右下角
# “菜单”图标按钮；点按钮、Esc 或手柄 Start 唤出（用户 11-24：右键改为跑步，不再唤出），画面稍暗，四个主命令从右下向上展开，
# 子菜单在命令列左侧；再按一次、右键或点空白处收起。
# 输入层级：收起时 Esc/Start 唤出；展开且在根层时右键/Esc/Start 收起；进了子菜单由 GameUi 逐级返回，
# 回到根层后再按才收起。只改表现：选命令仍经 sidebar_requested 走原来的 side_menu。
class_name CityMenu
extends RefCounted

## 入口按钮（1920×1080 设计矩形，贴右下），四态贴图 ui:hd2d.menu_button.<态>，缺图时用带框按钮。
const BUTTON: Rect2 = Rect2(1784, 944, 112, 112)
const STATES: Dictionary[String, StringName] = {
	"normal": &"normal",
	"hover": &"hover",
	"pressed": &"pressed",
	"disabled": &"disabled",
}
## 命令列与入口按钮的间距、压暗程度。
const GAP: float = 16.0
const DIM: float = 0.25
## 居中确认卡在场时的压暗（定稿帧 15 对 14 取同一块地面，三通道都是 0.667，主导 11-20 要求取样对齐）。
const CARD_DIM: float = 0.333
## A2 城市 05：命令列自下向上展开的时长（定稿帧约 0.15 秒）。
const UNFOLD_SECONDS: float = 0.15
## 入场补间登记（FirstFrameCensus 读取）的元数据名与依据。
const ENTRANCE_META: StringName = &"entrance_tween"
const UNFOLD_WHY: String = "A2 城市 05 定稿帧：主命令面板与命令钮原位自下向上展开约 0.15 秒"

var button: Button
var dim: ColorRect
var tip: PanelContainer
var open: bool = false
## 组合根注入：菜单、文字框或偏好面板在场时为真，此时输入交给它们。
var busy: Callable
## 组合根注入：命令列打开的子菜单（GameUi 菜单）正在等作答时为真；back 退一层（RC-291、RC-293）。
var submenu: Callable
var back: Callable
## RC-307：GameUi 的整屏画面（情报档案、交易台等）在场时为真；命令列与界面同在第 10 层且先拿到点击，
## 整屏画面盖在命令列上时命令按钮不收鼠标，点击交给画面上的按钮（如详情“返回”）。
var covered: Callable
var _tip_label: Label
## 各态整图样式（缺图为空）；展开时 normal、hover 换成展开态（A2 共用件）。
var _boxes: Dictionary[String, StyleBox] = {}
var _open_box: StyleBox
var _shown_open: bool = false
var _host: Node
var _unfold: Tween
## 帧 17 藏起的子菜单快照（确认框关掉时复原）与当前是否藏着。
var _shaded_ghost: Control
var _hiding: bool = false


func _init(host: Node) -> void:
	_host = host
	if host is GameHud:
		for command: Button in (host as GameHud).command_buttons:
			MenuFocus.follow_pointer(command, _at_root)
			command.focus_entered.connect(_focus_command.bind(command))
	dim = ColorRect.new()
	dim.name = "CityMenuDim"
	dim.color = Color(0, 0, 0, DIM)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.hide()
	host.add_child(dim)
	host.move_child(dim, 0)
	button = Button.new()
	button.name = "CityMenuButton"
	button.theme_type_variation = &"HdFramedButton"
	button.focus_mode = Control.FOCUS_NONE
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host.add_child(button)
	tip = PanelContainer.new()
	tip.name = "CityMenuTip"
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip_label = Label.new()
	_tip_label.add_theme_color_override(&"font_color", UiSkinHd.CREAM)
	tip.add_child(_tip_label)
	tip.hide()
	host.add_child(tip)
	button.mouse_entered.connect(_show_tip.bind(true))
	button.mouse_exited.connect(_show_tip.bind(false))


func _at_root() -> bool:
	return open and not (busy.is_valid() and busy.call())


## 子菜单占用期间保留所属命令的金底。回到根层后改选其他命令时撤掉旧金底。
func _focus_command(command: Button) -> void:
	var hud: GameHud = _host as GameHud
	if not _at_root() or hud.is_sea() or hud.active_command < 0:
		return
	if hud.command_buttons[hud.active_command] != command:
		hud.active_command = -1
		hud._layout()


## 悬停提示文字（按最近一次输入的设备换说法，GameHud.set_device）。
func set_caption(caption: String) -> void:
	_tip_label.text = caption
	_place_tip()


## 有四态整图就用整图；没有时沿用带框按钮，图标位留透明占位（不用文字或临时图形顶替）。
func set_art(art: ArtResolver, caption: String) -> void:
	_tip_label.text = caption
	button.tooltip_text = ""
	if art == null:
		return
	tip.add_theme_stylebox_override(&"panel", UiSkin.box(art, &"hd2d.button.normal"))
	var whole: bool = UiSkinHd.icon(art, "normal", "menu_button") != null
	_boxes.clear()
	for state: String in STATES:
		var image: Texture2D = UiSkinHd.icon(art, state, "menu_button") if whole else null
		if image == null:
			button.remove_theme_stylebox_override(STATES[state])
			continue
		var box: StyleBoxTexture = StyleBoxTexture.new()
		box.texture = image
		_boxes[state] = box
		button.add_theme_stylebox_override(STATES[state], box)
	# 展开态切图 menu_button.open（C3）未交付时用按下态。
	var opened: Texture2D = UiSkinHd.icon(art, "open", "menu_button") if whole else null
	_open_box = _boxes["pressed"] if _boxes.has("pressed") else null
	if opened != null:
		var open_box: StyleBoxTexture = StyleBoxTexture.new()
		open_box.texture = opened
		_open_box = open_box
	_shown_open = false
	show_open(open)
	button.icon = null if whole else UiSkinHd.blank_icon()


## 命令列展开时按钮停在展开态（normal、hover 都换成展开态图），收起后恢复。
func show_open(value: bool) -> void:
	if value == _shown_open or _open_box == null:
		return
	_shown_open = value
	for state: String in ["normal", "hover"]:
		var box: StyleBox = _open_box
		if not value:
			box = _boxes[state] if _boxes.has(state) else null
		if box != null:
			button.add_theme_stylebox_override(STATES[state], box)


## A2 城市 05：港内命令列显隐。打开时纸面板与命令钮以面板底边为轴自下向上展开并淡入，
## 约 0.15 秒；收起照旧立即隐藏（展开中收起也立即复原）。只改画面，不改焦点与输入。
func unfold(panel: Control, value: bool) -> void:
	var was: bool = panel.visible
	panel.visible = value
	var running: bool = _unfold != null and _unfold.is_valid()
	if not value:
		if running:
			_unfold.kill()
			_settle(1.0, panel)
		return
	if was:
		return
	if running:
		_unfold.kill()
	_settle(0.0, panel)
	_unfold = panel.create_tween()
	_unfold.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_unfold.tween_method(_settle.bind(panel), 0.0, 1.0, UNFOLD_SECONDS)


## 展开进度 t（0..1）：纸面板与各命令钮按面板底边纵向缩放、同步淡入；t=1 时完全复原。
func _settle(t: float, panel: Control) -> void:
	var parts: Array[Control] = [panel]
	var hud: GameHud = _host as GameHud
	if hud != null:
		for command: Button in hud.command_buttons:
			parts.append(command)
	# 轴心用 position（不含缩放）算：面板与命令钮同在 HUD 下；global_position 带着上一帧缩放的偏移，
	# 用它算会逐帧漂移，钮越出面板底边（#1824 复验 FFC 抓到，命令钮首帧落到 894～1132）。
	var floor_y: float = panel.position.y + panel.size.y
	for part: Control in parts:
		part.pivot_offset = Vector2(part.size.x * 0.5, floor_y - part.position.y)
		part.scale = Vector2(1.0, maxf(t, 0.01))
		part.modulate.a = t
		# 首帧一致性探针（FirstFrameCensus）按这份登记校验轨迹：以面板底边为轴纵向缩放、不越过终值。
		part.set_meta(ENTRANCE_META, {"axis": panel, "seconds": UNFOLD_SECONDS, "why": UNFOLD_WHY})


## A2 城市 17（主导 12-07 照定稿）：港内系统确认框在场时，命令列、命令钮与子菜单快照整体不显示，
## 街景按确认卡同一档压暗（由调用方按返回值处理）；答完原样恢复。只改透明度：HUD 每次排版会重设
## visible，改它会被盖掉；展开动画也只在命令列刚打开时动透明度，二者不会同时发生。
## 羊皮纸确认卡（ConfirmCardView）不经系统确认框，不受影响。
func confirm_shade() -> bool:
	var ui: GameUi = HdConfirmLayout.showing() if open else null
	var hide_now: bool = ui != null
	var ghost: Control = HdNumberGhost.port_ghost(ui) if hide_now else null
	if ghost != null:
		ghost.modulate.a = 0.0
		_shaded_ghost = ghost
	if hide_now == _hiding:
		return hide_now
	_hiding = hide_now
	if not hide_now and is_instance_valid(_shaded_ghost):
		_shaded_ghost.modulate.a = 1.0
		_shaded_ghost = null
	var hud: GameHud = _host as GameHud
	if hud != null:
		hud.command_panel.modulate.a = 0.0 if hide_now else 1.0
		for command: Button in hud.command_buttons:
			command.modulate.a = 0.0 if hide_now else 1.0
	return hide_now


## 港内街景用确认卡那一档压暗的时机：系统确认框（帧 17）、居中确认卡（帧 15）、舰队人事面板。
## 先算系统确认框（顺带藏起命令列），不让短路跳过复原。
func card_open() -> bool:
	return confirm_shade() or ConfirmCardView.centered_open or FleetPanelShell.open


func layout(safe: Rect2, k: float) -> void:
	button.position = Vector2(
		safe.end.x - (1920.0 - BUTTON.position.x) * k, safe.end.y - (1080.0 - BUTTON.position.y) * k
	)
	button.size = BUTTON.size * k
	dim.position = Vector2.ZERO
	dim.size = safe.end + safe.position
	_place_tip()


## 命令列底边（全局 y）：贴在入口按钮上方。
func column_bottom(k: float) -> float:
	return button.position.y - GAP * k


func _show_tip(shown: bool) -> void:
	tip.visible = shown and button.is_visible_in_tree()
	_place_tip()


## 提示在按钮左侧、与按钮底边对齐，不出画面。
func _place_tip() -> void:
	if not tip.visible:
		return
	tip.reset_size()
	tip.position = Vector2(
		button.position.x - tip.size.x - UiScale.px(8),
		button.position.y + button.size.y - tip.size.y
	)


## 右键、Esc、手柄 B 与 Tab、手柄 Start：收起时唤出（城市里右键除外，见 GameHud._input），展开在根层时收起。菜单等在场时不接管。
func toggle_event(event: InputEvent) -> bool:
	if busy.is_valid() and busy.call():
		return false
	return (
		GameInputActions.pressed(event, &"app_cancel")
		or GameInputActions.pressed(event, &"app_menu")
	)


## 组合根注入 covered 用：GameUi 有整屏画面显示时为真。
static func screen_open(ui: GameUi) -> bool:
	# A2 城市 17：系统确认框在场时命令钮已藏起，也不收鼠标。
	if HdConfirmLayout.showing() == ui and ui != null:
		return true
	return ui.active and ui._screens().any(func(screen: UiScreen) -> bool: return screen.visible)


## RCW-0265：城内主栏或菜单/弹窗占着输入时为真，供 TravelInput 阻断摇杆回中与移动输入；
## 实时读取 open 与 busy，主栏被直接隐藏而不发信号时也会立即恢复，不长久锁死输入。
func blocks_city_move() -> bool:
	if not is_instance_valid(_host):
		return false
	var hud: GameHud = _host as GameHud
	if hud == null or hud.is_sea():
		return false
	return open or (busy.is_valid() and busy.call())
