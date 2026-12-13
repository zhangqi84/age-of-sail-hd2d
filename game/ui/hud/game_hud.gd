# HD-2D 皮肤的 HUD（线 4，docs/art/ui-hd2d.md §6.3、§6.7）：顶栏与主命令列。
# 视图只保留挂载点：协调器创建本层，把 sidebar_requested 转给视图的 request_sidebar/request_info。
# 版式按 1920×1080 的矩形写，按 s = UiScale.factor / 1.5 缩放；顶栏贴上边，命令列贴右边（§5.4）。
# 层号 10：海上天气层、移轴层在其下，偏好与对话模态层（20）在其上（与线 1 约定）。
class_name GameHud
extends CanvasLayer
signal sidebar_requested(action: StringName)
## 港内命令列展开／收起，保持街景取景不动。
signal menu_toggled(open: bool)

const LAYER: int = 10
## 海上每 tick（及日结每一步）都发的事件：协调器把 HUD 合到下一帧刷新一次，不每个事件全量刷新（tick 只有 0.15 秒）
const TICK_EVENTS: Array[StringName] = [
	&"time.tick",
	&"time.strategic_slot",
	&"voyage.moved",
	&"voyage.speed_changed",
	&"world.sea_view",
	&"time.environment",
	&"time.periodic_step"
]
## 与 SeaOverlay.SIDEBAR_ACTIONS 同序：原版侧栏 MENU26..29。
const ACTIONS: Array[StringName] = [&"info", &"organization", &"command", &"menu"]
## A2 城市 05（DEC-MODERNIZE，用户 11-11 批准）：港内根层五项，“行动”拆成“随身物”“系统”直达。
const CITY_ACTIONS: Array[StringName] = [&"info", &"organization", &"command", &"items", &"system"]
## 港内根层各命令直接打开的子菜单 id（与 CITY_ACTIONS 同序；随身物是整屏，没有子菜单）。
const CITY_SUBMENUS: Array[StringName] = [
	&"fleet.information",
	&"city.sidebar.menu27",
	&"city.sidebar.menu28",
	&"",
	&"city.sidebar.functions"
]
## 港内后两项的图标：随身物用航海“道具”图标，系统用齿轮。
const CITY_ICONS: Array[String] = ["sail.items", "verb.settings"]
const TOP_BAR: Rect2 = Rect2(16, 16, 1888, 72)
const COMMAND_GROUP: StringName = &"hud_command_panel"
## 港口（用户 10-26 选 L1 乙）：平时隐藏，唤出时贴右下、在入口按钮上方；面板内四个大按钮，按钮高 96、间距 8。
const PORT_COLUMN: Rect2 = Rect2(1576, 0, 320, 0)
const PORT_BUTTON_HEIGHT: float = 96.0
## A2 城市 05：港内命令列是羊皮纸面板，行用 A0 列表行（悬停浅纸金边、选中金底），深墨字。
const PAPER_ROW: float = 60.0
const PAPER_PAD: Vector2 = Vector2(20, 18)
const PAPER_STATES: Array[StringName] = [
	&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"
]
## 海上（A2 海上 B 版，用户 2026-11-11）：左上横向资源条（高 64、宽随内容），其下只留“菜单”钮，
## 点开才展开指令列（SeaMenu）；舰队栏在左下。
const SEA_BAR: Rect2 = Rect2(8, 8, 0, 64)
## 资源条字号（1280 设计单位）：16 = 24 像素。
const SEA_BAR_FONT: float = 16.0
## 资源条在窄屏放不下时挪进舰队栏天气行的尾部字段数（海上天数、航速、健康）。
## 资源条最小字号也放不下时，前 SEA_BAR_FIXED 项（日期、金钱、食物、淡水）留下，其余挪进舰队栏天气行。
const SEA_BAR_FIXED: int = 4
## 没给图标键时按位置配的默认图标（日期、金钱、食物、淡水，其余不留图标位）。
const SEA_ICONS: Array[String] = ["status.date", "status.gold", "status.food", "status.water"]
const BUTTON_GAP: float = 8.0
## 主命令图标（§4.2 command 组），与 ACTIONS 同序；第四个港内为“行动”，海上为“航海”。
const COMMAND_ICONS: Array[String] = ["command.info", "command.personnel", "command.order"]
## 海上舰队栏，锚定左下（左、下各留 8，紧缩版 432×138，可一键折叠为极简条）。
const FLEET_BAR: Rect2 = Rect2(
	8, 1080.0 - 8.0 - HdFleetBar.HEIGHT, HdFleetBar.WIDTH, HdFleetBar.HEIGHT
)
## 海上子菜单全关之后隔这么多帧再收指令列（接着开下一层菜单的那一两帧不闪）。
const SEA_CLEAR_FRAMES: int = 3
## 海上“停船 / 出航”（下锚 / 起锚）的文案键：未下锚时显示 29 号菜单的“停船”，下锚后显示 46 号的“出航”。
const ANCHOR_TEXTS: Array[String] = ["voyage.menu.29.anchor", "voyage.menu.46.anchor"]
## RC-291：收起命令列后最多追退子菜单的帧数（每帧退一层，流程弹出上一层要一两帧）。
const COLLAPSE_FRAMES: int = 30
## 海上选格提示条：选格项 → 开头那句的文案键尾（ui:hud.hint.pick.<尾>）；条与舰队栏的间隔（1920 设计值）。
const SEA_PICKS: Dictionary = {
	&"voyage.landing": "landing", &"voyage.scout": "scout", &"voyage.destination": "destination"
}
const PICK_GAP: float = 52.0

