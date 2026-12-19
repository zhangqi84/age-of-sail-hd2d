# 海战接舷的单挑卡（A2 海战子层第 13～15 帧，用户 11-11 选 B 方向，效果图 local/ui-spec/a2-battle/13_*_B.png、
# 15_*_B.png）：整屏压暗，左右两张提督半身像对峙（第 13、14 帧我方在左，第 15 帧敌方在左），中央横向羊皮纸卡，
# 顶上封蜡双剑（切图 seal.duel），大字问句或说明句，下面一两行结果走向。
# 第 13 帧“是”（金色主按钮）“否”；第 14 帧不设按钮，点一下或按确认键才收起（用户 11-24）；第 15 帧只有“应战”。
# 接管 DuelChallengeCard；作答语义同 ConfirmCardSpec（YES / NO）。←→ 切换，鼠标移上即选中。
class_name HdDuelChallengeView
extends UiScreen

## 设计尺寸（1920 像素，见效果图）。
const CARD_WIDTH: float = 1020.0
const PAD: Vector2 = Vector2(70, 96)
## 封蜡下沿到问句、按钮到卡底的空白。
const GAP: float = 34.0
const SETTLE_MSEC: int = 600
const SEAL: float = 150.0
## 立绘边长、人物中线离屏幕边的距离（左、右）、落到屏幕下沿外的比例（RC-379 用户 11-26 定 75% 档）。
const BUST: float = 700.0
const BUST_MIDDLE: Vector2 = Vector2(190, 345)
const BUST_SINK: float = 0.04
## 按头定位（主导 11-26 定 A）：头的里侧离卡边至少 HEAD_GAP；不够就往外移，但右边头外沿不越过 HEAD_RIGHT_LIMIT
## （离屏幕右边，指令栏文字从这里开始），左边头外沿不越过 HEAD_LEFT_LIMIT（脸不出屏）；越限的个例让卡片压住帽檐一窄条。
const HEAD_GAP: float = 16.0
const HEAD_RIGHT_LIMIT: float = 185.0
const HEAD_LEFT_LIMIT: float = 8.0
## 头部外框：从最上一行不透明像素往下取图高的这一比例（立绘头顶约 1%、下巴约 25%）；alpha 门限。
const HEAD_ROWS: float = 0.22
const HEAD_ALPHA: float = 0.16
## 按头高归一（主导 11-26 定）：立绘构图有到大腿、腰像、胸像三类，头在图里占比差一倍。按眼到嘴的竖直距离统一成
## HEAD_RULER（若昂 75% 时的值），两侧眼线都放在离屏幕下沿 EYE_LINE 处；眼、嘴行与内容底见 bust_metrics.json
## （tools/art/bust_metrics.py 生成）。表里没有的立绘照旧按 BUST 边长摆。
const HEAD_RULER: float = 43.75
const EYE_LINE: float = 586.0
const METRICS: String = "shared/portraits/bust_metrics.json"
## 内容底落在屏幕里的（腰像、胸像）下沿渐隐，不露截断线：从眼下 FADE_FROM 个眼嘴距（肩线以下）和
## 内容底往上 FADE_SPAN 个眼嘴距两者取低的那个开始，先压到暗场的底色 FADE_INK，后半段才变透明，
## 不留一截半透明的身体浮在 HUD 上（主导 11-26）。
## 11-26 用户否决渐隐收口，改为美术把图底补长（方案 C）；开关留着，默认关。
const FADE_ON: bool = false
const FADE_FROM: float = 3.0
const FADE_SPAN: float = 4.0
const FADE_INK: Color = Color(0.02, 0.03, 0.06)
## 底部暗角（主导 11-26）：暗场之上、人物之下一条全宽暗带，从屏幕下沿往上 VIGNETTE 高，alpha 自下而上
## VIGNETTE_ALPHA→0，色同暗场；渐隐尾巴落进连续的暗底，不在亮草地或面板上成团。顶不越过卡片下沿。
## 11-26 随渐隐一起关（用户否决渐隐收口）。
const VIGNETTE_ON: bool = false
const VIGNETTE: float = 320.0
const VIGNETTE_ALPHA: float = 0.55
const VIGNETTE_SHADER: String = """
shader_type canvas_item;
uniform vec4 tint = vec4(0.02, 0.03, 0.06, 0.55);
void fragment() {
	COLOR = vec4(tint.rgb, tint.a * smoothstep(0.0, 1.0, UV.y));
}
"""
## 渐隐是否先压到底色再透明（false 时直接透明）。11-26 实拍比过：先压暗的尾巴在亮草地上仍成一团暗影，
## 直接透明看不出团块，取 false。
const FADE_INKED: bool = false
const FADE_SHADER: String = """
shader_type canvas_item;
uniform float fade_from = 2.0;
uniform float fade_to = 3.0;
uniform vec3 ink = vec3(0.02, 0.03, 0.06);
uniform bool inked = true;
void fragment() {
	COLOR = texture(TEXTURE, UV) * COLOR;
	float fade = smoothstep(fade_from, fade_to, UV.y);
	if (inked) {
		COLOR.rgb = mix(COLOR.rgb, ink, smoothstep(0.0, 0.6, fade));
		COLOR.a *= 1.0 - smoothstep(0.45, 1.0, fade);
	} else {
		COLOR.a *= 1.0 - fade;
	}
}
"""

