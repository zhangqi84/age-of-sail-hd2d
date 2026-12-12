# 单挑甲板读招一手的结算（交互分镜第 10 步，定稿 B/10）：谁赢下这一手、原因、双方各被推多少、紫色效果标签。
# 两种摆法：
# - 舞台（正式单挑）：亮牌那一拍过后两张牌收走，结论用大字写在舞台中央，不带底框，下面一条金线、原因、推动、标签；
# - 横幅（新手引导讲解条）：两张牌留在桌上，结算照旧写在顶部羊皮纸横幅里。
# 字号按设计像素记在 meta "pt"，由牌桌随界面缩放。
class_name HdDuelDeckSettle
extends PanelContainer

const DARK_INK: Color = Color("2a1d12")
const PURPLE: Color = Color("8a4fd0")
const PARCHMENT: Color = Color("ead8ae")
const CREAM: Color = Color("f6ecd2")
## 舞台摆法原因、推动两行的米黄字与垫底的半透明深色横带（B/10；界面不用白字）。
const BEIGE: Color = Color("ecd9a8")
const BAND: Color = Color(0.1, 0.07, 0.04, 0.72)
const GOLD: Color = Color("c4963c")
## 舞台摆法的设计宽度（1920 下），横幅摆法沿用 800。
const STAGE_WIDTH: float = 900.0
const BANNER_WIDTH: float = 800.0
## 舞台摆法的上沿（1920×1080 设计坐标）：顶栏底板下沿（246）之下留出间距，在顶栏下方的天空里（B/10，主导 11-21）。
const STAGE_TOP: float = 260.0
## 横带左右留白（设计像素）：渐隐段落在字外。
const FADE: float = 96.0
## 方案 D 侧移：离人物、离屏幕边的留空（设计像素），身体取上半截（头和上身）判定。
const GAP: float = 24.0
const EDGE: float = 8.0
const UPPER: float = 0.55
## 倒地者最多被终局牌组遮住的宽度比例（只遮到脚）。
const FEET: float = 0.3
## 右上对手牌背扇形与已出木框那一块（设计坐标，见 HdDuelDeckFoe.AREA）。
const ROW: Rect2 = HdDuelDeckFoe.AREA

## 为真时按舞台摆法（正式单挑），否则按横幅摆法（新手引导讲解条）。
var stage: bool = true
var verdict: Label
var reason: Label
var pushes: Label
var tags: HFlowContainer
## 视图给的回调：两人整身在屏幕上的范围（全局坐标，[主角, 对手]）；空时只居中。
var avoid: Callable
## 本次摆法：0 居中、-1 主角外侧、1 对手外侧（用例与夹具读）。
var side: int = 0
var _rule: ColorRect
var _rule_box: CenterContainer
var _band: PanelContainer
var _k: float = 1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column: VBoxContainer = VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	verdict = _label()
	column.add_child(verdict)
	_rule = ColorRect.new()
	_rule.color = GOLD
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rule_box = CenterContainer.new()
	_rule_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rule_box.add_child(_rule)
	column.add_child(_rule_box)
	# 原因、推动两行垫一条半透明深色横带，压在海面、栏杆上也读得清（B/10）。
	var lines: VBoxContainer = VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reason = _label()
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(reason)
	pushes = _label()
	lines.add_child(pushes)
	_band = PanelContainer.new()
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_band.add_child(lines)
	column.add_child(_band)
	tags = HFlowContainer.new()
	tags.alignment = FlowContainer.ALIGNMENT_CENTER
	tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(tags)
	add_child(column)
	hide()
	set_stage(true)


## 切换摆法：字号、颜色、描边与金线一起换。
func set_stage(on: bool) -> void:
	stage = on
	var sizes: Array[float] = [64.0, 34.0, 28.0]
	if not on:
		sizes = [30.0, 20.0, 20.0]
	for index: int in 3:
		var label: Label = [verdict, reason, pushes][index]
		label.set_meta(&"pt", sizes[index])
	# 舞台上没有底框：结论深墨字加羊皮色粗描边；原因、推动米黄字垫深色横带。
	verdict.add_theme_color_override(&"font_outline_color", PARCHMENT)
	verdict.add_theme_constant_override(&"outline_size", 14 if on else 0)
	for label: Label in [reason, pushes]:
		label.add_theme_color_override(&"font_color", BEIGE if on else DARK_INK)
	_rule_box.visible = on
	# 舞台上横带按字宽收拢，原因句短，不折行（折行会把横带挤窄、句子断在半截）。
	reason.autowrap_mode = (TextServer.AUTOWRAP_OFF if on else TextServer.AUTOWRAP_WORD_SMART)
	_skin_band()


