# HD-2D 是/否确认（用户 10-26 定 Q2）：画面居中小窗，底部并排“是 / 否”两个按钮；不再列“返回”，
# 取消用右键或返回键。只改位置与外观，作答与取消语义仍由 GameUi 负责。
# 丙级系统框（用户 2026-11-03 定稿“甲 金线深底”，效果图 local/notice-cards/c/c_a_1_city_confirm.png）：
# 细金线深底窗，问句居中不再套标题条，下面一道金细线；“是”为金底深棕字的主按钮，“否”深底金细边。
class_name HdConfirmLayout
extends RefCounted

const WIDTH: float = 720.0
const PADDING: float = 24.0
## 问句字号相对菜单字号的倍数（效果图 30 / 25）。
const TITLE_SCALE: float = 1.2

## RC-020：画面上有不能压的东西时（标题卷轴标志），给出确认框可放的区域（全局坐标）；空区表示照常居中。
## 由 HdTitleScreen 挂上（dialog_zone）。
static var keep_clear: Callable = Callable()
## 最近一次排成系统确认框的宿主（A2 城市 17：港内命令列据此判断确认框在不在场）。
static var _host: WeakRef


## 标准两键确认才换成小窗；选主角等自带确认的画面不经过这里。
static func applies(ui: GameUi) -> bool:
	return ui._kind == &"confirm" and ui._buttons.size() == 2


