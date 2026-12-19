# #124：现代输入辅助；只读拥有者通行查询，不调用自动航行、不取随机。
# 连续步频由调用方每次 request_input/动画门决定，输入层不自行推进 core。
class_name TravelInput
extends Node
signal answered(action: StringName, value: int)
signal target_selected(position: Vector2)
signal map_direction(direction: int)
signal map_confirmed
signal map_cancelled
## 海上不在等输入（正播一步补间）时收到会改变航行的输入：换向（move，值为方向）、点海面（destination）、
## 下锚（stop）。视图据此截断补间，让 request_input 当帧交出命令（DEC-MOVE-CONTINUOUS，Hd2dSeaStepPace）。
signal interrupted(action: StringName, value: int)

const CITY_DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const SEA_DIRS: Array[Vector2i] = [
	Vector2i.UP,
	Vector2i(1, -1),
	Vector2i.RIGHT,
	Vector2i.ONE,
	Vector2i.DOWN,
	Vector2i(-1, 1),
	Vector2i.LEFT,
	Vector2i(-1, -1)
]
const DEAD_ZONE: float = 0.5
## 连续移动时摇杆的半径死区（推杆幅度低于此不动，以上按幅度从 0 到满速）。
const STICK_DEAD_ZONE: float = 0.2
## 摇杆走跑两档的回差：推到 RUN_ON 起跑，退到 RUN_OFF 以下才落回走。
const STICK_RUN_ON: float = 0.75
const STICK_RUN_OFF: float = 0.65
## 十字键按住右扳机跑：按下、松开的回差。
const TRIGGER_RUN_ON: float = 0.5
const TRIGGER_RUN_OFF: float = 0.4
## 触屏双击跑：第一击松开到第二击按下不超过这么久（毫秒）、相距不超过这么远（设计像素，按界面倍率放大）。
const DOUBLE_TAP_MSEC: int = 300
const DOUBLE_TAP_PX: float = 48.0
const NO_TARGET: Vector2 = Vector2(-1.0, -1.0)
# 键位都来自 GameInputActions 动作表；这里只保留别名供查询与测试。
const DIRECTION_KEYS: Array[int] = GameInputActions.DIRECTION_KEYS
const KEYPAD_KEYS: Array[int] = GameInputActions.KEYPAD_KEYS
# 动作表到旅行动作的对应。中文26208海上侧栏第9..12行键码2F/2A/2B/3D（/ * + =）依次为MENU26..29：
# 侧栏0..3依次为情报（MENU26）、人事（MENU27）、指令（MENU28）、航海（MENU29），#326。
const ACTIONS: Array[Array] = [
	[&"app_confirm", &"confirm"],
	[&"app_cancel", &"cancel"],
	[&"app_destination", &"destination"],
	[&"app_stop", &"stop"],
	[&"app_info", &"info"],
	[&"app_sidebar_0", &"info"],
	[&"app_menu", &"menu"],
	[&"app_sidebar_1", &"organization"],
	[&"app_fleet", &"fleet"],
	[&"app_sidebar_2", &"command"],
	[&"app_sidebar_3", &"fourth"],
	[&"app_harbor_map", &"harbor_map"],
]
## 海上不在等输入时先记下、下一次等输入时补交的动作（取消即开航海菜单；下锚还会截断补间当帧生效；
## chart 为舰队栏“海图”快捷钮，A2 海上 01）。RC-418：任意点航行键（键盘 5、手柄 X）也补交——漂航时补间一拍接一拍，
## 等输入只在拍与拍之间一瞬，按下那一刻多半不在等输入，原来直接丢掉。只记按下（event_action 不认松开与连发）。
## F4 在 action_pressed 里才由 fourth 转成 menu，收栏后仍在补间时也要接住。
const SEA_QUEUED: Array[StringName] = [&"cancel", &"stop", &"chart", &"destination", &"fourth"]
## 侧栏四行的旅行动作，下标即港内 side_menu 序号（MENU26..29）。
## A2：港内追加 4“随身物”、5“系统”两个直达入口（HD 根层五项用 0、1、2、4、5）。
const SIDEBAR: Array[StringName] = [
	&"info",
	&"organization",
	&"command",
	&"menu",
	&"items",
	&"system",
	&"harbor_map",
	&"current_task",
	&"fleet"
]
## 屏幕上的方向键与动作按钮面板：桌面版不显示（用户 2026-10-21 定“实际游戏不需要方向键”，
## 左下角让给 HUD 舰队栏），只用键盘、手柄与点选；移动版或带触屏的设备照常显示，保证只用触屏能玩通。
## 面板照常创建，隐藏时直接调用（hold_direction、action_pressed）不受影响。
static var show_touch_panel: bool = (
	OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
)
## 设置里的“默认跑步”（用户 2026-12-15 1-A 缺省为真）：为真时键盘、十字键默认跑，按住 app_run（Shift）或右扳机改走；
## 鼠标、摇杆、触屏不受影响。
static var default_run: bool = true
var sea: bool = false
var steering: SeaSteering = SeaSteering.new()
## 补间中排队的显式命令或点海面位置：先刷队列，长按与跨段代走不得抢占。
var command_pending: bool:
	get:
		return _queued != &"" or _queued_target.x >= 0.0
