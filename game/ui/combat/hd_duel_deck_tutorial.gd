# 单挑新手引导的教学层（新手引导分镜-甲板读招.md §3，用户 11-10 通过原型 local/duel-ui-mockups/tutorial/）：
# 课次条、教学气泡（带尾巴指向目标）、高亮圈与压暗、结果讲解条、“跳过教学”木牌、结束页（克制速查卡 B）。
# 牌桌照常画这一手的牌面；本层只叠在上面，按 DeckDuelSpec.tutorial 摆放。切图见
# art_source/ui/hd2d/duel_tutorial/README.md（2560 尺度，画到设计坐标乘 HdDuelDeckArt.DESIGN_RATIO）。
class_name HdDuelDeckTutorial
extends Control

## 点击继续（气泡、讲解条）。
signal continued
signal skipped
## 结束页：0 开始单挑，1 再练一次。
signal ended(value: int)

const DIM: float = 0.5
const HOLE_PAD: float = 18.0
const HOLE_RADIUS: float = 14.0
const MAX_HOLES: int = 4
const BUBBLE_WIDTH: float = 400.0
## 默认放在左侧人物头顶上方的空带（顶栏 180 以下、人物头约 360 以上）：拉开距离后主角往左退，
## 放在身体高度会压住主角（用户 11-14 RC11 第 9 课）。
const BUBBLE_LEFT: Vector2 = Vector2(110, 196)
const TAIL_MAX: float = 56.0
const BAR: Rect2 = Rect2(640, 116, 640, 50)
## 课名条为结算卡让位时的淡出、淡入速度（每秒透明度）。
const BAR_FADE: float = 6.0
const SKIP: Rect2 = Rect2(1716, 268, 184, 50)
const EXPLAIN: Rect2 = Rect2(690, 650, 560, 0)
## 讲解条右缘离牌桌右边至少留这么多（设计像素）。
const EXPLAIN_EDGE: float = 24.0
## 结束页：定高到设计稿底边留 24，按钮固定在卡底；速查表放不下时在卡内滚动（RC-304：原先高度随内容撑开，
## 默认窗口下“开始单挑”“再练一次”被挤出窗口）。
const END: Rect2 = Rect2(576, 178, 768, 878)
## 结束页克制速查的网格（设计像素）：小图、招名列宽、克怕两栏宽、小签等宽。
const CHART_ICON: Vector2 = Vector2(30, 42)
const CHART_NAME: float = 84.0
const CHART_CELL: float = 260.0
const CHART_CHIP: float = 60.0
const CHART_GAP: float = 8.0
const ICONS: Dictionary = {
	"speed": "tutorial/icon_speed",
	"guard": "tutorial/icon_guard",
	"shield": "tutorial/icon_shield",
	"feet": "tutorial/icon_feet",
	"dodge": "tutorial/icon_dodge",
}
const DOT_GAP: float = 6.0
## 讲解条时两张亮牌（原型 03b）：设计坐标，牌 200×280，中间“对”，上方写名字；避开两人头部。
const PAIR_CARD: Vector2 = Vector2(200, 280)
const PAIR_LEFT: Vector2 = Vector2(675, 290)
const PAIR_RIGHT: Vector2 = Vector2(935, 290)
const END_PANEL: String = "res://content/art/shared/ui_hd2d/parchment/panel.png"
const DETAIL_LESSONS: Array[int] = [3, 11]
const CHART_ORDER: Array[String] = ["thrust", "slash", "heavy", "kick", "parry", "dodge"]
const KEY: String = "ui:duel.tutorial."
const SHADER: String = """
shader_type canvas_item;
uniform vec4 holes[4];
uniform int count = 0;
uniform float radius = 14.0;
uniform float dim = 0.5;
uniform vec2 size = vec2(1920.0, 1080.0);
float box(vec2 p, vec4 r) {
	vec2 c = r.xy + r.zw * 0.5;
	vec2 q = abs(p - c) - r.zw * 0.5 + vec2(radius);
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}
void fragment() {
	vec2 p = UV * size;
	float a = dim;
	for (int i = 0; i < 4; i++) {
		if (i < count) {
			a *= smoothstep(-1.0, 1.0, box(p, holes[i]));
		}
	}
	COLOR = vec4(0.0, 0.0, 0.0, a);
}
"""