## 填一手的结果。winner：1 你赢、-1 对手赢、0 平手。
func fill(catalog: DeckDuelCatalog, report: Dictionary, winner: int, ashore: bool = false) -> void:
	var verdicts: Dictionary = {1: "verdict_win", -1: "verdict_lose", 0: "verdict_even"}
	verdict.text = catalog.say("ui", str(verdicts[winner]))
	# 结论大字照定稿一律深墨字，输了也不用红字（用户 11-20）。
	verdict.add_theme_color_override(&"font_color", DARK_INK)
	reason.text = catalog.say("notes", str(report.get("note", "")))
	reason.visible = not reason.text.is_empty()
	var push_enemy: int = report.get("push_enemy", 0)
	var push_player: int = report.get("push_player", 0)
	pushes.text = catalog.say("ui", "result_pushes", [push_enemy, push_player])
	for child: Node in tags.get_children():
		tags.remove_child(child)
		child.queue_free()
	var effects: Array = report.get("effects", [])
	for row: Variant in effects:
		if row is Dictionary:
			var effect: Dictionary = row
			tags.add_child(_tag(catalog, effect, ashore))


## 随界面缩放重设底框、金线与标签底；banner 是横幅摆法用的羊皮纸横幅（牌桌按切图给）。
func skin(k: float, banner: StyleBox) -> void:
	_k = k
	if stage:
		var empty: StyleBoxEmpty = StyleBoxEmpty.new()
		empty.set_content_margin_all(12 * k)
		add_theme_stylebox_override(&"panel", empty)
	else:
		add_theme_stylebox_override(&"panel", banner)
	_rule.custom_minimum_size = Vector2(420, 3) * k
	_skin_band()
	for tag: Node in tags.get_children():
		(tag as Label).add_theme_stylebox_override(
			&"normal", HdDuelDeckFrame.trigger_style(k, PURPLE)
		)


## 摆位：area 是牌桌大小，origin、k 是设计稿到屏幕的换算。舞台摆法水平居中；横幅摆法在顶部。
## 舞台摆法压到两人头和上身时整块原样侧移（方案 D，主导 11-21），见 _dodge。
func place(origin: Vector2, k: float) -> void:
	var width: float = (STAGE_WIDTH if stage else BANNER_WIDTH) * k
	# reset_size 会缩到内容宽：先缩再撑回设计宽，再按实际宽居中。
	reset_size()
	var used: float = size.x
	size = Vector2(maxf(width, size.x), size.y)
	var spot: Vector2 = Vector2(origin.x + 960.0 * k, origin.y + (STAGE_TOP if stage else 76.0) * k)
	side = 0
	if stage:
		spot = _dodge(origin, k, used, spot)
	position = Vector2(spot.x - size.x * 0.5, spot.y)


## 方案 D：居中（定稿）压到两人的头或上身时，整块（含横带渐隐段）挪到主角外侧，右缘离主角留 GAP；
## 主角外侧放不下（主角贴左边）就镜像到对手右侧，与右上已出、牌背那一排相交时上沿下移到那排之下。
## 两侧都放不下照旧居中。判定用视图给的实际身体范围，不按距离写死。返回内容中心 x 与上沿 y。
func _dodge(origin: Vector2, k: float, used: float, spot: Vector2) -> Vector2:
	var bodies: Array[Rect2] = bodies()
	var tall: float = size.y
	if bodies.size() < 2 or not _hits(Rect2(spot.x - used * 0.5, spot.y, used, tall), bodies):
		return spot
	var left: float = bodies[0].position.x - GAP * k - used * 0.5
	if left - used * 0.5 >= origin.x + EDGE * k:
		side = -1
		return Vector2(left, spot.y)
	var right: float = bodies[1].end.x + GAP * k + used * 0.5
	if right + used * 0.5 > origin.x + (1920.0 - EDGE) * k:
		return spot
	side = 1
	var row: Rect2 = Rect2(origin + ROW.position * k, ROW.size * k)
	if Rect2(right - used * 0.5, spot.y, used, tall).intersects(row):
		return Vector2(right, row.end.y + GAP * k)
	return Vector2(right, spot.y)


## 两人头和上身的范围（牌桌坐标）：视图给的整身范围取上半截；横躺（比高宽，倒地）的整块保留。
## 两人在牌桌坐标里的范围。whole 为假时站着的只算上半身（结算块的判法）；为真时整身（终局牌）。
func bodies(whole: bool = false) -> Array[Rect2]:
	var found: Array[Rect2] = []
	if not avoid.is_valid():
		return found
	var rects: Array[Rect2] = []
	var got: Array = avoid.call()
	rects.assign(got)
	var parent: Control = get_parent() as Control
	var shift: Vector2 = parent.get_global_rect().position if parent != null else Vector2.ZERO
	for rect: Rect2 in rects:
		var keep: float = 1.0 if whole or rect.size.x > rect.size.y else UPPER
		found.append(Rect2(rect.position - shift, Vector2(rect.size.x, rect.size.y * keep)))
	return found