## 当前在场的 HUD（场景视图取景时避让界面用，见 reserved_rects）；不在场时为 null。
static var _current: GameHud
var top_bar: HdTopBar
var command_buttons: Array[Button] = []
var command_panel: PanelContainer
var fleet_bar: HdFleetBar
## 海上正在选格的那一项（MapPickSpec.id）；空串＝没在选格。
var sea_pick: StringName = &""
## 海上下锚 / 起锚：左侧面板第五个命令，与四个主命令同框同图标位；只用鼠标也能切换锚位，
## 键盘 S、手柄 Y（app_stop）走同一出口 &"stop"。
var anchor_button: Button
## 当前航行的锚位状态（协调器每次刷新 HUD 时给）；按钮文字逐帧按它切换。
var voyage: VoyageControl
## 海上“菜单”钮与指令列的开合（B 版）。
var sea_menu: SeaMenu
## 开局引导乙：港内顶栏下方的“目标”条。
var goal_strip: GoalStrip
## 目标设施在本港海港地图上（点目标条直达海港地图）。
var goal_on_map: bool = false
## 目标条写的是当前委托（点目标条开“当前委托”）。
var goal_task: bool = false
## 港内主命令入口：右下角菜单按钮、压暗层与开合状态。
var city_menu: CityMenu
## A2 底边操作提示条（城市；海上随 PR④ 接）。
var key_hints: HdKeyHints
## 组合根注入：右上角偏好齿轮（A2：齿轮也报进占用区，线 1 的指引标据此避让）。
var gear: Callable
## 子菜单打开时对应的主命令下标（高亮加小三角指向子菜单）；-1 表示没有。
var active_command: int = -1
## 港内整屏（A3 ⑩ 人事一屏，定稿帧 16）打开时顶栏左端改写“港名－人事”、目标条收起；空为照常。
var overlay_title: String = ""
## 协调器给的命令文字；每次排版重写，场景怎么搭都不会留空白按钮。
var _labels: Array[String] = []
var _phase: int = -1
var _suppressed: bool = false
## 上次 _layout 时的 _layout_key。
var _laid_out: Array = []
var _art: ArtResolver
var _label: Callable
var _anchor_shown: int = -1
## 港内顶栏字段（set_status 的参数）与海上资源条字段、天气行；按阶段择一画到 top_bar。
var _port_scene: String = ""
var _port_fields: Array[String] = []
var _port_values: Dictionary = {}
var _port_icons: Array[String] = []
var _sea_fields: Array[String] = []
var _sea_alerts: Array[int] = []
var _sea_icons: Array[String] = []
var _weather: String = ""
## 上次 set_goal 排版时的输入（目标条三段文字、画面尺寸、界面缩放、皮肤、命令按钮的当前文字）；
## 都没变就不重排（RC-180：协调器每个游戏事件都调一次）。按钮文字被别处清掉、改缩放时照常重排补回。
var _goal_inputs: Array = []
## RC-441：上次 set_goal 时的状态实例（GameState.get_instance_id）；换了一局或读了档就不演“旧目标划线”。
var _goal_owner: int = 0
## 羊皮纸命令列的样式缓存（界面倍率变了重取）：[面板, 悬停行, 选中行]。
var _paper_styles: Array[StyleBox] = []
var _paper_k: float = -1.0
## 上一帧提示条看到的状态（0 空闲、1 子菜单、2 对白等别的界面）；变了就重排提示条。
var _hint_state: int = 0
## RC-291：子菜单开着时点锚钮收起命令列，之后这么多帧内逐级退掉子菜单。
var _collapse_frames: int = 0
## 海上：子菜单关掉后等这么多帧没有界面在场，再撤高亮、收指令列；0 表示没在等。
var _sea_clear: int = 0


func _ready() -> void:
	_current = self
	layer = LAYER
	top_bar = HdTopBar.new()
	top_bar.parchment = true
	add_child(top_bar)
	command_panel = PanelContainer.new()
	command_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	command_panel.add_to_group(COMMAND_GROUP)  # RC-452：随身物纸框按它让位
	add_child(command_panel)
	fleet_bar = HdFleetBar.new()
	fleet_bar.chart_requested.connect(func() -> void: sidebar_requested.emit(&"chart"))
	fleet_bar.collapse_changed.connect(func(_c: bool) -> void: _layout())
	add_child(fleet_bar)
	sea_menu = SeaMenu.new(self)
	sea_menu.button.pressed.connect(func() -> void: set_sea_open(not sea_menu.open))
	goal_strip = GoalStrip.new()
	add_child(goal_strip)
	key_hints = HdKeyHints.new()
	add_child(key_hints)
	add_child(HintGuard.new(key_hints, UiScreen.on_screen))  # RC-452：整屏视图盖着时让位或收起。
	for index: int in CITY_ACTIONS.size():
		var button: Button = Button.new()
		button.theme_type_variation = &"HdFramedButton"
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_command_pressed.bind(index))
		add_child(button)
		command_buttons.append(button)
	anchor_button = Button.new()
	anchor_button.name = "AnchorButton"
	anchor_button.theme_type_variation = &"HdFramedButton"
	anchor_button.focus_mode = Control.FOCUS_NONE
	anchor_button.pressed.connect(_anchor_pressed)
	add_child(anchor_button)
	city_menu = CityMenu.new(self)
	city_menu.button.pressed.connect(func() -> void: set_menu_open(not city_menu.open))
	city_menu.dim.gui_input.connect(_dim_input)
	UiScale.listen(_layout)
	set_phase(-1)


## 主题由协调器传入（与界面同一 Theme），顶栏切图另取。
func set_skin(skin: Theme, art: ArtResolver) -> void:
	command_panel.theme = skin
	fleet_bar.set_art(art)
	for button: Button in command_buttons:
		button.theme = skin
	anchor_button.theme = skin
	top_bar.set_art(art)
	sea_menu.set_art(art)
	goal_strip.set_art(art)
	key_hints.set_art(art)
	city_menu.button.theme = skin
	city_menu.tip.theme = skin
	_art = art
	_layout()