const ON_SIZE: Vector2 = Vector2(270, 70)
const OFF_SIZE: Vector2 = Vector2(270, 70)
## 整屏暗场：盖在海战 HUD 之上、人物与卡片之下；对 13_B 取样，指令栏文字约剩三成亮度（RC-379，原 0.6）。
const SHADE: Color = Color(0.02, 0.03, 0.06, 0.72)
const MORE: Color = Color("66481f")
const ALARM: Color = Color("6e1a12")

## 立绘头部的左右外框（占图宽的比例），按贴图缓存，同一张图只读一次。
static var _heads: Dictionary[String, Vector2] = {}
## bust_metrics.json：相对 shared/ 的路径 → [眼 y, 嘴 y, 内容底 y]；首次用时读一次。
static var _metrics: Dictionary = {}
static var _metrics_root: String = ""
static var _shaders: Dictionary[String, Shader] = {}

var _spec: DuelChallengeCard
var _shown_msec: int = 0
var _art: ArtResolver
var _shade: ColorRect
var _busts: Array[TextureRect] = []
## 两侧立绘的眼、嘴、内容底（图内像素行）；查不到为零。
var _rows: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
## 各侧取到的是不是美术补长的 :bust_tall。
var _tall: Array[bool] = [false, false]
var _panel: PanelContainer
var _column: VBoxContainer
var _seal: TextureRect
var _vignette: ColorRect
var _yes: Button
var _no: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade = ColorRect.new()
	_shade.color = SHADE
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_shade)
	_vignette = ColorRect.new()
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paint: ShaderMaterial = ShaderMaterial.new()
	paint.shader = _shader(VIGNETTE_SHADER)
	paint.set_shader_parameter(&"tint", Color(SHADE.r, SHADE.g, SHADE.b, VIGNETTE_ALPHA))
	_vignette.material = paint
	_vignette.visible = VIGNETTE_ON
	add_child(_vignette)
	for _index: int in 2:
		var bust: TextureRect = TextureRect.new()
		bust.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bust.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bust.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		add_child(bust)
		_busts.append(bust)
	_panel = PanelContainer.new()
	add_child(_panel)
	_column = VBoxContainer.new()
	_column.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel.add_child(_column)
	_seal = TextureRect.new()
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(_seal)
	UiScale.listen(_rebuild)
	_panel.minimum_size_changed.connect(_fit, CONNECT_DEFERRED)
	_shade.gui_input.connect(_clicked)
	_panel.gui_input.connect(_clicked)
	hide()


func present(menu: MenuSpec) -> bool:
	if not menu is DuelChallengeCard or HdMenuLayout.art == null:
		return false
	_spec = menu as DuelChallengeCard
	_art = HdMenuLayout.art
	show()
	_rebuild()
	_shown_msec = Time.get_ticks_msec()
	return true


func spec() -> DuelChallengeCard:
	return _spec


func handle_input(event: InputEvent) -> bool:
	for action: StringName in [&"app_left", &"app_right", &"app_up", &"app_down"]:
		if GameInputActions.pressed(event, action, true):
			if is_instance_valid(_no) and is_instance_valid(_yes):
				(_yes if get_viewport().gui_get_focus_owner() == _no else _no).grab_focus()
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		var focused: Button = get_viewport().gui_get_focus_owner() as Button
		if focused != null and focused in [_yes, _no]:
			focused.pressed.emit()
		elif closable():
			_answer(ConfirmCardSpec.YES)
		return true
	return false


func _k() -> float:
	return UiScale.factor / 1.5


## 第 14 帧没有按钮：点暗场或卡片就收起（只用鼠标能玩通）。
func _clicked(event: InputEvent) -> void:
	var press: InputEventMouseButton = event as InputEventMouseButton
	if press == null or not press.pressed or press.button_index != MOUSE_BUTTON_LEFT:
		return
	if closable():
		_answer(ConfirmCardSpec.YES)


