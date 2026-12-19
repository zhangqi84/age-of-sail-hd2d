# HD-2D 数量面板（用户 2026-11-04 选方向 A 羊皮纸账册卡，效果图 local/number-input/a_*_1920.png）：
# 标题与现有量、说明、减 数字 加、滑条（刻度和上下限）、四个步进键、确认与返回、底部操作提示。
# 全游戏数量输入共用；只改外观与输入手段，数值仍由 GameUi 的 SpinBox 持有，确认、取消语义不变。
class_name HdNumberInput
extends RefCounted

## 卡片宽度（1920 像素），字号见效果图。
const CARD_WIDTH: float = 650.0
## A3 酒-04 招募卡（样板 Q12）：问句在对白框里时的紧凑卡宽（1920 像素）。
const Q12_WIDTH: float = 640.0
const DIGIT_SIZE: int = 76
const BODY_SIZE: int = 24
const HEAD_SIZE: int = 40
const HINT_SIZE: int = 22
const BUTTON_SIZE: int = 30
const TICKS: int = 11
## 数量卡右缘离屏幕边的最小距离（像素）。
const EDGE: float = 16.0

## 下一次数量面板的标题与“现有”说明（GameInteraction.set_number_heading 设定），用掉即清空。空表示不显示。
static var heading: String = ""
static var status: String = ""
## RC-058：下一次数量面板的合计行（数量 → 文案，如“单价 41 金币，合计 410 金币”）；
## 由 GameInteraction.set_number_unit 按规则层给的单价设定，建面板时用掉即清空。空表示不显示。
static var total_text: Callable
## RC-228：下一次数量面板随数量变化的一行（数量 → 文案，如“改装后 加农炮 1 门”），建面板时用掉即清空。
static var result_text: Callable
## A3 酒-04：问句已留在对白框里（GameInteraction 置位），卡上不再写问句；建面板时用掉即清空。
static var spoken: bool = false
## RC-064：下一次数量框的初值（GameInteraction.set_number_initial 设定）；负数表示从下限起。
static var initial: int = -1
## A3 船-05（定稿帧 24）：标题下的两栏行（每项 [标签, 数值] 字符串），建面板时用掉即清空。
static var rows: Array[Array] = []
## RC-074：上限为 0 时面板写的说明（GameInteraction.set_number_limit_note 设定），用掉即清空。
static var limit_text: String = ""


## UI-8：设施外（水手分配、酬金、战后货物等）也用 HD 数量面板。
static func art_for(view: FacilityView) -> ArtResolver:
	return view._art if view.visible else HdMenuLayout.art


## 设施内按设施版式缩放，设施外按界面缩放。
static func scale_for(view: FacilityView) -> float:
	return view.layout_scale() if view.visible else UiScale.factor


## 回车先交宿主消费，避免共享编辑器先提交脏文本、宿主再把这次纠偏当成第二次确认。
static func field(ui: GameUi, minimum: int, maximum: int) -> SpinBox:
	var number: SpinBox = SpinBox.new()
	number.min_value = minimum
	number.max_value = maximum
	number.get_line_edit().text_submitted.connect(
		func(_value: String) -> void:
			# 提交会同步打开下一菜单；先吃掉当前Enter，避免穿透成第二次回答。
			ui.get_viewport().set_input_as_handled()
			ui._accept_edit()
	)
	number.value = HdNumberInput.take_initial(minimum, maximum)
	UiScale.touch_minimum(number)
	return number