## 港口与海上显示；其他阶段整层隐藏。
func set_phase(phase: int) -> void:
	if phase != _phase:
		city_menu.open = false
		sea_menu.open = false
		_sea_clear = 0
		active_command = -1
	_phase = phase
	visible = phase in [GameFlow.Phase.PORT, GameFlow.Phase.SEA] and not _suppressed
	_layout()


## 设施画面打开时让出画布；关闭后按当前阶段恢复。
## RC-369：港内进退设施每次整层 _layout 约 42 毫秒。命令列本来就收着、上次排版以来画面条件没变时，
## 排版结果不会变，只切显隐；期间窗口、倍率、皮肤、语言、文字变过就补排一次（_layout_key）。
func set_suppressed(value: bool) -> void:
	if value == _suppressed:
		return
	_suppressed = value
	var settled: bool = _phase == GameFlow.Phase.PORT and not city_menu.open and active_command < 0
	city_menu.open = false
	sea_menu.open = false
	active_command = -1
	if settled and (value or _layout_key() == _laid_out):
		visible = not _suppressed
		var viewport: Vector2 = get_viewport().get_visible_rect().size
		_layout_hints(DisplayLayout.safe_rect(viewport), UiScale.factor / 1.5, false)
		return
	set_phase(_phase)


## _layout 读到的画面条件；与上次排版时相同，重排出来的结果就相同。
## 顶栏字段不在内：隐藏期间 set_status 照样直接写顶栏，不靠这次补排。
func _layout_key() -> Array:
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	return [
		_phase,
		viewport,
		DisplayLayout.safe_rect(viewport),
		UiScale.factor,
		PreferenceGear.slot_width(),
		_art,
		city_menu.button.theme,
		TranslationServer.get_locale(),
		_labels.duplicate(),
		overlay_title,
		goal_strip.text.text,
		city_menu.open,
		active_command,
		city_menu.button.text,
		command_buttons.map(func(button: Button) -> String: return button.text),
	]


## menu_caption：港内入口按钮的悬停提示“菜单（Esc）”。
func set_labels(labels: Array[String], info_enabled: bool, menu_caption: String = "") -> void:
	city_menu.set_art(_art, menu_caption)
	_labels = labels.duplicate()
	for index: int in mini(labels.size(), command_buttons.size()):
		command_buttons[index].text = labels[index]
	command_buttons[0].disabled = not info_enabled


## 海上资源条：fields 为日期在前的各字段全文（SeaGauges.fields），weather 为舰队栏天气行。
## alerts：低于警戒线、数字要变红的字段下标；icons：同序图标键（见 SeaGauges.bar）。
func set_sea_status(
	fields: Array[String], weather: String, alerts: Array[int] = [], icons: Array[String] = []
) -> void:
	if (
		fields == _sea_fields
		and weather == _weather
		and alerts == _sea_alerts
		and icons == _sea_icons
	):
		return
	_sea_fields = fields.duplicate()
	_weather = weather
	_sea_alerts = alerts.duplicate()
	_sea_icons = icons.duplicate()
	if is_sea():
		_refresh_sea_bar()


## RC-367：日期每步都变（0.2 秒一次），只重排资源条与天气行；整层 _layout 会重建全部样式，每次约 45 毫秒。
func _refresh_sea_bar() -> void:
	if top_bar == null:
		return
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var k: float = UiScale.factor / 1.5
	_layout_sea_bar(safe, k, PreferenceGear.slot_width())
	fleet_bar.place_in(safe, k)


## 开局目标：goal 为 null 时不显示；只在港内显示（海上没有顶栏）。label 为 GameUi.label。
## on_map：目标设施在本港海港地图上有高亮，第二行改提示去地图看。
## task：写的是当前委托（TaskGoal），点击改开“当前委托”，第二行提示跟着换。
## second：第一行是剧情下一站时写在第二行的当前委托（RC-399），没有时为 null。
## quiet：剧情行收起（RC-399 B），换成委托或隐藏时不演“旧目标划线”。
## owner：当前状态实例（GameState.get_instance_id，0 为不区分）。RC-441：回标题新开一局或读档后，
## 目标条还记着上一局最后一条目标，第一次刷新会把它当“刚完成”划线；实例变了按 quiet 处理并清排版缓存。
func set_goal(
	label: Callable,
	goal: TextRef,
	on_map: bool = false,
	task: bool = false,
	second: TextRef = null,
	quiet: bool = false,
	owner: int = 0
) -> void:
	if owner != 0 and owner != _goal_owner:
		_goal_owner = owner
		_goal_inputs = []
		quiet = true
	_label = label
	goal_on_map = on_map and goal != null
	goal_task = task and goal != null
	_anchor_shown = -1
	# 委托一路自带“委托·”，不再加“目标：”；开局目标照旧。
	var caption: String = "" if goal_task else label.call(TextRef.ui("goal.caption"))
	var hint_key: String = "goal.task_hint" if goal_task else "goal.more"
	var hint: String = label.call(TextRef.ui("goal.map_hint" if on_map else hint_key))
	var text: String = label.call(goal) if goal != null else ""
	var below: String = label.call(second) if second != null and goal != null else ""
	var shown: Array[String] = []
	for button: Button in command_buttons:
		shown.append(button.text)
	var inputs: Array = [
		caption, text, hint, get_viewport().get_visible_rect().size, UiScale.factor, shown, below
	]
	if inputs == _goal_inputs:
		return
	_goal_inputs = inputs
	goal_strip.set_goal(caption, text, hint, below, quiet)
	_layout()


