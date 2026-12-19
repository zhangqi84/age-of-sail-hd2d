# RC-156：造船厂买船、造船的单件画面（ui-hd2d.md §6.6.1，用户 2026-10-31 选 C 版加属性区 S1）。
# 接管 ShipDetailSpec。背景、老板立绘、顶栏与名牌仍由 FacilityView 画，
# 本视图叠在上面画船图卡面板（标题、船图、翻页、属性表、价格）和对话框（介绍、问句、是/否）。
# 数据全由规则层下发：翻页只回 PREV / NEXT，由规则层算出新一项再问；界面只排版、加千分位与金块拆分。
# 键鼠与手柄：←→、LB/RB（PageUp/PageDown）、滚轮翻页；↑↓ 在是/否之间切换焦点；右键、Esc、B 取消（经 GameUi）。
# 坐标按 1920×1080 设计稿，原点与倍率跟 FacilityView 同一套（design_area），与老板立绘、名牌对齐。
class_name ShipDetailView
extends UiScreen

const PANEL: Rect2 = Rect2(24, 112, 1176, 640)
const NAME_X: float = 72.0
const TITLE_MIDDLE: float = 166.0
const SUBTITLE_GAP: float = 20.0
## RC-410（用户 11-27 选 A）：无防暴风保护的船型在标题行“新造／二手 N 号”后面带红签“不耐暴风雨”。
## 签高、左右内边距、圆角、描边（1920 设计像素），字号（设计单位，同其他字号乘 1.5 为像素）。
const STORM_HEIGHT: float = 46.0
const STORM_PAD: float = 16.0
const STORM_RADIUS: float = 6.0
const STORM_EDGE: float = 2.0
const STORM_SIZE: float = 20.0
## 深红底、浅米字（禁用白字），描边再深一档。
const STORM_FILL: Color = Color8(138, 36, 24)
const STORM_INK: Color = Color8(244, 230, 200)
const STORM_BORDER: Color = Color8(96, 22, 14)
## 二手页“立刻到手”说明靠标题栏右端，与属性表右缘对齐（RC-219）。
const READY_RIGHT: float = 1160.0
## 右侧说明与左边副标题、红签之间至少留的空（1920 设计像素）。
const READY_GAP: float = 16.0
const PICTURE: Rect2 = Rect2(64, 244, 720, 405)
const OUTLINE: float = 3.0
## 线稿图框的细描边（船-03 方案 A）。
const LINEART_OUTLINE: float = 1.0
const PAGER_CENTER: Vector2 = Vector2(424, 689)
## 翻页箭头点击区边长与离页码中心的距离。
const ARROW: float = 48.0
const ARROW_OFFSET: float = 88.0
const STATS_LEFT: float = 824.0
const STATS_RIGHT: float = 1160.0
const STATS_TOP: float = 244.0
const STATS_ROW: float = 76.0
const STAT_ICON: float = 40.0
const STAT_GAP: float = 12.0
const PRICE: Rect2 = Rect2(812, 576, 360, 120)
const PRICE_ICON_X: float = 832.0
const PRICE_LABEL_Y: float = 610.0
const PRICE_VALUE_RIGHT: float = 1152.0
const PRICE_VALUE_Y: float = 660.0
## 对话框最小矩形；底边固定，文字多时按内容往上长（用户 10-31：文字不许伸到按钮区）。
const DIALOG: Rect2 = Rect2(752, 872, 1152, 184)
## 名牌（同 §6.1），写设施称呼“造船厂老板”。
const PLATE: Rect2 = Rect2(776, 832, 240, 52)
## 对话框内边距：左右、上（让开名牌）、下。
const DIALOG_PAD_X: float = 40.0
const DIALOG_PAD_TOP: float = 40.0
const DIALOG_PAD_BOTTOM: float = 32.0
## 右侧按钮栏：“是”在上、“否”在下，竖排；与文字区隔开 COLUMN_GAP。
const ANSWER: Vector2 = Vector2(160, 60)
const ANSWER_GAP: float = 12.0
const COLUMN_GAP: float = 40.0
## 按钮栏上下留白：两枚按钮加留白正好放进最小对话框（60×2+12+24×2=180 ≤ 184）。
const ANSWER_PAD: float = 24.0
## 介绍与问句之间的行距。
const QUESTION_GAP: float = 14.0
## 字号（设计单位，1920 下乘 1.5 为像素）。
const NAME_SIZE: float = 40.0
const SMALL_SIZE: float = 18.0
const VALUE_SIZE: float = 26.0
const PRICE_SIZE: float = 30.0
const BODY_SIZE: float = 20.0
const BRASS: Color = Color("b0843e")
const AMOUNT: Color = Color("7a4a12")
const CARD_FILL: Color = Color("cfc092")
## 标题下的细线（用户 2026-11-04 定 D：整个面板换羊皮纸，标题不再是木条）。
const TITLE_RULE: Rect2 = Rect2(44, 224, 1136, 3)
## 属性行：图标键、标签键。
const STATS: Array[Array] = [
	["status.durability", "shipyard.detail_durability"],
	["status.crew", "shipyard.detail_crew"],
	["info.cargo", "shipyard.detail_cargo"],
	["status.cannon", "shipyard.detail_cannons"],
]
## HdFramedButton 各状态用的切图（同 VoyageLogView）。
const BUTTON_STATES: Array = [
	[&"normal", "normal"],
	[&"hover", "focus"],
	[&"focus", "focus"],
	[&"pressed", "pressed"],
	[&"hover_pressed", "pressed"],
	[&"disabled", "disabled"],
]