## 第 14 帧现在能不能收：亮出不到 SETTLE_MSEC 的点击、确认不算（RC-374：点“是”时连点，第二下会把说明卡点没，
## 看着像选了决斗就直接战败）。
func closable() -> bool:
	return (
		visible
		and _spec != null
		and _spec.kind == DuelChallengeCard.BLOCKED
		and Time.get_ticks_msec() - _shown_msec >= SETTLE_MSEC
	)


func _answer(value: int) -> void:
	hide()
	host.submit(Choice.answer(value))


func _rebuild() -> void:
	if not visible or _spec == null:
		return
	var k: float = _k()
	for child: Node in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	_yes = null
	_no = null
	var people: Array[Person] = [_spec.left_person, _spec.right_person]
	for index: int in 2:
		var key: StringName = _bust_key(people[index])
		_busts[index].texture = (
			_art.resolve(key, &"shared") as Texture2D if not key.is_empty() else null
		)
		_tall[index] = String(key).ends_with(":bust_tall")
		_rows[index] = _metric(key)
		if _tall[index] and _busts[index].texture != null:
			_rows[index] = tall_row(
				_rows[index],
				_metric(StringName(String(key).trim_suffix("_tall"))),
				_busts[index].texture.get_height()
			)
	var style: StyleBoxTexture = ParchmentSkin.panel(_art, k)
	style.content_margin_left = PAD.x * k
	style.content_margin_right = PAD.x * k
	# 用户 11-12 去掉结果行后卡片收矮：上边距让出半个封蜡，封蜡下沿到卡底之间问句与按钮上下居中。
	style.content_margin_top = (SEAL * 0.5 + GAP) * k
	style.content_margin_bottom = (GAP + 8) * k
	_panel.add_theme_stylebox_override(&"panel", style)
	_column.add_theme_constant_override(&"separation", roundi(14 * k))
	var head_color: Color = (
		ALARM if _spec.kind == DuelChallengeCard.CHALLENGED else ParchmentSkin.INK
	)
	_line(host.label(_spec.headline), head_color, 50, true)
	if _spec.kind == DuelChallengeCard.ASK and _spec.own_crew >= 0:
		var counts: TextRef = TextRef.ui(
			"combat.duel_challenge.crew", [_spec.own_crew, _spec.enemy_crew]
		)
		_line(host.label(counts), ALARM if _spec.crew_hint != null else ParchmentSkin.INK, 32)
		if _spec.crew_hint != null:
			_line(host.label(_spec.crew_hint), ALARM, 24)
	for index: int in _spec.lines.size():
		# 说明卡最后一行是“点击继续”，照教学羊皮纸卡的小字棕色（这张纸底色深，压暗一档看得清）。
		var more: bool = _spec.kind == DuelChallengeCard.BLOCKED and index == _spec.lines.size() - 1
		var color: Color = MORE if more else ParchmentSkin.INK
		_line(host.label(_spec.lines[index]), color, 26 if more else 36)
	if _spec.kind != DuelChallengeCard.BLOCKED:
		_footer(k)
	_seal.texture = UiSkinHd.texture(_art, "seal.duel")
	_fit()
	if is_instance_valid(_yes):
		_yes.grab_focus()
	_mark()


## 半身像：六位主角用 original:person:<人物号>:bust，其他人按头像号取 portrait 的 bust 变体；没有就不画。
func _bust_key(person: Person) -> StringName:
	if person == null:
		return &""
	# 主导 11-26：先取美术往下补长的 :bust_tall（原像素原位不动、画布加高，单挑卡专用），没有再用 :bust。
	var bases: Array[String] = ["original:person:%d" % person.id]
	var face: StringName = PortraitIds.person(person, PortraitIds.nation(person, Callable()))
	if not face.is_empty():
		bases.append(String(face))
	var keys: Array[StringName] = []
	for suffix: String in [":bust_tall", ":bust"]:
		for base: String in bases:
			keys.append(StringName(base + suffix))
	for key: StringName in keys:
		if not _art.asset_path(key, &"shared").is_empty():
			return key
	return &""


