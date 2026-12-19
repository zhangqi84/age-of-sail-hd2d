# 验收：无（A2 共用件，城市 01、05 与海上 01 定稿帧底边的操作提示条；用户 2026-11-11 批准还原计划）
# 底边居中的一条羊皮纸提示：“键帽 + 动作”若干组，按最近一次用的设备（鼠标、键盘、手柄）换键帽；
# 键帽有切图（keycap.<键>，字烤进图）就画图，没有就写成深墨细框小字；显示数秒后淡出，
# 换了设备或换了一组提示再亮起。只做提示，鼠标穿透；唯一例外是“返回”那一格（键帽为右键、Esc、B）：
# RC-354（主导 11-22）点它等同右键返回，悬停字变金色，当前不可取消或不在 GameUi 之下时不响应（BackClick）。
# RC-470（主导 12-09 定甲）：淡出后“返回”格照样响应（凭位置点它首击即返回），指针移进提示条就重新亮起。
class_name HdKeyHints
extends PanelContainer

## 1920 设计值：两端内边距、组距、键帽与文字的间距、键帽高、字号。
const PAD: Vector2 = Vector2(40, 10)
const GROUP_GAP: float = 48.0
const CAP_GAP: float = 12.0
const CAP_HEIGHT: float = 40.0
const SIZE: int = 26
## 最窄宽度（城市 05 定稿帧约 700）：两三组提示时条不缩成一小截。
const MIN_WIDTH: float = 700.0
## 亮着停留的秒数与淡出秒数。
const HOLD: float = 5.0
const FADE: float = 0.6
## 底条切图：专用 hint.strip（C6）未交付时用顶栏同一条羊皮纸。
const STRIPS: Array[String] = ["hint.strip", "topbar.parchment"]
## “返回”格的键帽键名，与悬停时的金色字。
const BACK_CAPS: Array[String] = ["mouse_right", "esc", "b"]
const BACK_HOVER: Color = Color("a8761c")

## RC-422：最近一次输入的设备（树里任一提示条都会记下，不论可见与否）；空表示还没有输入。
## 跟随输入的提示条进树、变可见时按它起步：用键盘打开的页面第 0 帧就是键盘键帽，不再先画一帧鼠标版。
static var last_device: StringName = &""

## 当前设备：&"mouse"、&"keyboard"、&"controller"（触屏按鼠标显示）。
var device: StringName = &"mouse"
## 最窄宽度（1920 设计值）；设施左下角的短提示条（A3 通-02）设得更窄。
var min_width: float = MIN_WIDTH
## 常亮不淡出（标题、选主角这类停留画面）。
var steady: bool = false
## 自己按输入换设备（标题、选主角没有 HUD 转告设备）。
var follows_input: bool = false
## 没有切图的键帽也画成键帽（HdKeycap 程序画，A4 起的界面用）；默认仍写成粗体字，不动现有画面。
var drawn_caps: bool = false
## RC-452：被面板盖住、又让不开时整条收起（HintGuard 设）；不改提示内容，让开后照旧显示。
var blocked: bool = false:
	set(value):
		if value == blocked:
			return
		blocked = value
		if blocked:
			hide()
		elif not items().is_empty():
			show()
var _art: ArtResolver
## RC-422：宿主最近一次的摆放（fit 的安全区；fit_left 另记左缘，NAN 表示居中）。跟随输入的提示条换设备后宽度会变，按它重摆。
var _fit_safe: Rect2 = Rect2()
var _fit_left: float = NAN
var _fitted: bool = false
var _k: float = 1.0
## 设备 → 若干组 [键帽键名, 键帽文字, 动作文字]，可再跟 [前缀键帽键名, 前缀键帽文字]（如“长按”标记，
## 画在主键帽之前）。键帽键名对应 keycap.<键名> 切图，空串表示只写字。
var _sets: Dictionary = {}
var _row: HBoxContainer
var _shown: float = 0.0
var _key: String = ""
## RC-470：指针按着时收到的换设备请求，松开后那一帧再换（空表示没有待换的）。
var _pending: StringName = &""


