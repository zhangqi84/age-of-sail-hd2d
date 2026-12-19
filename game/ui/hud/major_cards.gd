# 甲级大事卡（用户 2026-11-03 定稿“甲 羊皮纸文书”；演出规格 art_source/ui/hd2d/notice_card/README.md 第〇节）：
# 打断式的大事（授爵、海战胜利、伙伴加入、俘获敌船）弹在画面正中：底图压暗，卡后一圈金色光芒慢转，
# 卡上方宋体大标题；卡从 0.6 倍弹入（0.35 秒 ease-out-back），右下“点击或按任意键继续”配上下浮动的小三角。
# 点击、任意键或手柄确认关闭（0.2 秒淡出）；弹出期间暂停航行与战斗输入；多件排队，一张关了再弹下一张。
# 对话、菜单在场时先等。卡片样子由 MajorCardPainter 画，内容由 MajorFeed 拼。原版这些结果只在对话里写一行。
class_name MajorCards
extends CanvasLayer

const LAYER: int = 20
const DIM: Color = Color(10 / 255.0, 8 / 255.0, 6 / 255.0, 0.59)
## 1920 像素：光芒直径、每圈秒数、柔光不透明度。
const RAYS: float = 1400.0
const RAYS_TURN: float = 40.0
const GLOW: float = 0.24
## 大标题：宋体 64，金色，2 像素深棕描边。
const HEADLINE_SIZE: float = 64.0
const HEADLINE_INK: Color = Color("f6d682")
const HEADLINE_EDGE: Color = Color("3b2416")
## 继续提示：黑体 22，暗底上的浅棕；离右下角的距离。
const HINT_SIZE: float = 22.0
const HINT_INK: Color = Color("968a74")
const HINT_MARGIN: Vector2 = Vector2(48, 44)
const POP_FROM: float = 0.6
const POP_TIME: float = 0.35
const FADE_OUT: float = 0.2
## 对话、菜单、剧情都收起后再等这么久才弹（换页、接续对话的空档不算空闲）。
const SETTLE: float = 0.3
## 底图模糊：屏幕纹理取第几级 mipmap（1920 下约 8 像素模糊）。
const BLUR_LOD: float = 3.0
const BACKDROP_SHADER: String = """
shader_type canvas_item;
uniform sampler2D screen: hint_screen_texture, filter_linear_mipmap;
uniform vec4 dim: source_color;
uniform float lod = 3.0;
void fragment() {
	vec3 base = textureLod(screen, SCREEN_UV, lod).rgb;
	COLOR = vec4(mix(base, dim.rgb, dim.a), 1.0);
}
"""

## 演出时长倍率；0 表示立即到位（测试与截图）。
var time_scale: float = 1.0
## 为 true 时先不弹（组合根注入：对话框、菜单在场）。
var blocked: Callable = func() -> bool: return false
## 弹出与关闭时暂停、恢复航行与战斗输入（组合根注入 GameUiCoordinator._pause_travel）。
var pause: Callable = func(_paused: bool) -> void: pass
## 继续提示的文字（组合根注入 GameUi.label）。
var hint_text: Callable = func() -> String: return ""
## 弹出前刷新卡片内容的可选钩子（RCW-0275：剧情领船卡在展示瞬间按最新实船属性重算）。
var prepare: Callable
## 当前这张的内容；没有时为空。
var showing: Dictionary = {}
var overlay: Control
var backdrop: ColorRect
var card: Control
var _fx: Control
var _glow: GradientTexture2D
var _queue: Array[Dictionary] = []
var _art: ArtResolver
var _time: float = 0.0
## 连续空闲（blocked 为假）了多久。
var _idle: float = 0.0
var _pop: float = 1.0
var _fade: float = 1.0
var _tween: Tween


