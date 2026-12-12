# A2 城市整屏 A 版（用户 2026-11-11 选定）视图侧叠层：门的拱形金线描边、设施名签木牌、画面外目标指引标。
# 挂在 CanvasLayer 第 8 层（低于 HUD 的第 10 层，菜单压暗层能盖住它），只画不接输入。数据由 Hd2dCityWayfinding
# 每帧填好（屏幕坐标、名字、图标），这里只按原型画。
# 切图（美术 #1230）：ui:hd2d.city.nameplate.{normal,goal}（C1 木牌，目标版右端红蜡封）、
# wayfind.offscreen.plate（C4 纸签，左端火漆）。指引箭头不用切图 wayfind.offscreen.arrow（用户 2026-11-19：小三角贴边时
# 看不出往右上还是右下），改为代码画的带尾大箭头：从纸签朝目标的一侧伸出，按主角 → 目标的方位角连续旋转，深色描边。
# 缺图（测试夹具）时用代码画的同色占位。
class_name Hd2dCityWayfindingOverlay
extends Control

## 设计尺寸（1920 宽）；实际乘界面倍率 k = UiScale.factor / 1.5。
const TAG_FONT: int = 28
## 名签尺寸按定稿第 3、4 帧 1:1（主导 2026-11-21：单行 188×60、双行约 194×100；原先约大 1.2 倍）：文字离木牌边
## 横 27、纵 9（设计像素），切图 188×60 厚金框大铆钉，九宫 左 48 上 36 右 48 下 23（美术 37dce3b9b）。
const TAG_PAD: Vector2 = Vector2(27, 9)
const TAG_MIN_HEIGHT: float = 60.0
## 目标版木牌右端红蜡封占的宽（设计像素），文字不压上去。
const TAG_SEAL_PAD: float = 30.0
## 双行目标版（常态底板＋火漆件）：火漆与单行切图里的同径（实拍 42），整枚收在金框内侧（右框厚 14、再留 2），
## 竖直居中；文字区右边界随之多让出，留 38（主导 2026-11-21：原先一半压出框、还小一圈）。
const TAG_SEAL_SIDE: float = 42.0
const TAG_FRAME: float = 14.0
const TAG_SEAL_GAP: float = 2.0
const TAG_TALL_SEAL_PAD: float = 38.0
const TAG_ICON_GAP: float = 10.0
const TAG_MARGINS: Rect2 = Rect2(48, 36, 48, 23)
const MARKER_FONT: int = 26
const MARKER_HEIGHT: float = 63.0
## 纸签左端火漆、右端毛边占的宽（设计像素，同切图 margins：左、上、右、下）。
const PLATE_MARGINS: Rect2 = Rect2(64, 0, 24, 0)
const SEAL_RADIUS: float = 22.0
## 指引箭头（设计像素）：全长、箭头宽（不小于纸签高的六成）、杆宽、离纸签的间距、描边宽。
const ARROW_LENGTH: float = 64.0
const ARROW_WIDTH: float = 46.0
const ARROW_SHAFT: float = 18.0
const ARROW_GAP: float = 4.0
const ARROW_OUTLINE: float = 4.0
## 门描边（美术规格 2026-11-11）：#F0C446 不透明，1920 宽下 6 像素，外发光约 7 像素、两层、不透明度约 60%。
const OUTLINE_WIDTH: float = 6.0
const OUTLINE_GLOW: float = 7.0
## 外发光由内到外各层的不透明度（叠起来近处约六成、外缘渐隐）。
const GLOW_ALPHA: Array[float] = [0.3, 0.18, 0.1, 0.05]
const OUTLINE: Color = Color8(240, 196, 70)
const WOOD: Color = Color8(58, 36, 20, 240)
const WOOD_EDGE: Color = Color8(196, 150, 70)
const GOLD: Color = Color8(232, 190, 80)
const PAPER: Color = Color8(236, 218, 176, 245)
const SEAL: Color = Color8(178, 28, 30)
const ARROW: Color = Color8(226, 44, 26)
const ARROW_EDGE: Color = Color8(36, 14, 6)
const ARROW_HALO: Color = Color(1, 0.95, 0.8, 0.55)