## 子菜单打开时高亮对应主命令；index 为 -1 时全部恢复。
func set_active_command(index: int, menu_id: StringName = &"") -> void:
	# 港内命令列展开时高亮由入口自己管（所按命令一直亮到收起），不随子菜单 id 清掉。
	if not is_sea() and city_menu.open:
		return
	# A2 城市 06（主导 11-18）：F1、Back 等直达键从走路直接开港内子菜单时，根层命令列跟着展开、压暗，
	# 对应主命令高亮，画面与从入口钮进来一样；收起照常逐级返回。
	var city: int = CITY_SUBMENUS.find(menu_id) if not menu_id.is_empty() else -1
	if not is_sea() and city >= 0:
		city_menu.open = true
		active_command = city
		HdMenuLayout.port_title = command_buttons[city].text
		_layout()
		menu_toggled.emit(true)
		return
	if is_sea():
		# 海上：关子菜单先不撤高亮，接着开下一层（委任的港名单等）时指令列与高亮留着（定稿帧 06）；
		# 真没界面了再由 _process 收。
		_sea_clear = SEA_CLEAR_FRAMES if index < 0 else 0
		if index < 0:
			return
	if index == active_command:
		return
	active_command = index
	_layout()


## icon_keys：§4.2 图标键，场景字段在前、右侧字段依次在后（见 HdTopBar.set_fields）。
## 港内整屏一屏的顶栏标题；scene 为空时恢复港名、目标条照常。
func set_overlay(scene: String) -> void:
	if scene == overlay_title:
		return
	overlay_title = scene
	_layout()


## 港名（顶栏左端，没有整屏覆盖时的原样）。
func port_scene() -> String:
	return _port_scene


func set_status(
	scene: String, fields: Array[String], values: Dictionary = {}, icon_keys: Array[String] = []
) -> void:
	_port_scene = scene
	_port_fields = fields.duplicate()
	_port_values = values.duplicate()
	_port_icons = icon_keys.duplicate()
	if not is_sea():
		top_bar.flash_changes = true
		top_bar.set_fields(scene, fields, values, icon_keys)
		top_bar.set_alerts([])


## 海上舰队栏：旗舰船长头像、船名，耐久与水手两条（当前/上限）。
func show_fleet(
	face: Texture2D, ship_name: String, values: Array[Vector2i], captions: Array[String] = []
) -> void:
	fleet_bar.show_ship(face, ship_name, values, captions)


## 海上子菜单 → 左侧面板的主命令下标（情报及其下级、人事、指令、航海）；其他菜单为 -1。
static func command_for(menu_id: StringName) -> int:
	var key: String = String(menu_id)
	if key.begins_with("fleet.information"):
		return 0
	var index: int = ["sea.menu27", "sea.menu28", "sea.29", "sea.46"].find(key)
	return mini(index, 2) + 1 if index >= 0 else -1


## 这个菜单所属指令在指令列上的名字（“情报”“人事”…）；HUD 不在或对不上时原样返回 fallback。
static func command_caption(menu_id: StringName, fallback: String) -> String:
	var index: int = command_for(menu_id)
	if not is_instance_valid(_current) or index < 0 or index >= _current.command_buttons.size():
		return fallback
	var text: String = _current.command_buttons[index].text
	return fallback if text.is_empty() else text


func is_sea() -> bool:
	return _phase == GameFlow.Phase.SEA


func _exit_tree() -> void:
	if _current == self:
		_current = null


## 当前 HUD 的占用区（全局坐标）；没有 HUD 或 HUD 隐藏时为空。城市镜头只避让常驻栏，弹层和名签仍避让所有控件。
static func reserved_rects(permanent_only: bool = false) -> Array[Rect2]:
	var result: Array[Rect2] = []
	if is_instance_valid(_current):
		result = _current.occupied_rects(permanent_only)
	return result


## 命令列占用区（全局坐标），供事件图片、文字框等避让。
func occupied_rects(permanent_only: bool = false) -> Array[Rect2]:
	var result: Array[Rect2] = []
	if not visible:
		return result
	result.append(top_bar.get_global_rect())
	# A2：目标条、齿轮与底边提示条也算占用（线 1 的指引标、名签据此避让）。
	var gear_button: Control = gear.call() if gear.is_valid() else null
	if is_instance_valid(gear_button) and gear_button.is_visible_in_tree():
		result.append(gear_button.get_global_rect())
	if goal_strip.visible:
		result.append(goal_strip.get_global_rect())
	if not permanent_only and key_hints.visible and key_hints.modulate.a > 0.0:
		result.append(key_hints.get_global_rect())
	if is_sea() and fleet_bar.visible:
		# 海上左下角的舰队卡：文字框从它右侧开始（TextBoxFit）。
		result.append(fleet_bar.get_global_rect())
	if is_sea():
		result.append(sea_menu.button.get_global_rect())
		if not sea_menu.expanded(active_command):
			return result
	if not is_sea():
		result.append(city_menu.button.get_global_rect())
		if permanent_only or not city_menu.open:
			return result
	# RC-056：只并入看得见的命令键。港内第五键（随身物，#1254）出海时隐藏但仍停在港内版式的右下角，
	# 并进来会把命令列撑成大半个屏幕，文字框按它让位后整块落到屏幕右外，玩家看不到提示却在等确认。
	var column: Rect2 = command_buttons[0].get_global_rect()
	for button: Button in command_buttons:
		if button.visible:
			column = column.merge(button.get_global_rect())
	if anchor_button.visible:
		column = column.merge(anchor_button.get_global_rect())
	if command_panel.visible:
		column = column.merge(command_panel.get_global_rect())
	result.append(column)
	return result