## number 已在 list 中；在其位置换成“减 数字 加”一行，下方加滑条、上下限和步进键。scale 为 1280 设计单位倍率。
static func build(list: VBoxContainer, number: SpinBox, art: ArtResolver, scale: float) -> void:
	var k: float = scale / 1.5
	list.set_meta(&"heading", [heading, status])
	list.set_meta(&"spoken", spoken)
	list.set_meta(&"rows", rows.duplicate())
	rows.clear()
	spoken = false
	heading = ""
	status = ""
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "NumberRow"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", roundi(16 * k))
	list.add_child(row)
	list.move_child(row, number.get_index())
	row.add_child(step_button(art, "minus", number, -1, k))
	number.reparent(row)
	row.add_child(step_button(art, "plus", number, 1, k))
	number.custom_minimum_size = Vector2(330, 130) * k
	_hide_spin_buttons(number)
	_dress_field(number, art, k)
	bind_editor(number)
	var track: HSlider = slider(number, art, k)
	list.add_child(track)
	list.move_child(track, row.get_index() + 1)
	var bounds: HBoxContainer = _bounds(number, k)
	list.add_child(bounds)
	list.move_child(bounds, track.get_index() + 1)
	var steps: HBoxContainer = _steps(number, art, k)
	list.add_child(steps)
	list.move_child(steps, bounds.get_index() + 1)
	if number.max_value <= number.min_value:
		_lock(list, row, track, number, k)
	limit_text = ""
	# 底部操作提示：鼠标和手柄都写，手柄在用时换成对应手柄的按键名（线 6 #457 的文案）。
	var hint: Label = Label.new()
	hint.name = "PadHint"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ParchmentSkin.text(hint, ParchmentSkin.HINT, ceili(HINT_SIZE * k))
	hint.hide()
	list.add_child(hint)
	if result_text.is_valid():
		_live_line(list, number, bounds, "Result", result_text, k)
	if total_text.is_valid():
		_live_line(list, number, bounds, "Total", total_text, k)
	result_text = Callable()
	total_text = Callable()


## 上下限下面一行随数量变化的字（合计、改装后）。
static func _live_line(
	list: VBoxContainer,
	number: SpinBox,
	bounds: HBoxContainer,
	name: String,
	text_of: Callable,
	k: float
) -> void:
	var line: Label = Label.new()
	line.name = name
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ParchmentSkin.text(line, ParchmentSkin.INK, ceili(BODY_SIZE * k))
	var update: Callable = func(value: float) -> void:
		var shown: String = text_of.call(roundi(value))
		line.text = shown
	update.call(number.value)
	number.value_changed.connect(update)
	list.add_child(line)
	list.move_child(line, bounds.get_index() + 1)


## 数字框：SpinBox 的字设成透明，上面叠一个带千分位的标签；键入时跟着框里的字走。
static func _dress_field(number: SpinBox, art: ArtResolver, k: float) -> void:
	var edit: LineEdit = number.get_line_edit()
	# 编辑态使用原生文字和光标，避免千位分隔符与插入点错位。
	edit.add_theme_color_override(&"caret_color", Color.TRANSPARENT)
	edit.add_theme_color_override(&"font_color", Color.TRANSPARENT)
	edit.add_theme_color_override(&"selection_color", Color("94682f66"))
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.add_theme_font_override(&"font", UiSkinHd.font(true))
	edit.add_theme_font_size_override(&"font_size", ceili(DIGIT_SIZE * k))
	edit.add_theme_stylebox_override(&"normal", ParchmentSkin.box(art, "field"))
	edit.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	var shown: Label = Label.new()
	shown.name = "Shown"
	shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shown.set_anchors_preset(Control.PRESET_FULL_RECT)
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ParchmentSkin.text(shown, ParchmentSkin.INK, ceili(DIGIT_SIZE * k), true)
	number.add_child(shown)
	edit.editing_toggled.connect(
		func(editing: bool) -> void:
			shown.visible = not editing
			number.set_meta(&"normal_ink", ParchmentSkin.INK if editing else Color.TRANSPARENT)
			edit.add_theme_color_override(
				&"caret_color", ParchmentSkin.INK if editing else Color.TRANSPARENT
			)
			edit.add_theme_color_override(
				&"font_color", ParchmentSkin.INK if editing else Color.TRANSPARENT
			)
			if not editing:
				shown.text = DisplayFormat.money(roundi(number.value))
	)
	var show_value: Callable = func(value: float) -> void:
		shown.text = DisplayFormat.money(roundi(value))
	show_value.call(number.value)
	number.value_changed.connect(show_value)


