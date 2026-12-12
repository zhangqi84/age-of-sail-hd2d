# 单挑甲板读招出牌界面（B 羊皮纸方案）的静态框体：底部木托盘、左右两块名牌卷轴（头像在左端圆框里，右边镜像）。
# 贴图用美术切图（HdDuelDeckArt：tray、nameplate），取不到时托盘、名牌退回平涂。
# 名牌改由出牌界面自己画，单挑面板原来那块约 150 高的名牌在甲板读招里收起（主导 11-10 意见第 6 条）。
class_name HdDuelDeckFrame
extends Control

## 托盘摆法（见 STAGE_TRAYS）。
enum { PLAY, REVEAL, SETTLE }

const BUTTON_ART: String = "res://content/art/shared/ui_hd2d/parchment/%s_%s.png"
## 设计稿坐标（1920×1080）：托盘铺满底边（切图只横向拉伸，按高度定缩放）。
const TRAY: Rect2 = Rect2(0, 752, 1920, 328)
## 名牌卷轴（切图 538×147 等比缩到宽 500）。左右对称，右边镜像。
const PLATES: Array[Rect2] = [Rect2(56, 10, 500, 137), Rect2(1364, 10, 500, 137)]
## 定稿 B 顶栏（美术 11-20 按 B/05 抠，1920 尺度）：通栏不透明底板 ui:hd2d.duel_top.bar，
## 名牌换燕尾飘带 .nameplate（左名牌，右边水平镜像）。这两件不在时照旧（主导 11-20：有新键就用）。
const BAND_ART: String = "ui/duel_top/bar"
const RIBBON_ART: String = "ui/duel_top/nameplate"
const BAND: Rect2 = Rect2(0, 0, 1920, 246)
const RIBBONS: Array[Rect2] = [Rect2(30, 37, 488, 144), Rect2(1402, 37, 488, 144)]
## 飘带上头像的位置（相对左名牌左上，美术给 x45–145、y−20–96，头顶高出纸卷 20），不套圆框；
## 名字区左右留白（设计像素，左名牌；右名牌左右对调）：头像一侧从头像外沿再留 20，卷尾一侧留 60，两边名字离头像一样远；
## 名字在纸卷带（切图 y 24–92）里上下居中，放不下就缩字号（主导 11-21：名字偏下、右名字贴头像）。
const RIBBON_FACE: Rect2 = Rect2(45, -20, 100, 116)
const RIBBON_NAME: Vector2 = Vector2(165, 60)
const RIBBON_PAPER: Vector2 = Vector2(24, 92)
const RIBBON_NAME_PT: float = 34.0
## 起手标签离对手头顶、离右上那一排的留空（设计像素）。
const TELL_GAP: float = 8.0
## 托盘三种摆法（定稿 B/05、B/09、B/10）：出牌时铺满底边；亮牌时收成居中木框
## （ui:hd2d.duel_tray.reveal_frame）；结算时变贴底边的大木桌（.table，火漆绳结画在图里）。
## 两件是 1920 尺度；没有对应切图时用 tray 切图拉到同样大小。手牌区与牌大小随之换。
const STAGE_TRAYS: Array[Rect2] = [TRAY, Rect2(394, 710, 1132, 333), Rect2(136, 699, 1613, 380)]
const STAGE_ART: Array[String] = ["tray", "ui/duel_tray/reveal_frame", "ui/duel_tray/table"]
const STAGE_HANDS: Array[Rect2] = [
	HdDuelDeckHand.TRAY, Rect2(520, 752, 880, 252), Rect2(255, 712, 1410, 301)
]
const STAGE_CARDS: Array[Vector2] = [Vector2(200, 280), Vector2(180, 252), Vector2(215, 301)]
## 头像直径占名牌高的比例：和名牌等高、探出卷轴左端（主导 11-10 第 4 轮）。
const FACE_SCALE: float = 1.0
## 卷轴切图里头像圆框的圆心与半径（切图像素，美术 README 粗测，按实图微调）。
const CAVITY: Vector3 = Vector3(57, 70, 32)
## 名字区（切图像素）：圆框右侧到右端卷边之前。
const NAME_LEFT: float = 150.0
const NAME_RIGHT: float = 80.0