func _layout() -> void:
	if top_bar == null:
		return
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	var k: float = UiScale.factor / 1.5
	top_bar.position = safe.position + TOP_BAR.position * k
	# HD 右上角留给偏好齿轮（各画面同一位置），顶栏右端让出这一格。
	var gear: float = PreferenceGear.slot_width()
	top_bar.size = Vector2(safe.size.x - TOP_BAR.position.x * 2 * k - gear, TOP_BAR.size.y * k)
	var sea: bool = _phase == GameFlow.Phase.SEA
	if sea:
		_layout_sea_bar(safe, k, gear)
	else:
		top_bar.font_design = UiSkinHd.TOPBAR_SIZE
		var scene: String = _port_scene if overlay_title.is_empty() else overlay_title
		top_bar.flash_changes = true
		top_bar.set_fields(scene, _port_fields, _port_values, _port_icons)
		top_bar.set_alerts([])
	goal_strip.visible = (
		not sea and not goal_strip.text.text.is_empty() and overlay_title.is_empty()
	)
	goal_strip.fit(safe.position, k)
	var sea_open: bool = sea and not sea_menu.quiet and sea_menu.expanded(active_command)
	sea_menu.button.visible = sea and not sea_menu.quiet
	var caption: String = _label.call(TextRef.ui("hud.hint.menu")) if _label.is_valid() else ""
	sea_menu.layout(safe, k, caption, sea_open)
	fleet_bar.visible = sea
	fleet_bar.fit(k)
	fleet_bar.place_in(safe, k)
	anchor_button.visible = sea_open
	_refresh_anchor()
	# 港口命令列贴右下：按到右缘、下缘的距离换算，非 16:9 时多出的宽度留在左侧场景里。
	city_menu.layout(safe, k)
	# 主导 11-18：人事一屏等整屏三栏界面打开时（overlay_title 非空）收起根层命令列，关闭后恢复；提示条照常。
	var port_open: bool = not sea and city_menu.open and overlay_title.is_empty()
	city_menu.show_open(port_open)
	_layout_hints(safe, k, sea)
	city_menu.button.visible = not sea
	# 压暗照旧（定稿帧 16：街景压暗）；居中确认卡在场时也压（定稿帧 15，主导 11-20），顶栏不压。
	city_menu.dim.visible = _street_dimmed()
	var count: int = action_count()
	# 海上命令段多一个“停船 / 出航”，同高同框排在四个主命令之后。
	var stack_buttons: Array[Button] = command_buttons.slice(0, count)
	for index: int in range(count, command_buttons.size()):
		command_buttons[index].hide()
	if sea:
		stack_buttons.append(anchor_button)
	var paper: bool = not sea and _paper_column(k)
	if paper:
		command_panel.add_theme_stylebox_override(&"panel", _paper_styles[0])
	else:
		command_panel.remove_theme_stylebox_override(&"panel")
	var gap: float = 0.0 if paper else BUTTON_GAP * k
	var height: float = (PAPER_ROW if paper else PORT_BUTTON_HEIGHT) * k
	var frame: StyleBox = command_panel.get_theme_stylebox(&"panel")
	var column: Vector2 = Vector2(
		PORT_COLUMN.size.x * k,
		height * count + gap * (count - 1) + frame.content_margin_top + frame.content_margin_bottom
	)
	var origin: Vector2 = Vector2(
		safe.end.x - (1920.0 - PORT_COLUMN.position.x) * k, city_menu.column_bottom(k) - column.y
	)
	city_menu.unfold(command_panel, port_open)
	command_panel.position = origin
	command_panel.size = column
	var inner: Rect2 = Rect2(
		origin + Vector2(frame.content_margin_left, frame.content_margin_top),
		(
			column
			- Vector2(
				frame.content_margin_left + frame.content_margin_right,
				frame.content_margin_top + frame.content_margin_bottom
			)
		)
	)
	if sea:
		count = stack_buttons.size()
	var stack: float = height * count + gap * (count - 1)
	var top: float = inner.position.y + (inner.size.y - stack) * 0.5
	var squeeze: float = sea_menu.squeeze_for(count, safe, k) if sea else 1.0
	for index: int in count:
		var button: Button = stack_buttons[index]
		button.visible = sea_open or port_open
		# 港内展开时键盘与手柄可上下选；海上沿用快捷键，不抢焦点。
		button.focus_mode = Control.FOCUS_ALL if port_open else Control.FOCUS_NONE
		if index < _labels.size() and button != anchor_button:
			button.text = _labels[index]
		# 图标按 §4.2 ID 取，缺图时放同尺寸透明占位；文字左对齐排在图标位之后。
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var key: String = "command.sail" if sea else "command.action"
		if index < COMMAND_ICONS.size():
			key = COMMAND_ICONS[index]
		elif not sea and index - COMMAND_ICONS.size() < CITY_ICONS.size():
			key = CITY_ICONS[index - COMMAND_ICONS.size()]
		elif button == anchor_button:
			key = "sail.anchor"
		if sea:
			# 海上指令列：每行一块羊皮纸小钮，贴在“菜单”钮下面（SeaMenu）。
			var row: Rect2 = sea_menu.row_rect(index, safe, k, squeeze)
			button.icon = sea_menu.row_icon(key)
			sea_menu.dress(button, index == active_command, k)
			button.position = row.position
			button.size = row.size
			continue
		button.remove_meta(&"sea_menu_dress")  # 港内样式盖掉了海上的，回海上要重新换装（RC-411 的跳过依据）
		button.add_theme_font_override(&"font", UiSkinHd.font())
		button.add_theme_font_size_override(&"font_size", UiScale.font_size(UiSkinHd.TOPBAR_SIZE))
		button.icon = UiSkinHd.icon_or_blank(_art, key)
		button.add_theme_constant_override(&"h_separation", roundi(UiScale.px(12)))
		button.remove_theme_constant_override(&"icon_max_width")
		button.clip_text = false
		if paper:
			_paper_row(button, port_open and index == active_command, k)
		else:
			button.theme_type_variation = &"HdFramedButton"
			_mark_active(button, port_open and index == active_command)
		button.position = Vector2(inner.position.x, top + (height + gap) * index)
		button.size = Vector2(inner.size.x, height)
	_laid_out = _layout_key()