## 数量卡和无美术的简版共用。预览不触发二次调整，外部直接赋值则接管未提交的原文。
static func bind_editor(number: SpinBox) -> void:
	HdEditableNumber.attach(number, null, preview.bind(number))
	number.value_changed.connect(
		func(value: float) -> void:
			if number.has_meta(&"dirty_text") and not number.get_meta(&"previewing", false):
				HdEditableNumber.adjust(number, roundi(value), number.set_value_no_signal)
	)


## 共享编辑器以无信号方式预览数值；把预览同步给合计、滑条、投资进度和上下限提示。
static func preview(value: int, number: SpinBox) -> void:
	number.set_meta(&"previewing", true)
	number.value_changed.emit(float(value))
	number.remove_meta(&"previewing")


## 统一接管所有非键入改值。到达边界时也要撤销旧输入和提示。
static func adjust(number: SpinBox, next: float) -> void:
	HdEditableNumber.adjust(
		number,
		roundi(next),
		func(target: int) -> void:
			if roundi(number.value) == target:
				preview(target, number)
			else:
				number.value = target
	)


static func slider(number: SpinBox, art: ArtResolver, k: float) -> HSlider:
	var slider: HSlider = HSlider.new()
	slider.min_value = number.min_value
	slider.max_value = number.max_value
	slider.step = 1
	slider.value = number.value
	slider.focus_mode = Control.FOCUS_NONE
	slider.custom_minimum_size = Vector2(530 * k, 46 * k)
	slider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var track: StyleBoxTexture = ParchmentSkin.box(art, "slider.track")
	slider.add_theme_stylebox_override(&"slider", track)
	var fill: StyleBoxTexture = ParchmentSkin.box(art, "slider.fill")
	for style: StyleBoxTexture in [track, fill]:
		style.content_margin_top = 10 * k
		style.content_margin_bottom = 10 * k
	slider.add_theme_stylebox_override(&"grabber_area", fill)
	slider.add_theme_stylebox_override(&"grabber_area_highlight", fill)
	slider.add_theme_icon_override(&"grabber", ParchmentSkin.icon(art, "slider.knob", 44 * k))
	var hover: Texture2D = ParchmentSkin.icon(art, "slider.knob.hover", 44 * k)
	slider.add_theme_icon_override(&"grabber_highlight", hover)
	slider.value_changed.connect(func(value: float) -> void: adjust(number, value))
	slider.drag_started.connect(func() -> void: adjust(number, slider.value))
	number.value_changed.connect(func(value: float) -> void: slider.set_value_no_signal(value))
	# 刻度线画在轨道下沿，美术说明用代码画。
	slider.draw.connect(
		func() -> void:
			var y: float = slider.size.y - 6 * k
			for index: int in TICKS:
				var x: float = slider.size.x * index / (TICKS - 1)
				slider.draw_line(Vector2(x, y), Vector2(x, y + 6 * k), ParchmentSkin.MUTED, 1.0)
	)
	return slider


## 滑条下的上下限。
static func _bounds(number: SpinBox, k: float) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "NumberBounds"
	row.custom_minimum_size.x = 530 * k
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for value: float in [number.min_value, number.max_value]:
		var bound: Label = Label.new()
		bound.text = DisplayFormat.money(roundi(value))
		bound.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bound.horizontal_alignment = (
			HORIZONTAL_ALIGNMENT_LEFT if value == number.min_value else HORIZONTAL_ALIGNMENT_RIGHT
		)
		ParchmentSkin.text(bound, ParchmentSkin.MUTED, ceili(24 * k))
		row.add_child(bound)
	return row