## 圆形头像：贴图按“铺满后居中裁切”画进圆里。
class FaceDisc:
	extends Control
	var texture: Texture2D
	## 透明底胸像：整张直接贴（定稿 B 顶栏，不套圆框）；否则按圆框画脸。
	var square: bool = false
	## 胸像水平翻转：右名牌且立绘允许翻转时才翻（多数立绘衣饰不对称，不许翻）。
	var mirror: bool = false

	func _draw() -> void:
		if texture == null:
			return
		if square:
			var area: Rect2 = Rect2(Vector2.ZERO, size)
			if mirror:
				area = Rect2(Vector2(size.x, 0), Vector2(-size.x, size.y))
			draw_texture_rect(texture, area, false)
			return
		var radius: float = size.x * 0.5
		var source: Vector2 = texture.get_size()
		var side: float = minf(source.x, source.y)
		var offset: Vector2 = (source - Vector2(side, side)) * 0.5
		var points: PackedVector2Array = []
		var uvs: PackedVector2Array = []
		for step: int in 48:
			var direction: Vector2 = Vector2.RIGHT.rotated(TAU * step / 48.0)
			points.append(size * 0.5 + direction * radius)
			uvs.append((offset + (Vector2.ONE + direction) * 0.5 * side) / source)
		draw_colored_polygon(points, Color.WHITE, uvs, texture)
		draw_arc(size * 0.5, radius - 2.0, 0, TAU, 48, Color("b8913f"), maxf(3.0, radius * 0.07))


var tray: Panel
## 托盘下沉比例：0 在位，1 整块沉到屏幕下沿以下（开局亮牌时收起，发牌时升起；主导 11-10）。
var tray_drop: float = 0.0:
	set(value):
		tray_drop = value
		_place_tray()
## 托盘摆法：PLAY、REVEAL、SETTLE。
var stage: int = PLAY
var _band: Panel
var _plates: Array[Panel] = []
var _faces: Array[FaceDisc] = []
var _names: Array[Label] = []
var _origin: Vector2 = Vector2.ZERO
var _k: float = 1.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band = _panel()
	_band.hide()
	add_child(_band)
	tray = _panel()
	add_child(tray)
	for side: int in 2:
		var plate: Panel = _panel()
		add_child(plate)
		_plates.append(plate)
		var face: FaceDisc = FaceDisc.new()
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.add_child(face)
		_faces.append(face)
		var title: Label = Label.new()
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		title.add_theme_color_override(&"font_color", Color("2a1d12"))
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.add_child(title)
		_names.append(title)
		plate.hide()


## 名牌：[玩家, 对手] 的名字与头像（头像为空时露出贴图里的圆框）。busts 为透明底胸像（定稿 B 顶栏
## 头像直接贴在飘带上、不套圆框）；某一侧没有胸像就照旧画圆框头像，不拿带底色的方图顶替（主导 11-20）。
## flips 为该侧头像能否水平翻转（立绘 manifest 的 horizontal_flip_allowed）：右名牌飘带镜像，头像只在允许时翻。
func set_fighters(
	names: Array[String],
	faces: Array[Texture2D],
	busts: Array[Texture2D] = [],
	flips: Array[bool] = []
) -> void:
	for side: int in 2:
		_names[side].text = names[side] if side < names.size() else ""
		var bust: Texture2D = busts[side] if side < busts.size() else null
		_faces[side].texture = (
			bust if bust != null else (faces[side] if side < faces.size() else null)
		)
		_faces[side].square = bust != null
		_faces[side].mirror = side == 1 and side < flips.size() and flips[side]
		_faces[side].queue_redraw()
		_plates[side].visible = not _names[side].text.is_empty()
	set_frame(_origin, _k)  # 名字定了才知道放不放得下，字号要重算