var movement_blocked: bool:
	get:
		return _movement_blocked()
## A2：F4 / 第四个直达键在港内开“随身物”（HD 根层第四项）；为假时照旧开“行动”，海上开“航海”。
var city_items: bool = false
## DEC-MOVE-CONTINUOUS（RC-095）：城市连续移动。方向键、手柄只记下按住的方向（move_vector 每帧读），
## 不再一按就交一步；格界由视图里的 Hd2dCityWalker 按画面位置交给规则。
var continuous: bool = false
## 可选实时拦截（func() -> bool）：城内主栏或菜单打开期间阻断未消费移动输入与摇杆回中，不影响菜单导航与侧栏提交。
var move_blocked: Callable
## RC-056（RCW-0013）：航行中两步之间不在等待输入，侧栏按钮点下去会被丢掉、要连点几次才开。
## 侧栏动作先记下，下一次开始等待输入时补交（只记最后一个）；暂停、地图模式、停路径时清掉。
## 海上点海面、Esc 与右键（取消即开航海菜单）同样先记下（RC-056 复查：委任自动航行时每步大半时间在播
## 移动动画、推进时钟，不在等输入，点海面几乎都被丢掉，看起来像点击失灵）。
## 暂停（偏好、退出确认）期间写入的值记进 _resume_waiting，解除暂停时才生效（RC-076：暂停中视图
## 重新打开等待门，解除时又被暂停前的旧值盖回去，海上就停住、点击无反应）。
var waiting: bool = false:
	set(value):
		if paused:
			_resume_waiting = value
			return
		waiting = value
		if value and (_queued != &"" or _queued_target.x >= 0.0):
			_flush_queued.call_deferred()
var paused: bool = false
var path: Array[Vector2i] = []
var held: int = -1
## 本次 target_selected 要不要跑过去（城市右键、触屏双击）；发信号前写好，只有城市视图读。
var target_run: bool = false
## 毫秒时钟（触屏双击用），用例可换。
var clock: Callable = Time.get_ticks_msec
var _resume_waiting: bool = false
## 解除暂停后、本层收到下一次按下之前的松手不算点地：关偏好等面板时按钮上的松手会在解除暂停后
## 漏到这里，被当成点地，主角平白走一步（#681 触屏用例）。
var _press_armed: bool = true
## 右键只认本层成对的按下与松开（命令列展开时右键按下会被它收掉，松开漏到这里不算）。
var _right_armed: bool = false
var _stick_run: bool = false
var _trigger_run: bool = false
## 触屏上一击的松开时刻与位置、本击是不是双击的第二击。
var _tap_msec: int = -1
var _tap_position: Vector2 = Vector2.ZERO
var _tap_run: bool = false
var _buttons: CanvasLayer
var _pressed: Dictionary[String, Vector2i] = {}
var _stick: Vector2 = Vector2.ZERO
var _analog: bool = false
var _pointer_course: Vector2 = Vector2.ZERO
## 下锚前仍推着的摇杆须先回中。只跟踪该杆的两轴，不把键盘或菜单方向算进来。
var _blocked_stick: Vector2 = Vector2.ZERO
var _path_passable: Callable
var _map_mode: bool = false
var _queued: StringName = &""
## _queued 是带值的命令（queue_command）时为真，值在 _queued_value；等输入时按原值提交。
var _queued_command: bool = false
var _queued_value: int = 0
## 不在等输入时最后一次点海面的屏幕位置（x 为负表示没有）；补交时按当时的镜头重新拾取。
var _queued_target: Vector2 = NO_TARGET


