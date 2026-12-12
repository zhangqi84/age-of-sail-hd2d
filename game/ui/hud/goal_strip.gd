# 开局引导乙（用户 10-26 选定）：城市顶栏下方左侧的“目标”条，按剧情阶段显示下一步（OpeningGoal）。
# 不抢焦点；点击打开本主角介绍卡（#667 评审，主导 10-27 定）。没有目标（含第一次出港之后）时隐藏。
# A2 城市 01、19（用户 2026-11-11 批准还原计划）：有 goal.strip 切图时换羊皮纸条，左端红火漆，深墨字一行；
# 目标换了时双行：上行旧目标划红线淡出，下行新目标，火漆发光，数秒后收回单行。
# 羊皮纸条上不写第二行提示（定稿帧只一行），提示改作悬停说明；没有切图时沿用两行深底条。
# RC-399（主导 11-26）：第一行是剧情下一站、身上又有委托时，委托写在第二行（sub）；定稿帧没画两行，
# 照主导意见沿用同一字样叠一行、用现成的双行切图，不新造部件。两行时目标更新只做滑入与火漆发光，不留划线旧目标。
class_name GoalStrip
extends PanelContainer

## 点击目标条：宿主打开本主角的介绍卡。
signal pressed

## 1920×1080 设计稿：顶栏下方 12px、左缘与顶栏对齐，最宽 760；两行。
const AREA: Rect2 = Rect2(16, 100, 760, 84)
## 羊皮纸条（1920 像素）：单行高、双行高、字左让（火漆位）、右内边距、字号。
## 11-21 美术重抠：条高与切图一致（单 398×64、双 439×104），九宫 80/16/24/16，左端火漆烘在切图里；
## 条高不等于切图高时中段纵向拉伸，火漆被拉成椭圆，所以条高取切图原高、切图先按倍率缩放。
const PAPER_SINGLE: float = 64.0
const PAPER_DOUBLE: float = 104.0
const PAPER_MARGINS: Array[float] = [80.0, 16.0, 24.0, 16.0]
const PAPER_LEAD: float = 84.0
const PAPER_RIGHT: float = 28.0
const PAPER_SIZE: int = 26
## 火漆（seal.anchor 64×65，与切图里烘的火漆同一枚）：圆心距条左缘（1920 像素），发光时盖在切图火漆上。
const SEAL_X: float = 32.0
## 旧目标划线色、更新后停留秒数、淡出秒数、火漆发光秒数。
const STRIKE: Color = Color8(178, 40, 40)
const HOLD: float = 4.0
const FADE: float = 0.6
const GLOW: float = 1.2
## A2 第 19 帧“新目标滑入”（主导 11-19 记，归线 1）：新目标一行从右侧 SLIDE_PX（1920 像素）处滑到原位并淡入，
## 用时 SLIDE 秒（缓出），和旧目标划线、火漆发光同时开始；只是画面，不挡输入。
const SLIDE: float = 0.45
const SLIDE_PX: float = 36.0

var tag: Label
var text: Label
var more: Label
## 目标更新时上行的旧目标（划线、淡出）。
var old: Label
## 第二行：剧情下一站之下的当前委托（RC-399），没有时隐藏。
var sub: Label
var _row: HBoxContainer
var _art: ArtResolver
var _paper: bool = false
var _seal: Texture2D
var _k: float = 1.0
var _since: float = -1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 0)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(column)
	old = _label(column, UiSkinHd.SECONDARY, false)
	old.name = "Old"
	old.hide()
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(row)
	_row = row
	tag = _label(row, UiSkinHd.TITLE, true)
	text = _label(row, UiSkinHd.CREAM, false)
	text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub = _label(column, UiSkinHd.CREAM, false)
	sub.name = "Sub"
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub.hide()
	more = _label(column, UiSkinHd.SECONDARY, false)
	gui_input.connect(
		func(event: InputEvent) -> void:
			var click: InputEventMouseButton = event as InputEventMouseButton
			if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
				accept_event()
				pressed.emit()
	)
	set_process(false)
	hide()


func set_art(art: ArtResolver) -> void:
	_art = art
	_paper = HdWidgets.has_cut(art, "goal.strip.single")
	# 美术 11-21 新出独立火漆件 seal.anchor（月底前只在美术分支）；索引里没有时退回旧的 commission.seal.story。
	var seal_key: String = (
		"seal.anchor" if HdWidgets.has_cut(art, "seal.anchor") else "commission.seal.story"
	)
	_seal = HdWidgets._texture(art, seal_key) if _paper else null
	_restyle()