var _spec: ShipDetailSpec
var _art: ArtResolver
var _origin: Vector2 = Vector2.ZERO
## 1920 设计像素到屏幕像素的倍率。
var _k: float = 1.0
var _panel: PanelContainer
var _title_bar: Panel
var _name: Label
var _subtitle: Label
var _ready_note: Label
## RC-410 不耐暴风雨红签。
var _storm: Label
var _card: Control
var _picture: TextureRect
var _previous: Button
var _next: Button
var _page: Label
var _rules: Control
var _stat_icons: Array[TextureRect] = []
var _stat_labels: Array[Label] = []
var _stat_values: Array[Label] = []
var _price_box: Panel
var _price_icon: TextureRect
var _price_label: Label
var _price: Label
var _dialog: Panel
var _plate: Label
var _intro: Label
var _question: Label
var _yes: Button
var _no: Button
## 本次排版后的对话框矩形（1920 设计单位），测试与名牌定位用。
var _dialog_rect: Rect2 = DIALOG
## 翻页作答时焦点在“否”：规则层再问下一页时焦点仍落在“否”（GameUi 作答时会先收起本视图）。
var _keep_no: bool = false
## 羊皮纸切图取的是哪个界面倍率；0 表示还没取。
var _paper_factor: float = 0.0


func covers_dialogue() -> bool:
	return true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_title_bar = _box()
	_name = _label(ParchmentSkin.INK, true)
	_subtitle = _label(ParchmentSkin.MUTED)
	_ready_note = _label(ParchmentSkin.MUTED)
	_ready_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_storm = _label(STORM_INK, true)
	_storm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_storm.hide()
	_card = Control.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.draw.connect(_draw_card)
	add_child(_card)
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	_previous = _arrow("◁", _turn.bind(ShipDetailSpec.PREV))
	_next = _arrow("▷", _turn.bind(ShipDetailSpec.NEXT))
	_page = _label(ParchmentSkin.INK)
	_page.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rules = Control.new()
	_rules.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rules.draw.connect(_draw_rules)
	add_child(_rules)
	for _row: Array in STATS:
		_stat_icons.append(_icon())
		_stat_labels.append(_label(ParchmentSkin.MUTED))
		var value: Label = _label(ParchmentSkin.INK, true)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_stat_values.append(value)
	_price_box = _box()
	_price_icon = _icon()
	_price_label = _label(ParchmentSkin.MUTED)
	_price = _label(AMOUNT, true)
	_price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_dialog = _box()
	_plate = _label(UiSkinHd.CREAM, true)
	_plate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intro = _label(UiSkinHd.CREAM)
	_intro.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_question = _label(UiSkinHd.TITLE, true)
	_question.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_yes = _button(_answer.bind(ShipDetailSpec.YES))
	_no = _button(_answer.bind(ShipDetailSpec.NO))
	_yes.focus_neighbor_bottom = _no.get_path()
	_no.focus_neighbor_top = _yes.get_path()
	UiScale.listen(_layout)
	hide()