func _ready() -> void:
	GameInputActions.register()
	_buttons = CanvasLayer.new()
	_buttons.visible = show_touch_panel
	add_child(_buttons)
	var panel: GridContainer = GridContainer.new()
	_buttons.add_child(panel)
	var labels: Array[String] = []
	labels.assign(["↑", "↗", "→", "↘", "↓", "↙", "←", "↖"] if sea else ["↑", "→", "↓", "←"])
	for index: int in labels.size():
		var button: Button = make_button(labels[index], "direction_%d" % index, panel)
		button.button_down.connect(func() -> void: hold_direction(index, true))
		button.button_up.connect(func() -> void: hold_direction(index, false))
	# #207：城市 request_input 只接收移动与取消（侧栏菜单待 #189），✓/☰ 在城市无效，不再显示；
	# 海上 ✓ 用于目的地选图确认，☰ 打开功能菜单，保留。
	var actions: Array[StringName] = [&"cancel"]
	if sea:
		actions = [
			&"confirm", &"cancel", &"menu", &"port_call", &"landing", &"destination", &"stop"
		]
	var action_labels: Dictionary[StringName, String] = {
		&"confirm": "✓",
		&"cancel": "×",
		&"menu": "☰",
		&"port_call": "⚓",
		&"landing": "⇩",
		&"destination": "◎",
		&"stop": "■"
	}
	for action: StringName in actions:
		var button: Button = make_button(action_labels[action], String(action), panel)
		button.pressed.connect(func() -> void: action_pressed(action))
	get_viewport().size_changed.connect(_layout_controls.bind(panel))
	_layout_controls.call_deferred(panel)


func make_button(label: String, identifier: String, panel: GridContainer) -> Button:
	var button: Button = Button.new()
	button.name = identifier
	button.text = label
	button.focus_mode = Control.FOCUS_NONE
	UiScale.touch_minimum(button, Vector2(48, 48))
	UiScale.control_font(button)
	panel.add_child(button)
	return button


func _layout_controls(panel: GridContainer) -> void:
	if not is_inside_tree() or not is_instance_valid(panel) or panel.is_queued_for_deletion():
		return
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return
	var viewport_size: Vector2 = viewport.get_visible_rect().size
	layout_in_safe_rect(panel, DisplayLayout.safe_rect(viewport_size))


func layout_in_safe_rect(panel: GridContainer, safe: Rect2) -> void:
	var separation: int = ceili(UiScale.px(4))
	panel.add_theme_constant_override(&"h_separation", separation)
	panel.add_theme_constant_override(&"v_separation", separation)
	var width: float = UiScale.target(48)
	for button: Button in panel.get_children():
		width = maxf(width, button.get_combined_minimum_size().x)
	panel.columns = clampi(
		floori((safe.size.x - UiScale.px(32) + separation) / (width + separation)), 1, 8
	)
	panel.reset_size()
	panel.position = (
		safe.position
		+ Vector2(UiScale.px(16), maxf(UiScale.px(16), safe.size.y - panel.size.y - UiScale.px(12)))
	)


func refresh_ui_scale() -> void:
	if is_instance_valid(_buttons) and _buttons.get_child_count() > 0:
		_layout_controls(_buttons.get_child(0) as GridContainer)


func hold_direction(direction: int, pressed: bool) -> void:
	if continuous and not sea:
		var identifier: String = "touch:%d" % direction
		if pressed:
			_pressed[identifier] = CITY_DIRS[direction]
		else:
			_pressed.erase(identifier)
		return
	if not pressed:
		if held == direction:
			held = -1
		return
	if not waiting:
		if sea and not paused and not _map_mode:
			held = direction
			interrupted.emit(&"move", direction)
		return
	if _map_mode:
		map_direction.emit(direction)
		return
	submit(&"move", direction)
	held = direction