## 港内目标条是否换了羊皮纸（有 goal.strip 切图）。
func paper() -> bool:
	return _paper


## caption 为“目标”的当前语言文案，hint 为第二行；goal 为空时隐藏。
## 羊皮纸条上 goal 换成另一个非空目标时，旧目标划线留在上行数秒。
## quiet：剧情下一站收起（RC-399 B）时换行不演划线、滑入，直接换成委托或隐藏。
func set_goal(
	caption: String, goal: String, hint: String = "", second: String = "", quiet: bool = false
) -> void:
	var previous: String = text.text
	var changed: bool = _paper and not previous.is_empty() and not goal.is_empty() and not quiet
	if quiet:
		_stop()
	if changed and previous != goal:
		# 两行时不再叠第三行旧目标（切图只有单、双两档），只滑入、发光。
		old.text = tag.text + previous
		old.visible = second.is_empty()
		old.modulate.a = 1.0
		_since = 0.0
		_slide(0.0)
		set_process(true)
	elif goal.is_empty():
		_stop()
	tag.text = _tag_text(caption)
	# 委托一路不写“目标：”（主导 11-20：“目标：委托·…：去…”两个冒号别扭），空前缀时整块收起。
	tag.visible = not tag.text.is_empty()
	text.text = goal
	sub.text = second
	sub.visible = not second.is_empty() and not goal.is_empty()
	if sub.visible and old.visible:
		# 两行时不叠第三行：上一次更新的划线旧目标还没淡完也立刻收起（切图只有单、双两档）。
		old.hide()
		old.text = ""
	more.text = hint
	more.visible = not hint.is_empty() and not _paper
	tooltip_text = hint if _paper else ""
	visible = not goal.is_empty()
	queue_redraw()


## 正在演示“目标更新”（旧目标还在上行）。
func updating() -> bool:
	return old.visible