## 牌桌：取目标控件（HdDuelDeckBoard.part）。
var board: HdDuelDeckBoard
var info: Dictionary = {}
var _origin: Vector2 = Vector2.ZERO
var _k: float = 1.0
var _shade: ColorRect
var _rings: Array[Panel] = []
var _bubble: PanelContainer
var _bubble_text: Label
var _bubble_more: Label
var _tail: TextureRect
var _bar: PanelContainer
var _dots: HBoxContainer
var _bar_title: Label
var _explain: PanelContainer
var _explain_icon: TextureRect
var _explain_text: Label
var _skip: Button
## 发牌期间点了跳过，等下一次询问再答（RC-296）。
var _skip_pending: bool = false
var _end: PanelContainer
var _end_title: Label
var _chart: VBoxContainer
## 结束页速查表的滚动区（RC-304）。
var _end_scroll: ScrollContainer
var _rules: Label
var _start: Button
var _again: Button
var _versus: Label
var _knock: Label
var _names: Array[Label] = []
## 这一步点哪里都算“继续”（气泡、讲解条）。
var _catching: bool = false


func _init(table: HdDuelDeckBoard = null) -> void:
	board = table
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade = ColorRect.new()
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = SHADER
	_shade.material = material
	add_child(_shade)
	for index: int in MAX_HOLES:
		var ring: Panel = Panel.new()
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(ring)
		_rings.append(ring)
	_build_bubble()
	_build_bar()
	_build_explain()
	_versus = _label(44, Color("f3e6c8"), _say("ui.versus"))
	_versus.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.8))
	_versus.add_theme_constant_override(&"outline_size", 8)
	add_child(_versus)
	_knock = _label(22, Color("f3e6c8"), _say("ui.knock"))
	add_child(_knock)
	for index: int in 2:
		var name: Label = _label(26, Color("f3e6c8"))
		name.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.8))
		name.add_theme_constant_override(&"outline_size", 6)
		add_child(name)
		_names.append(name)
	_skip = HdDuelDeckFrame.button(24, "quiet")
	_skip.pressed.connect(_on_skip)
	add_child(_skip)
	_build_end()
	hide_all()


func _build_bubble() -> void:
	var column: VBoxContainer = VBoxContainer.new()
	_bubble_text = _label(36, HdDuelDeckBoard.DARK_INK)
	_bubble_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	column.add_child(_bubble_text)
	_bubble_more = _label(18, Color("8a6a3c"))
	_bubble_more.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	column.add_child(_bubble_more)
	_bubble = _box(column)
	_tail = TextureRect.new()
	_tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tail.texture = HdDuelDeckArt.tex("tutorial/bubble_tail")
	_tail.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(_tail)
	add_child(_bubble)


func _build_bar() -> void:
	# 原型：11 个点在左半边均匀排开，课名靠右（主导 11-11 f）。
	var row: HBoxContainer = HBoxContainer.new()
	_dots = HBoxContainer.new()
	_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	_dots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_dots)
	_bar_title = _label(24, Color("f3e6c8"))
	_bar_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_bar_title)
	_bar = _box(row)
	add_child(_bar)


func _build_explain() -> void:
	var row: HBoxContainer = HBoxContainer.new()
	_explain_icon = TextureRect.new()
	_explain_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_explain_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_explain_icon)
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_explain_text = _label(34, HdDuelDeckBoard.DARK_INK)
	_explain_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	column.add_child(_explain_text)
	var more: Label = _label(18, Color("8a6a3c"), _say("ui.continue"))
	more.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	column.add_child(more)
	row.add_child(column)
	_explain = _box(row)
	add_child(_explain)


func _build_end() -> void:
	var column: VBoxContainer = VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	_end_title = _label(56, HdDuelDeckBoard.DARK_INK, _say("end.title"))
	column.add_child(_end_title)
	var card: VBoxContainer = VBoxContainer.new()
	card.add_child(_label(30, HdDuelDeckBoard.DARK_INK, _say("end.chart")))
	_chart = VBoxContainer.new()
	card.add_child(_chart)
	_rules = _label(22, HdDuelDeckBoard.DARK_INK)
	_rules.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	card.add_child(_rules)
	var chart_box: PanelContainer = _box(card)
	chart_box.name = "ChartBox"
	chart_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_end_scroll = ScrollContainer.new()
	_end_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_end_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_end_scroll.add_child(chart_box)
	column.add_child(_end_scroll)
	RivetScroll.attach(_end_scroll, null)  # 翻页铆扣（UI-15，用户 11-21 再定）。
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_start = HdDuelDeckFrame.button(30, "primary")
	_start.text = _say("end.start")
	_start.pressed.connect(func() -> void: ended.emit(0))
	buttons.add_child(_start)
	_again = HdDuelDeckFrame.button(30, "primary")
	_again.text = _say("end.again")
	_again.pressed.connect(func() -> void: ended.emit(1))
	buttons.add_child(_again)
	column.add_child(buttons)
	_end = _box(column)
	_end.mouse_filter = Control.MOUSE_FILTER_STOP
	# 滚轮要落到速查表的滚动区上（_box 把框内控件都设成了不接鼠标）。
	_end_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_end)


