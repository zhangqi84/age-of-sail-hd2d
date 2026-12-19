# A3 ③ T2 名单＋详情卡（定稿帧 05、06、13）：中间羊皮纸名单，右侧详情卡随焦点换；设施根层命令列的快照
# 留在左边（HdNumberGhost）。接管 PickListSpec；缺切图时退回文字菜单。
# 操作：↑↓ 换行（换行即换卡）；确认键选这一行；←→ 在名单与卡内动作钮之间切换；鼠标悬停预览，
# 点一行选定，再点同一行提交；取消交回 GameUi。各批用 register(detail, fill) 填卡。
class_name HdPickList
extends UiScreen

## 1920 设计值：名单宽、详情卡宽、两者与命令列的间距、顶边、最高；行高（单行、带次行）。
const LIST_WIDTH: float = 560.0
const CARD_WIDTH: float = 560.0
const GAP: float = 20.0
## RC-451：界面倍率放大后三块横排放不下时，名单最窄收到这么宽（1920 设计值；行内名字过长省略号截断）。
const LIST_MIN: float = 440.0
## 名单、卡离屏幕安全区右缘、下缘（左下提示条之上）至少留的空白（1920 设计值）。
const EDGE: float = 24.0
const BOTTOM_RESERVE: float = 110.0
const TOP: float = 130.0
const MAX_HEIGHT: float = 700.0
const ROW_HEIGHT: float = 76.0
const TALL_ROW: float = 104.0
const PICTURE: float = 64.0
const PAD: Vector2 = Vector2(20, 20)
const WARN_INK: Color = Color("a02416")
## 焦点在卡内动作钮时，名单当前行金底的透明度。
const DIM: float = 0.55
const SELL_SHIP: StringName = &"shipyard.sell.ship"
## A3 船-13（定稿帧 26）：船首像名单选定后同卖船名单垫在购买确认卡下面。
const FIGUREHEAD: StringName = &"shipyard.figurehead"
const SELL_FLAGSHIP: StringName = &"shipyard.sell.flagship"

## detail → func(card: HdPickCard, option: MenuOption, ui: GameUi) -> void
static var _fills: Dictionary[StringName, Callable] = {}

var _spec: PickListSpec
var _art: ArtResolver
var _panel: PanelContainer
var _scroll: ScrollContainer
var _list: VBoxContainer
var _card: HdPickCard
var _rows: Array[Button] = []
var _action_buttons: Array[Button] = []
var _current: int = -1
## 悬停只预览，不代替原本的第一次点击。
var _armed: int = -1
## 作答后留在画面上（lingers）期间为真：不重建、不抢焦点。
var _held: bool = false
## 打开时要预选的行（PickListSpec.focus_value 对应的下标，-1 为第一可选行）；首次排版时用。
var _preselect: int = -1
## A3 船-11：卖旗舰时先选新旗舰，那张名单换掉了卖船名单；这里记下卖船名单与选中行，选完换回来垫在清单卡下。
var _behind: PickListSpec
var _behind_row: int = -1


static func register(detail: StringName, fill: Callable) -> void:
	_fills[detail] = fill


## GameUi.choose 用：名单菜单记作 &"pick"（设施根层快照留着，提示条照列表给），其余照旧 &"menu"。
static func kind_of(menu: MenuSpec) -> StringName:
	return &"pick" if menu is PickListSpec else &"menu"


static func unregister(detail: StringName) -> void:
	_fills.erase(detail)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = PanelContainer.new()
	_panel.name = "PickPanel"
	add_child(_panel)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_panel.add_child(_scroll)
	RivetScroll.attach(_scroll, null)  # 长列表统一翻页铆扣（UI-15；用户 11-21 定不出竖滚动条）。
	_list = VBoxContainer.new()
	_list.name = "Rows"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	_card = HdPickCard.new()
	add_child(_card)
	# 卡里正文折行后最小高度才定下来（委托书说明两行），跟着再摆一次，动作钮不压出卡底。
	_card.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
	_panel.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
	# 名单行数变了（卖旗舰后换回卖船名单）滚动区高度要跟着算；ScrollContainer 不往上传最小尺寸。
	_list.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
	UiScale.listen(_rescale)
	visibility_changed.connect(
		func() -> void:
			if not visible:
				_unshrink(_menu_ghost())
	)
	hide()