func set_frame(origin: Vector2, k: float) -> void:
	_origin = origin
	_k = k
	_place_tray()
	_band.visible = HdDuelDeckArt.has(BAND_ART)
	if _band.visible:
		_place(_band, BAND)
		_skin(_band, BAND_ART, k, false)
	var ribbon: bool = HdDuelDeckArt.has(RIBBON_ART)
	for side: int in 2:
		var plate: Panel = _plates[side]
		if ribbon:
			_ribbon(side)
			continue
		_place(plate, PLATES[side])
		var art: Texture2D = HdDuelDeckArt.tex("nameplate")
		var ratio: float = plate.size.x / art.get_width() if art != null else 1.0
		_skin(plate, "nameplate", ratio, side == 1)
		var center: Vector2 = Vector2(CAVITY.x, CAVITY.y) * ratio
		var left: float = NAME_LEFT * ratio
		var right: float = NAME_RIGHT * ratio
		if side == 1:
			center.x = plate.size.x - center.x
			var swap: float = left
			left = right
			right = swap
		var radius: float = plate.size.y * 0.5 * FACE_SCALE
		_faces[side].position = center - Vector2.ONE * radius
		_faces[side].size = Vector2.ONE * radius * 2
		_names[side].position = Vector2(left, 0)
		_names[side].size = Vector2(plate.size.x - left - right, plate.size.y)
		_names[side].add_theme_font_size_override(
			&"font_size", maxi(HdDuelDeckBoard.MIN_FONT, roundi(30 * k))
		)
		if side == 1:
			_clear_gear(plate, center.x + radius)


## 换托盘摆法（定稿 B/09 亮牌、B/10 结算），手牌按新摆法重排；hand 为空时只换托盘。
func set_stage(value: int, hand: HdDuelDeckHand = null) -> void:
	stage = value
	if hand != null:
		hand.set_layout(STAGE_HANDS[value], STAGE_CARDS[value])
	_place_tray()


func _place_tray() -> void:
	var rect: Rect2 = STAGE_TRAYS[stage]
	_place(tray, rect)
	tray.position.y += rect.size.y * _k * tray_drop
	var art: String = STAGE_ART[stage] if HdDuelDeckArt.has(STAGE_ART[stage]) else "tray"
	var wood: Texture2D = HdDuelDeckArt.tex(art)
	var scale: float = _k if art.begins_with("ui/") else HdDuelDeckArt.DESIGN_RATIO * _k
	if art == "tray" and wood != null:
		scale = rect.size.y * _k / wood.get_height()
	_skin(tray, art, scale, false)


## 定稿 B 顶栏的燕尾名牌：头像画在纸卷内侧，名字在其右；右边镜像。
func _ribbon(side: int) -> void:
	var plate: Panel = _plates[side]
	_place(plate, RIBBONS[side])
	_skin(plate, RIBBON_ART, _k, side == 1)
	var face: Rect2 = RIBBON_FACE
	var left: float = RIBBON_NAME.x
	var right: float = RIBBON_NAME.y
	if side == 1:
		face.position.x = RIBBONS[side].size.x - face.end.x
		var swap: float = left
		left = right
		right = swap
	if _faces[side].square:
		_faces[side].position = face.position * _k
		_faces[side].size = face.size * _k
	else:
		# 没有胸像：圆框头像（直径取头像位宽）贴在头像位下部，不探出纸卷太多。
		var side_len: float = face.size.x * _k
		_faces[side].size = Vector2(side_len, side_len)
		_faces[side].position = Vector2(face.position.x * _k, face.end.y * _k - side_len)
	var label: Label = _names[side]
	label.position = Vector2(left * _k, RIBBON_PAPER.x * _k)
	label.size = Vector2(plate.size.x - (left + right) * _k, (RIBBON_PAPER.y - RIBBON_PAPER.x) * _k)
	label.add_theme_font_size_override(
		&"font_size", fit_font(label, label.size.x, RIBBON_NAME_PT * _k)
	)
	if side == 1:
		_clear_gear(plate, plate.size.x)


## 起手标签摆位（返回左上角）：在对手头顶（有视图给的头部范围就按它，没有就按 spot 的中心 x、上沿 y），
## 与右上已出签、小牌、对手牌背那一排相交时往左挪到那一排左侧留空（主导 11-21：四者任何时刻不相交）。
static func tell_at(
	bodies: Array[Rect2], spot: Vector2, tag: Vector2, origin: Vector2, k: float
) -> Vector2:
	var tall: float = tag.y
	var at: Vector2 = spot
	if bodies.size() >= 2:
		at = Vector2(bodies[1].get_center().x, bodies[1].position.y - tall - TELL_GAP * k)
	at.y = maxf(at.y, origin.y + (BAND.end.y + TELL_GAP) * k)
	var row: Rect2 = Rect2(
		origin + HdDuelDeckSettle.ROW.position * k, HdDuelDeckSettle.ROW.size * k
	)
	if Rect2(at.x - tag.x * 0.5, at.y, tag.x, tall).intersects(row):
		at.x = minf(at.x, row.position.x - TELL_GAP * k - tag.x * 0.5)
	return Vector2(at.x - tag.x * 0.5, at.y)


