# 新游戏开场章题卡（A4④，定稿帧 新-09，用户 2026-11-14 选 B）：点“出航”后盖住加载过程，
# 主角油画轻度模糊压暗作底，居中两道金线之间写“年份 · 出发港”、主角全名和一句短引子；
# 左下提示“进港”，右下在港口还没搭好时写“准备出航…”。
# 至少停 HOLD 秒且港口舞台就绪才收起；按确认键、点鼠标可提前收（舞台没就绪时记下，就绪即收）。
# 无界面运行不亮出。只读状态取数，不动规则层；没有专属油画的主角（扩展包）只有深色底。
class_name OpeningChapterCard
extends Control

signal closed

## 1920×1080 设计值。
const DESIGN: Vector2 = Vector2(1920, 1080)
const RULE_X: Vector2 = Vector2(580, 1340)
const RULE_Y: Array[float] = [417.0, 663.0]
const HEADING: Rect2 = Rect2(360, 440, 1200, 56)
const NAME: Rect2 = Rect2(260, 498, 1400, 92)
const LEAD: Rect2 = Rect2(360, 592, 1200, 52)
const WAIT: Rect2 = Rect2(1420, 1016, 460, 48)
const GOLD: Color = Color("d9b566")
const NAME_INK: Color = Color("f2dfae")
const LEAD_INK: Color = Color("cdbb98")
const HOLD: float = 2.0
const FADE_IN: float = 0.3
const FADE_OUT: float = 0.45
const LARGE_ART_HEIGHT: float = 1200.0

## 无界面运行（自动化用例、场景回放）不亮出章题卡：它在场时会吃掉按键，脚本紧接着发的输入不能被它拦住。
var instant: bool = DisplayServer.get_name() == "headless"
var _art: ArtResolver
var _scale: float = 1.0
var _origin: Vector2 = Vector2.ZERO
var _shown: float = 0.0
var _stage_ready: bool = false
var _skip: bool = false
var _closing: bool = false
var _backdrop: ColorRect
var _picture: TextureRect
var _rules: Control
var _heading: Label
var _name: Label
var _lead: Label
var _wait: Label
var _hints: HdKeyHints


func _init() -> void:
	name = "OpeningChapterCard"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.03, 0.04, 0.06)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var blur: ShaderMaterial = ShaderMaterial.new()
	blur.shader = preload("res://game/ui/hero/opening_chapter.gdshader")
	_picture.material = blur
	add_child(_picture)
	_rules = Control.new()
	_rules.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rules.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rules.draw.connect(_draw_rules)
	add_child(_rules)
	_heading = _label()
	_name = _label()
	_lead = _label()
	_wait = _label()
	_wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hints = HdKeyHints.new()
	_hints.min_width = 0.0
	_hints.steady = true
	_hints.follows_input = true
	add_child(_hints)
	hide()
	set_process(false)


func _ready() -> void:
	UiScale.listen(_layout)


func set_art(art: ArtResolver) -> void:
	_art = art
	_hints.set_art(art)


## 章题卡要写的内容：只读当前状态。没有玩家主角时返回空表（不显示）。
static func contents(session: GameSession, label: Callable) -> Dictionary:
	if session == null or session.ctx == null or session.ctx.state == null:
		return {}
	var state: GameState = session.ctx.state
	if state.player == null or state.person(state.player.hero_id) == null:
		return {}
	var hero_id: int = state.player.hero_id
	var profile: HeroProfile = HeroProfile.read(state, 0, hero_id, label)
	var date: GameDate = GameDate.for_display(state.calendar)
	var lead: String = ""
	if not profile.key.is_empty():
		lead = label.call(TextRef.ui("new_game.chapter.lead." + profile.key))
	return {
		"key": profile.key,
		"heading": label.call(TextRef.ui("new_game.chapter.heading", [date.year, profile.port])),
		"name": profile.full_name,
		"lead": lead,
		"wait": label.call(TextRef.ui("startup.setting_sail")),
		"enter": label.call(TextRef.ui("new_game.chapter.enter")),
	}


## 亮出章题卡。shown 为 contents 的结果；空表不显示。
func open(shown: Dictionary) -> void:
	if shown.is_empty() or instant:
		return
	_heading.text = str(shown.get("heading", ""))
	_name.text = str(shown.get("name", ""))
	_lead.text = str(shown.get("lead", ""))
	_wait.text = str(shown.get("wait", ""))
	_picture.texture = _illustration(str(shown.get("key", "")))
	_picture.visible = _picture.texture != null
	var enter: String = str(shown.get("enter", ""))
	var keys: Array = [["enter", "Enter", enter]]
	_hints.show_hints({&"mouse": keys, &"keyboard": keys, &"controller": [["a", "A", enter]]})
	_shown = 0.0
	_stage_ready = false
	_skip = false
	_closing = false
	_wait.show()
	modulate.a = 1.0
	show()
	_layout()
	set_process(true)