func present(menu: MenuSpec) -> bool:
	if not menu is PickListSpec or HdMenuLayout.art == null:
		return false
	var next: PickListSpec = menu as PickListSpec
	_behind = null
	if _held and _spec != null and _spec.id == SELL_SHIP and next.id == SELL_FLAGSHIP:
		_behind = _spec
		_behind_row = _current
	_spec = next
	_art = HdMenuLayout.art
	_held = false
	_card.show()
	_current = -1
	_preselect = -1
	for index: int in _spec.options.size():
		if _spec.focus_value >= 0 and _spec.options[index].value == _spec.focus_value:
			_preselect = index
	show()
	_rebuild()
	return true


## RC-239：规格要求选后留着时，名单与卡不收起，但不再接焦点和鼠标（下一句提示的确认键不被行按钮吃掉）。
func lingers(choice: Choice) -> bool:
	if choice.cancelled or _spec == null or not _spec.hold_after_pick:
		return false
	if _behind != null:
		# 新旗舰选好了：换回卖船名单（原尺寸、原选中行），接着的清单卡压在它上面（定稿帧 22）。
		_spec = _behind
		_behind = null
		_current = -1
		_preselect = _behind_row
		_rebuild()
		_layout.call_deferred()
	_held = true
	_freeze()
	return true


## 留着的名单不接焦点和鼠标（下一句提示的确认键不被行按钮吃掉）。
func _freeze() -> void:
	for button: Button in _rows + _action_buttons:
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paint_rows()
	if is_inside_tree():
		get_viewport().gui_release_focus()


## 换窗口尺寸：留着的名单也要按新比例重排（帧 22 名单垫在卡下时，换档后行高还停在旧比例）；
## 重排后照旧不接焦点，收起的船况卡仍收着。
func _rescale() -> void:
	if not _held:
		_rebuild()
		return
	var card_shown: bool = _card.visible
	_held = false
	_rebuild()
	_held = true
	_card.visible = card_shown
	_freeze()


## A3 船-11（定稿帧 22）：卖船名单选完留着时，清单确认卡出来也不收名单，名单垫在卡下、不重排；
## 右侧船况卡收起。修理名单（RC-239）照旧只陪着提示句。
func keeps_for(kind: StringName) -> bool:
	if not (_held and kind == &"confirm" and _spec != null and _spec.id in [SELL_SHIP, FIGUREHEAD]):
		return false
	_card.hide()
	return true


func spec() -> PickListSpec:
	return _spec


func current() -> int:
	return _current


func card() -> HdPickCard:
	return _card


func rows() -> Array[Button]:
	return _rows


func action_buttons() -> Array[Button]:
	return _action_buttons


func handle_input(event: InputEvent) -> bool:
	if _rows.is_empty():
		return false
	for action: StringName in [&"app_up", &"app_down"]:
		if GameInputActions.pressed(event, action, true):
			_step(-1 if action == &"app_up" else 1)
			return true
	for action: StringName in [&"app_left", &"app_right"]:
		if GameInputActions.pressed(event, action, true):
			_toggle_side(action == &"app_right")
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		var focused: Button = get_viewport().gui_get_focus_owner() as Button
		if focused in _action_buttons:
			if not focused.disabled:
				focused.pressed.emit()
		else:
			_submit_row(_current)
		return true
	return false


func _k() -> float:
	return UiScale.factor / 1.5


func _rebuild() -> void:
	if not visible or _spec == null or _held:
		return
	var k: float = _k()
	var keep: int = _current if _current >= 0 else _preselect
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_rows.clear()
	_panel.add_theme_stylebox_override(&"panel", HdPaper.panel(_art, k, PAD))
	_list.add_theme_constant_override(&"separation", roundi(4 * k))
	for index: int in _spec.options.size():
		var row: Button = _row(index, k)
		_list.add_child(row)
		_rows.append(row)
	_card.dress(_art, k)
	_card.labeler = host.label
	_layout()
	var first: int = keep if keep >= 0 and keep < _rows.size() else _first_enabled()
	_focus_row(first)
	# 选中行没变时 _focus_row 不重画；新建的行要补上金底（换档重建后选中行曾没有金底）。
	_paint_rows()