## 名签：{"point": Vector2（底边中点）, "name": String, "icon": Texture2D, "goal": bool, "enter": bool}。
var tags: Array[Dictionary] = []
## 指引标：{"box": Rect2（纸签，已贴边避让；箭头画在框外朝目标一侧）, "angle": float, "name": String, "icon": Texture2D}。
var markers: Array[Dictionary] = []
## 悬停门的描边折线（屏幕坐标）；空表示不画。
var outline: PackedVector2Array = PackedVector2Array()
## 名签第二行（文案键 ui:city.wayfind.enter，接上文本后由 Hd2dCityWayfinding 替换）。
var enter_text: String = "▶ 进入"
## 取切图用；为空或缺图时画占位。
var art: ArtResolver
var _textures: Dictionary[StringName, Texture2D] = {}
var _styles: Dictionary[StringName, StyleBoxTexture] = {}


func _ready() -> void:
	name = "WayfindingOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


static func scale_k() -> float:
	return UiScale.factor / 1.5


func _draw() -> void:
	var k: float = scale_k()
	if outline.size() >= 2:
		# 外发光（原型 arch_glow：同色线高斯模糊半径约 7、约六成不透明）：由外到内四层逐层加浓，边缘渐隐，
		# 不再是两道等透明宽带（主导 2026-11-21 A2 重核：实机描边看着半透明发糊，看不出实线）。
		for layer: int in [4, 3, 2, 1]:
			var glow: Color = OUTLINE
			glow.a = GLOW_ALPHA[layer - 1]
			var spread: float = OUTLINE_GLOW * 2.0 * layer / 4.0
			draw_polyline(outline, glow, (OUTLINE_WIDTH + spread) * k, true)
		draw_polyline(outline, OUTLINE, OUTLINE_WIDTH * k, true)
	for tag: Dictionary in tags:
		_draw_tag(tag, k)
	for marker: Dictionary in markers:
		_draw_marker(marker, k)


## 名签木牌的大小（设计像素乘 k）：图标、名字一行；enter 时下面加一行“▶ 进入”；目标版右端留出红蜡封。
static func tag_size(
	text: String, enter: bool, k: float, extra: String = "▶ 进入", goal: bool = false
) -> Vector2:
	var font: Font = UiSkinHd.font(true)
	var size: int = TextFit.font_size(TAG_FONT, k)
	var line: float = font.get_height(size)
	var width: float = line + TAG_ICON_GAP * k + font.get_string_size(text, 0, -1, size).x
	var height: float = line
	if enter:
		width = maxf(width, font.get_string_size(extra, 0, -1, size).x)
		height += line
	var result: Vector2 = Vector2(width, height) + TAG_PAD * 2.0 * k
	if goal:
		result.x += (TAG_TALL_SEAL_PAD if enter else TAG_SEAL_PAD) * k
	result.y = maxf(result.y, TAG_MIN_HEIGHT * k)
	return result


## 指引标纸签的大小（设计像素乘 k）：火漆、图标、名字、毛边；箭头另占 arrow_reach。
static func marker_size(text: String, k: float) -> Vector2:
	var font: Font = UiSkinHd.font(true)
	var font_size: int = TextFit.font_size(MARKER_FONT, k)
	var line: float = font.get_height(font_size)
	var text_width: float = font.get_string_size(text, 0, -1, font_size).x
	var ends: float = PLATE_MARGINS.position.x + PLATE_MARGINS.size.x + 24.0
	var plate: float = ends * k + line + 8.0 * k + text_width
	return Vector2(plate, MARKER_HEIGHT * k)


## 箭头伸出纸签外的最远距离（像素）：纸签整块须离安全框边至少这么远，箭头才不出框。
static func arrow_reach(k: float) -> float:
	return (ARROW_GAP + ARROW_LENGTH) * k


