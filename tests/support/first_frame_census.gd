# “首帧即终值”探针（主导 11-27 普查，RC-415／421／422／423 同类）：挂在走查用例上，逐帧记录 main 下每个可见控件的全局矩形。
# 控件新出现（上一帧不可见、这一帧可见）记为第 0 帧，跟到第 SPAN 帧；第 0 帧与第 SPAN 帧矩形不同就记一条（lines）。
# 采样在 process_frame 上，读到的是上一帧排完版（含延迟排序）后画出来的样子。只看 Control 矩形，_draw 自绘的内容看不到。
# late=true 时走查器每步改由排在协调器之后处理的节点推进（UiWalker.late_driver），复现“流程在协调器本帧之后推进”的实机时机；
# RC-421 只在这种时机下出现。ANIMATED 里是设计如此的动画，逐项写依据，命中就不记；登记了 entrance_tween 的入场补间
# 改按轨迹校验（六条判据见 entrance_ok）。
class_name FirstFrameCensus
extends RefCounted

const SPAN: int = 12
const EPSILON: float = 0.01
const PREFIX: String = "FFC|"
## 设计如此的动画：控件名、所在脚本类（祖先里有它）、允许的变化与依据。只放过“仅竖向位移且不超过 shift 设计单位”。
const ANIMATED: Array[Dictionary] = [
	{
		"name": "Continue",
		"inside": "GameTextBox",
		"shift": 4.0,
		"why": "UI-7：文字框“继续”三角上下浮动 4 设计单位（game_text_box.gd 的 _bob 补间，ui-hd2d.md §4）",
	},
]

## 入场补间（控件元数据 entrance_tween 登记的、设计如此的入场动画）：时长上限、稳定余量、稳态保持窗、墙钟看门狗、首帧缩放上限、像素容差。
## 现有登记：CityMenu.unfold（A2 城市 05 定稿帧，主命令面板与命令钮原位自下向上展开 0.15 秒，#1824）。
const ENTRANCE_META: StringName = &"entrance_tween"
const ENTRANCE_MAX_SECONDS: float = 0.2
const ENTRANCE_SETTLE_MARGIN: float = 0.05
const ENTRANCE_HOLD_SECONDS: float = 0.05
const ENTRANCE_TIME_EPSILON: float = 0.0001
const ENTRANCE_WALL_LIMIT_MSEC: int = 2000
const ENTRANCE_FIRST_MAX: float = 0.5
const ENTRANCE_TOLERANCE: float = 0.5

var main: Node
var tree: SceneTree
var test: GutTest
var size_label: String = ""
var frame: int = 0
var lines: Array[String] = []
## 诊断用：置真时 finish 另外逐条打出出现帧与第 0～SPAN 帧的矩形序列，并记下期间的输入事件（帧号＋事件）。
var verbose: bool = false
var _details: Array[String] = []
var _inputs: Array[String] = []
## 实例 id → {born, rects, alpha, path, root, menu, done}
var _live: Dictionary = {}
var _short: int = 0
var _checked: int = 0


class LateDriver:
	extends Node
	signal ticked

	func _process(_delta: float) -> void:
		ticked.emit()


class InputLog:
	extends Node
	var census: FirstFrameCensus

	func _input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			return
		census._inputs.append("%d %s" % [census.frame, event.as_text()])


static func attach(
	owner: GutTest, host: Node, window: Vector2i, late: bool = false
) -> FirstFrameCensus:
	var census: FirstFrameCensus = FirstFrameCensus.new()
	census.main = host
	census.tree = owner.get_tree()
	census.test = owner
	owner.get_window().size = window
	if late:
		var driver: LateDriver = LateDriver.new()
		driver.process_priority = 100000
		owner.add_child_autofree(driver)
		UiWalker.late_driver = driver
		census.size_label = "晚驱动@"
	for step: int in 6:
		await census.tree.process_frame
	var actual: Vector2 = owner.get_viewport().get_visible_rect().size
	census.size_label += "%dx%d" % [int(actual.x), int(actual.y)]
	# 挂上之前已经可见的控件不算新出现。
	census._sample(true)
	census.tree.process_frame.connect(census._on_frame)
	# 走查器无头时几帧就点下一步；每个停顿点多等 SPAN+2 帧，面板活满 SPAN 帧才比得到；
	# 有登记入场补间的控件在场时再按游戏时间等到补间放完，避免快机器无头 12 帧不足 0.15 秒被误判未稳定。
	var scene: SceneTree = census.tree
	UiWalker.default_wait = func(_walker: UiWalker) -> void:
		for step: int in SPAN + 2:
			await scene.process_frame
		var extra: GameTimeBudget = GameTimeBudget.new(
			ENTRANCE_MAX_SECONDS + ENTRANCE_SETTLE_MARGIN + ENTRANCE_HOLD_SECONDS + 0.05
		)
		var wall_deadline: int = Time.get_ticks_msec() + ENTRANCE_WALL_LIMIT_MSEC + 500
		while (
			census._has_pending_entrance()
			and extra.left()
			and Time.get_ticks_msec() < wall_deadline
		):
			await scene.process_frame
			extra.spend(scene.root)
		if census._has_pending_entrance() and Time.get_ticks_msec() >= wall_deadline:
			census._timeout_pending_entrances()
	return census