func set_frame(origin: Vector2, k: float) -> void:
	_origin = origin
	_k = k
	_layout()


func hide_all() -> void:
	info = {}
	_catching = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for node: Control in [_shade, _bubble, _tail, _bar, _explain, _skip, _end, _versus, _knock]:
		node.hide()
	for node: Label in _names:
		node.hide()
	for ring: Panel in _rings:
		ring.hide()


## 这一步要不要冻住手牌（只讲话、不出牌的步骤）。
func show_step(spec: DeckDuelSpec) -> bool:
	info = spec.tutorial
	if _skip_pending and not info.is_empty():
		_skip_pending = false
		skipped.emit.call_deferred()
	if info.is_empty():
		hide_all()
		return false
	var step: StringName = info.get("step", &"")
	_catching = step in [DeckDuelTutorial.BUBBLE, DeckDuelTutorial.EXPLAIN, DeckDuelTutorial.WRONG]
	if info.get("open_table", false):
		_catching = false
	mouse_filter = Control.MOUSE_FILTER_STOP if _catching else Control.MOUSE_FILTER_IGNORE
	_fill_bar()
	var text: String = info.get("text", "")
	var talking: bool = (
		step in [DeckDuelTutorial.BUBBLE, DeckDuelTutorial.ASK, DeckDuelTutorial.WRONG]
	)
	_bubble_text.text = text
	_bubble_more.text = _say("ui.continue") if _catching else ""
	_bubble_more.visible = _catching
	_bubble.visible = talking and not text.is_empty()
	_explain.visible = step == DeckDuelTutorial.EXPLAIN
	if _explain.visible:
		_explain_text.text = text
		var icon: String = ICONS.get(str(info.get("icon", "")), "")
		_explain_icon.texture = HdDuelDeckArt.tex(icon) if not icon.is_empty() else null
		_explain_icon.visible = _explain_icon.texture != null
	_end.visible = step == DeckDuelTutorial.END
	if _end.visible:
		_fill_end(spec.catalog)
		_start.grab_focus.call_deferred()
	_skip.text = _say("ui.skip")
	_skip.visible = step != DeckDuelTutorial.END
	_bar.show()
	_layout()
	return _catching or _end.visible or step == DeckDuelTutorial.RESULT


## 第 10 课：等玩家自己点开牌表。
func waits_for_table() -> bool:
	return info.get("open_table", false)


## 悬停、选中时出不出说明卡：正式单挑、第 3 课（讲快慢）、第 11 课（放手打）出。
func shows_detail() -> bool:
	return info.is_empty() or info.get("lesson", 0) in DETAIL_LESSONS


## 这一步高亮点名的第一张牌（target 里的 card:<键>）；没有时为空。手牌默认焦点停在它上面（RC-295）。
func focus_key() -> StringName:
	for target: Variant in info.get("target", []):
		var name: String = str(target)
		if name.begins_with("card:"):
			return StringName(name.get_slice(":", 1))
	return &""


## 这张牌、这个圆钮这一手开不开放（引导只开放 allow 里的；正式单挑都开放）。
func allows(key: StringName) -> bool:
	var allow: Array = info.get("allow", [])
	return info.is_empty() or allow.is_empty() or String(key) in allow


## 不能出的牌盖多暗：引导里已有整屏压暗，牌本身只轻压一层，剪影招式仍认得出（主导 11-11 a）。
func lock_dim() -> float:
	return 0.5 if info.is_empty() else 0.15


## 结束页收起手牌（主导 11-12：面板下沿不露半截牌）。
func hides_hand() -> bool:
	return info.get("step", &"") == DeckDuelTutorial.END


## 只讲话的步骤冻住手牌后别压太暗（整屏另有压暗）。
func lighten(items: Array[Control]) -> void:
	for item: Control in items:
		item.modulate = Color(0.85, 0.85, 0.85)