## 箭头朝右半边（含略偏左的竖直方向）时纸签正放，否则左右翻。
static func pointing_right(angle: float) -> bool:
	return Vector2.from_angle(angle).x >= -0.2


## 双行目标版木牌上火漆件的矩形：与单行同径，整枚在右金框内侧，竖直居中于牌面。
static func tall_seal_rect(box: Rect2, k: float) -> Rect2:
	var side: float = TAG_SEAL_SIDE * k
	var right: float = box.end.x - (TAG_FRAME + TAG_SEAL_GAP) * k
	return Rect2(Vector2(right - side, box.get_center().y - side * 0.5), Vector2(side, side))


## 名签文字区（图标＋名字、第二行“进入”）的外接矩形，与 _draw_tag 同一算法；用例用它核文字不压火漆。
static func tag_text_rect(
	text: String, enter: bool, k: float, box: Rect2, extra: String = "▶ 进入", goal: bool = false
) -> Rect2:
	var font: Font = UiSkinHd.font(true)
	var font_size: int = TextFit.font_size(TAG_FONT, k)
	var line: float = font.get_height(font_size)
	var inner_width: float = box.size.x
	if goal:
		inner_width -= (TAG_TALL_SEAL_PAD if enter else TAG_SEAL_PAD) * k
	var center_x: float = box.position.x + inner_width * 0.5
	var width: float = line + TAG_ICON_GAP * k + font.get_string_size(text, 0, -1, font_size).x
	if enter:
		width = maxf(width, font.get_string_size(extra, 0, -1, font_size).x)
	var lines: float = line * (2.0 if enter else 1.0)
	return Rect2(
		Vector2(center_x - width * 0.5, box.get_center().y - lines * 0.5), Vector2(width, lines)
	)


func _draw_tag(tag: Dictionary, k: float) -> void:
	var text: String = tag["name"]
	var enter: bool = tag.get("enter", false)
	var goal: bool = tag.get("goal", false)
	var size: Vector2 = tag_size(text, enter, k, enter_text, goal)
	var bottom: Vector2 = tag["point"]
	var box: Rect2 = Rect2(bottom - Vector2(size.x * 0.5, size.y), size)
	# 目标版切图右端自带正圆火漆，只能横拉；双行（拉高）时改用常态底板再叠火漆件，火漆不变形。
	var tall: bool = box.size.y > TAG_MIN_HEIGHT * k + 1.0
	var key: StringName = &"city.nameplate.goal" if goal and not tall else &"city.nameplate.normal"
	var plate: StyleBoxTexture = _style(key, TAG_MARGINS)
	if plate != null:
		_draw_scaled_box(plate, box, k)
		if goal and tall:
			_seal_in(tall_seal_rect(box, k))
	else:
		_board(box, k, WOOD, WOOD_EDGE)
		for corner: Vector2 in [
			box.position,
			Vector2(box.end.x, box.position.y),
			Vector2(box.position.x, box.end.y),
			box.end
		]:
			var inset: Vector2 = (box.get_center() - corner).sign() * 7.0 * k
			draw_circle(corner + inset, 3.5 * k, GOLD)
		if goal and tall:
			_seal_in(tall_seal_rect(box, k))
		elif goal:
			_seal(Vector2(box.end.x - SEAL_RADIUS * k * 0.8, box.get_center().y), k * 0.8)
	var inner: Rect2 = box
	if goal:
		inner.size.x -= (TAG_TALL_SEAL_PAD if enter else TAG_SEAL_PAD) * k
	var font: Font = UiSkinHd.font(true)
	var font_size: int = TextFit.font_size(TAG_FONT, k)
	var line: float = font.get_height(font_size)
	var lines: float = line * (2.0 if enter else 1.0)
	var name_width: float = line + TAG_ICON_GAP * k + font.get_string_size(text, 0, -1, font_size).x
	var origin: Vector2 = Vector2(
		inner.get_center().x - name_width * 0.5, box.get_center().y - lines * 0.5
	)
	_icon(tag.get("icon"), Rect2(origin, Vector2(line, line)), ParchmentSkin.WOOD_TEXT)
	var baseline: float = origin.y + font.get_ascent(font_size)
	draw_string(
		font,
		Vector2(origin.x + line + TAG_ICON_GAP * k, baseline),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		ParchmentSkin.WOOD_TEXT
	)
	if enter:
		var width: float = font.get_string_size(enter_text, 0, -1, font_size).x
		draw_string(
			font,
			Vector2(inner.get_center().x - width * 0.5, baseline + line),
			enter_text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size,
			ParchmentSkin.WOOD_TEXT
		)