func finish() -> void:
	UiWalker.default_wait = Callable()
	UiWalker.late_driver = null
	if tree.process_frame.is_connected(_on_frame):
		tree.process_frame.disconnect(_on_frame)
	var name: String = test.gut.get_current_test_object().name
	for line: String in lines:
		test.gut.p("%s%s|%s|%s" % [PREFIX, size_label, name, line])
	for line: String in _details + _inputs:
		test.gut.p("%sDETAIL|%s|%s|%s" % [PREFIX, size_label, name, line])
	test.gut.p(
		(
			"%sSUMMARY|%s|%s|帧 %d，满 %d 帧比对 %d 个，不足 %d 帧消失 %d 个，不相等 %d 条"
			% [PREFIX, size_label, name, frame, SPAN, _checked, SPAN, _short, lines.size()]
		)
	)


## 诊断用：开 verbose 并挂输入记录（在 attach 之后调）。
func trace(owner: GutTest) -> void:
	verbose = true
	var log: InputLog = InputLog.new()
	log.census = self
	owner.add_child_autofree(log)


func _on_frame() -> void:
	if not is_instance_valid(main):
		return
	frame += 1
	_sample(false)


func _sample(baseline: bool) -> void:
	var seen: Dictionary = {}
	var stack: Array[Node] = [main]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is CanvasItem and not (node as CanvasItem).visible:
			continue
		if node is CanvasLayer and not (node as CanvasLayer).visible:
			continue
		if node is Viewport and node != main:
			continue
		if node is Control:
			_track(node as Control, seen, baseline)
		var children: Array[Node] = node.get_children()
		for index: int in range(children.size() - 1, -1, -1):
			stack.append(children[index])
	for id: int in _live.keys():
		if not seen.has(id):
			var record: Dictionary = _live[id]
			if not record["done"]:
				_short += 1
				var rects: Array[Rect2] = record["rects"]
				if rects.size() >= 2 and not _all_same(rects):
					_compare(record, rects, "存活 %d 帧即消失" % rects.size())
			_live.erase(id)


func _track(control: Control, seen: Dictionary, baseline: bool) -> void:
	var id: int = control.get_instance_id()
	seen[id] = true
	var record: Dictionary = _live.get(id, {})
	if record.is_empty():
		record = {
			"born": frame,
			"wall_born": Time.get_ticks_msec(),
			"rects": [] as Array[Rect2],
			"times": [] as Array[float],
			"done": baseline,
			"elapsed": 0.0,
			"timed_out": false,
		}
		if not baseline:
			record["path"] = _path(control)
			record["alpha"] = _alpha(control)
			record["root"] = _root(control)
			record["menu"] = _menu()
			record["animated"] = _animated(control)
			var entrance: Dictionary = control.get_meta(ENTRANCE_META, {})
			record["entrance"] = entrance
		_live[id] = record
	if record["done"]:
		return
	var rects: Array[Rect2] = record["rects"]
	var times: Array[float] = record["times"]
	if not rects.is_empty():
		var elapsed: float = record["elapsed"]
		record["elapsed"] = elapsed + tree.root.get_process_delta_time()
	rects.append(control.get_global_rect())
	var current_elapsed: float = record["elapsed"]
	times.append(current_elapsed)
	if _track_done(record, rects.size(), Time.get_ticks_msec()):
		record["done"] = true
		_checked += 1
		_compare(record, rects)


static func _track_done(record: Dictionary, count: int, wall_now_msec: int = -1) -> bool:
	if count <= SPAN:
		return false
	var entrance: Dictionary = record.get("entrance", {})
	if entrance.is_empty():
		return true
	var seconds: float = entrance.get("seconds", INF)
	if seconds <= 0.0 or seconds > ENTRANCE_MAX_SECONDS:
		return true
	var elapsed: float = record.get("elapsed", 0.0)
	var finish_at: float = seconds + ENTRANCE_SETTLE_MARGIN + ENTRANCE_HOLD_SECONDS
	if elapsed + ENTRANCE_TIME_EPSILON >= finish_at:
		return true
	var wall_born: int = record.get("wall_born", -1)
	if (
		wall_born >= 0
		and wall_now_msec >= 0
		and wall_now_msec - wall_born >= ENTRANCE_WALL_LIMIT_MSEC
	):
		record["timed_out"] = true
		return true
	return false