## 提示牌摆到对手头顶（见 tell_at），底边尖角对准对手的头（第二批 8，主导选 a）：牌为让开已出那行被挪开时，
## 尖角跟着头走，不再停在牌的正中。bodies、spot 与 tell.position 同为牌桌坐标。
static func aim_tell(
	tell: Control, bodies: Array[Rect2], spot: Vector2, origin: Vector2, k: float
) -> void:
	tell.position = tell_at(bodies, spot, tell.size, origin, k)
	var style: HdDuelDeckNine = tell.get_theme_stylebox(&"panel") as HdDuelDeckNine
	if style == null:
		return
	var head: float = bodies[1].get_center().x if bodies.size() >= 2 else spot.x
	style.pin_at = clampf((head - tell.position.x) / maxf(tell.size.x, 1.0), 0.0, 1.0)
	tell.queue_redraw()


## 标签字号：points 放得下就用它，放不下按宽度等比缩小（不小于最小字号）。
static func fit_font(label: Label, width: float, points: float) -> int:
	var font: Font = label.get_theme_font(&"font")
	var pt: int = maxi(HdDuelDeckBoard.MIN_FONT, roundi(points))
	if font == null or label.text.is_empty():
		return pt
	var wide: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pt).x
	if wide <= width:
		return pt
	return maxi(HdDuelDeckBoard.MIN_FONT, floori(pt * width / wide))


## 对手名牌（连探出右端的头像）给右上角的设置齿轮让位，不被齿轮压住脸（RC-342）。
## 齿轮在各画面固定于安全区右上角（10-26 统一），满宽顶栏都按 PreferenceGear.slot_width() 让出这一格。
func _clear_gear(plate: Control, reach: float) -> void:
	if not is_inside_tree():
		return
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var limit: float = safe.end.x - PreferenceGear.slot_width()
	var right: float = get_global_transform().origin.x + plate.position.x + reach
	if right > limit:
		plate.position.x -= right - limit


## 给面板或标签套切图九宫底；scale 为切图像素到屏幕像素。取不到切图时不动原样式。
static func _skin(target: Panel, name: String, scale: float, flip: bool) -> void:
	var style: HdDuelDeckNine = HdDuelDeckArt.nine(name, 1.0)
	if style == null:
		target.add_theme_stylebox_override(&"panel", flat_paper(0))
		return
	style.scale = scale
	style.flip_h = flip
	target.add_theme_stylebox_override(&"panel", style)


## 羊皮纸底：临时贴图用 B 原型 17b 的绳边羊皮纸（九宫格拉伸），取不到时退回平涂。
static func paper(margin: float) -> StyleBox:
	var art: Texture2D = HdDuelDeckRound.art("res://content/duel/placeholder/paper.png")
	if art == null:
		return flat_paper(margin)
	var style: StyleBoxTexture = StyleBoxTexture.new()
	style.texture = art
	style.set_texture_margin_all(44)
	style.set_content_margin_all(margin + 18)
	return style


## 出牌界面里的切图九宫底：边宽随界面缩放，pad 为内容边距（设计像素：左、上、右、下），
## pin 为底边正中不拉宽的一段（切图像素），art 为切图另乘的缩放（飘带借结算横幅缩小用）。取不到切图时用 fallback。
static func cut(
	name: String, k: float, pad: Array, fallback: StyleBox, pin: float = 0.0, art: float = 1.0
) -> StyleBox:
	var style: HdDuelDeckNine = HdDuelDeckArt.nine(name, k * art)
	if style == null:
		return fallback
	style.pin_center = pin
	style.content_margin_left = pad[0] * k
	style.content_margin_top = pad[1] * k
	style.content_margin_right = pad[2] * k
	style.content_margin_bottom = pad[3] * k
	return style