func _init() -> void:
	name = "KeyHints"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row = HBoxContainer.new()
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_row)
	set_process(false)
	hide()


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE and follows_input and not last_device.is_empty():
		device = last_device
	# 进树后才知道在不在 GameUi 之下：重排一次让“返回”格按实际挂载决定可不可点。
	if what == NOTIFICATION_ENTER_TREE and not _sets.is_empty():
		_key = ""
		_rebuild()
	if (
		what == NOTIFICATION_VISIBILITY_CHANGED
		and follows_input
		and is_visible_in_tree()
		and not last_device.is_empty()
		and last_device != device
	):
		set_device(last_device)


func set_art(art: ArtResolver) -> void:
	_art = art
	_key = ""
	_rebuild()


## sets：设备 → [[键帽键名, 键帽文字, 动作文字], ...]；内容没变就不重亮。
func show_hints(sets: Dictionary) -> void:
	_sets = sets
	_rebuild()


## RC-470：指针按着时不换（换设备会整排重建，按中的“返回”格当场被换掉，这一下点击落空；键盘操作过后
## 第一次用鼠标点“返回”没反应）。所有提示条都经这里换设备：自己跟随输入的、设施与 HUD 由宿主转告的，
## 一律按 RC-420 的公共做法推迟到松开后那一帧；含可点“返回”格且切向鼠标时再统一延后到下一帧，
## 确保同一帧的鼠标按下一定先到达原“返回”格的 gui_input，不依赖系统按键态轮询时机。
func set_device(value: StringName) -> void:
	_pending = &"mouse" if value == &"touch" else value
	if _pending == &"mouse" and device != &"mouse" and _defer_mouse():
		return
	_settle_device()


func _defer_mouse() -> bool:
	if not is_inside_tree() or find_child("Back", true, false) == null:
		return false
	var tree: SceneTree = get_tree()
	if tree == null:
		return false
	if not tree.process_frame.is_connected(_settle_device):
		tree.process_frame.connect(_settle_device, CONNECT_ONE_SHOT)
	return true


func _settle_device() -> void:
	if _pending.is_empty() or UiScale.wait_release(_settle_device):
		return
	device = _pending
	_pending = &""
	_rebuild()
	_refit()


## 换设备后宽度变了：跟随输入的提示条按宿主最近一次的摆放重摆（居中的仍居中，靠左的左缘不动）；
## RC-470：宿主摆位的提示条（如设施视图右下角补给表）也要重算自身尺寸并触发 resized，
## 让宿主 _align_hints 保持右缘贴边，避免键盘 4 项切到鼠标 2 项时仍留旧宽、“返回”格大幅左移。
func _refit() -> void:
	if not _fitted:
		return
	if follows_input:
		if is_nan(_fit_left):
			fit(_fit_safe, _k)
		else:
			fit_left(_fit_safe, _k, _fit_left)
		return
	reset_size()
	var width: float = minf(maxf(get_combined_minimum_size().x, min_width * _k), _fit_safe.size.x)
	size = Vector2(width, get_combined_minimum_size().y)


## 收起（菜单、对白在场时让位）。下次 show_hints 或换设备时再亮。
func clear() -> void:
	_sets = {}
	_key = ""
	_rebuild()


## 摆到安全区底边居中，k 为 1920 基准倍率。
func fit(safe: Rect2, k: float) -> void:
	if not is_equal_approx(k, _k):
		_k = k
		_key = ""
		_rebuild()
	_fit_safe = safe
	_fit_left = NAN
	_fitted = true
	reset_size()
	var width: float = minf(maxf(get_combined_minimum_size().x, min_width * k), safe.size.x)
	size = Vector2(width, get_combined_minimum_size().y)
	position = Vector2(
		roundf(safe.get_center().x - width * 0.5), roundf(safe.end.y - size.y - 20.0 * k)
	)


## 摆到安全区左下角，左缘对齐 left（全局像素；A3 设施命令列下方）。
func fit_left(safe: Rect2, k: float, left: float) -> void:
	fit(safe, k)
	_fit_left = left
	position.x = roundf(left)