## 这张立绘要不要按头高归一（主导 11-26）：补长的 :bust_tall 一律归一；原 :bust 只有归一后图底仍出屏
## （到大腿类，眼下内容 ≥ EYE_LINE / HEAD_RULER 个眼嘴距）才归一，否则照旧按 BUST 边长摆，不露截断口。
## 美术补长图入库前 main 上腰像、胸像维持原样，入库后自动按头高归一。与分辨率无关（k 两边约掉）。
static func normalizes(row: Vector3, tall_art: bool) -> bool:
	var ruler: float = row.y - row.x
	if ruler <= 0.0:
		return false
	return tall_art or (row.z - row.x) * HEAD_RULER / ruler >= EYE_LINE


## :bust_tall 的眼、嘴、内容底行：表里有就用；还没有时（美术图先入库、表后补）借原 :bust 的眼、嘴行，
## 补长图原像素原位不动所以眼、嘴行相同，内容底取到图的最后一行。都没有返回零向量。
static func tall_row(own: Vector3, base: Vector3, height: int) -> Vector3:
	if own != Vector3.ZERO or base == Vector3.ZERO:
		return own
	return Vector3(base.x, base.y, height - 1)


## 立绘的眼、嘴、内容底行；表里没有返回零向量。
func _metric(key: StringName) -> Vector3:
	if key.is_empty():
		return Vector3.ZERO
	var shared: String = _art.art_directory.path_join("shared")
	if _metrics_root != _art.art_directory:
		_metrics_root = _art.art_directory
		var raw: Variant = JSON.parse_string(
			PackFiles.read_text(_art.art_directory.path_join(METRICS))
		)
		_metrics = raw if raw is Dictionary else {}
	var found: Variant = _metrics.get(_art.asset_path(key, &"shared").trim_prefix(shared + "/"))
	var listed: Array = found if found is Array else []
	var rows: PackedFloat64Array = PackedFloat64Array(listed)
	if rows.size() < 3:
		return Vector3.ZERO
	return Vector3(rows[0], rows[1], rows[2])


static func _shader(code: String) -> Shader:
	if not _shaders.has(code):
		var shader: Shader = Shader.new()
		shader.code = code
		_shaders[code] = shader
	return _shaders[code]


func _fit() -> void:
	var k: float = _k()
	var screen: Rect2 = get_viewport().get_visible_rect()
	var safe: Rect2 = DisplayLayout.safe_rect(screen.size)
	position = Vector2.ZERO
	size = screen.size
	_shade.position = Vector2.ZERO
	_shade.size = screen.size
	_panel.size = Vector2(minf(CARD_WIDTH * k, safe.size.x), 0)
	_panel.position = safe.get_center() - _panel.size * 0.5 + Vector2(0, 40 * k)
	var seal: float = SEAL * k
	_seal.size = Vector2(seal, seal)
	_seal.position = Vector2(safe.get_center().x - seal * 0.5, _panel.position.y - seal * 0.5)
	var card_bottom: float = _panel.position.y + _panel.get_combined_minimum_size().y
	var shade_top: float = maxf(screen.size.y - VIGNETTE * k, card_bottom + 8 * k)
	_vignette.position = Vector2(0, shade_top)
	_vignette.size = Vector2(screen.size.x, maxf(screen.size.y - shade_top, 0.0))
	for index: int in 2:
		var bust: TextureRect = _busts[index]
		var art: Texture2D = bust.texture
		bust.visible = art != null
		if art == null:
			continue
		# 整幅立绘不裁：袖子、手不会一刀直切；里侧伸到羊皮纸卡后面由卡盖住，下边 BUST_SINK 落到屏幕外，不露截断的腿。
		var tall: float = minf(BUST * k, screen.size.y * 0.87)
		var wide: float = tall * art.get_width() / maxf(art.get_height(), 1.0)
		var row: Vector3 = _rows[index]
		var top: float = screen.size.y - tall * (1.0 - BUST_SINK)
		bust.material = null
		if normalizes(row, _tall[index]) and art.get_height() > 0:
			var unit: float = HEAD_RULER * k / (row.y - row.x)
			tall = art.get_height() * unit
			wide = art.get_width() * unit
			top = screen.size.y - EYE_LINE * k - row.x * unit
			if FADE_ON and top + row.z * unit < screen.size.y:
				bust.material = _fade(row, art.get_height())
		# :bust_tall 画布比宽高，宽、高各按同一比例摆。
		bust.size = Vector2(wide, tall)
		var left: float = (
			BUST_MIDDLE.x * k - wide * 0.5
			if index == 0
			else screen.size.x - BUST_MIDDLE.y * k - wide * 0.5
		)
		bust.position = Vector2(
			_clear_card(left, wide, head(art), index == 0, screen.size.x, k), top
		)
	move_child(_panel, -1)
	move_child(_seal, -1)