## 四个步进键按范围换档：上限 60 是 ±1、±10，上限 4,800 是 ±10、±100。只给鼠标点，不进焦点链。
static func _steps(number: SpinBox, art: ArtResolver, k: float) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "NumberSteps"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", roundi(14 * k))
	var big: int = NumberPadInput.big_step(number)
	var small: int = maxi(1, big / 10)
	for delta: int in [-big, -small, small, big]:
		var step: Button = Button.new()
		step.text = ("+" if delta > 0 else "−") + DisplayFormat.money(absi(delta))
		step.focus_mode = Control.FOCUS_NONE
		step.custom_minimum_size = Vector2(130, 52) * k
		ParchmentSkin.button(step, art, "step", ceili(BODY_SIZE * k))
		step.pressed.connect(func() -> void: adjust(number, number.value + delta))
		row.add_child(step)
	return row


## 确认、返回并排，按钮 136×52（1920 像素）。
## 布局末尾调用：把面板换成羊皮纸卡，宽度固定、高度按内容，有快照时贴在它右侧，否则居中。
static func fit(ui: GameUi) -> void:
	# A3 T7：名称输入卡同在布局末尾接管（GameUi._layout 只在这里留了钩子）。
	if HdNameCard.fit(ui):
		return
	if ui._kind != &"number" or ui._list.get_node_or_null(^"NumberRow") == null:
		return
	var view: FacilityView = ui.facility_view
	var k: float = scale_for(view) / 1.5
	var art: ArtResolver = art_for(view)
	if art == null:
		return
	ui._panel.add_theme_stylebox_override(&"panel", ParchmentSkin.panel(art, k))
	ui._list.add_theme_constant_override(&"separation", roundi(14 * k))
	ui._menu_column.add_theme_constant_override(&"separation", roundi(12 * k))
	if is_instance_valid(ui._hint):
		ui._hint.hide()
	_dress_head(ui, art, k)
	# A3 ⑤ 银行（定稿帧 08）：输入区并在账本卡下方、与账本卡同宽，排版收紧。
	var ledger: Rect2 = BankLedger.below(view)
	# A3 码-04（定稿帧 15）：补给表在场时数量卡贴在表右侧，同银行紧凑排版。
	var supply: Rect2 = SupplyTableView.beside(ui)
	if ledger.size.x <= 0.0 and supply.size.x > 0.0:
		ledger = supply
	# A3 酒-14：赌桌在场时下注卡同银行紧凑排版，贴右（读数牌下注时还没出现，不会叠）。
	var safe_rect: Rect2 = DisplayLayout.safe_rect(ui.get_viewport().get_visible_rect().size)
	if ledger.size.x <= 0.0 and is_instance_valid(view.gamble) and view.gamble.on_table():
		ledger = view.gamble.bet_rect(safe_rect)
	var said: bool = ui._list.get_meta(&"spoken", false)
	if ledger.size.x > 0.0:
		BankAmountCard.compact(ui, art, k, ledger.size.x / k)
		# A3 码-04（主导 11-20）：窄档标题行放不下时排成两行——船名与项一行，“现有／最多可补”另起一行。
		if supply.size.x > 0.0 and ui._panel.get_combined_minimum_size().x > supply.size.x:
			_status_below(ui)
	elif said:
		# A3 酒-04（样板 Q12，主导 11-19）：问句在对白框里时卡片同银行收紧——不画四个步进小钮、
		# 卡里不写操作说明（交左下提示条），说明行另起一行放在标题下。
		BankAmountCard.compact(ui, art, k, Q12_WIDTH)
		_status_below(ui)
	ui._scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ui._scroll.custom_minimum_size.y = ui._list.get_combined_minimum_size().y
	var safe: Rect2 = DisplayLayout.safe_rect(ui.get_viewport().get_visible_rect().size)
	ui._panel.size = Vector2(minf((Q12_WIDTH if said else CARD_WIDTH) * k, safe.size.x), 0)
	var offer_rows: Array = ui._list.get_meta(&"rows", [])
	if not offer_rows.is_empty():
		# A3 船-05（定稿帧 24）：开价卡与议价卡同宽，贴根菜单快照右侧（中间经过单件画面时放回快照）。
		HdNumberGhost.restore_root(ui)
		ui._panel.size = Vector2(minf(DealCard.WIDTH * k, safe.size.x), 0)
		# 定稿帧 24：开价卡标题下有细线（银行紧凑卡把它藏了，这里放回）。
		var rule: Control = ui._menu_column.get_node_or_null(^"ParchmentRule") as Control
		if rule != null:
			rule.show()
	var at: Vector2 = safe.get_center() - ui._panel.size * 0.5
	if view.get_node_or_null(HdNumberGhost.NAME) != null:
		at = HdNumberGhost.beside(ui, at)
	if ledger.size.x > 0.0:
		ui._panel.size = Vector2(ledger.size.x, 0)
		at = ledger.position
	# A3 码-04：字号有下限，卡片可能比给定宽度宽；右缘离屏幕边至少 EDGE 像素（主导 11-20）。
	var width: float = maxf(ui._panel.size.x, ui._panel.get_combined_minimum_size().x)
	at.x = maxf(safe.position.x, minf(at.x, safe.end.x - width - EDGE))
	ui._panel.position = Vector2(at.x, minf(at.y, safe.end.y - ui._panel.size.y))
	# 补给表按卡的实际左缘收窄让位（卡不压表）。
	if supply.size.x > 0.0:
		SupplyTableView.make_room(ui, at.x)