## 结算卡亮出时调用：课名条立刻透明（RC-297：淡出途中会有一两帧叠在结算卡上）。
func give_way() -> void:
	_bar.modulate.a = 0.0


## 讲解条时牌桌留着刚亮的两张牌。
func keeps_plate() -> bool:
	return info.get("step", &"") == DeckDuelTutorial.EXPLAIN


func _process(delta: float) -> void:
	if not info.is_empty() and visible:
		_place_targets()
		# RC-297：一手的结算卡摆在顶部时课名条让位（亮出那帧由 give_way 立刻清掉），结算收起再淡回。
		var target: float = 0.0 if board != null and board.plate.visible else 1.0
		_bar.modulate.a = move_toward(_bar.modulate.a, target, delta * BAR_FADE)


func _gui_input(event: InputEvent) -> void:
	if not _catching:
		return
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_continue()


func _unhandled_input(event: InputEvent) -> void:
	if _catching and event.is_action_pressed(&"ui_accept"):
		get_viewport().set_input_as_handled()
		_continue()


## 点“跳过教学”：在等回答时直接跳过；第 11 课摊牌、洗牌发牌期间（牌桌还没在等回答，点了原先没反应，
## RC-296）先记下，替玩家洗牌并放快发牌，下一次询问一到就答跳过。
func _on_skip() -> void:
	if board != null and not board.waiting and board.dealing:
		_skip_pending = true
		if board.deal_waiting:
			board.start_shuffle()
		board.pool.skip()
		return
	skipped.emit()


## RC-296：点掉后不再挡点击（第 11 课点掉气泡后紧接着摊牌洗牌，全屏引导层仍是 STOP 会吞掉点牌堆的鼠标）。
func _continue() -> void:
	_catching = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	continued.emit()


func _fill_bar() -> void:
	var count: int = info.get("lessons", 0)
	var lesson: int = info.get("lesson", 0)
	var ending: bool = info.get("step", &"") == DeckDuelTutorial.END
	_clear(_dots)
	for index: int in count:
		var dot: TextureRect = TextureRect.new()
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		dot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var on: bool = ending or index + 1 == lesson
		var done: bool = index + 1 < lesson
		var name: String = "on" if on else ("done" if done else "off")
		dot.texture = HdDuelDeckArt.tex("tutorial/lesson_dot_" + name)
		dot.custom_minimum_size = Vector2.ONE * (30.0 if on else 21.0) * _k
		_dots.add_child(dot)
	_dots.add_theme_constant_override(&"separation", roundi(DOT_GAP * _k))
	var title: String = info.get("title", "")
	_bar_title.text = (_say("end.title") if ending else _say("ui.lesson", [str(lesson), title]))


## 结束页的克制速查（B 版）：每张牌一行，“克”“怕”两栏用内容表的克、怕字串，下面四句口诀。
func _fill_end(catalog: DeckDuelCatalog) -> void:
	_clear(_chart)
	_end_scroll.scroll_vertical = 0
	if catalog == null:
		return
	var rows: Variant = catalog.text.get("ui", {})
	var ui: Dictionary = rows if rows is Dictionary else {}
	var counters: Dictionary = ui.get("counters", {})
	var weak: Dictionary = ui.get("weak", {})
	# 与牌表版式乙统一（用户 11-12）：严格网格，表头“克（赢）”“怕（输）”同克怕卡，小签等宽、各行上下对齐。
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override(&"separation", roundi(CHART_GAP * _k))
	var names: Array[String] = [
		catalog.say("ui", "table_move"),
		catalog.say("ui", "table_beats"),
		catalog.say("ui", "table_fears")
	]
	var colors: Array[Color] = [Color("6e5434"), Color("3f5f3a"), Color("7a2a22")]
	var widths: Array[float] = [CHART_ICON.x + CHART_GAP + CHART_NAME, CHART_CELL, CHART_CELL]
	for index: int in 3:
		var label: Label = _label(20, colors[index], names[index])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.custom_minimum_size = Vector2(widths[index], 30) * _k
		head.add_child(label)
	_chart.add_child(head)
	for index: int in CHART_ORDER.size():
		var key: String = CHART_ORDER[index]
		var row: PanelContainer = _chart_row(
			key,
			catalog.card_name(StringName(key)),
			_plain(str(counters.get(key, ""))),
			_plain(str(weak.get(key, ""))),
			index % 2 == 0
		)
		_chart.add_child(row)
	var rules: Array[String] = []
	for index: int in 4:
		rules.append(_say("end.rule.%d" % index))
	_rules.text = "\n".join(rules)