## 最近一次输入的设备（GameUi.device_changed）：提示条换键帽。
func set_device(device: StringName) -> void:
	key_hints.set_device(device)
	# A2 分镜问题 6（主导 11-18）：入口钮悬停提示按设备写唤出键，不再写死“右键 / Esc”。
	if _label.is_valid() and device in [&"mouse", &"touch", &"keyboard", &"controller"]:
		var key: String = "mouse" if device == &"touch" else String(device)
		var caption: String = _label.call(TextRef.ui("hud.menu_button." + key))
		city_menu.set_caption(caption)


## 城市底边提示：命令列展开时“↑↓ 选择 / 确定 / 收起”，走路时不显示；
## 菜单、对白等在场时让位（它们有自己的提示与位置）。海上 PR④ 再接。
func _layout_hints(safe: Rect2, k: float, sea: bool) -> void:
	var state: int = _hint_state_now()
	var hd: bool = _label.is_valid()
	key_hints.steady = sea and hd and SEA_PICKS.has(sea_pick)
	if key_hints.steady:
		# 海上选格：一句“要选什么”加确认、返回，选完才收；条放在舰队栏右边（定稿帧 09、15）。
		key_hints.show_hints(_pick_hint_sets(sea_pick))
		key_hints.fit(safe, k)
		var left: float = fleet_bar.position.x + fleet_bar.size.x + PICK_GAP * k
		key_hints.position.x = clampf(
			maxf(key_hints.position.x, left), safe.position.x, safe.end.x - key_hints.size.x
		)
		(get_node(^"HintGuard") as HintGuard).settle(key_hints.position, k)
		return
	# 用户 11-24：走路时不再常驻提示条，首次进城市由 CityGuide 说明一次；命令列展开时才有。
	if sea or state == 2 or not hd or not city_menu.open:
		key_hints.clear()
		return
	# RC-293：命令列的子菜单里也留提示条，右键 / Esc / B 写“返回”。
	key_hints.show_hints(hint_sets(state == 1))
	key_hints.fit(safe, k)
	(get_node(^"HintGuard") as HintGuard).settle(key_hints.position, k)


## 海上选格开始、结束（MapPickSpec.id；空串＝结束）：底边提示条跟着亮、收。
func set_sea_pick(id: StringName) -> void:
	if id == sea_pick:
		return
	sea_pick = id
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	_layout_hints(DisplayLayout.safe_rect(viewport), UiScale.factor / 1.5, is_sea())


## 选格提示条三种设备的提示组：开头一句只写字，后面是确认与返回。
func _pick_hint_sets(id: StringName) -> Dictionary:
	var word: Callable = func(key: String) -> String: return _label.call(TextRef.ui(key))
	var title: Array = ["", "", word.call("hud.hint.pick." + str(SEA_PICKS[id]))]
	var back: String = word.call("preferences.hint.back")
	var confirm: String = word.call("hud.hint.confirm")
	return {
		&"mouse": [title, ["", word.call("preferences.hint.right_click"), back]],
		&"keyboard": [title, ["enter", "Enter", confirm], ["esc", "Esc", back]],
		&"controller": [title, ["a", "A", confirm], ["b", "B", back]],
	}


func _hint_state_now() -> int:
	if not (city_menu.busy.is_valid() and city_menu.busy.call()):
		return 0
	var sub: bool = city_menu.open and city_menu.submenu.is_valid() and city_menu.submenu.call()
	return 1 if sub else 2


## 三种设备的提示组：[键帽键名（keycap.<名> 切图）, 键帽文字, 动作]。sub：在命令列的子菜单里。
func hint_sets(sub: bool = false) -> Dictionary:
	# 右键、返回复用设置页提示条的字（线 3 定稿）；Start 用 keycap.start（#1230），缺图时写字。
	var word: Callable = func(key: String) -> String:
		var shared: bool = key in ["right_click", "back"]
		var id: String = ("preferences.hint." if shared else "hud.hint.") + key
		return _label.call(TextRef.ui(id))
	var leave: String = word.call("back" if sub else "close")
	return {
		&"mouse":
		[
			["", "↑↓", word.call("select")],
			["mouse_left", word.call("left_click"), word.call("confirm")],
			["mouse_right", word.call("right_click"), leave],
		],
		&"keyboard":
		[
			["", "↑↓", word.call("select")],
			["enter", "Enter", word.call("confirm")],
			["esc", "Esc", leave],
		],
		&"controller":
		[
			["", "↑↓", word.call("select")],
			["a", "A", word.call("confirm")],
			["b", "B", leave],
		],
	}


## 港内命令列能否用羊皮纸（HD 且切图在库）；能就备好三样样式。
func _paper_column(k: float) -> bool:
	if not HdWidgets.has_cut(_art, "parchment.panel"):
		return false
	if _paper_styles.is_empty() or not is_equal_approx(_paper_k, k):
		# 原型比例的细边纸面板（HdPaper，主导 11-12 评审“外框比原型重”）。
		var panel: StyleBoxTexture = HdPaper.panel(_art, k, PAPER_PAD)
		var plain: StyleBox = StyleBoxEmpty.new()
		var hover: StyleBox = _row_box("list.row.hover", plain)
		_paper_styles = [panel, hover, _row_box("list.row.selected", hover)]
		_paper_k = k
	return true


func _row_box(key: String, fallback: StyleBox) -> StyleBox:
	if not HdWidgets.has_cut(_art, key):
		return fallback
	# 行内左侧让出金三角（HdListRow.LEAD 的一半够放图标），文字在图标之后。
	return HdPaper.row(_art, key, UiScale.factor / 1.5, HdListRow.LEAD * 0.5)