## 标题行（名称、现有量）与细线放在问句上面；没有标题时只写问句。
static func _dress_head(ui: GameUi, art: ArtResolver, k: float) -> void:
	var title: Label = ui._title
	var plain: StyleBoxEmpty = StyleBoxEmpty.new()
	title.add_theme_stylebox_override(&"normal", plain)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ParchmentSkin.text(title, ParchmentSkin.INK, ceili(BODY_SIZE * k))
	var said: bool = ui._list.get_meta(&"spoken", false)
	title.visible = not said
	var texts: Array = ui._list.get_meta(&"heading", ["", ""])
	var name: String = texts[0]
	if name.is_empty() or ui._menu_column.get_node_or_null(^"ParchmentHead") != null:
		return
	var head: HBoxContainer = HBoxContainer.new()
	head.name = "ParchmentHead"
	var left: Label = Label.new()
	left.text = name
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ParchmentSkin.text(left, ParchmentSkin.INK, ceili(HEAD_SIZE * k), true)
	head.add_child(left)
	var right: Label = Label.new()
	right.text = texts[1]
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ParchmentSkin.text(right, ParchmentSkin.MUTED, ceili(BODY_SIZE * k))
	head.add_child(right)
	ui._menu_column.add_child(head)
	ui._menu_column.move_child(head, title.get_index())
	var rule: Panel = Panel.new()
	rule.name = "ParchmentRule"
	rule.custom_minimum_size.y = 3 * k
	rule.add_theme_stylebox_override(&"panel", ParchmentSkin.box(art, "rule"))
	ui._menu_column.add_child(rule)
	ui._menu_column.move_child(rule, head.get_index() + 1)
	# A3 船-05：标题就是问句时只写一次（开价卡标题“您开价多少？”）。
	if title.text == name:
		title.visible = false
	var extra: Array = []
	for row: Array in ui._list.get_meta(&"rows", []):
		if row.size() > 2 and row[2] is Vector2i:
			var progress: Vector2i = row[2]
			_progress_line(ui, art, str(row[1]), progress, rule, k)
		elif row.size() > 2 and row[2] is bool and row[2]:
			_warn_line(ui, str(row[1]), k)
		else:
			extra.append(row)
	if not extra.is_empty():
		var grid: GridContainer = GridContainer.new()
		grid.name = "ParchmentRows"
		grid.columns = 2
		grid.add_theme_constant_override(&"v_separation", roundi(8 * k))
		for row: Array in extra:
			var caption: Label = Label.new()
			caption.text = str(row[0])
			caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ParchmentSkin.text(caption, ParchmentSkin.MUTED, ceili(BODY_SIZE * k))
			grid.add_child(caption)
			var value: Label = Label.new()
			value.text = str(row[1])
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			ParchmentSkin.text(value, ParchmentSkin.INK, ceili(BODY_SIZE * k), true)
			grid.add_child(value)
		ui._menu_column.add_child(grid)
		ui._menu_column.move_child(grid, rule.get_index() + 1)