## 接管船只单件画面；翻页后再次收到时原地刷新，焦点留在原来的是/否上。
func present(menu: MenuSpec) -> bool:
	if menu.id != ShipDetailSpec.MENU or not menu is ShipDetailSpec:
		return false
	if HdMenuLayout.art == null:
		return false
	var keep_no: bool = _keep_no
	_keep_no = false
	_spec = menu as ShipDetailSpec
	if _art != HdMenuLayout.art:
		_set_art(HdMenuLayout.art)
	_refresh()
	show()
	_layout()
	(_no if keep_no else _yes).grab_focus()
	return true


func can_turn() -> bool:
	return visible and _spec != null and _spec.pages > 1


func spec() -> ShipDetailSpec:
	return _spec


## ←→、LB/RB、滚轮翻页；↑↓ 切换是/否；确认按下焦点按钮。取消交 GameUi。
func handle_input(event: InputEvent) -> bool:
	for action: StringName in [&"app_left", &"app_page_up", &"app_scroll_up"]:
		if GameInputActions.pressed(event, action, true):
			_turn(ShipDetailSpec.PREV)
			return true
	for action: StringName in [&"app_right", &"app_page_down", &"app_scroll_down"]:
		if GameInputActions.pressed(event, action, true):
			_turn(ShipDetailSpec.NEXT)
			return true
	if (
		GameInputActions.pressed(event, &"app_up", true)
		or GameInputActions.pressed(event, &"app_down", true)
	):
		(_yes if get_viewport().gui_get_focus_owner() == _no else _no).grab_focus()
		return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		var focused: Button = get_viewport().gui_get_focus_owner() as Button
		if focused in [_yes, _no]:
			focused.pressed.emit()
		return true
	return false


func _set_art(art: ArtResolver) -> void:
	_art = art
	_paper_factor = 0.0
	_dialog.add_theme_stylebox_override(&"panel", UiSkinHd.thin(art, &"hd2d.dialog.frame"))
	_plate.add_theme_stylebox_override(&"normal", UiSkin.box(art, &"hd2d.nameplate"))
	for index: int in STATS.size():
		var icon_key: String = STATS[index][0]
		_stat_icons[index].texture = UiSkinHd.icon_or_blank(art, icon_key)
	_price_icon.texture = UiSkinHd.icon_or_blank(art, "status.gold")
	# 确认稿按钮高 60：只留切图左右边距，上下不撑高（同 VoyageLogView）。
	for row: Array in BUTTON_STATES:
		var state: StringName = row[0]
		var slice: String = row[1]
		var source: StyleBox = UiSkin.box(art, StringName("hd2d.button." + slice))
		var style: StyleBox = source.duplicate() as StyleBox
		style.content_margin_top = 0
		style.content_margin_bottom = 0
		for button: Button in [_yes, _no]:
			button.add_theme_stylebox_override(state, style)


