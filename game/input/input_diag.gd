# RC-063、RC-247：Codex 在 Windows 上用鼠标点粮食分配加减、码头“补给”、近海“停船”没反应或走错项，
# 开发机注入事件全部生效，分不清是游戏问题还是点击工具问题。本节点把真实的鼠标按下和松开、
# 命中的控件、事件走到哪一层被吞掉写进 Godot 文件日志（user://logs/godot.log），发布包也能开。
# 默认关闭；启动参数 --input-diag（导出包写在 -- 之后或直接写）或环境变量 NK2_INPUT_DIAG=1 打开。
#
# 每次鼠标按键一组行，前缀 NK2_INPUT，#序号相同：
#   raw      窗口收到的原始事件：键位、按下/松开、坐标、按下前移动了几次、悬停控件、估算命中、焦点
#   input    走过所有 _input 仍未被吞（没有这行 = 被某个 _input 吞掉，看同号的 scroll 行）
#   button   原生按钮收到 down/up/pressed（列表行由滚动控制器在松开时补发 pressed）
#   scroll   列表滚动控制器的判定：接管按下、松开时是否补发 pressed、为何不补发
#   unhandled 走完界面层仍没人处理
#   focus    焦点变化
class_name InputDiag
extends Node

const ARG: String = "--input-diag"
const ENV: String = "NK2_INPUT_DIAG"
const PREFIX: String = "NK2_INPUT"

static var enabled: bool = false
## 输出目标；测试注入收集函数，默认 print（写进 Godot 文件日志）。
static var sink: Callable = Callable()
static var _seq: int = 0

var _moves: int = 0
var _last_move: Vector2 = Vector2.ZERO


## 参数或环境变量打开时把诊断节点挂到根窗口最前面（_input 与 _unhandled_input 都最后轮到它）。
static func install_from(
	arguments: PackedStringArray, environment: String, root: Window
) -> InputDiag:
	if not (ARG in arguments or environment == "1"):
		return null
	enabled = true
	var node: InputDiag = InputDiag.new()
	node.name = "InputDiag"
	root.add_child.call_deferred(node)
	root.move_child.call_deferred(node, 0)
	note("on", "version=%s" % ProjectSettings.get_setting("application/config/version", ""))
	return node


## 其他模块报告自己的判定；关闭时不拼字符串以外不做任何事。
static func note(stage: String, text: String) -> void:
	if not enabled:
		return
	var line: String = "%s t=%d #%d %s %s" % [PREFIX, Time.get_ticks_msec(), _seq, stage, text]
	if sink.is_valid():
		sink.call(line)
	else:
		print(line)


static func describe(node: Node) -> String:
	if not is_instance_valid(node):
		return "-"
	var path: String = str(node.get_path())
	var parts: PackedStringArray = path.split("/", false)
	var tail: String = "/".join(parts.slice(maxi(0, parts.size() - 3)))
	var label: String = ""
	if node is Button:
		label = (node as Button).text.strip_edges().replace("\n", " ").left(16)
	return "%s[%s]" % [tail, label] if not label.is_empty() else tail


## 估算点上的控件：自上而下找最深的、可见且不忽略鼠标的控件（与引擎取法近似，不含裁剪细节）。
static func control_at(root: Node, point: Vector2) -> Control:
	var layers: Array[Node] = [root]
	for child: Node in root.find_children("*", "CanvasLayer", true, false):
		if (child as CanvasLayer).visible:
			layers.append(child)
	layers.sort_custom(func(a: Node, b: Node) -> bool: return _layer(a) > _layer(b))
	for layer: Node in layers:
		var found: Control = _deepest(layer, point, layer)
		if found != null:
			return found
	return null


static func _layer(node: Node) -> int:
	return (node as CanvasLayer).layer if node is CanvasLayer else 0


static func _deepest(node: Node, point: Vector2, layer: Node) -> Control:
	var children: Array[Node] = node.get_children()
	children.reverse()
	for child: Node in children:
		if child is CanvasLayer or child is Window:
			continue
		if child is CanvasItem and not (child as CanvasItem).visible:
			continue
		var found: Control = _deepest(child, point, layer)
		if found != null:
			return found
	if node == layer or not node is Control:
		return null
	var control: Control = node as Control
	if control.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		return null
	return control if control.get_global_rect().has_point(point) else null


func _enter_tree() -> void:
	var window: Window = get_window()
	if not window.window_input.is_connected(_window_input):
		window.window_input.connect(_window_input)
	get_viewport().gui_focus_changed.connect(_focus_changed)
	get_tree().node_added.connect(_watch)
	for node: Node in get_tree().root.find_children("*", "BaseButton", true, false):
		_watch(node)


func _exit_tree() -> void:
	enabled = false


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		note("input", "passed")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		note("unhandled", "nobody_handled")


func _window_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_moves += 1
		_last_move = (event as InputEventMouseMotion).position
		return
	if event is InputEventMouseButton:
		var mouse: InputEventMouseButton = event as InputEventMouseButton
		if mouse.pressed:
			_seq += 1
		note("raw", record(mouse))
		_moves = 0
	elif event is InputEventKey and event.is_pressed() and not event.is_echo():
		note("key", (event as InputEventKey).as_text_physical_keycode())


func record(mouse: InputEventMouseButton) -> String:
	var viewport: Viewport = get_viewport()
	return (
		"btn=%d %s dbl=%s pos=%s mask=%d moves=%d last_move=%s hover=%s hit=%s focus=%s"
		% [
			mouse.button_index,
			"down" if mouse.pressed else "up",
			mouse.double_click,
			mouse.position.round(),
			mouse.button_mask,
			_moves,
			_last_move.round(),
			describe(viewport.gui_get_hovered_control()),
			describe(control_at(get_tree().root, mouse.position)),
			describe(viewport.gui_get_focus_owner()),
		]
	)


func _watch(node: Node) -> void:
	if not node is BaseButton:
		return
	var button: BaseButton = node as BaseButton
	if button.has_meta(&"input_diag"):
		return
	button.set_meta(&"input_diag", true)
	button.button_down.connect(_button.bind(button, "down"))
	button.button_up.connect(_button.bind(button, "up"))
	button.pressed.connect(_button.bind(button, "pressed"))


func _button(button: BaseButton, what: String) -> void:
	note("button", "%s %s disabled=%s" % [what, describe(button), button.disabled])


func _focus_changed(control: Control) -> void:
	note("focus", describe(control))