func fit(origin: Vector2, k: float) -> void:
	if not is_equal_approx(k, _k):
		_k = k
		_restyle()
	_strip_style()
	var font_size: int = (
		TextFit.font_size(PAPER_SIZE, k) if _paper else ceili(UiSkinHd.MENU_SIZE * 1.5 * k)
	)
	for label: Label in [tag, text, old, sub]:
		label.add_theme_font_size_override(&"font_size", font_size)
	more.add_theme_font_size_override(&"font_size", ceili(UiSkinHd.SECONDARY_SIZE * 1.5 * k))
	# 正文可截断（省略号），最小宽会缩到 0；按实际字宽给最小宽，整条不超过 AREA 宽。
	var box: StyleBox = get_theme_stylebox(&"panel")
	var chrome: float = (
		(box.get_minimum_size().x if box != null else 0.0)
		+ (
			(
				tag.get_combined_minimum_size().x
				+ (tag.get_parent() as HBoxContainer).get_theme_constant(&"separation")
			)
			if tag.visible
			else 0.0
		)
	)
	var font: Font = text.get_theme_font(&"font")
	var want: float = font.get_string_size(text.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	text.custom_minimum_size.x = minf(ceilf(want), maxf(0.0, AREA.size.x * k - chrome))
	var room: float = maxf(
		0.0, AREA.size.x * k - (box.get_minimum_size().x if box != null else 0.0)
	)
	var sub_want: float = font.get_string_size(sub.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	sub.custom_minimum_size.x = minf(ceilf(sub_want), room) if sub.visible else 0.0
	var tall: float = AREA.size.y + (AREA.size.y * 0.5 if sub.visible else 0.0)
	if _paper:
		tall = PAPER_DOUBLE if old.visible or sub.visible else PAPER_SINGLE
	position = origin + AREA.position * k
	custom_minimum_size = Vector2(0, tall * k)
	size = Vector2(0, tall * k)
	reset_size()
	size.x = minf(size.x, AREA.size.x * k)


func _process(delta: float) -> void:
	_since += delta
	_slide(_since)
	queue_redraw()
	if _since <= HOLD:
		return
	old.modulate.a = clampf(1.0 - (_since - HOLD) / FADE, 0.0, 1.0)
	if old.modulate.a > 0.0:
		return
	_stop()
	fit(position - AREA.position * _k, _k)


## 新目标一行在 at 秒时的位移与不透明度（容器排版会把位置复位，所以每帧重设；滑完归零）。
func _slide(at: float) -> void:
	var t: float = clampf(at / SLIDE, 0.0, 1.0) if at >= 0.0 else 1.0
	var eased: float = 1.0 - pow(1.0 - t, 3.0)
	_row.position.x = (1.0 - eased) * SLIDE_PX * _k
	_row.modulate.a = eased


## 新目标是否还在滑入。
func sliding() -> bool:
	return _since >= 0.0 and _since < SLIDE


func _stop() -> void:
	_slide(-1.0)
	old.hide()
	old.text = ""
	_since = -1.0
	set_process(false)
	queue_redraw()


func _draw() -> void:
	if not _paper:
		return
	if old.visible and not old.text.is_empty():
		# 旧目标划红线：线宽 3（1920），只划字宽。
		var font: Font = old.get_theme_font(&"font")
		var font_size: int = old.get_theme_font_size(&"font_size")
		var width: float = (
			font.get_string_size(old.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		)
		var rect: Rect2 = Rect2(old.global_position - global_position, old.size)
		var y: float = rect.get_center().y
		var color: Color = STRIKE
		color.a = old.modulate.a
		draw_line(
			Vector2(rect.position.x, y),
			Vector2(rect.position.x + minf(width, rect.size.x), y),
			color,
			maxf(1.0, 3.0 * _k)
		)
	if _seal == null:
		return
	# 按火漆切图原比例画（64×65），不按正方形拉；条高取切图原高，圆心在条的竖直中线上。
	var seal: Vector2 = _seal.get_size() * _k
	var center: Vector2 = Vector2(SEAL_X * _k, size.y * 0.5)
	if _since >= 0.0 and _since < GLOW:
		# 火漆发光：放大一圈的暖光，随时间淡掉。
		var glow: float = 1.0 - _since / GLOW
		var halo: Vector2 = seal * (1.0 + 0.35 * glow)
		draw_texture_rect(
			_seal, Rect2(center - halo * 0.5, halo), false, Color(1.0, 0.85, 0.45, 0.55 * glow)
		)
	draw_texture_rect(_seal, Rect2(center - seal * 0.5, seal), false)


func _restyle() -> void:
	if _art == null:
		return
	if not _paper:
		add_theme_stylebox_override(&"panel", UiSkin.box(_art, &"hd2d.button.normal"))
		return
	_strip_style()
	for label: Label in [tag, text, sub]:
		label.add_theme_color_override(&"font_color", ParchmentSkin.INK)
		label.add_theme_font_override(&"font", UiSkinHd.font(true))
	old.add_theme_color_override(&"font_color", ParchmentSkin.OFF)
	(tag.get_parent() as HBoxContainer).add_theme_constant_override(&"separation", 0)


## 单行、双行两张切图（goal.strip.single / double），双行缺图时拉高单行那张。
func _strip_style() -> void:
	if not _paper:
		return
	var key: String = "goal.strip.single"
	if (old.visible or sub.visible) and HdWidgets.has_cut(_art, "goal.strip.double"):
		key = "goal.strip.double"
	# 切图先按倍率缩放，九宫边距同比（同舰队面板），两档火漆都不变形。
	var style: StyleBoxTexture = StyleBoxTexture.new()
	style.texture = UiSkin._scaled_texture(HdWidgets._texture(_art, key), _k, true)
	for side: int in 4:
		style.set_texture_margin(side, roundf(PAPER_MARGINS[side] * _k))
	style.content_margin_left = PAPER_LEAD * _k
	style.content_margin_right = PAPER_RIGHT * _k
	style.content_margin_top = 6.0 * _k
	style.content_margin_bottom = 6.0 * _k
	add_theme_stylebox_override(&"panel", style)


## 羊皮纸条上“目标”后接全角冒号，和正文连成一句（定稿帧“目标：去府邸见父亲公爵”）。
func _tag_text(caption: String) -> String:
	if not _paper or caption.is_empty() or caption.ends_with("："):
		return caption
	return caption + "："


func _label(row: BoxContainer, color: Color, bold: bool) -> Label:
	var label: Label = Label.new()
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_font_override(&"font", UiSkinHd.font(bold))
	row.add_child(label)
	return label