## 开场“单挑”牌匾（分镜第 1 步，切图 title_plaque 1240×451）：上横幅“单挑”、下横幅双方名字、木座写胜利条件；
## 停 hold 秒后淡出。取不到切图时直接跳过。
func show_title(texts: Array[String], hold: float) -> void:
	var art: Texture2D = HdDuelDeckArt.tex("title_plaque")
	if art == null or texts.size() < 3:
		return
	var plaque: TextureRect = TextureRect.new()
	plaque.texture = art
	plaque.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plaque.stretch_mode = TextureRect.STRETCH_SCALE
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ratio: float = HdDuelDeckArt.DESIGN_RATIO * _k
	plaque.size = art.get_size() * ratio
	plaque.position = _origin + Vector2(960, 130) * _k - Vector2(plaque.size.x * 0.5, 0)
	add_child(plaque)
	# 写字区（切图像素）：标题、名字、胜利条件。
	var zones: Array[Rect2] = [
		Rect2(60, 39, 1120, 166), Rect2(180, 205, 880, 90), Rect2(80, 330, 1080, 100)
	]
	var points: Array[float] = [64.0, 30.0, 26.0]
	for index: int in 3:
		var label: Label = Label.new()
		label.text = texts[index]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var color: Color = HdDuelDeckBoard.INK if index == 2 else HdDuelDeckBoard.DARK_INK
		label.add_theme_color_override(&"font_color", color)
		label.add_theme_font_size_override(
			&"font_size", maxi(HdDuelDeckBoard.MIN_FONT, roundi(points[index] * _k))
		)
		label.position = zones[index].position * ratio
		label.size = zones[index].size * ratio
		plaque.add_child(label)
	plaque.modulate.a = 0.0
	var tween: Tween = create_tween()
	tween.tween_property(plaque, "modulate:a", 1.0, 0.2)
	tween.tween_interval(hold)
	tween.tween_property(plaque, "modulate:a", 0.0, 0.25)
	await tween.finished
	plaque.queue_free()


## 名牌上的两个名字（开场牌匾用）。
func fighter_names() -> Array[String]:
	return [_names[0].text, _names[1].text]


## 写一行带气势宝石的字：text 里的 on、off 字符换成宝石切图（gem_on、gem_off），其余照写。
static func gem_line(
	target: RichTextLabel, text: String, on: String, off: String, side: int
) -> void:
	target.clear()
	var lit: Texture2D = HdDuelDeckArt.tex("gem_on")
	var dark: Texture2D = HdDuelDeckArt.tex("gem_off")
	for letter: String in text:
		if letter == on and lit != null:
			target.add_image(lit, side, side)
		elif letter == off and dark != null:
			target.add_image(dark, side, side)
		else:
			target.add_text(letter)


static func rich(color: Color) -> RichTextLabel:
	var made: RichTextLabel = RichTextLabel.new()
	made.fit_content = true
	made.autowrap_mode = TextServer.AUTOWRAP_OFF
	made.scroll_active = false
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_theme_color_override(&"default_color", color)
	return made


static func flat_paper(margin: float) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = HdDuelDeckBoard.PARCHMENT
	style.set_corner_radius_all(6)
	style.set_border_width_all(3)
	style.border_color = HdDuelDeckBoard.PARCHMENT_EDGE
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 6
	style.set_content_margin_all(margin)
	return style


## 状态条：临时贴图用 B 原型 12b 左下的火漆条，左端红蜡封让出文字。
static func seal_strip() -> StyleBox:
	var art: Texture2D = HdDuelDeckRound.art("res://content/duel/placeholder/status.png")
	if art == null:
		return wood(10)
	var style: StyleBoxTexture = StyleBoxTexture.new()
	style.texture = art
	style.texture_margin_left = 96
	style.texture_margin_right = 40
	style.texture_margin_top = 12
	style.texture_margin_bottom = 12
	style.content_margin_left = 90
	style.content_margin_right = 24
	style.content_margin_top = 8
	style.content_margin_bottom = 10
	return style


## 深木底（占位）：状态条、牌池框。
static func wood(margin: float) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = HdDuelDeckBoard.WOOD
	style.set_corner_radius_all(8)
	style.set_border_width_all(3)
	style.border_color = HdDuelDeckBoard.BRASS
	style.set_content_margin_all(margin)
	return style