## A3 船-15（主导 11-21 终版）：细线下一行“本港累计投资 ×× / ××”与进度条；已投实色，拨数量时拟投部分
## （已投＋这次）用同一张金色填充降不透明度预览。progress 为 (已投, 上限)。
static func _progress_line(
	ui: GameUi, art: ArtResolver, text: String, progress: Vector2i, rule: Control, k: float
) -> void:
	if ui._menu_column.get_node_or_null(^"ParchmentProgress") != null:
		return
	var box: VBoxContainer = VBoxContainer.new()
	box.name = "ParchmentProgress"
	box.add_theme_constant_override(&"separation", roundi(8 * k))
	var caption: Label = Label.new()
	caption.text = text
	ParchmentSkin.text(caption, ParchmentSkin.INK, ceili(BODY_SIZE * k))
	box.add_child(caption)
	var bar: HdProgressBar = HdProgressBar.new()
	bar.name = "Bar"
	bar.set_art(art, "gold")
	bar.fit(k)
	bar.bar_height(22 * k)
	bar.value_label.hide()
	bar.warn_low = false
	bar.set_value(progress.x, progress.y)
	bar.set_pending(progress.x, progress.y)
	box.add_child(bar)
	ui._menu_column.add_child(box)
	ui._menu_column.move_child(box, rule.get_index() + 1)
	if is_instance_valid(ui._number):
		var preview: Callable = func(value: float) -> void:
			bar.set_pending(progress.x + roundi(value), progress.y)
		preview.call(ui._number.value)
		ui._number.value_changed.connect(preview)


## A3 船-14（主导 11-21）：警示行（rows 第三项为 true）写成红字，放在“改装后”那一行下面（没有就放在滑条区末尾）。
static func _warn_line(ui: GameUi, text: String, k: float) -> void:
	if ui._list.get_node_or_null(^"Warn") != null:
		return
	var line: Label = Label.new()
	line.name = "Warn"
	line.text = text
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ParchmentSkin.text(line, ConfirmCardView.SHORT_INK, ceili(BODY_SIZE * k))
	ui._list.add_child(line)
	var result: Label = ui._list.get_node_or_null(^"Result") as Label
	if result != null:
		# 主导 11-21：与“改装后”同一左沿（跟着那一行的对齐与横向排法走）。
		line.horizontal_alignment = result.horizontal_alignment
		line.size_flags_horizontal = result.size_flags_horizontal
		ui._list.move_child(line, result.get_index() + 1)


## 样板 Q12：标题一行只写命令名，说明（来了 N 人　每人 × 金币）另起一行放在标题下。
static func _status_below(ui: GameUi) -> void:
	var head: HBoxContainer = ui._menu_column.get_node_or_null(^"ParchmentHead") as HBoxContainer
	if head == null or head.get_child_count() < 2:
		return
	var status_label: Label = head.get_child(head.get_child_count() - 1) as Label
	if status_label == null or status_label.text.is_empty():
		return
	head.remove_child(status_label)
	status_label.name = "ParchmentStatus"
	ui._menu_column.add_child(status_label)
	ui._menu_column.move_child(status_label, head.get_index() + 1)