func _init() -> void:
	layer = LAYER
	overlay = Control.new()
	overlay.name = "MajorCard"
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.gui_input.connect(_overlay_input)
	overlay.hide()
	add_child(overlay)
	backdrop = ColorRect.new()
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shader: Shader = Shader.new()
	shader.code = BACKDROP_SHADER
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("dim", DIM)
	material.set_shader_parameter("lod", BLUR_LOD)
	backdrop.material = material
	overlay.add_child(backdrop)
	_fx = Control.new()
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx.draw.connect(_draw_fx)
	overlay.add_child(_fx)
	card = Control.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.draw.connect(_draw_card)
	overlay.add_child(card)
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, Color(HEADLINE_INK, GLOW))
	gradient.set_color(1, Color(HEADLINE_INK, 0.0))
	_glow = GradientTexture2D.new()
	_glow.gradient = gradient
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(0.5, 0.0)
	_glow.width = 256
	_glow.height = 256


func set_art(art: ArtResolver) -> void:
	_art = art


func push(content: Dictionary) -> void:
	if content.is_empty():
		return
	_queue.append(content)
	_next()


func pending() -> int:
	return _queue.size()


## 会话切换（读档、开新局、回标题）时清空排队旧卡并解除当前展示与暂停，避免跨档误弹（RCW-0275）。
func clear() -> void:
	_queue.clear()
	_idle = 0.0
	if _tween != null and _tween.is_valid():
		_tween.kill()
		_tween = null
	_fade = 1.0
	_pop = 1.0
	if not showing.is_empty():
		showing = {}
		overlay.hide()
		pause.call(false)


func _process(delta: float) -> void:
	if showing.is_empty():
		_idle = 0.0 if blocked.is_valid() and blocked.call() else _idle + delta
		_next()
		return
	_time += delta
	_place()
	_fx.queue_redraw()
	card.queue_redraw()


func _next() -> void:
	if not showing.is_empty() or _queue.is_empty() or not is_inside_tree():
		return
	if blocked.is_valid() and blocked.call():
		_idle = 0.0
		return
	if time_scale > 0.0 and _idle < SETTLE:
		return
	var next_card: Dictionary = {}
	while not _queue.is_empty():
		var candidate: Dictionary = _queue.pop_front()
		if prepare.is_valid():
			var refreshed: Variant = prepare.call(candidate)
			if refreshed is Dictionary:
				candidate = refreshed
		if not candidate.is_empty():
			next_card = candidate
			break
	if next_card.is_empty():
		return
	showing = next_card
	_time = 0.0
	overlay.show()
	overlay.modulate.a = 1.0
	pause.call(true)
	_place()
	if time_scale <= 0.0:
		_set_pop(1.0)
		return
	_set_pop(0.0)
	_tween = create_tween()
	_tween.tween_method(_set_pop, 0.0, 1.0, POP_TIME)
	_tween.tween_callback(func() -> void: _tween = null)


## 关掉当前这张（淡出后弹下一张）。
func dismiss() -> void:
	if showing.is_empty() or _fade < 1.0:
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if time_scale <= 0.0 or not is_inside_tree():
		_finish()
		return
	_fade = 0.0
	_tween = create_tween()
	_tween.tween_property(overlay, "modulate:a", 0.0, FADE_OUT)
	_tween.tween_callback(_finish)


func _finish() -> void:
	_tween = null
	_fade = 1.0
	showing = {}
	overlay.hide()
	pause.call(false)
	_next()


func _set_pop(value: float) -> void:
	_pop = value
	_place()
	_fx.queue_redraw()


func _overlay_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		overlay.accept_event()
		dismiss()


## 任意键或手柄键关闭；弹出期间吃掉所有按键，不漏给下面的画面（淡出时不再吃）。
func _input(event: InputEvent) -> void:
	if showing.is_empty() or _fade < 1.0:
		return
	var pressed: bool = (
		(event is InputEventKey and (event as InputEventKey).pressed)
		or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed)
	)
	if pressed and not event.is_echo():
		dismiss()
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventAction:
		get_viewport().set_input_as_handled()


func _k() -> float:
	return scale_k()


## 大事卡的缩放（按界面倍率）。
static func scale_k() -> float:
	return UiScale.factor / 1.5


func _spec() -> Dictionary:
	var kind: String = showing.get("kind", "frame")
	var spec: Dictionary = MajorCardPainter.KINDS[kind]
	return spec