func _refresh() -> void:
	_name.text = _text(_spec.title)
	_subtitle.text = _text(
		(
			TextRef.ui("shipyard.detail_new")
			if _spec.stock_no <= 0
			else TextRef.ui("shipyard.detail_used", [_spec.stock_no])
		)
	)
	_ready_note.text = _ready_text()
	_storm.visible = _spec.storm_prone
	_storm.text = _text(TextRef.ui("shipyard.detail_storm"))
	# 船-03（用户 11-16 选 C 墨线稿）：羊皮纸单件画面与选船名单同用 ShipArt，先取线稿、未入库退回彩图；
	# 两样都没有时只画空卡（ShipArt 先查共享索引，免得严格模式报缺图）。
	_picture.texture = ShipArt.picture(_art, _spec.ship_type)
	var lineart: bool = ShipArt.is_lineart(_picture.texture)
	_picture.self_modulate = ShipArt.LINEART_INK if lineart else Color.WHITE
	# 用户 11-18 选 A：线稿直接印在面板羊皮纸上（不铺底色、只留细描边），墨线深褐。
	_picture.material = ShipArt.ink_material() if lineart else null
	_card.queue_redraw()
	_page.text = _text(TextRef.ui("shipyard.detail_page", [_spec.page, _spec.pages]))
	var paged: bool = _spec.pages > 1
	for arrow: Button in [_previous, _next]:
		arrow.disabled = not paged
	var values: Array[TextRef] = [
		(
			TextRef.ui("shipyard.detail_number", [_spec.durability_max])
			if _spec.stock_no <= 0
			else TextRef.ui("shipyard.detail_pair", [_spec.durability, _spec.durability_max])
		),
		TextRef.ui("shipyard.detail_crew_range", [_spec.crew_min, _spec.crew_max]),
		TextRef.ui("shipyard.detail_number", [_spec.cargo]),
		TextRef.ui("shipyard.detail_number", [_spec.cannons]),
	]
	for index: int in STATS.size():
		var caption: String = STATS[index][1]
		_stat_labels[index].text = _text(TextRef.ui(caption))
		_stat_values[index].text = _text(values[index])
	_price_label.text = _text(TextRef.ui("shipyard.detail_price"))
	_price.text = _text(DisplayFormat.purse(_spec.price))
	_sync_plate()
	_intro.text = _text(_spec.intro) if _spec.intro != null else ""
	_question.text = _text(_spec.question) if _spec.question != null else ""
	_yes.text = _text(TextRef.ui("common.yes"))
	_no.text = _text(TextRef.ui("common.no"))
	_card.queue_redraw()
	_rules.queue_redraw()


## 宿主改界面倍率（UiScale.rescale_controls）后按设计稿重排，字号以本视图为准。
func refresh_ui_scale() -> void:
	_layout()


func _layout() -> void:
	if not visible or _spec == null:
		return
	var facility: FacilityView = host.facility_view if host != null else null
	var scale: float = 1.0
	if is_instance_valid(facility):
		_origin = facility.design_area().position
		scale = facility.layout_scale()
	else:
		var design: Rect2 = DisplayLayout.design_rect(get_viewport().get_visible_rect().size)
		_origin = design.position
		scale = design.size.x / 1280.0
	_k = scale / 1.5
	_dress_paper()
	# 先定字号再摆位置：标签按旧字号撑大后不会自己缩回，右对齐的数值会往右下偏。
	_apply_fonts()
	_place(_panel, PANEL)
	_place(_title_bar, TITLE_RULE)
	var name_width: float = _name.get_minimum_size().x / _k
	_place(_name, Rect2(NAME_X, TITLE_MIDDLE - 48, name_width, 96))
	_place(_subtitle, Rect2(NAME_X + name_width + SUBTITLE_GAP, TITLE_MIDDLE - 48, 400, 96))
	var used: float = NAME_X + name_width + SUBTITLE_GAP + _subtitle.get_minimum_size().x / _k
	if _spec.storm_prone:
		used = _layout_storm(used)
	# RC-410（主导 11-27）：右侧“立刻到手，新造要等 N 天”只占标题行剩下的宽度，放不下就在逗号处断成两行
	# （高度仍在标题行内），不压副标题与红签（至少隔 READY_GAP）。不用自动折行：它会把标签撑高、字掉出标题行。
	var note_left: float = used + READY_GAP
	_ready_note.text = _ready_text()
	_ready_note.custom_minimum_size = Vector2.ZERO
	if _ready_note.get_minimum_size().x / _k > READY_RIGHT - note_left:
		_ready_note.text = _two_lines(_ready_note.text)
	_place(_ready_note, Rect2(note_left, TITLE_MIDDLE - 48, READY_RIGHT - note_left, 96))
	_place(_card, PICTURE.grow(OUTLINE))
	_place(_picture, PICTURE)
	_place(_page, Rect2(PAGER_CENTER - Vector2(60, ARROW * 0.5), Vector2(120, ARROW)))
	var offset: Vector2 = Vector2(ARROW_OFFSET, 0)
	var half: Vector2 = Vector2(ARROW, ARROW) * 0.5
	_place(_previous, Rect2(PAGER_CENTER - offset - half, Vector2(ARROW, ARROW)))
	_place(_next, Rect2(PAGER_CENTER + offset - half, Vector2(ARROW, ARROW)))
	_place(_rules, Rect2(Vector2.ZERO, Vector2(1920, 1080)))
	for index: int in STATS.size():
		var top: float = STATS_TOP + index * STATS_ROW
		var icon_top: float = top + (STATS_ROW - STAT_ICON) * 0.5
		_place(_stat_icons[index], Rect2(STATS_LEFT, icon_top, STAT_ICON, STAT_ICON))
		var label_x: float = STATS_LEFT + STAT_ICON + STAT_GAP
		_place(_stat_labels[index], Rect2(label_x, top, 160, STATS_ROW))
		_place(_stat_values[index], Rect2(label_x, top, STATS_RIGHT - label_x, STATS_ROW))
	_place(_price_box, PRICE)
	var icon_top: float = PRICE_LABEL_Y - STAT_ICON * 0.5
	_place(_price_icon, Rect2(PRICE_ICON_X, icon_top, STAT_ICON, STAT_ICON))
	var price_label_x: float = PRICE_ICON_X + STAT_ICON + STAT_GAP
	_place(_price_label, Rect2(price_label_x, PRICE_LABEL_Y - 24, 200, 48))
	var price_width: float = PRICE_VALUE_RIGHT - PRICE_ICON_X
	_place(_price, Rect2(PRICE_ICON_X, PRICE_VALUE_Y - 30, price_width, 60))
	_layout_dialog()
	_card.queue_redraw()
	_rules.queue_redraw()