static func _hits(block: Rect2, bodies: Array[Rect2]) -> bool:
	for body: Rect2 in bodies:
		if block.intersects(body):
			return true
	return false


## 横带：舞台摆法是半透明深色圆角条（左右留宽边），横幅摆法不要。
func _skin_band() -> void:
	if not stage:
		_band.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
		return
	# 两端渐隐（定稿 B/10 的横带也是虚边）：一步之内两人站得近，横带两端会落到人身上，
	# 实色整块会把人压黑（主导 11-21）；中段照旧深色垫字，左右多留 FADE 宽让渐隐落在字外。
	var fade: Gradient = Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.18, 0.82, 1.0])
	var clear: Color = Color(BAND, 0.0)
	fade.colors = PackedColorArray([clear, BAND, BAND, clear])
	var strip: GradientTexture2D = GradientTexture2D.new()
	strip.gradient = fade
	strip.width = 256
	strip.height = 4
	var band: StyleBoxTexture = StyleBoxTexture.new()
	band.texture = strip
	band.content_margin_left = FADE * _k
	band.content_margin_right = FADE * _k
	band.content_margin_top = 8 * _k
	band.content_margin_bottom = 10 * _k
	_band.add_theme_stylebox_override(&"panel", band)


func _tag(catalog: DeckDuelCatalog, effect: Dictionary, ashore: bool) -> Label:
	var source: String = catalog.say("sources", str(effect.get("source", "")))
	var title: String = str(effect.get("name", ""))
	var text: String = catalog.say_place(ashore, "effects", str(effect.get("effect", "")))
	var line: String = "%s·%s：%s" % [source, title, text] if not title.is_empty() else text
	var tag: Label = _label(20.0)
	tag.text = line
	tag.add_theme_color_override(&"font_color", CREAM)
	tag.add_theme_stylebox_override(&"normal", HdDuelDeckFrame.trigger_style(_k, PURPLE))
	return tag


static func _label(points: float = 20.0) -> Label:
	var label: Label = Label.new()
	label.set_meta(&"pt", points)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override(&"font_color", DARK_INK)
	label.add_theme_font_size_override(&"font_size", roundi(points))
	return label


## 终局牌摆位（第二批 6，用户 11-21；主导 11-23 定顺序）。返回牌组左上角（牌桌坐标），人用整身范围：
## ① 倒地者与站立者之间的空隙放得下整组（左右各留 GAP）就居中放进去；
## ② 否则挪到站立者外侧；再不行整组下移到站立者脚下 GAP 处，横向依次试原位、倒地者右侧、左侧
##    （倒地者只许被下托遮到脚：重叠不超过 FEET 宽）；
## ③ 都不行保持原位。不压人时原位不动。
func end_spot(block: Rect2, origin: Vector2, k: float) -> Vector2:
	var found: Array[Rect2] = bodies(true)
	if not _hits(block, found):
		return block.position
	var standing: Array[Rect2] = []
	var lying: Array[Rect2] = []
	for body: Rect2 in found:
		(lying if body.size.x > body.size.y else standing).append(body)
	var left: float = origin.x + EDGE * k
	var right: float = origin.x + (1920.0 - EDGE) * k
	var floor_y: float = origin.y + (1080.0 - EDGE) * k
	var gap: float = GAP * k
	var tries: Array[Vector2] = []
	if standing.size() == 1 and lying.size() == 1:
		var near: Rect2 = lying[0] if lying[0].position.x < standing[0].position.x else standing[0]
		var far: Rect2 = standing[0] if near == lying[0] else lying[0]
		var room: float = far.position.x - near.end.x
		if room - 2.0 * gap >= block.size.x:
			tries.append(Vector2(near.end.x + (room - block.size.x) * 0.5, block.position.y))
	for body: Rect2 in standing:
		var outside: bool = lying.is_empty() or body.position.x > lying[0].position.x
		var x: float = body.end.x + gap if outside else body.position.x - gap - block.size.x
		tries.append(Vector2(x, block.position.y))
	var feet: float = block.position.y
	for body: Rect2 in standing:
		feet = maxf(feet, body.end.y + gap)
	var columns: Array[float] = [block.position.x]
	for body: Rect2 in lying:
		columns.append_array([body.end.x + gap, body.position.x - gap - block.size.x])
	for x: float in columns:
		tries.append(Vector2(x, feet))
	for spot: Vector2 in tries:
		var moved: Rect2 = Rect2(spot, block.size)
		if moved.position.x < left or moved.end.x > right or moved.end.y > floor_y:
			continue
		if _hits(moved, standing) or not _feet_only(moved, lying):
			continue
		return spot
	return block.position


static func _feet_only(block: Rect2, lying: Array[Rect2]) -> bool:
	for body: Rect2 in lying:
		var cover: Rect2 = block.intersection(body)
		if cover.size.x > body.size.x * FEET:
			return false
	return true