static func fit(ui: GameUi) -> bool:
	if not applies(ui):
		return false
	_host = weakref(ui)
	var k: float = UiScale.factor / 1.5
	var safe: Rect2 = DisplayLayout.safe_rect(ui.get_viewport().get_visible_rect().size)
	ui._panel.theme = null
	ui._list.add_theme_constant_override(&"separation", 0)
	ui._menu_column.add_theme_constant_override(&"separation", roundi(PADDING * k))
	if is_instance_valid(ui._hint):
		ui._hint.hide()
	if not ui._title.text.is_empty():
		UiSkinHd.lift_title(ui._title, ui._menu_column)
		var plain: StyleBoxEmpty = StyleBoxEmpty.new()
		plain.set_content_margin_all(PADDING * k)
		plain.content_margin_bottom = 0
		ui._title.add_theme_stylebox_override(&"normal", plain)
		ui._title.add_theme_font_override(&"font", UiSkinHd.font(true))
		ui._title.add_theme_color_override(&"font_color", UiSkinHd.CREAM)
		ui._title.add_theme_font_size_override(
			&"font_size", ceili(UiSkinHd.MENU_SIZE * 1.5 * TITLE_SCALE * k)
		)
		var line: Control = ui._menu_column.get_node_or_null(^"HdConfirmRule") as Control
		if line == null:
			line = rule(k)
			ui._menu_column.add_child(line)
		ui._menu_column.move_child(line, ui._title.get_index() + 1)
	ui._title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ui._title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_buttons(ui, k)
	ui._scroll.custom_minimum_size.y = 0
	ui._scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var width: float = minf(WIDTH * k, safe.size.x - UiScale.px(32))
	var height: float = ui._panel.get_combined_minimum_size().y
	ui._panel.size = Vector2(width, height)
	ui._panel.position = safe.get_center() - Vector2(width, height) * 0.5
	ui._panel.position.y = _clear_top(ui._panel.position.y, height)
	# RC-224：开机第一个确认框没有旧菜单留下的宽度，问句按近零宽折行，算出的高度
	# 超过窗口，问句被切到窗外。有了宽度重新折行后，最小高度变了再收紧一次。
	var again: Callable = _refit.bind(ui)
	if not ui._panel.minimum_size_changed.is_connected(again):
		ui._panel.minimum_size_changed.connect(again, CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	return true


## 正在显示的系统确认框的宿主；没有时返回 null。
static func showing() -> GameUi:
	var held: Object = _host.get_ref() if _host != null else null
	var ui: GameUi = held as GameUi
	if ui != null and ui.active and applies(ui) and ui._panel.visible:
		return ui
	return null


## RC-020：有让位区域时，框放进区域里上下居中；区域比框矮就贴区域上沿（宁可压提示条也不压标志）。
static func _clear_top(top: float, height: float) -> float:
	if not keep_clear.is_valid():
		return top
	var zone: Rect2 = keep_clear.call()
	if zone.size.y <= 0.0 and zone.position == Vector2.ZERO:
		return top
	return zone.position.y + maxf(0.0, (zone.size.y - height) * 0.5)


static func _refit(ui: GameUi) -> void:
	if is_instance_valid(ui) and ui.active and applies(ui):
		fit(ui)


## 底部按钮行：两个作答按钮从列表移进来，居中并排；焦点与点击沿用原按钮。
static func _buttons(ui: GameUi, k: float) -> void:
	var row: HBoxContainer = ui._menu_column.get_node_or_null(^"HdConfirmButtons") as HBoxContainer
	if row == null:
		row = HBoxContainer.new()
		row.name = "HdConfirmButtons"
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		ui._menu_column.add_child(row)
	ui._menu_column.move_child(row, ui._menu_column.get_child_count() - 1)
	for button: Button in ui._buttons:
		button.autowrap_mode = TextServer.AUTOWRAP_OFF
	# 与读档、数量框同一套底部按钮行：居中、等宽、“是”在左。
	UiSkinHd.footer_row(row, ui._buttons, k * 1.5)
	# 焦点在哪个钮哪个金底（用户 11-19 定）；默认焦点在“否”，见 focus_default。
	UiSkinHd.style_choices_by_focus(ui._buttons, k * 1.5)
	# 左右键在两个按钮间移动，上下键沿用 GameUi 的循环。
	var first: Button = ui._buttons[0]
	var second: Button = ui._buttons[1]
	first.focus_neighbor_right = second.get_path()
	second.focus_neighbor_left = first.get_path()


## RC-306：是／否两钮横排，左右键也在两钮间移动。左右键在 GameUi._mapped_menu_key 里已被吞下，
## 引擎焦点导航收不到，由 GameUi._unhandled_input 按上下同样处理（左＝上一个，右＝下一个）。
## 建完菜单后的默认焦点：第一个可用按钮；系统是/否确认框（A2 城市 17：覆盖存档、返回标题等）落在“否”，
## 误按确认不会执行不可撤销的操作。
static func focus_default(ui: GameUi) -> void:
	var buttons: Array[Button] = ui._buttons.duplicate()
	if ui._kind == &"confirm" and buttons.size() == 2:
		buttons.reverse()
	for button: Button in buttons:
		if not button.disabled:
			button.grab_focus()
			return


static func side_step(ui: GameUi, event: InputEvent) -> bool:
	return (
		ui._kind == &"confirm"
		and (
			GameInputActions.pressed(event, &"app_left", true)
			or GameInputActions.pressed(event, &"app_right", true)
		)
	)


## 问句下的金细线：左右各缩进 PADDING，1 像素高（效果图 c_a_1）。
static func rule(k: float) -> Control:
	var holder: MarginContainer = MarginContainer.new()
	holder.name = "HdConfirmRule"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_theme_constant_override(&"margin_left", roundi(PADDING * 2 * k))
	holder.add_theme_constant_override(&"margin_right", roundi(PADDING * 2 * k))
	var line: ColorRect = ColorRect.new()
	line.color = UiSkinHd.GOLD_LINE
	line.custom_minimum_size = Vector2(0, maxf(1.0, roundf(k)))
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(line)
	return holder


## 游戏内未配专卡的问句沿用原是非题的“否”焦点。系统确认与选主角有独立布局。
static func business_card(ui: GameUi, question: TextRef) -> ConfirmCardSpec:
	if HdMenuLayout.art == null:
		return null
	var key: String = String(question.id)
	for prefix: String in ["ui:title.", "ui:save.", "ui:new_game.", "ui:preferences."]:
		if key.begins_with(prefix):
			return null
	var shown: TextRef = (
		ui.reference_resolver.call(question)
		if ui.reference_resolver.is_valid()
		else SeaPresentationRefs.resolve(question)
	)
	if not answer_allowed(shown):
		return null
	var card: ConfirmCardSpec = ConfirmCardSpec.question(question, &"notice.seal.ally")
	card.context["business"] = true
	card.default_no = true
	if question.id == &"ui:fleet.dismiss_pool":
		card.title_text = TextRef.ui("archive.dismiss")
	return card


## 无法说明动作或成本的确认只能返回。
static func answer_allowed(displayed: TextRef) -> bool:
	return (
		displayed.id != &"ui:world.confirm_unbound_blocked"
		and displayed.id not in ModernUiRefs.UNBOUND
	)