## 当前设备的那组；没有就退回鼠标那组。
func items() -> Array:
	return _sets.get(device, _sets.get(&"mouse", []))


func _rebuild() -> void:
	var list: Array = items()
	var key: String = var_to_str([device, list, _k, _art != null, drawn_caps])
	if key == _key:
		return
	_key = key
	for child: Node in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	if list.is_empty():
		hide()
		set_process(false)
		return
	_style()
	_row.add_theme_constant_override(&"separation", roundi(GROUP_GAP * _k))
	for item: Array in list:
		var group: HBoxContainer = HBoxContainer.new()
		group.mouse_filter = Control.MOUSE_FILTER_IGNORE
		group.add_theme_constant_override(&"separation", roundi(CAP_GAP * _k))
		_row.add_child(group)
		if item.size() >= 5:
			group.add_child(_cap(str(item[3]), str(item[4])))
		# 键帽键名与文字都空：只写一句话（海上选格提示条开头的“选择登陆位置”）。
		if not (str(item[0]).is_empty() and str(item[1]).is_empty()):
			group.add_child(_cap(str(item[0]), str(item[1])))
		var words: Label = HdWidgets.line(group, str(item[2]), SIZE, ParchmentSkin.INK, _k)
		words.name = "Words"
		if str(item[0]) in BACK_CAPS:
			_back_cell(group, words)
	visible = not blocked
	modulate.a = 1.0
	_shown = 0.0
	set_process(true)


## “返回”格：整格可点（等同右键返回），悬停字变金色。
## RC-470：淡出后也响应。原先“modulate.a > 0.1 才响应”时，淡出的格仍是 STOP，看不见却拦下点击、什么也不做
## （RC29 录像：补给表 54 秒淡出，61 秒首击被吞，只把提示条换成鼠标版）。点下时顺带点亮提示条。
func _back_cell(group: HBoxContainer, words: Label) -> void:
	group.name = "Back"
	# 不在 GameUi 之下（城市、海上 HUD 的提示条）照旧穿透，免得挡住点地。
	if BackClick.owner_ui(self) == null:
		return
	group.mouse_filter = Control.MOUSE_FILTER_STOP
	group.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var ink: Callable = func(color: Color) -> void:
		words.add_theme_color_override(&"font_color", color)
	group.mouse_entered.connect(
		func() -> void: ink.call(BACK_HOVER if BackClick.can_back(self) else ParchmentSkin.INK)
	)
	group.mouse_exited.connect(func() -> void: ink.call(ParchmentSkin.INK))
	group.gui_input.connect(
		func(event: InputEvent) -> void:
			if BackClick.click(group, event):
				wake()
	)


## 第 index 组（键帽加动作字）的全局矩形；没有这一组返回空矩形。供调用方在某组上叠可点按的热区。
func group_rect(index: int) -> Rect2:
	if index < 0 or index >= _row.get_child_count():
		return Rect2()
	return (_row.get_child(index) as Control).get_global_rect()


## 重新亮起并从头计停留时间（不改内容、不重建）；没有内容或被让位收起时不管。
func wake() -> void:
	if not visible or items().is_empty():
		return
	modulate.a = 1.0
	_shown = 0.0
	set_process(true)


func _input(event: InputEvent) -> void:
	# RC-470：指针移进提示条（含“返回”格）就重新亮起，淡出后的返回热区人一靠近就看得见。
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if (
		motion != null
		and modulate.a < 1.0
		and is_visible_in_tree()
		and get_global_rect().has_point(motion.global_position)
	):
		wake()
	var seen: StringName = _device_of(event)
	if not seen.is_empty():
		last_device = seen
	if not follows_input or not is_visible_in_tree() or seen.is_empty():
		return
	set_device(seen)


static func _device_of(event: InputEvent) -> StringName:
	if event is InputEventJoypadButton:
		return &"controller"
	if event is InputEventKey:
		return &"keyboard"
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		return &"mouse"
	return &""


func _process(delta: float) -> void:
	if steady:
		return
	_shown += delta
	if _shown <= HOLD:
		return
	modulate.a = clampf(1.0 - (_shown - HOLD) / FADE, 0.0, 1.0)
	if modulate.a <= 0.0:
		set_process(false)