## 港口舞台已就绪：收起“准备出航…”，停够时间（或玩家已按键）就淡出。
func stage_ready() -> void:
	_stage_ready = true
	_wait.hide()


func is_open() -> bool:
	return visible


func _process(delta: float) -> void:
	if not visible:
		return
	if _closing:
		modulate.a = maxf(0.0, modulate.a - delta / FADE_OUT)
		if modulate.a <= 0.0:
			hide()
			set_process(false)
			_clear()
			closed.emit()
		return
	_shown += delta
	if _stage_ready and (_skip or _shown >= HOLD):
		_closing = true


## RC-445（主导 12-02 选 B）：收卡后清空文字与立绘并重绘。开局时 LoadingPulse 的 force_draw 抢在下一帧重绘前
## 画出章题卡，show() 当场生效而新内容还没进渲染服务器；不清的话换局后会先露出上一局的主角。
## 清掉后与进程里第一次开局一样（那时卡上也没有旧绘制）。
func _clear() -> void:
	for label: Label in [_heading, _name, _lead]:
		label.text = ""
		label.queue_redraw()
	_picture.texture = null
	_picture.queue_redraw()


## 章题卡在场时吃掉按键与点击，不漏给底下刚搭好的港口；确认键、鼠标左键、触屏记为“提前进港”。
func _input(event: InputEvent) -> void:
	if not visible or event is InputEventMouseMotion:
		return
	get_viewport().set_input_as_handled()
	var click: InputEventMouseButton = event as InputEventMouseButton
	var touch: InputEventScreenTouch = event as InputEventScreenTouch
	if (
		GameInputActions.pressed(event, &"app_confirm")
		or (click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT)
		or (touch != null and touch.pressed)
	):
		_skip = true


func _draw_rules() -> void:
	var width: float = maxf(1.0, roundf(2.0 * _scale))
	for y: float in RULE_Y:
		var at: float = _origin.y + y * _scale
		var left: float = _origin.x + RULE_X.x * _scale
		var right: float = _origin.x + RULE_X.y * _scale
		var middle: float = (left + right) * 0.5
		var gap: float = 16.0 * _scale
		_rules.draw_line(Vector2(left, at), Vector2(middle - gap, at), GOLD, width, true)
		_rules.draw_line(Vector2(middle + gap, at), Vector2(right, at), GOLD, width, true)
		var half: Vector2 = Vector2(10, 6) * _scale
		(
			_rules
			. draw_colored_polygon(
				[
					Vector2(middle - half.x, at),
					Vector2(middle, at - half.y),
					Vector2(middle + half.x, at),
					Vector2(middle, at + half.y),
				],
				GOLD
			)
		)


func _layout() -> void:
	if not visible:
		return
	var viewport: Vector2 = get_viewport_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	_scale = minf(safe.size.x / DESIGN.x, safe.size.y / DESIGN.y)
	_origin = safe.position + (safe.size - DESIGN * _scale) * 0.5
	_place(_heading, HEADING, 32, GOLD, false)
	_place(_name, NAME, 68, NAME_INK, true)
	_place(_lead, LEAD, 28, LEAD_INK, false)
	_place(_wait, WAIT, 24, LEAD_INK, false)
	_hints.fit_left(safe, _scale, safe.position.x + 40.0 * _scale)
	_rules.queue_redraw()


func _place(label: Label, rect: Rect2, design: int, color: Color, bold: bool) -> void:
	label.position = _origin + rect.position * _scale
	label.size = rect.size * _scale
	var pixels: int = TextFit.font_size(design, _scale)
	label.add_theme_font_override(&"font", UiSkinHd.font(bold))
	label.add_theme_font_size_override(&"font_size", pixels)
	label.add_theme_color_override(&"font_color", color)
	label.set_meta(&"ui_logical_font", pixels / UiScale.factor)


func _illustration(key: String) -> Texture2D:
	if key.is_empty() or _art == null:
		return null
	var id: String = "title:hero_" + key
	if get_viewport_rect().size.y >= LARGE_ART_HEIGHT:
		var large: Texture2D = _art.resolve(StringName(id + ":2560"), &"shared") as Texture2D
		if large != null:
			return large
	return _art.resolve(StringName(id), &"shared") as Texture2D


func _label() -> Label:
	var label: Label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.6))
	add_child(label)
	return label