func action_pressed(action: StringName) -> void:
	if action == &"fourth":
		action = &"items" if city_items and not sea else &"menu"
	elif action == &"harbor_map" and sea:
		action = &"chart"
	if sea and steering.enabled and not paused and not _map_mode:
		if _queued == &"stop":
			return
		_pointer_course = Vector2.ZERO
		if action in [&"stop", &"destination", &"landing", &"port_call", &"chart"]:
			release_held(true)
	if not waiting:
		if not paused and not _map_mode and (action in SIDEBAR or sea and action in SEA_QUEUED):
			_queued = action
			_queued_command = false
			if action == &"stop":
				interrupted.emit(action, 0)
		return
	_clear_queue()
	if _map_mode:
		if action in [&"confirm", &"cancel"]:
			waiting = false
			if action == &"confirm":
				map_confirmed.emit()
			else:
				map_cancelled.emit()
		return
	# 港内侧栏四行（中文20B3D城市选择器第8..11行，键码同海上 / * + =）提交 side_menu 0..3。
	var side: int = SIDEBAR.find(action)
	if not sea and side >= 0:
		# RCW-0265（同 RC-132）：城内直开侧栏菜单时松键会被菜单截走，先清按住方向避免关菜单后继续行走。
		release_held()
		submit(&"side_menu", side)
		return
	submit(&"menu" if sea and action == &"cancel" else action, 0)


# 偏好面板暂停只保存输入等待门，保留地图会话，不发动作。
func set_paused(value: bool) -> void:
	if paused == value:
		return
	if value:
		_clear_queue()
		_pointer_course = Vector2.ZERO
		_resume_waiting = waiting
		waiting = false
		stop_path()
		release_held()
		_press_armed = false
		_tap_msec = -1
		_tap_run = false
		target_run = false
		paused = true
	else:
		paused = false
		_press_armed = false
		waiting = _resume_waiting
		_resume_waiting = false


func is_waiting() -> bool:
	return waiting or (paused and _resume_waiting)


## 正在地图选格（任意点航行选目的地等）：此时 waiting 为真，但 submit 不收命令。
func is_map_mode() -> bool:
	return _map_mode


func set_map_mode(active: bool) -> void:
	stop_path()
	_clear_queue()
	_map_mode = active
	waiting = active


## 带值的命令（A2 海上点船快捷环、“靠港”小钮）：正等输入就直接提交；海上按 tick 连续推进时
## “等输入”只是每步之间的一瞬，这时先记着，下一次等输入提交（同侧栏键的排队）。暂停、选格时不收。
func queue_command(action: StringName, value: int) -> void:
	if paused or _map_mode:
		return
	if sea and steering.enabled:
		if _queued == &"stop":
			return
		if action in [&"landing", &"port_call"]:
			release_held(true)
	if waiting:
		submit(action, value)
		return
	_queued = action
	_queued_command = true
	_queued_value = value


func submit(action: StringName, value: int) -> void:
	if not waiting or _map_mode:
		return
	path.clear()
	waiting = false
	answered.emit(action, value)


func _clear_queue() -> void:
	_queued = &""
	_queued_target = NO_TARGET
	_queued_command = false
	_queued_value = 0


func _flush_queued() -> void:
	if not waiting or paused or _map_mode:
		return
	var action: StringName = _queued
	var target: Vector2 = _queued_target
	var command: bool = _queued_command
	var value: int = _queued_value
	if _movement_blocked() and (action == &"move" or (action == &"" and target.x >= 0.0)):
		_drop_move_queue()
		return
	_clear_queue()
	if action != &"" and command:
		submit(action, value)
	elif action != &"":
		action_pressed(action)
	elif target.x >= 0.0:
		target_selected.emit(target)


## 开列或取消转弯时丢弃排队中的移动与点海面目标（keep_target 为真时保留刚写入的新改航点），保留停船和菜单直达命令。
func _drop_move_queue(keep_target: bool = false) -> void:
	_pointer_course = Vector2.ZERO
	if not keep_target:
		_queued_target = NO_TARGET
	if _queued == &"move":
		_queued = &""
		_queued_command = false
		_queued_value = 0