func _first_enabled() -> int:
	for index: int in _spec.options.size():
		if _spec.options[index].enabled:
			return index
	return 0


func _row(index: int, k: float) -> Button:
	var option: MenuOption = _spec.options[index]
	var data: Dictionary = _spec.row(index)
	var tall: bool = data.has("sub") or data.has("bar") or data.has("tag")
	var row: HdListRow = HdListRow.make(_art, "", k)
	row.name = "Row%d" % index
	row.custom_minimum_size.y = (TALL_ROW if tall else ROW_HEIGHT) * k
	row.disabled = false
	var box: HBoxContainer = row.get_child(0)
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()
	var picture: Texture2D = _row_picture(data)
	if picture != null and data.get("person") != null:
		# 定稿帧 05：名单行首的小头像也带方框。
		var face: Control = HdPickCard.framed(_art, picture, Vector2.ONE * PICTURE * k)
		face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.add_child(face)
	elif picture != null:
		var rect: TextureRect = TextureRect.new()
		rect.name = "Picture"
		rect.texture = picture
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.custom_minimum_size = Vector2.ONE * PICTURE * k
		rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(rect)
	var text: VBoxContainer = VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_theme_constant_override(&"separation", roundi(4 * k))
	box.add_child(text)
	var ink: Color = ParchmentSkin.INK if option.enabled else ParchmentSkin.MUTED
	var head: HBoxContainer = HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_child(head)
	var title: Label = HdWidgets.line(head, host.label(option.label), 28, ink, k, true)
	title.name = "Name"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	TextFit.apply(title, TextFit.Mode.ELLIPSIS)
	if data.has("value"):
		var warn: bool = data.get("warn", false) == true
		var tone: Color = ParchmentSkin.MUTED if data.get("muted", false) == true else ink
		var value: Label = HdWidgets.line(
			head, _text(data["value"]), 26, WARN_INK if warn else tone, k, true
		)
		value.name = "Value"
	if data.has("sub") or data.has("bar"):
		var line: HBoxContainer = HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_theme_constant_override(&"separation", roundi(16 * k))
		text.add_child(line)
		var sub: Label = HdWidgets.line(
			line, _text(data.get("sub", "")), 22, ParchmentSkin.MUTED, k
		)
		sub.name = "Sub"
		sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		TextFit.apply(sub, TextFit.Mode.ELLIPSIS)
		if data.has("bar"):
			var amount: Vector2i = data["bar"]
			var progress: HdProgressBar = HdProgressBar.new()
			progress.name = "Bar"
			var ratio: float = float(amount.x) / maxf(1.0, float(amount.y))
			# 定稿帧 13：受损过半（低于一半）的船用红条。
			progress.set_art(_art, "red" if ratio < 0.5 else "green")
			progress.fit(k)
			progress.bar_width(160 * k)
			progress.value_label.hide()
			progress.set_value(amount.x, amount.y)
			line.add_child(progress)
	if data.has("tag"):
		var tags: HBoxContainer = HBoxContainer.new()
		tags.name = "Tag"
		tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
		HdWidgets.tag(tags, _art, _text(data["tag"]), &"paper", k)
		text.add_child(tags)
	# HdListRow 的墨色跟随读 _name/_trail：换成这里新建的标签（原标签已删）。不可选的行（船-13“已装备”）
	# 名字保持淡墨，不交给行改回深墨（主导 11-21：定稿帧 25 整行淡墨）。
	row._name = title if option.enabled else null
	# 淡墨数值（“完好”）不交给行去改墨色。
	row._trail = (
		null if data.get("muted", false) == true else head.get_node_or_null(^"Value") as Label
	)
	row.focus_entered.connect(_show_if_moved.bind(index))
	row.pressed.connect(
		func() -> void:
			if _armed == index:
				_submit_row(index)
			else:
				_focus_row(index)
	)
	return row


func _row_picture(data: Dictionary) -> Texture2D:
	if _art == null:
		return null
	var person: Person = data.get("person")
	if person != null:
		var face: StringName = PortraitIds.person(person, PortraitIds.nation(person, Callable()))
		var found: Texture2D = DialogMedallion.face_for(_art, face)
		if found != null:
			return found
	var icon: String = str(data.get("icon", ""))
	return UiSkinHd.texture(_art, icon) if not icon.is_empty() else null