## 下一个输入开始时调用：撤掉羊皮纸样式，其他菜单、确认框照旧。
static func restore(ui: GameUi) -> void:
	ui._panel.remove_theme_stylebox_override(&"panel")
	ui._panel.custom_minimum_size.y = 0
	var title: Label = ui._title
	if is_instance_valid(title):
		title.remove_theme_stylebox_override(&"normal")
		title.remove_theme_color_override(&"font_color")
		title.remove_theme_font_override(&"font")
		title.remove_theme_font_size_override(&"font_size")
	for key: NodePath in [
		^"ParchmentHead",
		^"ParchmentStatus",
		^"ParchmentRule",
		^"ParchmentRows",
		^"ParchmentProgress",
		^"HdSaveFooter"
	]:
		var node: Node = ui._menu_column.get_node_or_null(key)
		if node != null:
			ui._menu_column.remove_child(node)
			node.queue_free()


## 取不到设施美术时没有滑条，只放加减两键。
static func plain_steps(ui: GameUi) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	UiScale.control_constant(row, &"separation", UiSkin.SELECTION_SPACING)
	ui._list.add_child(row)
	for delta: int in [-1, 1]:
		var step: Button = Button.new()
		step.text = "−" if delta < 0 else "+"
		UiScale.touch_minimum(step, Vector2(88, 44))
		step.pressed.connect(
			func() -> void: HdNumberInput.adjust(ui._number, ui._number.value + delta)
		)
		row.add_child(step)


## 手柄按键说明：text 为空时隐藏（不是 HD 数量面板时 list 里没有这一行，什么也不做）。
static func pad_hint(list: VBoxContainer, text: String) -> void:
	var hint: Label = list.get_node_or_null(^"PadHint") as Label
	if hint != null:
		hint.text = text
		hint.visible = not text.is_empty()


static func pair(list: VBoxContainer, confirm: Button, back: Button, scale: float) -> void:
	var k: float = scale / 1.5
	var row: HBoxContainer = HBoxContainer.new()
	list.add_child(row)
	list.move_child(row, confirm.get_index())
	# RC-074：上限为 0 时“确认”不可按，只能返回。
	if list.get_node_or_null(^"LimitNote") != null:
		confirm.disabled = true
	UiSkinHd.footer_row(row, [confirm, back], k * 1.5)
	var art: ArtResolver = HdMenuLayout.art if HdMenuLayout.art != null else ArtResolver.new()
	ParchmentSkin.button(confirm, art, "primary", ceili(BUTTON_SIZE * k))
	if is_instance_valid(back):
		ParchmentSkin.button(back, art, "step", ceili(BUTTON_SIZE * k))
		# 留着带框类型：整行滚动控制器按它跳过，否则会把“返回”当列表行改成靠左。
		back.theme_type_variation = &"HdFramedButton"
	for button: Button in [confirm, back]:
		if is_instance_valid(button):
			button.custom_minimum_size = Vector2(165, 62) * k
	var hint: Node = list.get_node_or_null(^"PadHint")
	if hint != null:
		list.move_child(hint, list.get_child_count() - 1)


## RC-074：上限为 0（min == max）：滑条画成空格、加减与滑条都不可动，下方写“最多 0”及原因。
## Godot 的 HSlider 在 min == max 时画成满格，看着像还能加。
static func _lock(
	list: VBoxContainer, row: HBoxContainer, slider: HSlider, number: SpinBox, k: float
) -> void:
	slider.max_value = slider.min_value + 1
	slider.set_value_no_signal(slider.min_value)
	slider.editable = false
	slider.modulate = UiSkinHd.DISABLED
	number.editable = false
	for child: Node in row.get_children():
		var step: Button = child as Button
		if step != null:
			step.disabled = true
	var chips: Node = list.get_node_or_null(^"NumberSteps")
	if chips != null:
		for chip: Node in chips.get_children():
			(chip as Button).disabled = true
	var note: Label = Label.new()
	note.name = "LimitNote"
	note.text = limit_text
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 不自动换行：换行标签量高时还没有宽度，按内容收高会多算，冒出竖滚动条。
	ParchmentSkin.text(note, ParchmentSkin.INK, ceili(BODY_SIZE * k))
	list.add_child(note)
	list.move_child(note, slider.get_index() + 1)