func stop_path() -> void:
	# 路径已停止，旧海面点击不能跨过下次等待门。保留停船、侧栏等显式命令的优先级。
	_queued_target = NO_TARGET
	path.clear()
	held = -1
	if not continuous:
		# 连续移动时按住的键不随停路径清掉（撞人会停路径，键还按着就接着走）；暂停、进门时另清（release_held）。
		_pressed.clear()
		_stick = Vector2.ZERO
		_analog = false
	_path_passable = Callable()


## RC-132（RCW-0065）：进门时清掉按住的方向。设施菜单打开期间 GameUi 把方向键的松开也当菜单键截走，
## 这里收不到松键，回城后方向一直“按着”，主角又走回门里（门里推墙也照样判门，打烊时反复“关门了”）。
## 清掉后仍按着的键要松开再按才算（自动重复不重新算按住，见 update_direction）。
func release_held(cancel_turn: bool = false, keep_target: bool = false) -> void:
	if cancel_turn:
		_drop_move_queue(keep_target)
		if steering.enabled:
			steering.clear()
			if _stick != Vector2.ZERO:
				_blocked_stick = _stick
	held = -1
	_pressed.clear()
	_stick = Vector2.ZERO
	_analog = false
	_stick_run = false
	_trigger_run = false
	_right_armed = false


func _movement_blocked() -> bool:
	return move_blocked.is_valid() and move_blocked.call()


## 独立跟踪左摇杆回中锁：暂停、选格或菜单阻断期间回中也能解锁，避免退出后单轴推动被旧轴卡死。
func _track_blocked_stick(event: InputEvent) -> bool:
	if _blocked_stick == Vector2.ZERO or not event is InputEventJoypadMotion:
		return false
	var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
	if motion.axis not in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		return false
	_blocked_stick[motion.axis] = motion.axis_value
	if _blocked_stick.length() < STICK_DEAD_ZONE:
		_blocked_stick = Vector2.ZERO
	return true


func _block_unhandled(event: InputEvent) -> bool:
	if paused:
		_track_blocked_stick(event)
		return true
	if not _movement_blocked():
		return false
	# 主栏/菜单占着输入期间，阻断新移动输入，但放行按键/手柄松开与左摇杆回中以防残键。
	if (event is InputEventKey or event is InputEventJoypadButton) and not event.is_pressed():
		update_direction(event)
	elif event is InputEventJoypadMotion:
		if _track_blocked_stick(event):
			return true
		var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
		var dead: float = STICK_DEAD_ZONE if continuous or (sea and steering.enabled) else DEAD_ZONE
		if motion.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y] and absf(motion.axis_value) < dead:
			update_direction(event)
	return true


## 连续移动的方向输入（单位向量，静止为零）：按住的方向键、手柄十字键与摇杆之和；快慢另看 running。暂停、地图模式时为零。
func move_vector() -> Vector2:
	if paused or _map_mode or _movement_blocked():
		return Vector2.ZERO
	var vector: Vector2 = Vector2.ZERO
	if _stick.length() >= STICK_DEAD_ZONE:
		vector = _stick.normalized()
	for key: String in _pressed:
		vector += Vector2(_pressed[key])
	return vector.normalized()


## 按住的方向现在该跑还是该走（move_vector 非零时有意义）：键盘看 app_run、十字键看右扳机（默认跑步时反过来），
## 摇杆看推杆幅度，屏幕方向键面板只走。几种一起按时任一种要跑就跑。每帧读，行进中按下或松开当帧换档。
func running() -> bool:
	if _stick_run and _stick.length() >= STICK_DEAD_ZONE:
		return true
	for key: String in _pressed:
		if key.begins_with("key:") and _run_key() != default_run:
			return true
		if key.begins_with("pad:") and _trigger_run != default_run:
			return true
	return false


## app_run 是否按着：查引擎的按键状态而不记按下松开——松开可能被菜单收走，切出窗口也收不到松开。
func _run_key() -> bool:
	GameInputActions.ensure()
	return Input.is_action_pressed(&"app_run")