## 内容底落在屏幕里：从肩线以下渐隐到内容底，透明处就是原来的截断线。
func _fade(row: Vector3, height: int) -> ShaderMaterial:
	var ruler: float = row.y - row.x
	var start: float = maxf(row.x + FADE_FROM * ruler, row.z - FADE_SPAN * ruler)
	var paint: ShaderMaterial = ShaderMaterial.new()
	paint.shader = _shader(FADE_SHADER)
	paint.set_shader_parameter(&"fade_from", start / height)
	paint.set_shader_parameter(&"fade_to", row.z / height)
	paint.set_shader_parameter(&"ink", Vector3(FADE_INK.r, FADE_INK.g, FADE_INK.b))
	paint.set_shader_parameter(&"inked", FADE_INKED)
	return paint


## 头的里侧离卡边不足 HEAD_GAP 时把立绘往外推（只外移、不内收），外沿到限为止。
func _clear_card(
	left: float, tall: float, span: Vector2, on_left: bool, width: float, k: float
) -> float:
	if span.y <= span.x:
		return left
	if on_left:
		var inward: float = left + span.y * tall - (_panel.position.x - HEAD_GAP * k)
		var room: float = left + span.x * tall - HEAD_LEFT_LIMIT * k
		return left - clampf(inward, 0.0, maxf(room, 0.0))
	var overlap: float = _panel.position.x + _panel.size.x + HEAD_GAP * k - (left + span.x * tall)
	var space: float = width - HEAD_RIGHT_LIMIT * k - (left + span.y * tall)
	return left + clampf(overlap, 0.0, maxf(space, 0.0))


## 立绘头部的左右外框（占图宽比例，x 左 y 右）；读不出返回 (0, 0)，调用方按原位摆。
static func head(art: Texture2D) -> Vector2:
	if art == null:
		return Vector2.ZERO
	var key: String = (
		art.resource_path if not art.resource_path.is_empty() else str(art.get_instance_id())
	)
	if _heads.has(key):
		return _heads[key]
	var span: Vector2 = Vector2.ZERO
	var image: Image = art.get_image()
	if image != null:
		if image.is_compressed():
			image.decompress()
		var used: Rect2i = image.get_used_rect()
		# 按图宽量头部行数：:bust_tall 往下补长后，头仍在原 512 方图的上部。
		var square: int = mini(image.get_width(), image.get_height())
		var bottom: int = mini(used.end.y, used.position.y + ceili(square * HEAD_ROWS))
		var low: int = image.get_width()
		var high: int = -1
		for y: int in range(used.position.y, bottom):
			for x: int in range(used.position.x, used.end.x):
				if image.get_pixel(x, y).a > HEAD_ALPHA:
					low = mini(low, x)
					break
			for x: int in range(used.end.x - 1, used.position.x - 1, -1):
				if image.get_pixel(x, y).a > HEAD_ALPHA:
					high = maxi(high, x)
					break
		if high >= low:
			span = Vector2(float(low) / image.get_width(), float(high + 1) / image.get_width())
	_heads[key] = span
	return span


func _line(text: String, color: Color, size: int, bold: bool = false) -> Label:
	var line: Label = Label.new()
	line.text = text
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ParchmentSkin.text(line, color, ceili(size * _k()), bold)
	_column.add_child(line)
	return line


func _footer(k: float) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", roundi(24 * k))
	var spacer: Control = Control.new()
	spacer.custom_minimum_size = Vector2(0, 10 * k)
	_column.add_child(spacer)
	if _spec.notice:
		var accept: String = host.label(TextRef.ui("combat.duel_challenge.accept"))
		_yes = _button(accept, ConfirmCardSpec.YES)
		row.add_child(_yes)
	else:
		_yes = _button(host.label(TextRef.ui("common.yes")), ConfirmCardSpec.YES)
		row.add_child(_yes)
		_no = _button(host.label(TextRef.ui("common.no")), ConfirmCardSpec.NO)
		row.add_child(_no)
	_column.add_child(row)


func _button(text: String, value: int) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(_answer.bind(value))
	button.focus_entered.connect(_mark)
	button.mouse_entered.connect(button.grab_focus)
	return button


## 有焦点的是金色主按钮，另一个是木色深底按钮（效果图“否”是深底奶油字）。
func _mark() -> void:
	var k: float = _k()
	for button: Button in [_yes, _no]:
		if not is_instance_valid(button):
			continue
		var selected: bool = button.has_focus()
		ParchmentSkin.button(button, _art, "primary" if selected else "step", ceili(34 * k))
		button.custom_minimum_size = (ON_SIZE if selected else OFF_SIZE) * k
