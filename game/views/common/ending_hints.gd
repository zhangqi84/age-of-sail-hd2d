# A4 结局提示条：上遮幅右侧（对白、字幕段与片尾滚动都在 W−106，让开常驻右上的齿轮钮，RC-333）、
# 名单末帧右下、统计卡左下。
# 按最近用的设备换键帽；“跳过”那一组上叠一颗透明钮，鼠标点它打开跳过确认（不少于 44pt）。
class_name EndingHints
extends RefCounted

## 各设备的键帽：[键帽切图键名, 无切图时写的字]。快进为“长按”标记加确认键。
const CAPS: Dictionary = {
	&"keyboard": {"confirm": ["enter", "Enter"], "skip": ["tab", "Tab"], "cancel": ["esc", "Esc"]},
	&"controller": {"confirm": ["a", "A"], "skip": ["start", "Start"], "cancel": ["b", "B"]},
	&"mouse": {"confirm": ["mouse_left", ""], "skip": ["", ""], "cancel": ["mouse_right", ""]},
}

var strip: HdKeyHints
var skip: Button
var labels: Callable
## 摆放：top、bottom_right、bottom_left。
var place: StringName = &"top"
var _skip_group: int = -1


func _init(on_skip: Callable) -> void:
	strip = HdKeyHints.new()
	strip.steady = true
	strip.min_width = 0.0
	skip = Button.new()
	skip.name = "Skip"
	skip.flat = true
	skip.focus_mode = Control.FOCUS_NONE
	skip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"hover_pressed"]:
		skip.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	UiScale.touch_minimum(skip, Vector2(44, 44))
	skip.pressed.connect(on_skip)
	skip.hide()


## 一组提示：role 取 confirm / skip / cancel / fast。
static func group(role: String, key: String) -> Dictionary:
	return {"role": role, "key": key}


func story() -> void:
	place = &"top"
	show(
		[
			group("confirm", "ending.hint.next"),
			group("fast", "ending.hint.fast"),
			group("skip", "ending.hint.skip")
		]
	)


## RC-333（RC13）：片尾滚动原来贴到 W−28，“跳过”压在齿轮钮下；改与对白段同位，让开齿轮。
func scrolling() -> void:
	place = &"top"
	show([group("fast", "ending.hint.speed"), group("skip", "ending.hint.skip_credits")])


func prompt_sets() -> Dictionary:
	return sets([group("confirm", "ending.hint.decide"), group("cancel", "ending.skip.continue")])


func show(groups: Array[Dictionary]) -> void:
	strip.show_hints(sets(groups))
	_skip_group = -1
	for index: int in groups.size():
		if str(groups[index]["role"]) == "skip":
			_skip_group = index


func clear() -> void:
	strip.clear()
	_skip_group = -1
	skip.hide()


func sets(groups: Array[Dictionary]) -> Dictionary:
	var result: Dictionary = {}
	var hold: String = _text("ending.hint.hold")
	for kind: StringName in CAPS:
		var caps: Dictionary = CAPS[kind]
		var items: Array = []
		for entry: Dictionary in groups:
			var role: String = entry["role"]
			var words: String = _text(str(entry["key"]))
			var cap: Array = caps["confirm" if role == "fast" else role]
			var item: Array = [cap[0], cap[1], words]
			if role == "fast":
				item.append_array(["hold", hold])
			items.append(item)
		result[kind] = items
	return result


## 按画面摆好提示条与跳过热区；origin 为提示条父控件的全局左上角。
func layout(viewport: Vector2, origin: Vector2, k: float, playing: bool) -> void:
	if strip.items().is_empty():
		skip.hide()
		return
	strip.fit(Rect2(Vector2.ZERO, viewport), k)
	# 上遮幅里纵向居中（遮幅高 EndingView.BAR 可调，提示条跟着走）。
	var top: float = maxf(0.0, (roundf(viewport.y * EndingView.BAR / 1080.0) - strip.size.y) * 0.5)
	match place:
		&"top":
			strip.position = Vector2(viewport.x - strip.size.x - 106.0 * k, top).round()
		&"bottom_right":
			strip.position = (viewport - strip.size - Vector2(40, 22) * k).round()
		&"bottom_left":
			strip.position = Vector2(40.0 * k, viewport.y - strip.size.y - 22.0 * k).round()
	place_skip(origin, playing)


func place_skip(origin: Vector2, playing: bool) -> void:
	if _skip_group < 0 or strip.items().is_empty() or not playing:
		skip.hide()
		return
	var area: Rect2 = strip.group_rect(_skip_group)
	if not area.has_area():
		skip.hide()
		return
	skip.show()
	skip.position = area.position - origin
	skip.size = Vector2(
		maxf(area.size.x, skip.custom_minimum_size.x), maxf(area.size.y, skip.custom_minimum_size.y)
	)


func _text(key: String) -> String:
	var ref: TextRef = TextRef.ui(key)
	if labels.is_valid():
		var value: String = labels.call(ref)
		return value
	return String(ref.id)


static func device_for(event: InputEvent, device: StringName) -> StringName:
	var next: StringName = device
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		next = &"mouse"
	elif event is InputEventMouseMotion:
		# 指针一动就换成鼠标提示：点下去之前“跳过”热区已经在原位（按下时才换会把热区挪开）。
		next = &"mouse"
	elif event is InputEventKey:
		next = &"keyboard"
	elif event is InputEventJoypadButton:
		next = &"controller"
	elif event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event
		if absf(motion.axis_value) > 0.5:
			next = &"controller"
	return next