## 卡片按 1920 设计坐标水平居中、卡中心 y 照规格；弹入时以卡中心缩放。
func _place() -> void:
	if showing.is_empty():
		return
	var k: float = _k()
	var view: Vector2 = get_viewport().get_visible_rect().size
	var kind: String = showing.get("kind", "frame")
	var size: Vector2 = MajorCardPainter.card_size(kind, k)
	var center_y: float = MajorCardPainter._f(_spec(), "center") * k
	card.size = size
	card.pivot_offset = size * 0.5
	card.position = Vector2((view.x - size.x) * 0.5, center_y - size.y * 0.5)
	var eased: float = Tween.interpolate_value(
		POP_FROM, 1.0 - POP_FROM, _pop, 1.0, Tween.TRANS_BACK, Tween.EASE_OUT
	)
	card.scale = Vector2.ONE * eased


## 卡后柔光与慢转的光芒，卡上方的大标题，右下的继续提示（压暗与模糊由 backdrop 着色器做）。
func _draw_fx() -> void:
	if showing.is_empty():
		return
	var view: Vector2 = _fx.size
	var k: float = _k()
	var center: Vector2 = card.position + card.size * 0.5
	var appear: float = clampf(_pop, 0.0, 1.0)
	var side: float = RAYS * k
	var square: Rect2 = Rect2(-Vector2.ONE * side * 0.5, Vector2.ONE * side)
	_fx.draw_texture_rect(
		_glow, Rect2(center + square.position, square.size), false, Color(1, 1, 1, appear)
	)
	var rays: Texture2D = UiSkinHd.texture(_art, "notice.major.rays") if _art != null else null
	if rays != null:
		_fx.draw_set_transform(center, TAU * _time / RAYS_TURN, Vector2.ONE)
		_fx.draw_texture_rect(rays, square, false, Color(1, 1, 1, appear))
		_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_headline(view, k, appear)
	_hint(view, k)


## 大事卡标题在缩放 k 下的字号与字宽（C3 量宽用例与绘制共用）。
static func headline_px(k: float) -> int:
	return maxi(1, roundi(HEADLINE_SIZE * k))


static func headline_width(text: String, k: float) -> float:
	var font: Font = UiSkinHd.serif(true)
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, headline_px(k)).x


func _headline(view: Vector2, k: float, appear: float) -> void:
	var font: Font = UiSkinHd.serif(true)
	var text: String = showing.get("headline", "")
	var px: int = headline_px(k)
	var wide: float = headline_width(text, k)
	var y: float = MajorCardPainter._f(_spec(), "headline") * k
	var middle: float = (font.get_ascent(px) - font.get_descent(px)) * 0.5
	var at: Vector2 = Vector2((view.x - wide) * 0.5, y + middle)
	var shade: Color = Color(0, 0, 0, 0.5 * appear)
	_fx.draw_string(font, at + Vector2(0, 4) * k, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, shade)
	_fx.draw_string_outline(
		font,
		at,
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		px,
		maxi(2, roundi(4 * k)),
		Color(HEADLINE_EDGE, appear)
	)
	_fx.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(HEADLINE_INK, appear))


func _hint(view: Vector2, k: float) -> void:
	var text: String = hint_text.call()
	if text.is_empty():
		return
	var font: Font = UiSkinHd.font()
	var px: int = maxi(1, roundi(HINT_SIZE * k))
	var wide: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var base: Vector2 = view - HINT_MARGIN * k
	_fx.draw_string(
		font, Vector2(base.x - wide, base.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, HINT_INK
	)
	var bob: float = sin(_time * TAU / 1.2) * 3.0 * k
	var tip: Vector2 = Vector2(base.x + 14 * k, base.y - px * 0.3 + bob)
	var half: float = 6.0 * k
	var triangle: PackedVector2Array = [
		tip + Vector2(-half, -half), tip + Vector2(half, -half), tip + Vector2(0, half * 0.6)
	]
	_fx.draw_colored_polygon(triangle, HEADLINE_INK)


func _draw_card() -> void:
	if showing.is_empty():
		return
	MajorCardPainter.paint(card, showing, _art)