## 速查表一行：牌名，再是“克”“怕”两栏的牌名小签（墨绿、暗红，同单挑详情卡）；隔行垫 chart_row 底色。
func _chart_row(
	key: String, name: String, beats: String, fears: String, shaded: bool
) -> PanelContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", roundi(CHART_GAP * _k))
	var title: Label = _label(28, HdDuelDeckBoard.DARK_INK, name)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.custom_minimum_size = Vector2(CHART_NAME, 48) * _k
	# 招名前的线描牌面小图，与牌表同尺寸（30×42）。
	var icon: TextureRect = TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = CHART_ICON * _k
	icon.texture = (
		HdDuelDeckArt.tex(HdDuelDeckArt.face_path(StringName(key))) if not key.is_empty() else null
	)
	row.add_child(icon)
	row.add_child(title)
	var columns: Array[String] = [beats, fears]
	var tags: Array[String] = ["tag_counter", "tag_weak"]
	for index: int in 2:
		var cell: HBoxContainer = HBoxContainer.new()
		cell.custom_minimum_size = Vector2(CHART_CELL, 48) * _k
		cell.add_theme_constant_override(&"separation", roundi(4 * _k))
		for part: String in columns[index].split("、", false):
			var chip: Label = _label(20, Color("f3e6c8"), part)
			chip.custom_minimum_size = Vector2(CHART_CHIP, 0) * _k
			var flat: StyleBoxFlat = StyleBoxFlat.new()
			flat.bg_color = Color("3f5f3a") if index == 0 else Color("7a2a22")
			flat.set_corner_radius_all(4)
			chip.add_theme_stylebox_override(
				&"normal", HdDuelDeckFrame.cut(tags[index], _k, [8, 2, 8, 2], flat)
			)
			cell.add_child(chip)
		row.add_child(cell)
	var holder: PanelContainer = _box(row)
	# 有底色、无底色两种行的内边距一样，各列才上下对齐。
	var empty: StyleBoxEmpty = StyleBoxEmpty.new()
	empty.content_margin_left = 6 * _k
	empty.content_margin_right = 6 * _k
	empty.content_margin_top = 2 * _k
	empty.content_margin_bottom = 2 * _k
	holder.add_theme_stylebox_override(
		&"panel",
		HdDuelDeckFrame.cut("tutorial/chart_row", _k, [6, 2, 6, 2], empty) if shaded else empty
	)
	return holder


## 克、怕字串去掉括号里的补充说明（速查卡只列牌名）。
static func _plain(text: String) -> String:
	var at: int = text.find("（")
	return text.substr(0, at) if at >= 0 else text


func _layout() -> void:
	if not is_inside_tree():
		return
	var k: float = _k
	(_shade.material as ShaderMaterial).set_shader_parameter(&"size", size)
	_bubble.add_theme_stylebox_override(
		&"panel",
		HdDuelDeckFrame.cut("tutorial/bubble", k, [28, 22, 28, 14], HdDuelDeckFrame.paper(12))
	)
	_bar.add_theme_stylebox_override(
		&"panel",
		HdDuelDeckFrame.cut("tutorial/lesson_bar", k, [24, 4, 24, 4], HdDuelDeckFrame.wood(4))
	)
	_explain.add_theme_stylebox_override(
		&"panel",
		HdDuelDeckFrame.cut("tutorial/result_bar", k, [26, 18, 26, 12], HdDuelDeckFrame.paper(12))
	)
	_end.add_theme_stylebox_override(&"panel", _end_style(k))
	var chart: PanelContainer = _end.find_child("ChartBox", true, false) as PanelContainer
	if chart != null:
		chart.add_theme_stylebox_override(
			&"panel",
			HdDuelDeckFrame.cut(
				"table_panel", k, [44, 40, 44, 40], HdDuelDeckFrame.paper(20), 0.0, 0.8
			)
		)
	var sign: StyleBox = HdDuelDeckFrame.cut(
		"tutorial/skip_sign", k, [20, 4, 20, 4], HdDuelDeckFrame.wood(4)
	)
	for state: StringName in [&"normal", &"hover", &"focus", &"pressed"]:
		_skip.add_theme_stylebox_override(state, sign)
	for state: StringName in [
		&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"
	]:
		_skip.add_theme_color_override(state, Color("f3e6c8"))
	var ring_style: StyleBox = HdDuelDeckFrame.cut(
		"tutorial/highlight_ring", k, [0, 0, 0, 0], StyleBoxEmpty.new()
	)
	for ring: Panel in _rings:
		ring.add_theme_stylebox_override(&"panel", ring_style)
	_scale_fonts(self)
	for button: Button in [_skip, _start, _again]:
		var points: float = button.get_meta(&"pt", 26.0)
		button.add_theme_font_size_override(&"font_size", maxi(16, roundi(points * k)))
	_start.custom_minimum_size = Vector2(240, 64) * k
	_again.custom_minimum_size = Vector2(240, 64) * k
	_explain_icon.custom_minimum_size = Vector2(85, 85) * HdDuelDeckArt.DESIGN_RATIO * k
	_place(_bar, BAR)
	_place(_skip, SKIP)
	_place(_explain, EXPLAIN)
	_fit_explain()
	_place(_end, END)
	_place_targets()