## 指引标：纸签填在 box（Hd2dCityWayfinding 已按贴边、避让算好）里，箭头在朝目标的一端、按方向旋转；
## 朝左时纸签左右翻过来（火漆到右端），文字不翻。
func _draw_marker(marker: Dictionary, k: float) -> void:
	var text: String = marker["name"]
	var angle: float = marker["angle"]
	var box: Rect2 = marker["box"]
	var arrow_right: bool = pointing_right(angle)
	var plate_box: Rect2 = box
	var plate: StyleBoxTexture = _style(&"wayfind.offscreen.plate", PLATE_MARGINS)
	var seal_side: float = PLATE_MARGINS.position.x * k
	if plate != null:
		if arrow_right:
			_draw_scaled_box(plate, plate_box, k)
		else:
			draw_set_transform(Vector2(plate_box.end.x, plate_box.position.y), 0.0, Vector2(-k, k))
			draw_style_box(plate, Rect2(Vector2.ZERO, plate_box.size / k))
			draw_set_transform(Vector2.ZERO)
	else:
		_board(plate_box, k, PAPER, ParchmentSkin.LINE)
		var seal_x: float = (
			plate_box.position.x + seal_side * 0.5
			if arrow_right
			else plate_box.end.x - seal_side * 0.5
		)
		_seal(Vector2(seal_x, plate_box.get_center().y), k)
	var font: Font = UiSkinHd.font(true)
	var font_size: int = TextFit.font_size(MARKER_FONT, k)
	var line: float = font.get_height(font_size)
	var start: float = (
		plate_box.position.x + seal_side + 8.0 * k
		if arrow_right
		else plate_box.position.x + (PLATE_MARGINS.size.x + 8.0) * k
	)
	var top: float = plate_box.get_center().y - line * 0.5
	_icon(marker.get("icon"), Rect2(Vector2(start, top), Vector2(line, line)), ParchmentSkin.INK)
	draw_string(
		font,
		Vector2(start + line + 8.0 * k, top + font.get_ascent(font_size)),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		ParchmentSkin.INK
	)
	_arrow(arrow_base(plate_box, angle, ARROW_GAP * k), angle, k)


## 箭头根部：纸签朝目标那一侧的中点再往外 gap。与 Hd2dCityWayfinding.marker_box 的摆法一致：方向偏上下
## （竖向分量超过横向两倍）时纸签横着居中，箭头从上沿或下沿伸出；其余从左端或右端伸出，箭身再按方位角转。
static func arrow_base(plate: Rect2, angle: float, gap: float) -> Vector2:
	var direction: Vector2 = Vector2.from_angle(angle)
	var center: Vector2 = plate.get_center()
	if absf(direction.y) > absf(direction.x) * 2.0:
		var y: float = plate.end.y + gap if direction.y > 0.0 else plate.position.y - gap
		return Vector2(center.x, y)
	var x: float = plate.end.x + gap if direction.x >= 0.0 else plate.position.x - gap
	return Vector2(x, center.y)


## 带尾箭头的轮廓（根部在原点、沿 +x 指向，设计像素乘 k）：杆、两翼、尖。
static func arrow_shape(k: float) -> PackedVector2Array:
	var length: float = ARROW_LENGTH * k
	var head: float = length * 0.55
	var wing: float = ARROW_WIDTH * k * 0.5
	var shaft: float = ARROW_SHAFT * k * 0.5
	return PackedVector2Array(
		[
			Vector2(0, -shaft),
			Vector2(length - head, -shaft),
			Vector2(length - head, -wing),
			Vector2(length, 0),
			Vector2(length - head, wing),
			Vector2(length - head, shaft),
			Vector2(0, shaft),
		]
	)