## 羊皮纸命令行：普通不画底、悬停浅纸金边；键盘焦点与所开子菜单用选中金底；字始终深墨。
func _paper_row(button: Button, active: bool, k: float) -> void:
	var plain: StyleBox = StyleBoxEmpty.new()
	plain.content_margin_left = HdListRow.LEAD * 0.5 * k
	var hover: StyleBox = _paper_styles[1]
	var chosen: StyleBox = _paper_styles[2]
	for state: StringName in PAPER_STATES:
		var style: StyleBox = plain
		if active or state in [&"pressed", &"hover_pressed", &"focus"]:
			style = chosen
		elif state == &"hover":
			style = hover
		button.add_theme_stylebox_override(state, style)
	for color: StringName in [
		&"font_color",
		&"font_hover_color",
		&"font_pressed_color",
		&"font_focus_color",
		&"font_hover_pressed_color"
	]:
		button.add_theme_color_override(color, ParchmentSkin.INK)
	button.add_theme_color_override(&"font_disabled_color", ParchmentSkin.OFF)


## 海上资源条：贴左上、宽随内容，最宽到齿轮左侧；最小字号也放不下时把淡水之后的
## 海上天数与告警项挪进舰队栏天气行（README“1280 宽放不下时先缩字号，再挪进舰队栏”）。
func _layout_sea_bar(safe: Rect2, k: float, gear: float) -> void:
	top_bar.font_design = SEA_BAR_FONT
	top_bar.position = safe.position + SEA_BAR.position * k
	top_bar.size.y = SEA_BAR.size.y * k
	var room: float = safe.size.x - SEA_BAR.position.x * 2 * k - gear
	var shown: Array[String] = _sea_fields.duplicate()
	var moved: Array[String] = []
	var smallest: int = floori(UiScale.font_size(SEA_BAR_FONT) * HdTopBar.MIN_FONT_RATIO)
	for attempt: int in 2:
		var left: String = ""
		var right: Array[String] = []
		if not shown.is_empty():
			left = shown[0]
			right = shown.slice(1)
		var icons: Array[String] = []
		for index: int in shown.size():
			icons.append(_sea_icon(index))
		top_bar.flash_changes = false
		top_bar.set_fields(left, right, {}, icons)
		if attempt == 1 or top_bar.needed_width(smallest) <= room or shown.size() <= SEA_BAR_FIXED:
			break
		moved = shown.slice(SEA_BAR_FIXED)
		shown = shown.slice(0, SEA_BAR_FIXED)
	top_bar.fit_width(0.0, room)
	var alerts: Array[int] = []
	for field: int in _sea_alerts:
		if field < shown.size():
			alerts.append(field)
	top_bar.set_alerts(alerts)
	moved.push_front(_weather)
	fleet_bar.set_weather(" · ".join(moved) if moved.size() > 1 else _weather, voyage)


func _sea_icon(index: int) -> String:
	if not _sea_icons.is_empty():
		return _sea_icons[index] if index < _sea_icons.size() else ""
	return SEA_ICONS[index] if index < SEA_ICONS.size() else ""


## RC-217：切换语言后重取“停船 / 出航”。
func relabel() -> void:
	_anchor_shown = -1
	_refresh_anchor()


## 锚位一变就换文字（下锚在航行流程里当帧切换，没有单独的事件）。原版文案中间的空格去掉。
func _refresh_anchor() -> void:
	if not anchor_button.visible or not _label.is_valid():
		return
	var shown: int = 1 if voyage != null and voyage.anchored else 0
	if shown == _anchor_shown:
		return
	_anchor_shown = shown
	var text: String = _label.call(TextRef.ui(ANCHOR_TEXTS[shown]))
	anchor_button.text = text.replace(" ", "").replace("\u3000", "")


## 港内缺羊皮纸切图时的旧样式：子菜单打开时主命令用选中条，字改深棕（选中禁用白字）；
## 子菜单在命令列左侧，不画外伸三角。
func _mark_active(button: Button, active: bool) -> void:
	for state: StringName in PAPER_STATES:
		button.remove_theme_stylebox_override(state)
	for color: StringName in [
		&"font_color",
		&"font_hover_color",
		&"font_pressed_color",
		&"font_focus_color",
		&"font_hover_pressed_color",
		&"font_disabled_color"
	]:
		button.remove_theme_color_override(color)
	var selected: MenuSelectionStyle = null
	if active and _art != null:
		selected = UiSkinHd.selection(_art)
		selected.triangle_outward = false
		button.add_theme_stylebox_override(&"normal", selected)
		button.add_theme_color_override(&"font_color", UiSkinHd.SELECTED)


## 海上“菜单”钮：展开或收起指令列。
func set_sea_open(value: bool) -> void:
	if not is_sea() or value == sea_menu.open:
		return
	sea_menu.open = value
	_layout()


## 指令列里的“停船 / 出航”：发命令并收起指令列。
func _anchor_pressed() -> void:
	sea_menu.open = false
	sidebar_requested.emit(&"stop")
	_layout()


## 海上指令列展开且没有别的界面时：右键、Esc、Tab、Start 收起；点列外（海面）也收起，但点击照常交给海面。
func _sea_input(event: InputEvent) -> void:
	if not sea_menu.open or (city_menu.busy.is_valid() and city_menu.busy.call()):
		return
	if city_menu.toggle_event(event):
		set_sea_open(false)
		get_viewport().set_input_as_handled()
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	var rows: Array[Button] = command_buttons.duplicate()
	rows.append(anchor_button)
	if not sea_menu.covers(click.position, rows):
		set_sea_open(false)


## 海上子菜单全关、没有界面在场满 SEA_CLEAR_FRAMES 帧：撤高亮并收起指令列（海面让出来）。
func _sea_settle(busy: bool) -> void:
	if _sea_clear <= 0:
		return
	if busy:
		_sea_clear = SEA_CLEAR_FRAMES
		return
	_sea_clear -= 1
	if _sea_clear == 0:
		active_command = -1
		sea_menu.open = false
		_layout()