## 讲解条按文字自然宽度撑开（单行）；伸出牌桌右缘时改在剩余宽度内折行（规划 C3），放得下不动。
func _fit_explain() -> void:
	TextFit.release(_explain_text)
	var right: float = _origin.x + (HdDuelDeckBoard.DESIGN.x - EXPLAIN_EDGE) * _k
	var room: float = right - _explain.position.x
	# 容器的最小宽缓存要到下一帧才跟着标签更新，这里直接按各部件现算（标签自己的最小宽是当场排版的）。
	var row: HBoxContainer = _explain.get_child(0) as HBoxContainer
	var column: Control = row.get_child(1) as Control
	var need: float = _explain.get_theme_stylebox(&"panel").get_minimum_size().x
	var need_text: float = 0.0
	for line: Node in column.get_children():
		need_text = maxf(need_text, (line as Label).get_minimum_size().x)
	need += need_text
	if _explain_icon.visible:
		need += _explain_icon.custom_minimum_size.x + row.get_theme_constant(&"separation")
	if need > room:
		TextFit.apply(_explain_text, TextFit.Mode.WRAP)
		# 改成折行后容器的最小宽同样要到帧末才更新，现在设宽会被旧的最小宽撑回去；排在它后面再设。
		_narrow_explain.call_deferred(room)


func _narrow_explain(room: float) -> void:
	if _explain_text.autowrap_mode != TextServer.AUTOWRAP_OFF:
		_explain.size = Vector2(room, 0.0)