func _focus_row(index: int) -> void:
	if index < 0 or index >= _rows.size():
		return
	_armed = index
	_rows[index].grab_focus()
	# 无头或没进树时 grab_focus 不发信号，直接换卡。
	if _current != index:
		_show(index)


func _show_if_moved(index: int) -> void:
	if is_instance_valid(_spec) and _current != index and index < _rows.size():
		_show(index)


func _step(delta: int) -> void:
	if _rows.is_empty():
		return
	_focus_row(clampi(_current + delta, 0, _rows.size() - 1))


## 在名单与卡内动作钮之间切换；没有动作钮时不动。
func _toggle_side(to_card: bool) -> void:
	var enabled: Array[Button] = _action_buttons.filter(
		func(b: Button) -> bool: return not b.disabled
	)
	if to_card and not enabled.is_empty():
		enabled[0].grab_focus()
	elif not to_card:
		_focus_row(_current)


func _show(index: int) -> void:
	_current = index
	_paint_rows()
	var option: MenuOption = _spec.options[index]
	_card.clear()
	var fill: Callable = _fills.get(_spec.detail, Callable())
	if fill.is_valid():
		fill.call(_card, option, host)
	else:
		_card.heading(host.label(option.label), null, &"picture")
		if option.note != null:
			_card.lines([host.label(option.note)], true)
	_build_actions(option)
	_layout.call_deferred()
	_settle()


## 折行标签要等一帧拿到宽度才算出行数，卡的最小高度随后才变：下一帧再按最小高度摆一次。
func _settle() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if visible:
		_layout()


func _build_actions(option: MenuOption) -> void:
	for button: Button in _action_buttons:
		button.get_parent().remove_child(button)
		button.queue_free()
	_action_buttons.clear()
	var k: float = _k()
	for action: MenuOption in _spec.actions:
		var button: Button = Button.new()
		button.name = "Action%d" % action.value
		button.text = host.label(action.label)
		button.disabled = not option.enabled or not action.enabled
		var value: int = action.value
		button.pressed.connect(func() -> void: _submit_row(_current, value))
		MenuFocus.follow_pointer(button)
		button.focus_entered.connect(_mark_actions)
		button.focus_exited.connect(_mark_actions)
		_card.actions.add_child(button)
		_action_buttons.append(button)
	_card.actions.visible = not _action_buttons.is_empty()
	_mark_actions()
	if is_instance_valid(_card):
		_card.actions.add_theme_constant_override(&"separation", roundi(24 * k))


## 当前行整行金底（与命令列选中同一种 select.bar，A0 只有这一种选中样式）；焦点在卡内动作钮时
## 金底略淡，表示“当前对象”。
func _paint_rows() -> void:
	if _art == null:
		return
	var focused: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var on_card: bool = focused != null and focused in _action_buttons
	var bar: StyleBoxTexture = UiSkin.box(_art, &"hd2d.select.bar").duplicate()
	if on_card:
		bar.modulate_color = Color(1, 1, 1, DIM)
	var plain: StyleBoxEmpty = StyleBoxEmpty.new()
	var hover: StyleBox = plain
	if HdWidgets.has_cut(_art, "list.row.hover"):
		hover = HdPaper.row(_art, "list.row.hover", _k(), 0)
	else:
		var tint: StyleBoxFlat = StyleBoxFlat.new()
		tint.bg_color = Color(ParchmentSkin.LINE, 0.18)
		hover = tint
	for row_index: int in _rows.size():
		var row: Button = _rows[row_index]
		var selected: bool = row_index == _current
		var style: StyleBox = bar if selected else plain
		for state: StringName in [&"normal", &"pressed", &"hover_pressed", &"focus"]:
			row.add_theme_stylebox_override(state, style)
		var preview: bool = not selected and not row.disabled and not _held
		row.add_theme_stylebox_override(&"hover", hover if preview else style)


func on_card() -> bool:
	var focused: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	return focused != null and focused in _action_buttons