func next_direction(position: Vector2i) -> int:
	if paused or _map_mode or _movement_blocked():
		return -1
	var reached: int = path.find(position)
	if reached >= 0:
		path = path.slice(reached + 1)
	if path.is_empty():
		return held
	var directions: Array[Vector2i] = SEA_DIRS if sea else CITY_DIRS
	var direction: int = directions.find(path[0] - position)
	if direction < 0 or (_path_passable.is_valid() and not _path_passable.call(path[0])):
		stop_path()
		return -1
	return direction


func set_destination(start: Vector2i, target: Vector2i, passable: Callable) -> bool:
	stop_path()
	if _map_mode or not passable.is_valid() or start == target:
		return false
	var queue: Array[Vector2i] = [start]
	var previous: Dictionary[Vector2i, Vector2i] = {start: start}
	var cursor: int = 0
	var directions: Array[Vector2i] = SEA_DIRS if sea else CITY_DIRS
	while cursor < queue.size() and queue.size() < 16384:
		var cell: Vector2i = queue[cursor]
		cursor += 1
		if cell == target:
			while cell != start:
				path.push_front(cell)
				cell = previous[cell]
			_path_passable = passable
			return true
		for delta: Vector2i in directions:
			var next: Vector2i = cell + delta
			if previous.has(next):
				continue
			var allowed: bool = passable.call(next)
			if allowed:
				previous[next] = cell
				queue.append(next)
	return false


func _stop_pending() -> bool:
	return sea and steering.enabled and not _map_mode and _queued == &"stop"


func _unhandled_input(event: InputEvent) -> void:
	if _block_unhandled(event) or _city_walk() and _walk_run_pointer(event):
		return
	if event is InputEventScreenTouch or (not sea and event is InputEventMouseButton):
		_press_armed = _press_armed or event.is_pressed()
	var armed: bool = _press_armed
	# 松手即使发生在动画等待/菜单应答之后，也必须清除连续移动。
	var direction: int = update_direction(event)
	if not waiting or _stop_pending():
		if not _stop_pending():
			_queue_event(event, armed)
			if sea and not _map_mode and direction >= 0 and event.is_pressed():
				interrupted.emit(&"move", direction)
		return
	if event is InputEventMouseButton:
		var mouse: InputEventMouseButton = event
		if GameInputActions.pressed(mouse, &"app_cancel"):
			action_pressed(&"cancel")
			get_viewport().set_input_as_handled()
			return
		if _clicked(mouse, armed):
			target_run = false
			target_selected.emit(mouse.position)
		return
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if not touch.pressed and armed:
			target_run = _tap_run
			target_selected.emit(touch.position)
		return
	if direction >= 0 and event.is_pressed():
		if _map_mode:
			map_direction.emit(direction)
		elif not continuous:
			submit(&"move", direction)
		get_viewport().set_input_as_handled()
		return
	var action: StringName = event_action(event)
	if not action.is_empty():
		action_pressed(action)
		get_viewport().set_input_as_handled()


## 在城市里连续行走（选格模式除外）：右键、双击换走跑只在这时有效。
func _city_walk() -> bool:
	return continuous and not sea and not _map_mode