## 红签摆在副标题（“新造”“二手 N 号”）右边，与标题行垂直居中；宽度随字。返回签右缘（设计像素）。
func _layout_storm(left: float) -> float:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = STORM_FILL
	style.border_color = STORM_BORDER
	style.set_border_width_all(maxi(1, roundi(STORM_EDGE * _k)))
	style.set_corner_radius_all(roundi(STORM_RADIUS * _k))
	style.content_margin_left = STORM_PAD * _k
	style.content_margin_right = STORM_PAD * _k
	_storm.add_theme_stylebox_override(&"normal", style)
	_storm.custom_minimum_size = Vector2.ZERO
	var width: float = _storm.get_minimum_size().x / _k
	var top: float = TITLE_MIDDLE - STORM_HEIGHT * 0.5
	_place(_storm, Rect2(left + SUBTITLE_GAP, top, width, STORM_HEIGHT))
	return left + SUBTITLE_GAP + width


## 羊皮纸切图按界面倍率缩放，换窗口大小要重取，否则四角花饰还是旧尺寸。
func _dress_paper() -> void:
	if is_equal_approx(_paper_factor, UiScale.factor):
		return
	_paper_factor = UiScale.factor
	_panel.add_theme_stylebox_override(&"panel", ParchmentSkin.box(_art, "panel"))
	_title_bar.add_theme_stylebox_override(&"panel", ParchmentSkin.box(_art, "rule"))
	_price_box.add_theme_stylebox_override(&"panel", ParchmentSkin.box(_art, "field"))


## 在第一个逗号后断行（中文“，”或西文“, ”）；没有逗号原样返回。
static func _two_lines(text: String) -> String:
	for mark: String in ["，", ", "]:
		var at: int = text.find(mark)
		if at >= 0 and at + mark.length() < text.length():
			return (
				text.substr(0, at + mark.length()).strip_edges()
				+ "\n"
				+ text.substr(at + mark.length())
			)
	return text


## 二手船与新造的差别写在标题栏（RC-219）：本港能造写要等几天，造不了只写立刻到手；新造页不写。
func _ready_text() -> String:
	if _spec.stock_no <= 0:
		return ""
	if _spec.build_days < 0:
		return _text(TextRef.ui("shipyard.detail_used_now"))
	return _text(TextRef.ui("shipyard.detail_used_wait", [_spec.build_days]))