## 按界面倍率 k 画九宫格切图：边距按切图像素乘 k 缩放（StyleBoxTexture 的边距本身不随 k 变）。
func _draw_scaled_box(style: StyleBoxTexture, box: Rect2, k: float) -> void:
	draw_set_transform(box.position, 0.0, Vector2(k, k))
	draw_style_box(style, Rect2(Vector2.ZERO, box.size / k))
	draw_set_transform(Vector2.ZERO)


## 九宫格切图 ui:hd2d.<key>，margins 为 左、上、右、下（同 manifest）；缺图为 null。
## 换美术解析器：已取过的切图（含缺图时记下的空）一并作废，下一帧重取。
func set_art(value: ArtResolver) -> void:
	art = value
	_textures.clear()
	_styles.clear()
	queue_redraw()


func _style(key: StringName, margins: Rect2) -> StyleBoxTexture:
	if not _styles.has(key):
		var texture: Texture2D = _texture(key)
		var style: StyleBoxTexture = null
		if texture != null:
			style = StyleBoxTexture.new()
			style.texture = texture
			style.texture_margin_left = margins.position.x
			style.texture_margin_top = margins.position.y
			style.texture_margin_right = margins.size.x
			style.texture_margin_bottom = margins.size.y
		_styles[key] = style
	return _styles[key]


func _texture(key: StringName) -> Texture2D:
	if not _textures.has(key):
		var found: Texture2D = null
		var id: StringName = StringName("ui:hd2d." + String(key))
		if art != null and FacilityView.indexed(art, id):
			found = art.resolve(id, &"shared") as Texture2D
		_textures[key] = found
	return _textures[key]


func _board(box: Rect2, k: float, fill: Color, edge: Color) -> void:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(maxi(2, roundi(3.0 * k)))
	style.set_corner_radius_all(roundi(4.0 * k))
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = roundi(4.0 * k)
	style.shadow_offset = Vector2(0, 2.0 * k)
	draw_style_box(style, box)


## 火漆：有正圆锚纹件（seal.anchor，美术 37dce3b9b）就画它，缺图时代码画红圆。
func _seal(center: Vector2, k: float) -> void:
	var side: float = SEAL_RADIUS * 2.0 * k
	_seal_in(Rect2(center - Vector2(side, side) * 0.5, Vector2(side, side)))


func _seal_in(rect: Rect2) -> void:
	var image: Texture2D = _texture(&"seal.anchor")
	if image != null:
		draw_texture_rect(image, rect, false)
		return
	var radius: float = rect.size.x * 0.5
	draw_circle(rect.get_center(), radius, SEAL)
	draw_arc(
		rect.get_center(), radius * 0.72, 0.0, TAU, 24, Color8(120, 12, 14), radius / 11.0, true
	)


func _arrow(base: Vector2, angle: float, k: float) -> void:
	var turned: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in arrow_shape(k):
		turned.append(base + p.rotated(angle))
	var closed: PackedVector2Array = turned.duplicate()
	closed.append(turned[0])
	# 外圈浅色光晕压在任何底色上都看得见，再画深色描边与红色箭身。
	draw_polyline(closed, ARROW_HALO, (ARROW_OUTLINE + 4.0) * k, true)
	draw_colored_polygon(turned, ARROW)
	draw_polyline(closed, ARROW_EDGE, ARROW_OUTLINE * k, true)


func _icon(icon: Variant, rect: Rect2, tint: Color) -> void:
	if icon is Texture2D:
		var texture: Texture2D = icon
		draw_texture_rect(texture, rect, false)
	else:
		draw_circle(rect.get_center(), rect.size.x * 0.18, tint)