func _has_pending_entrance() -> bool:
	for record: Dictionary in _live.values():
		if record["done"]:
			continue
		var entrance: Dictionary = record.get("entrance", {})
		if not entrance.is_empty():
			return true
	return false


func _timeout_pending_entrances() -> void:
	for record: Dictionary in _live.values():
		if record["done"]:
			continue
		var entrance: Dictionary = record.get("entrance", {})
		if entrance.is_empty():
			continue
		record["timed_out"] = true
		record["done"] = true
		_checked += 1
		var rects: Array[Rect2] = record["rects"]
		if not rects.is_empty():
			_compare(record, rects)


func _compare(record: Dictionary, rects: Array[Rect2], note: String = "") -> void:
	var end: int = rects.size() - 1
	var first: Rect2 = rects[0]
	var last: Rect2 = rects[end]
	var timed_out: bool = record.get("timed_out", false)
	if not timed_out and _all_same(rects):
		return
	var stable: int = end
	while stable > 0 and _same(rects[stable - 1], last):
		stable -= 1
	var settled: String = "第 %d 帧稳定" % stable
	if timed_out:
		settled = "入场补间墙钟超时未完成"
	elif not _same(rects[end - 1], last):
		settled = "%d 帧内未稳定" % end
	if not note.is_empty():
		settled = "%s，%s" % [note, settled]
	var kind: String = "尺寸变" if not _all_same_size(rects) else "仅位移"
	if not timed_out and _allowed(record, rects):
		return
	var entrance: Dictionary = record.get("entrance", {})
	var times: Array[float] = record.get("times", [] as Array[float])
	if not timed_out and not entrance.is_empty() and entrance_ok(entrance, rects, times):
		return
	var alpha: float = record["alpha"]
	if verbose:
		var series: PackedStringArray = []
		for rect: Rect2 in rects:
			series.append(_fmt(rect))
		var born: int = record["born"]
		_details.append("%s 出现于第 %d 帧：%s" % [record["path"], born, " ".join(series)])
	(
		lines
		. append(
			(
				"%s|%s|%s|%s|%s→%s|差 位置(%.1f,%.1f) 尺寸(%.1f,%.1f)|%s|首帧不透明度 %.2f"
				% [
					record["menu"],
					record["root"],
					record["path"],
					kind,
					_fmt(first),
					_fmt(last),
					last.position.x - first.position.x,
					last.position.y - first.position.y,
					last.size.x - first.size.x,
					last.size.y - first.size.y,
					settled,
					alpha,
				]
			)
		)
	)


## 命中 ANIMATED 某项时返回该项的浮动上限（设计单位），否则 -1。
static func _animated(control: Control) -> float:
	for rule: Dictionary in ANIMATED:
		if control.name != rule["name"]:
			continue
		var node: Node = control.get_parent()
		while node != null:
			var script: Script = node.get_script()
			if script != null and script.get_global_name() == rule["inside"]:
				var shift: float = rule["shift"]
				return shift
			node = node.get_parent()
	return -1.0


## 动画项：每一帧都与第 0 帧同宽高、同横坐标，竖向偏移不超过上限（按界面倍率换成像素）。
static func _allowed(record: Dictionary, rects: Array[Rect2]) -> bool:
	var shift: float = record.get("animated", -1.0)
	if shift < 0.0:
		return false
	var limit: float = shift * UiScale.factor + EPSILON
	for rect: Rect2 in rects:
		if not rect.size.is_equal_approx(rects[0].size):
			return false
		if absf(rect.position.x - rects[0].position.x) >= EPSILON:
			return false
		if absf(rect.position.y - rects[0].position.y) > limit:
			return false
	return true