## 对话框分两栏：左边文字区（介绍按区宽折行，问句另起一行），右边按钮栏（是、否竖排、上下居中）。
## 先按文字区宽度量出折行后的高度，对话框底边不动、往上长，名牌跟着对话框上沿走。
func _layout_dialog() -> void:
	var text_left: float = DIALOG.position.x + DIALOG_PAD_X
	var column_left: float = DIALOG.end.x - DIALOG_PAD_X - ANSWER.x
	var text_width: float = column_left - COLUMN_GAP - text_left
	var intro_height: float = _text_height(_intro, text_width)
	var question_height: float = _text_height(_question, text_width)
	var gap: float = QUESTION_GAP if intro_height > 0.0 and question_height > 0.0 else 0.0
	var text_height: float = intro_height + gap + question_height
	var answers: float = ANSWER.y * 2 + ANSWER_GAP
	var height: float = maxf(
		DIALOG.size.y,
		maxf(DIALOG_PAD_TOP + text_height + DIALOG_PAD_BOTTOM, answers + ANSWER_PAD * 2)
	)
	_dialog_rect = Rect2(DIALOG.position.x, DIALOG.end.y - height, DIALOG.size.x, height)
	_place(_dialog, _dialog_rect)
	# 同 FacilityView：名牌按字形撑高时往上长，只压住对话框上沿 PLATE_OVERLAP，不盖正文。
	_place(_plate, PLATE)
	var plate_height: float = maxf(_plate.size.y, _plate.get_combined_minimum_size().y)
	_plate.size.y = plate_height
	_plate.position.y = (
		_origin.y + (_dialog_rect.position.y + FacilityView.PLATE_OVERLAP) * _k - plate_height
	)
	var top: float = _dialog_rect.position.y + DIALOG_PAD_TOP
	_place(_intro, Rect2(text_left, top, text_width, intro_height))
	_place(_question, Rect2(text_left, top + intro_height + gap, text_width, question_height))
	var answers_top: float = _dialog_rect.position.y + (height - answers) * 0.5
	_place(_yes, Rect2(Vector2(column_left, answers_top), ANSWER))
	_place(_no, Rect2(Vector2(column_left, answers_top + ANSWER.y + ANSWER_GAP), ANSWER))


## 折行标签在给定宽度（设计单位）下的高度；空文字为 0。
func _text_height(label: Label, width: float) -> float:
	if label.text.is_empty():
		return 0.0
	label.custom_minimum_size = Vector2.ZERO
	label.size = Vector2(width * _k, 0)
	return label.get_minimum_size().y / _k


func _apply_fonts() -> void:
	_set_font(_name, NAME_SIZE)
	_set_font(_storm, STORM_SIZE)
	var small: Array[Control] = [_subtitle, _ready_note, _page, _previous, _next, _price_label]
	for label: Control in small + _stat_labels:
		_set_font(label, SMALL_SIZE)
	for value: Label in _stat_values:
		_set_font(value, VALUE_SIZE)
	_set_font(_plate, UiSkinHd.MENU_SIZE)
	for body: Control in [_intro, _question, _yes, _no]:
		_set_font(body, BODY_SIZE)
	# 金块与金币都有时价格较长：放不进价格块就逐级缩小字号，不越出框外。
	var units: float = PRICE_SIZE
	_set_font(_price, units)
	var room: float = (PRICE_VALUE_RIGHT - PRICE_ICON_X) * _k
	while units > SMALL_SIZE and _price.get_minimum_size().x > room:
		units -= 1.0
		_set_font(_price, units)


## 设施自己的名牌只随它的对话框出现；这里另画一块，文字取设施当前称呼。
## 设施名牌露出时只留它一块，免得两块叠在一起。它收起时要补上：刚打开时台词还在，随后才收。
func _sync_plate() -> void:
	var facility: FacilityView = host.facility_view if host != null else null
	if not is_instance_valid(facility):
		_plate.text = ""
		_plate.visible = false
		return
	if not facility.nameplate.visibility_changed.is_connected(_sync_plate):
		facility.nameplate.visibility_changed.connect(_sync_plate)
	_plate.text = facility.nameplate.text
	_plate.visible = not _plate.text.is_empty() and not facility.nameplate.is_visible_in_tree()