func _style() -> void:
	for key: String in STRIPS:
		if HdWidgets.has_cut(_art, key):
			var style: StyleBoxTexture = UiSkin.box(_art, StringName("hd2d." + key))
			style.content_margin_left = PAD.x * _k
			style.content_margin_right = PAD.x * _k
			style.content_margin_top = PAD.y * _k
			style.content_margin_bottom = PAD.y * _k
			add_theme_stylebox_override(&"panel", style)
			return
	remove_theme_stylebox_override(&"panel")


## 键帽：有切图画图（按高缩放、不拉伸），没有就写字加细框。
func _cap(id: String, text: String) -> Control:
	if drawn_caps:
		return HdKeycap.make(_art, id, text, CAP_HEIGHT * _k)
	var image: Texture2D = HdWidgets._texture(_art, "keycap." + id) if not id.is_empty() else null
	if image != null:
		var picture: TextureRect = TextureRect.new()
		picture.name = "Keycap"
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picture.texture = image
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var tall: float = CAP_HEIGHT * _k
		picture.custom_minimum_size = Vector2(tall * image.get_width() / image.get_height(), tall)
		picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return picture
	var cap: Label = Label.new()
	cap.name = "Keycap"
	cap.text = text
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ParchmentSkin.text(cap, ParchmentSkin.INK, TextFit.font_size(SIZE, _k), true)
	return cap


static func detail(ui: GameUi, art: ArtResolver, switch_key: String = "") -> HdKeyHints:
	var hints: HdKeyHints = HdKeyHints.new()
	hints.follows_input = true
	hints.steady = true
	hints.min_width = 0
	hints.set_art(art)
	hints.show_hints(detail_sets(ui, switch_key))
	return hints


static func detail_sets(ui: GameUi, switch_key: String = "") -> Dictionary:
	var close: String = ui.label(TextRef.ui("hud.hint.close"))
	var back: String = ui.label(TextRef.ui("common.back"))
	var sets: Dictionary = {
		&"mouse":
		[
			["mouse_left", ui.label(TextRef.ui("hud.hint.left_click")), close],
			["mouse_right", ui.label(TextRef.ui("preferences.hint.right_click")), back]
		],
		&"keyboard": [["enter", "Enter", close], ["esc", "Esc", back]],
		&"controller": [["a", "A", close], ["b", "B", back]],
	}
	if not switch_key.is_empty():
		for rows: Array in sets.values():
			rows.push_front(["", "↑↓", ui.label(TextRef.ui(switch_key))])
	return sets


## 纸面内嵌的操作说明跟随宿主设备，标签释放时自动断开。
static func paper_footer(
	ui: GameUi, line: Label, verb: String, paged: bool, arrows: String
) -> void:
	var refresh: Callable = _paper_text.bind(ui, line, verb, paged, arrows)
	if not ui.device_changed.is_connected(refresh):
		ui.device_changed.connect(refresh)
		line.tree_exiting.connect(ui.device_changed.disconnect.bind(refresh), CONNECT_ONE_SHOT)
	refresh.call(ui.current_device())


static func _paper_text(
	device_id: StringName, ui: GameUi, line: Label, verb: String, paged: bool, arrows: String
) -> void:
	var back: String = ui.label(TextRef.ui("common.back"))
	if device_id == &"mouse":
		line.text = (
			"%s %s　%s %s"
			% [
				ui.label(TextRef.ui("hud.hint.left_click")),
				verb,
				ui.label(TextRef.ui("preferences.hint.right_click")),
				back
			]
		)
	elif device_id == &"touch":
		line.text = "%s　%s" % [verb, back]
	else:
		var pad: bool = device_id == &"controller"
		var page: String = (
			("LB/RB" if pad else "PgUp/PgDn") + " " + ui.label(TextRef.ui("hud.hint.page")) + "　"
			if paged
			else ""
		)
		line.text = (
			"%s　%s%s %s　%s %s"
			% [arrows, page, "A" if pad else "Enter", verb, "B" if pad else "Esc", back]
		)