## 加减按钮的禁用样子：去色后最亮处取禁用灰，与“确认”变灰的文字同色（加号笔画多，只调暗会显得更亮）。
static func disabled_texture(texture: Texture2D) -> Texture2D:
	if texture == null:
		return null
	var image: Image = texture.get_image()
	if image == null:
		return texture
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	var brightest: float = 0.0
	for y: int in image.get_height():
		for x: int in image.get_width():
			var pixel: Color = image.get_pixel(x, y)
			if pixel.a > 0.0:
				brightest = maxf(brightest, pixel.get_luminance())
	if brightest <= 0.0:
		return texture
	for y: int in image.get_height():
		for x: int in image.get_width():
			var pixel: Color = image.get_pixel(x, y)
			var tone: Color = UiSkinHd.DISABLED * (pixel.get_luminance() / brightest)
			tone.a = pixel.a
			image.set_pixel(x, y, tone)
	return ImageTexture.create_from_image(image)


static func step_button(
	art: ArtResolver, key: String, number: SpinBox, delta: int, k: float
) -> BaseButton:
	var button: Button = Button.new()
	ParchmentSkin.button(button, art, "big", ceili(BODY_SIZE * k))
	button.custom_minimum_size = Vector2(100, 100) * k
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void: adjust(number, number.value + delta))
	var glyph: TextureRect = TextureRect.new()
	glyph.texture = UiSkinHd.texture(art, "parchment.icon." + key)
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.set_anchors_preset(Control.PRESET_FULL_RECT)
	button.add_child(glyph)
	var inset: float = 30 * k
	glyph.offset_left = inset
	glyph.offset_top = inset
	glyph.offset_right = -inset
	glyph.offset_bottom = -inset
	return button


## 取出并清空预设初值，夹在范围内；没有预设时返回下限。
static func take_initial(minimum: int, maximum: int) -> int:
	var value: int = initial
	initial = -1
	return clampi(value, minimum, maximum) if value >= 0 else minimum


## RC-155 跟进（用户看图）：去掉 SpinBox 自带的小上下箭头。4.3 起箭头拆成 up/down 各状态图标，
## 旧的 updown 已不起作用；箭头区宽度也清零，数字框不再右边多出一块。
static func _hide_spin_buttons(number: SpinBox) -> void:
	var blank: Texture2D = ImageTexture.new()
	for key: String in ["updown", "up", "up_hover", "up_pressed", "up_disabled"]:
		number.add_theme_icon_override(StringName(key), blank)
	for key: String in ["down", "down_hover", "down_pressed", "down_disabled"]:
		number.add_theme_icon_override(StringName(key), blank)
	for key: String in ["buttons_width", "set_min_buttons_width_from_icons"]:
		number.add_theme_constant_override(StringName(key), 0)
	for key: String in ["field_and_buttons_separation", "buttons_vertical_separation"]:
		number.add_theme_constant_override(StringName(key), 0)
	var empty: StyleBoxEmpty = StyleBoxEmpty.new()
	for part: String in ["up_background", "down_background"]:
		for state: String in ["", "_hovered", "_pressed", "_disabled"]:
			number.add_theme_stylebox_override(StringName(part + state), empty)
	number.add_theme_stylebox_override(&"field_and_buttons_separator", empty)
	number.add_theme_stylebox_override(&"up_down_buttons_separator", empty)