## 彩图外描 3 像素黄铜线；没有船图时画纸色空卡；线稿（方案 A）不铺底色、只描细线。
func _draw_card() -> void:
	if ShipArt.is_lineart(_picture.texture):
		# 船-03 方案 A：线稿不铺底色，只描一道细黄铜线。
		var thin: float = maxf(1.0, LINEART_OUTLINE * _k)
		_card.draw_rect(
			Rect2(Vector2.ONE * thin * 0.5, _card.size - Vector2.ONE * thin), BRASS, false, thin
		)
		return
	var outline: float = OUTLINE * _k
	var inner: Rect2 = Rect2(Vector2.ONE * outline, _card.size - Vector2.ONE * outline * 2)
	if _picture.texture == null:
		_card.draw_rect(inner, CARD_FILL)
	_card.draw_rect(
		Rect2(Vector2.ONE * outline * 0.5, _card.size - Vector2.ONE * outline),
		BRASS,
		false,
		outline
	)


## 属性行底：纸上一道细线。
func _draw_rules() -> void:
	for index: int in STATS.size():
		var y: float = (STATS_TOP + (index + 1) * STATS_ROW) * _k
		var left: float = STATS_LEFT * _k
		var right: float = STATS_RIGHT * _k
		_rules.draw_line(Vector2(left, y), Vector2(right, y), ParchmentSkin.LINE, maxf(1.0, _k))


func _turn(value: int) -> void:
	if visible and host != null and _spec != null and _spec.pages > 1:
		_keep_no = get_viewport().gui_get_focus_owner() == _no
		host.submit(Choice.answer(value))


func _answer(value: int) -> void:
	if visible and host != null:
		host.submit(Choice.answer(value))


## 按设计稿定位定尺寸；清掉界面倍率加的最小尺寸（按钮触点下限），版式以设计稿为准。
func _place(control: Control, rect: Rect2) -> void:
	control.custom_minimum_size = Vector2.ZERO
	control.position = _origin + rect.position * _k
	control.size = rect.size * _k


## 登记逻辑字号，免得宿主换倍率时被 UiScale.rescale_controls 再放大一次（同 VoyageLogView）。
func _set_font(control: Control, units: float) -> void:
	var pixels: int = ceili(units * 1.5 * _k)
	control.add_theme_font_size_override(&"font_size", pixels)
	control.set_meta(&"ui_logical_font", pixels / UiScale.factor)


func _label(color: Color, bold: bool = false) -> Label:
	var label: Label = Label.new()
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_font_override(&"font", UiSkinHd.font(bold))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


func _box() -> Panel:
	var box: Panel = Panel.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	return box


func _icon() -> TextureRect:
	var picture: TextureRect = TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)
	return picture


## 翻页箭头：无底框，深棕色，悬停金棕，灰显不隐藏。
func _arrow(glyph: String, callback: Callable) -> Button:
	var button: Button = Button.new()
	button.text = glyph
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_override(&"font", UiSkinHd.font())
	for color: StringName in [&"font_color", &"font_focus_color", &"font_pressed_color"]:
		button.add_theme_color_override(color, ParchmentSkin.INK)
	button.add_theme_color_override(&"font_hover_color", AMOUNT)
	button.add_theme_color_override(&"font_hover_pressed_color", AMOUNT)
	button.add_theme_color_override(&"font_disabled_color", ParchmentSkin.OFF)
	button.pressed.connect(callback)
	add_child(button)
	return button


func _button(callback: Callable) -> Button:
	var button: Button = Button.new()
	button.theme_type_variation = &"HdFramedButton"
	button.clip_text = true
	button.add_theme_font_override(&"font", UiSkinHd.font())
	MenuFocus.follow_pointer(button)
	button.pressed.connect(callback)
	add_child(button)
	return button


func _text(ref: TextRef) -> String:
	if host != null:
		return host.label(ref)
	return String(ref.id)