## 港内入口：唤出时焦点落到第一个可用命令（键盘与手柄可直接上下选）；收起时撤掉高亮。
func set_menu_open(value: bool) -> void:
	if is_sea() or value == city_menu.open:
		return
	city_menu.open = value
	if not value:
		# RC-291：子菜单开着时点锚钮收起，子菜单跟着逐级退掉，不留在左边挡住行走。
		if city_menu.submenu.is_valid() and city_menu.submenu.call():
			_collapse_frames = COLLAPSE_FRAMES
		active_command = -1
		HdMenuLayout.port_title = ""
	_layout()
	menu_toggled.emit(value)
	if value:
		_focus_command(0, 1)


func _command_pressed(index: int) -> void:
	if city_menu.busy.is_valid() and city_menu.busy.call():
		return
	if not is_sea():
		active_command = index
		HdMenuLayout.port_title = command_buttons[index].text
		_layout()
	sidebar_requested.emit(CITY_ACTIONS[index] if not is_sea() else ACTIONS[index])


## 港内街景压暗：命令列打开，或系统确认框、居中确认卡、舰队人事面板在场。
func _street_dimmed() -> bool:
	var card: bool = city_menu.card_open()
	city_menu.dim.color.a = CityMenu.CARD_DIM if card or not city_menu.open else CityMenu.DIM
	return not is_sea() and (city_menu.open or card)


func _dim_input(event: InputEvent) -> void:
	if city_menu.busy.is_valid() and city_menu.busy.call():
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		set_menu_open(false)
		get_viewport().set_input_as_handled()


## 港内入口的输入层级（§6.3）：菜单、文字框等在场时一律交给它们（右键逐级返回）；
## 否则 Esc/Start 开合命令列，右键只收起；展开时上下键选命令、确认键执行，其余键不再交给行走。
func _input(event: InputEvent) -> void:
	if visible and is_sea():
		_sea_input(event)
		return
	if not visible:
		return
	var toggled: bool = false
	# 用户 11-24：城市里右键是跑到目的地（视图接），命令列收起时鼠标右键不唤出也不消费；展开时照旧收起。
	if city_menu.open or not event is InputEventMouseButton:
		toggled = city_menu.toggle_event(event)
	if toggled:
		set_menu_open(not city_menu.open)
		get_viewport().set_input_as_handled()
		return
	if not city_menu.open or (city_menu.busy.is_valid() and city_menu.busy.call()):
		return
	if not (event is InputEventKey or event is InputEventJoypadButton):
		return
	for action: StringName in [&"app_preferences", &"app_fullscreen"]:
		if event.is_action(action, true):
			return
	if GameInputActions.pressed(event, &"app_up", true):
		_focus_command(_focused_command() - 1, -1)
	elif GameInputActions.pressed(event, &"app_down", true):
		_focus_command(_focused_command() + 1, 1)
	elif GameInputActions.pressed(event, &"app_confirm"):
		var index: int = _focused_command()
		if index >= 0:
			_command_pressed(index)
	get_viewport().set_input_as_handled()


## 子菜单关闭回到根层时，焦点回到刚才的命令。
func _process(_delta: float) -> void:
	if is_sea():
		_refresh_anchor()
	# RC-063：压暗层与界面同在第 10 层、排在后面，会盖住命令打开的面板；有界面在场时不拦鼠标，
	# 否则配给“－/＋”这类原生按钮点不动（菜单行由 GameUi._input 先处理，不受影响）。
	_collapse_submenus()
	var busy: bool = city_menu.busy.is_valid() and city_menu.busy.call()
	if is_sea():
		_sea_settle(busy)
	var state: int = _hint_state_now()
	if state != _hint_state:
		_hint_state = state
		var viewport: Vector2 = get_viewport().get_visible_rect().size
		_layout_hints(DisplayLayout.safe_rect(viewport), UiScale.factor / 1.5, is_sea())
	city_menu.dim.mouse_filter = Control.MOUSE_FILTER_IGNORE if busy else Control.MOUSE_FILTER_STOP
	city_menu.dim.visible = _street_dimmed()
	# RC-307：整屏画面盖着命令列时，命令按钮不拦点击（情报详情的“返回”在命令列上方）。
	var covered: bool = city_menu.covered.is_valid() and city_menu.covered.call()
	for command: Button in command_buttons:
		command.mouse_filter = Control.MOUSE_FILTER_IGNORE if covered else Control.MOUSE_FILTER_STOP
	if not city_menu.open or is_sea() or busy or _focused_command() >= 0:
		return
	_focus_command(maxi(active_command, 0), 1)


## RC-291：逐帧退一层子菜单；流程回到行走（没有子菜单）或到时限即停，退不掉的问句不硬退。
func _collapse_submenus() -> void:
	if _collapse_frames <= 0:
		return
	_collapse_frames -= 1
	if city_menu.open or is_sea():
		_collapse_frames = 0
	elif city_menu.submenu.is_valid() and city_menu.submenu.call() and city_menu.back.is_valid():
		city_menu.back.call()


## 根层文字：海上为侧栏四行；A2 城市 05 港内为五项，第四行起是“随身物”“系统”（“行动”拆开直达）。
static func root_labels(sidebar: Array[TextRef], sea: bool) -> Array[TextRef]:
	var result: Array[TextRef] = sidebar.duplicate()
	if not sea:
		result[3] = InformationText.menu(CitySideMenuFlow.OPTIONS_TEXT[4])
		result.append(TextRef.ui("hud.root.system"))
	return result


## 当前阶段的主命令数：港内五项，海上四项（另有停船钮）。
func action_count() -> int:
	return ACTIONS.size() if is_sea() else CITY_ACTIONS.size()


func _focused_command() -> int:
	for index: int in action_count():
		if command_buttons[index].has_focus():
			return index
	return -1


## 从 start 起按 step 方向找第一个可用命令并给焦点（首尾循环）。
func _focus_command(start: int, step: int) -> void:
	var count: int = action_count()
	for offset: int in count:
		var button: Button = command_buttons[posmod(start + offset * step, count)]
		if not button.disabled and button.is_visible_in_tree():
			button.grab_focus()
			return