## 长方形按钮：ui_hd2d 现有的羊皮纸切图四态，primary 金钮深棕字（出招、洗牌发牌、继续），
## step 木钮奶油字（取消、牌表）。取不到切图时退回平涂。
static func button(points: float, kind: String = "primary") -> Button:
	var made: Button = Button.new()
	made.set_meta(&"pt", points)
	var ink: Color = HdDuelDeckBoard.DARK_INK if kind == "primary" else Color("f0e2c4")
	for pair: Array in [
		[&"normal", "normal"],
		[&"hover", "hover"],
		[&"focus", "hover"],
		[&"pressed", "pressed"],
		[&"disabled", "disabled"],
	]:
		var path: String = BUTTON_ART % [kind, pair[1]]
		var style: StyleBox = flat_paper(8)
		var art: Texture2D = HdDuelDeckArt.png(path)
		if art != null:
			var texture: StyleBoxTexture = StyleBoxTexture.new()
			texture.texture = art
			texture.set_texture_margin_all(24)
			texture.set_content_margin_all(12)
			style = texture
		var state: StringName = pair[0]
		made.add_theme_stylebox_override(state, style)
	for color: StringName in [
		&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"
	]:
		made.add_theme_color_override(color, ink)
	return made


func _place(control: Control, rect: Rect2) -> void:
	control.position = _origin + rect.position * _k
	control.size = rect.size * _k


static func _panel() -> Panel:
	var panel: Panel = Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return panel


## 结算等紫色效果标签的底：切图 trigger_tag 九宫，取不到时平涂紫色圆角。
static func trigger_style(k: float, color: Color) -> StyleBox:
	var flat: StyleBoxFlat = StyleBoxFlat.new()
	flat.bg_color = color
	flat.set_corner_radius_all(6)
	return cut("trigger_tag", k, [40, 6, 40, 6], flat)


## 面板定宽、按内容撑高后水平居中。bottom 小于 0 时竖向也居中；否则下沿落在 bottom（屏幕像素），
## 整张仍夹在 area 里。单挑胜负卡用它：原先固定从设计 y=700 往下排，卷轴底边与火漆超出窗口被裁（RC-336）；
## 终局托盘收起后卷轴落在原托盘处（定稿 B/17、B/18：框在下方，两人都露出来）。
## 单挑界面整体用衬线字（思源宋体 Bold，照定稿 B；用户 11-20）：牌桌根节点挂这张主题，
## 名牌、交锋数、牌名、说明卡、结算、钮字一并换；字库缺失时退回界面黑体。
static func serif_theme() -> Theme:
	var serif: Theme = Theme.new()
	var font: Font = UiSkinHd.serif(true)
	serif.default_font = font
	for type: StringName in [&"Label", &"Button", &"LineEdit"]:
		serif.set_font(&"font", type, font)
	for item: StringName in [&"normal_font", &"bold_font"]:
		serif.set_font(item, &"RichTextLabel", font)
	return serif


## 终局卷轴删原因句之前那一版的高度（用户 11-20：不要换样式）：上下边距 60、110，大字 72 与原因 30 各一行，
## 继续钮，容器默认间距 4 两处。label 取字体，button 为钮的最小高。
static func old_result_height(label: Label, button: float, k: float) -> float:
	var font: Font = label.get_theme_font(&"font")
	var title: float = font.get_height(maxi(HdDuelDeckBoard.MIN_FONT, roundi(72 * k)))
	var reason: float = font.get_height(maxi(HdDuelDeckBoard.MIN_FONT, roundi(30 * k)))
	return (60 + 110) * k + title + reason + button + 4 * 2


static func center(panel: Control, width: float, area: Vector2, bottom: float = -1.0) -> void:
	panel.size = Vector2(width, 0)
	panel.reset_size()
	var height: float = maxf(panel.size.y, panel.get_combined_minimum_size().y)
	panel.size = Vector2(width, height)
	panel.position = (area - panel.size) * 0.5
	if bottom >= 0.0:
		panel.position.y = clampf(bottom - height, 0.0, maxf(area.y - height, 0.0))