## 高亮圈、压暗留空与气泡位置跟着目标走（牌会抬起、托盘会滑动，每帧重算）。
func _place_targets() -> void:
	var rects: Array[Rect2] = []
	if board != null:
		for target: Variant in info.get("target", []):
			var rect: Rect2 = _rect_of(str(target))
			if rect.has_area():
				rects.append(rect.grow(HOLE_PAD * _k))
	if _end.visible:
		# 结束页外圈金光（原型第 12 帧），只描边不压暗。
		rects = [_end.get_global_rect().grow(6 * _k)]
	var shown: int = mini(rects.size(), MAX_HOLES)
	var holes: PackedVector4Array = PackedVector4Array()
	for index: int in MAX_HOLES:
		var ring: Panel = _rings[index]
		ring.visible = index < shown
		if index < shown:
			var rect: Rect2 = rects[index]
			ring.position = rect.position
			ring.size = rect.size
			holes.append(Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
		else:
			holes.append(Vector4.ZERO)
	var material: ShaderMaterial = _shade.material as ShaderMaterial
	material.set_shader_parameter(&"holes", holes)
	material.set_shader_parameter(&"count", shown)
	material.set_shader_parameter(&"radius", HOLE_RADIUS * _k)
	material.set_shader_parameter(&"dim", DIM)
	material.set_shader_parameter(&"size", size)
	_shade.visible = shown > 0 and not _end.visible
	_place_bubble(rects[0] if not rects.is_empty() else Rect2())
	_place_pair()


## 气泡摆在人物以外的空当：目标在下半屏（手牌、圆钮）时放左侧木桶区；在上半屏时放目标左边，放不下放右边，再放不下放正下方；
## 尾巴指向目标。
func _place_bubble(target: Rect2) -> void:
	if not _bubble.visible:
		_tail.hide()
		return
	var width: float = BUBBLE_WIDTH * _k
	_bubble.size = Vector2(width, 0)
	_bubble.reset_size()
	_bubble.size.x = maxf(width, _bubble.get_combined_minimum_size().x)
	var box: Vector2 = _bubble.size
	var spot: Vector2 = _origin + BUBBLE_LEFT * _k
	if target.has_area() and target.get_center().y < _origin.y + 540 * _k:
		# 上半屏的目标：左边放得下就放左边（不压人物），否则放在正下方。
		spot = Vector2(
			target.position.x - box.x - TAIL_MAX * _k, target.get_center().y - box.y * 0.5
		)
		if spot.x < _origin.x + 16 * _k:
			spot.x = target.end.x + TAIL_MAX * 0.6 * _k
		if spot.x + box.x > _origin.x + (1920 - 16) * _k:
			spot = Vector2(target.get_center().x - box.x * 0.5, target.end.y + TAIL_MAX * _k)
	var screen: Rect2 = Rect2(_origin, Vector2(1920, 1080) * _k)
	spot.x = clampf(spot.x, screen.position.x + 16 * _k, screen.end.x - box.x - 16 * _k)
	spot.y = clampf(spot.y, screen.position.y + 180 * _k, screen.end.y - box.y - 16 * _k)
	_bubble.position = spot
	_tail.visible = target.has_area()
	if not _tail.visible:
		return
	# 尾巴从气泡边上离目标最近的点伸出，转向目标中心，长度不超过 56（设计）。
	var bubble_rect: Rect2 = Rect2(spot, box)
	var aim: Vector2 = target.get_center()
	var from: Vector2 = Vector2(
		clampf(aim.x, bubble_rect.position.x + 40 * _k, bubble_rect.end.x - 40 * _k),
		clampf(aim.y, bubble_rect.position.y + 30 * _k, bubble_rect.end.y - 30 * _k)
	)
	var tail_size: Vector2 = Vector2(64, 80) * HdDuelDeckArt.DESIGN_RATIO * _k
	tail_size.y = minf(tail_size.y, TAIL_MAX * _k)
	_tail.size = tail_size
	_tail.pivot_offset = Vector2(tail_size.x * 0.5, 0)
	_tail.position = from - Vector2(tail_size.x * 0.5, 0)
	_tail.rotation = (aim - from).angle() - PI * 0.5


## 结束页底板：切图 README 定 parchment/panel（九宫边距 128），取不到时退回羊皮纸占位。
static func _end_style(k: float) -> StyleBox:
	var panel: Texture2D = HdDuelDeckArt.png(END_PANEL)
	if panel == null:
		return HdDuelDeckFrame.paper(28)
	var style: HdDuelDeckNine = HdDuelDeckNine.new()
	style.texture = panel
	style.margins = [128, 128, 128, 128]
	style.scale = 0.6 * k
	for side: Side in [SIDE_LEFT, SIDE_RIGHT]:
		style.set_content_margin(side, 64 * k)
	style.set_content_margin(SIDE_TOP, 48 * k)
	style.set_content_margin(SIDE_BOTTOM, 56 * k)
	return style


## 高亮目标的屏幕矩形（见 DeckDuelTutorial.step_info）；找不到时为空矩形。选中了目标牌时改圈“出牌”钮。
func _rect_of(target: String) -> Rect2:
	var hand: HdDuelDeckHand = board.hand
	var found: Control = null
	var parts: Dictionary = {
		"tug": &"_tug", "tell": &"_tell", "distance": &"_status", "momentum": &"_status"
	}
	parts["table"] = &"_table"
	if parts.has(target):
		var member: StringName = parts[target]
		var node: Variant = board.get(member)
		found = node if node is Control else null
	elif target == "table_button":
		found = hand.table_button
	elif target == "table_fly":
		# 牌表旁的克怕卡（版式乙），和牌表一起留亮。
		var table: Variant = board.get(&"_table")
		if table is HdDuelDeckTable:
			var sheet: HdDuelDeckTable = table
			found = sheet.fly_panel()
	elif target == "rail":
		var tug: Variant = board.get(&"_tug")
		if not tug is Control:
			return Rect2()
		var tug_node: Control = tug
		var bar: Rect2 = tug_node.get_global_rect()
		return Rect2(bar.end.x - bar.size.y, bar.position.y, bar.size.y, bar.size.y)
	var spot: String = target.get_slice(":", 1)
	for item: Control in hand.items:
		var key: Variant = (
			item.get(&"key") if item is HdDuelDeckCard else item.get_meta(&"spot", "")
		)
		if target.contains(":") and str(key) == spot:
			found = item
	if found != null and hand.selected >= 0 and found == hand.items[hand.selected]:
		found = hand.confirm_button
	return found.get_global_rect() if found != null and found.is_visible_in_tree() else Rect2()


## 讲解条时两张亮牌：若这一手已按 RC-096 挪到两侧（board.aside.on），讲解停留期间继续留在屏幕左右两边、不回台中挡人；
## 其余情况照原型放大居中、中间“对”、上方写“你”和对手名字，输的那张不压暗。
func _place_pair() -> void:
	var showing: bool = keeps_plate() and board != null
	var held: Variant = board.get(&"_slots") if board != null else []
	var slots: Array = held if held is Array else []
	var first: Variant = slots[0] if slots.size() == 2 else null
	var first_card: HdDuelDeckCard = first if first is HdDuelDeckCard else null
	showing = showing and first_card != null and first_card.visible
	var keep_aside: bool = showing and board.aside.on
	_versus.visible = showing and not keep_aside
	_knock.visible = showing and info.get("knock", false)
	for label: Label in _names:
		label.visible = showing
	if not showing:
		return
	var names: Array[String] = board.frame.fighter_names()
	var spots: Array[Vector2] = [PAIR_LEFT, PAIR_RIGHT]
	for index: int in 2:
		var slot: HdDuelDeckCard = slots[index]
		if keep_aside:
			slot.position = board.aside.position(board, index)
			slot.size = board.aside.size() * _k
		else:
			slot.position = _origin + spots[index] * _k
			slot.size = PAIR_CARD * _k
		slot.set_who("")
		if slot.outcome < 0:
			slot.outcome = 0
			slot.queue_redraw()
		var name: Label = _names[index]
		name.text = _say("ui.you") if index == 0 else (names[1] if names.size() > 1 else "")
		name.position = slot.position + Vector2(0, -44 * _k)
		name.size = Vector2(slot.size.x, 40 * _k)
	var middle: float = (PAIR_LEFT.x + PAIR_CARD.x + PAIR_RIGHT.x) * 0.5
	_versus.position = _origin + Vector2(middle - 40, PAIR_LEFT.y + PAIR_CARD.y * 0.5 - 30) * _k
	_versus.size = Vector2(80, 60) * _k
	var flat: StyleBoxFlat = StyleBoxFlat.new()
	flat.bg_color = Color("9e2b25")
	flat.set_corner_radius_all(6)
	_knock.add_theme_stylebox_override(
		&"normal", HdDuelDeckFrame.cut("tag_reach", _k, [14, 4, 14, 4], flat)
	)
	_knock.reset_size()
	if keep_aside:
		var right_slot: HdDuelDeckCard = slots[1]
		_knock.position = Vector2(
			right_slot.position.x - _knock.size.x - 12 * _k, right_slot.position.y
		)
	else:
		_knock.position = _origin + (PAIR_RIGHT + Vector2(PAIR_CARD.x + 12, 0)) * _k


func _place(control: Control, rect: Rect2) -> void:
	control.position = _origin + rect.position * _k
	control.size = rect.size * _k


func _scale_fonts(node: Node) -> void:
	for child: Node in node.get_children():
		var label: Label = child as Label
		if label != null and label.has_meta(&"pt"):
			var points: float = label.get_meta(&"pt")
			label.add_theme_font_size_override(&"font_size", maxi(16, roundi(points * _k)))
		_scale_fonts(child)


static func _say(key: String, arguments: Array = []) -> String:
	return DeckDuelCatalog.line_of(KEY + key, arguments)


static func _label(points: float, color: Color, text: String = "") -> Label:
	var label: Label = Label.new()
	label.text = text
	label.set_meta(&"pt", points)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override(&"font_color", color)
	return label


static func _box(content: Control) -> PanelContainer:
	var holder: PanelContainer = PanelContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(content)
	_see_through(content)
	return holder


## 框里的排版容器默认 PASS，会接住点击再冒泡给引导层，压在牌上时下面的牌点不到
## （第 2 课气泡盖住劈砍牌中心，RCW-0170 同类卡点）；除按钮外都不接鼠标。
static func _see_through(node: Node) -> void:
	if node is BaseButton:
		return
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children():
		_see_through(child)


static func _clear(box: Node) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()