## 提示条（FacilityChrome 用）：换行、选行的动作名按名单给，有卡内动作钮时加“←→ 按钮”。
func hint_words(word: Callable) -> Array[String]:
	var move: String = (
		host.label(_spec.hint_move)
		if _spec != null and _spec.hint_move != null
		else word.call("hud.hint.select")
	)
	var pick: String = (
		host.label(_spec.hint_pick)
		if _spec != null and _spec.hint_pick != null
		else word.call("hud.hint.confirm")
	)
	var buttons: String = word.call("hud.hint.buttons") if not _action_buttons.is_empty() else ""
	return [move, pick, buttons]


## 有焦点的动作钮是金色主钮，其余细框（与确认卡同一套）。
func _mark_actions() -> void:
	_paint_rows()
	var k: float = _k()
	var focused: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	for index: int in _action_buttons.size():
		var button: Button = _action_buttons[index]
		var primary: bool = button == focused or (focused not in _action_buttons and index == 0)
		ParchmentSkin.button(button, _art, "primary" if primary else "quiet", ceili(28 * k))
		button.custom_minimum_size = Vector2(170, 56) * k


func _submit_row(index: int, action: int = -1) -> void:
	if index < 0 or index >= _spec.options.size():
		return
	var option: MenuOption = _spec.options[index]
	if not option.enabled:
		return
	host.submit(PickListSpec.answer(option.value, action))


## 名单贴在设施命令列（快照）右侧，卡再贴名单右侧；顶边对齐，高度随内容、不超过 MAX_HEIGHT。
## RC-451：宽度都乘界面倍率，125% 起三块横排超出屏幕右缘（酒馆闲聊人物卡第三个钮只露“雇”字）。放不下时
## 先把名单收窄（最窄 LIST_MIN），仍放不下就三块一起等比缩小（RC-452）；卡宽按内容最小宽度算；
## 名单高度不超过左下提示条之上。100% 及放得下的档位位置不变。
func _layout() -> void:
	if not visible:
		return
	var k: float = _k()
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	var left: float = safe.position.x + EDGE * k
	var ghost: Control = _menu_ghost()
	_unshrink(ghost)
	if ghost != null:
		left = ghost.get_global_rect().end.x + GAP * k
	var top: float = safe.position.y + TOP * k
	var bottom: float = safe.end.y - BOTTOM_RESERVE * k
	var tallest: float = minf(MAX_HEIGHT * k, bottom - top) - 2 * PAD.y * k
	var height: float = minf(_list.get_combined_minimum_size().y, maxf(ROW_HEIGHT * k, tallest))
	var right: float = safe.end.x - EDGE * k
	var card_width: float = maxf(CARD_WIDTH * k, _card.get_combined_minimum_size().x)
	var list_width: float = LIST_WIDTH * k
	var room: float = right - left - GAP * k - card_width
	if room < list_width:
		list_width = maxf(LIST_MIN * k, room)
	_scroll.custom_minimum_size = Vector2(list_width - 2 * PAD.x * k, height)
	_panel.size = Vector2.ZERO
	_panel.global_position = Vector2(left, top)
	_card.size = Vector2(card_width, _card.get_combined_minimum_size().y)
	_card.global_position = Vector2(left + list_width + GAP * k, top)
	# RC-452（用户 12-05 定原则，主导定 RC-451 150% 照此办）：名单收到最窄仍放不下时，命令列快照、名单、卡
	# 三块一起等比缩小到放得下，三块都露全、互不压。能不缩就不缩（125% 只收窄名单）。
	var blocks: Array[Control] = [_panel, _card]
	if ghost != null:
		blocks.push_front(ghost)
	var area: Rect2 = PanelFit.bounds(viewport)
	area.end.x = minf(area.end.x, right)
	PanelFit.fit_group(blocks, area, true)


## 撤销上次的整组缩小（命令列快照不归名单排版，名单收起时也要还原）。
func _unshrink(ghost: Control) -> void:
	PanelFit.reset(_panel)
	PanelFit.reset(_card)
	if ghost != null:
		PanelFit.reset(ghost)


func _menu_ghost() -> Control:
	if host == null or not is_instance_valid(host.facility_view):
		return null
	return host.facility_view.get_node_or_null(HdNumberGhost.NAME) as Control


func _text(value: Variant) -> String:
	if value is TextRef:
		var ref: TextRef = value
		return host.label(ref)
	return str(value)