## 城市走跑的指针判定；返回事件是否到此为止。
func _walk_run_pointer(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		_track_tap(touch)
	if not event is InputEventMouseButton:
		return false
	# 触屏另带出来的鼠标事件不算：同一下触摸已按 InputEventScreenTouch 处理，再算一次会把双击的跑盖回走。
	var mouse: InputEventMouseButton = event
	return mouse.device == InputEvent.DEVICE_ID_EMULATION or _right_click(mouse)


## 城市右键：本层成对的按下与松开才算，松开时跑过去。返回这个事件是不是右键（是就不再往下判取消）。
func _right_click(mouse: InputEventMouseButton) -> bool:
	if mouse.button_index != MOUSE_BUTTON_RIGHT:
		return false
	if mouse.pressed:
		_right_armed = true
	elif _right_armed:
		_right_armed = false
		if waiting:
			target_run = true
			target_selected.emit(mouse.position)
	get_viewport().set_input_as_handled()
	return true


## 触屏双击：第一击照常当场起步走，紧接着在附近的第二击升为跑；再连着点仍是跑。
func _track_tap(touch: InputEventScreenTouch) -> void:
	var now: int = clock.call()
	if not touch.pressed:
		_tap_msec = now
		_tap_position = touch.position
		return
	_tap_run = (
		_tap_msec >= 0
		and now - _tap_msec <= DOUBLE_TAP_MSEC
		and touch.position.distance_to(_tap_position) <= UiScale.px(DOUBLE_TAP_PX)
	)


## 海上不在等输入时收到的点海面、Esc、右键与侧栏键：先记下，下一次等待输入时补交（见 waiting）。
func _queue_event(event: InputEvent, armed: bool) -> void:
	if not sea or _map_mode:
		return
	if event is InputEventMouseButton:
		var mouse: InputEventMouseButton = event
		if GameInputActions.pressed(mouse, &"app_cancel"):
			action_pressed(&"cancel")
			get_viewport().set_input_as_handled()
		elif _clicked(mouse, armed):
			if steering.enabled:
				if _queued == &"stop":
					return
				release_held(true)
			_queued_target = mouse.position
			interrupted.emit(&"destination", 0)
		return
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if not touch.pressed and armed:
			if steering.enabled:
				if _queued == &"stop":
					return
				release_held(true)
			_queued_target = touch.position
			if steering.enabled:
				interrupted.emit(&"destination", 0)
		return
	var action: StringName = event_action(event)
	if action in SIDEBAR or action in SEA_QUEUED:
		action_pressed(action)
		get_viewport().set_input_as_handled()


## 鼠标点地：海上按下就算（DEC-MOVE-CONTINUOUS：点一下当帧起航；海上没有拖动操作），城市照旧松开才算。
func _clicked(mouse: InputEventMouseButton, armed: bool) -> bool:
	if sea:
		return (
			mouse.device != InputEvent.DEVICE_ID_EMULATION
			and GameInputActions.pressed(mouse, &"app_confirm")
		)
	return mouse.is_action_released(&"app_confirm") and armed


## Shift 点海面只指定航向。与点目的地一样，先到达补间的命令门，停船优先。
func point_course(goal: Vector2) -> bool:
	if not steering.enabled or paused or _map_mode or _movement_blocked() or _queued == &"stop":
		return false
	release_held()
	if steering.redirect(goal):
		return true
	_pointer_course = goal
	queue_command(&"move", SeaSteering.sector(goal))
	if _queued == &"move":
		interrupted.emit(&"steer", 0)
	return true


## 摇杆保留两轴比值；键盘、十字键与触控方向按钮仍给绝对方位。
func sea_goal(direction: int) -> Vector2:
	if _pointer_course != Vector2.ZERO and _queued != &"move":
		var goal: Vector2 = _pointer_course
		_pointer_course = Vector2.ZERO
		return goal
	if _analog and _pressed.is_empty() and direction == held:
		return _stick.normalized()
	return Vector2(SEA_DIRS[direction]).normalized()


func _sea_stick(motion: InputEventJoypadMotion) -> int:
	if _blocked_stick != Vector2.ZERO:
		_blocked_stick[motion.axis] = motion.axis_value
		if _blocked_stick.length() < STICK_DEAD_ZONE:
			_blocked_stick = Vector2.ZERO
		return -1
	# 用整体幅度判断死区，不能把偏东 12° 的小分量抹掉。
	_stick[motion.axis] = motion.axis_value
	_analog = _stick.length() >= (0.4 if _analog else DEAD_ZONE)
	if not _pressed.is_empty():
		return -1
	held = SeaSteering.sector(_stick) if _analog else -1
	return held


func update_direction(event: InputEvent) -> int:
	var direction: int = direction_for(event, sea)
	if event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event
		if motion.axis == JOY_AXIS_TRIGGER_RIGHT:
			_trigger_run = (
				motion.axis_value >= (TRIGGER_RUN_OFF if _trigger_run else TRIGGER_RUN_ON)
			)
		if motion.axis not in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
			return -1
		# 连续移动时摇杆按原值记（360°，move_vector 里按半径取死区）。
		if sea and steering.enabled and not _map_mode:
			return _sea_stick(motion)
		_track_blocked_stick(event)
		var keep: bool = continuous or absf(motion.axis_value) >= DEAD_ZONE
		_stick[motion.axis] = motion.axis_value if keep else 0.0
		_stick_run = _stick.length() >= (STICK_RUN_OFF if _stick_run else STICK_RUN_ON)
	elif event is InputEventKey:
		var key: InputEventKey = event
		if sea and steering.enabled and not _map_mode and key.echo:
			return -1
		var identifier: String = (
			"key:%d" % (key.keycode if key.keycode != 0 else key.physical_keycode)
		)
		# 城市连续移动时自动重复不重新算按住（RC-132：进门清掉后还按着的键要松开再按）。
		var repeat: bool = continuous and not sea and key.echo and not _pressed.has(identifier)
		if not key.pressed:
			_pressed.erase(identifier)
		elif direction >= 0 and not repeat:
			_pressed[identifier] = (SEA_DIRS if sea else CITY_DIRS)[direction]
	elif event is InputEventJoypadButton:
		var button: InputEventJoypadButton = event
		var identifier: String = "pad:%d" % button.button_index
		if not button.pressed:
			_pressed.erase(identifier)
		elif direction >= 0:
			_pressed[identifier] = (SEA_DIRS if sea else CITY_DIRS)[direction]
	else:
		return -1
	var vector: Vector2 = _stick
	if sea and steering.enabled and not _map_mode:
		vector = Vector2.ZERO
	for key: String in _pressed:
		vector += Vector2(_pressed[key])
	var cell: Vector2i = Vector2i(signf(vector.x), signf(vector.y))
	if not sea and cell.x != 0 and cell.y != 0:
		cell = Vector2i(cell.x, 0) if absf(vector.x) >= absf(vector.y) else Vector2i(0, cell.y)
	held = (SEA_DIRS if sea else CITY_DIRS).find(cell)
	if _analog and _pressed.is_empty() and not _map_mode:
		held = SeaSteering.sector(_stick)
	return held if direction >= 0 else -1


static func event_action(event: InputEvent) -> StringName:
	# 指针事件由 _unhandled_input 按位置处理，不映射为旅行动作。
	if not (event is InputEventKey or event is InputEventJoypadButton):
		return &""
	if not event.is_pressed() or event.is_echo():
		return &""
	GameInputActions.ensure()
	for pair: Array in ACTIONS:
		var action: StringName = pair[0]
		if GameInputActions.pressed(event, action):
			return pair[1]
	return &""


static func direction_for(event: InputEvent, at_sea: bool) -> int:
	if event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event
		if absf(motion.axis_value) < DEAD_ZONE:
			return -1
		if motion.axis == JOY_AXIS_LEFT_X:
			return (
				(2 if motion.axis_value > 0 else 6)
				if at_sea
				else (1 if motion.axis_value > 0 else 3)
			)
		if motion.axis == JOY_AXIS_LEFT_Y:
			return (
				(4 if motion.axis_value > 0 else 0)
				if at_sea
				else (2 if motion.axis_value > 0 else 0)
			)
		return -1
	if not (event is InputEventKey or event is InputEventJoypadButton):
		return -1
	GameInputActions.ensure()
	if not at_sea:
		event = _without_modifiers(event)
	# 按下与松开都要识别，松开用于清除连续移动。
	for index: int in GameInputActions.DIRECTIONS.size():
		if GameInputActions.matches(event, GameInputActions.DIRECTIONS[index]):
			if at_sea:
				return index
			return index / 2 if index % 2 == 0 else -1
	return -1


## 城市里按住 Shift（或改绑的 Ctrl、Alt）换走跑时方向键照样算方向：动作表按修饰键精确匹配，先去掉再比。
## 数字键与小键盘除外（Shift+8 是“*”一类的侧栏键）。
static func _without_modifiers(event: InputEvent) -> InputEvent:
	if not event is InputEventKey:
		return event
	var key: InputEventKey = event
	if not (key.shift_pressed or key.ctrl_pressed or key.alt_pressed):
		return event
	for code: int in [key.keycode, key.physical_keycode]:
		if code in DIRECTION_KEYS or code in KEYPAD_KEYS:
			return event
	var plain: InputEventKey = key.duplicate()
	plain.shift_pressed = false
	plain.ctrl_pressed = false
	plain.alt_pressed = false
	return plain