## 登记过入场补间的控件改按轨迹校验，六条全满足才放行（其余控件照旧第 0 帧即终值）：
## ① 登记的时长不超过 ENTRANCE_MAX_SECONDS（0.2 秒），且写了依据 why；
## ② 每一帧的横坐标、宽度都等于终值；
## ③ 每一帧都是终值矩形以登记的轴线（axis 控件终值矩形的底边）纵向缩放 s 的结果：s 取该帧高度与终值高度之比，
##    该帧上沿与“轴线 −（轴线 − 终值上沿）× s”相差不超过 ENTRANCE_TOLERANCE 像素（即原位展开，不从别处升起、不越过轴线）；
## ④ s 逐帧不减；
## ⑤ 首帧 s 不超过 ENTRANCE_FIRST_MAX（0.5），防“先画半截再跳”；
## ⑥ 在登记时限（seconds + ENTRANCE_SETTLE_MARGIN，其中 0.05 秒余量覆盖 20–30 fps 下的单帧采样误差）
##    内到达终值并在后续稳态保持窗（ENTRANCE_HOLD_SECONDS）内持续稳定：最后两帧相同；给出每帧时间戳时，
##    达到时限后的每一帧都必须已稳定在终值，避免 30 fps 超期动画在第 12 帧前停住或高帧率慢速漂移被漏放。
## 首帧不要求正好等于起始值 0：探针在 process_frame 上采样，读到的已是补间走过一帧后的样子。
static func entrance_ok(
	entrance: Dictionary, rects: Array[Rect2], times: Array[float] = []
) -> bool:
	var seconds: float = entrance.get("seconds", INF)
	var why: String = entrance.get("why", "")
	var holder: Object = entrance.get("axis", null)
	var axis_control: Control = holder as Control if is_instance_valid(holder) else null
	if seconds <= 0.0 or seconds > ENTRANCE_MAX_SECONDS or why.is_empty() or axis_control == null:
		return false
	if not entrance_track_ok(rects, axis_control.get_global_rect().end.y):
		return false
	if times.size() == rects.size():
		var deadline: float = seconds + ENTRANCE_SETTLE_MARGIN
		var last: Rect2 = rects[rects.size() - 1]
		for index: int in rects.size():
			if times[index] + ENTRANCE_TIME_EPSILON >= deadline and not _same(rects[index], last):
				return false
	return true


## 判据 ②～⑥（轴线纵坐标已知时）；反例用例直接用它校验真实轨迹。
static func entrance_track_ok(rects: Array[Rect2], axis_y: float) -> bool:
	var end: int = rects.size() - 1
	var last: Rect2 = rects[end]
	if end < 1 or last.size.y <= 0.0 or not _same(rects[end - 1], last):
		return false
	var previous: float = -1.0
	for index: int in rects.size():
		var rect: Rect2 = rects[index]
		if absf(rect.position.x - last.position.x) >= EPSILON:
			return false
		if absf(rect.size.x - last.size.x) >= EPSILON:
			return false
		var scale: float = rect.size.y / last.size.y
		var top: float = axis_y - (axis_y - last.position.y) * scale
		if absf(rect.position.y - top) > ENTRANCE_TOLERANCE:
			return false
		if scale + EPSILON < previous:
			return false
		if index == 0 and scale > ENTRANCE_FIRST_MAX:
			return false
		previous = scale
	return true


static func _same(a: Rect2, b: Rect2) -> bool:
	return (
		absf(a.position.x - b.position.x) < EPSILON
		and absf(a.position.y - b.position.y) < EPSILON
		and absf(a.size.x - b.size.x) < EPSILON
		and absf(a.size.y - b.size.y) < EPSILON
	)


static func _all_same(rects: Array[Rect2]) -> bool:
	if rects.size() < 2:
		return true
	var first: Rect2 = rects[0]
	for index: int in range(1, rects.size()):
		if not _same(first, rects[index]):
			return false
	return true


static func _all_same_size(rects: Array[Rect2]) -> bool:
	if rects.size() < 2:
		return true
	var first: Vector2 = rects[0].size
	for index: int in range(1, rects.size()):
		if not first.is_equal_approx(rects[index].size):
			return false
	return true


static func _fmt(rect: Rect2) -> String:
	return "(%.1f,%.1f %.1fx%.1f)" % [rect.position.x, rect.position.y, rect.size.x, rect.size.y]


## 自动命名（@Control@123）的节点换成脚本类名或引擎类名，带同级序号。
func _path(control: Control) -> String:
	var parts: PackedStringArray = []
	var node: Node = control
	while node != null and node != main:
		var label: String = node.name
		if label.begins_with("@"):
			var script: Script = node.get_script()
			var named: String = script.get_global_name() if script != null else ""
			label = (
				"<%s#%d>" % [named if not named.is_empty() else node.get_class(), node.get_index()]
			)
		parts.append(label)
		node = node.get_parent()
	parts.reverse()
	return "/".join(parts)


## 同一帧一起出现的最上层祖先，当作“面板”。
func _root(control: Control) -> String:
	var top: Control = control
	var parent: Node = control.get_parent()
	while parent is Control:
		var record: Dictionary = _live.get(parent.get_instance_id(), {})
		if record.is_empty() or record["born"] != frame or record["done"]:
			break
		top = parent as Control
		parent = parent.get_parent()
	return _path(top)


static func _alpha(item: CanvasItem) -> float:
	var alpha: float = item.self_modulate.a
	var node: Node = item
	while node is CanvasItem:
		alpha *= (node as CanvasItem).modulate.a
		node = node.get_parent()
	return alpha


func _menu() -> String:
	var ui: Object = main.get(&"ui")
	if ui == null:
		return "-"
	var active: bool = ui.get(&"active") == true
	return "%s%s" % [ui.get(&"menu_id"), "" if active else "(未激活)"]
