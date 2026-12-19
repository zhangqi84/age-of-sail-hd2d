# APP-5 / UI-17 选主角画面（A4 新-02 定稿帧，分镜 local/ui-spec/a4/分镜-新游戏流程.md；
# 流程见 docs/architecture/new-game-flow.md §2.2）：满屏主角油画，人物对侧一张羊皮纸资料卡
# （卷轴全名、身份、国籍／年龄／出发港、三条能力、主线侧重、简介），底部一排六头像加“确认”“返回”，
# 左下操作提示条。人物在画面左侧的主角（奥托、恩斯特）资料卡换到右边；底栏固定在底部居中（主导 11-15）。
# 规则层仍是 app.heroes 菜单、“可以了吗？”、名、姓、“可以了吗？”五问；本画面只替换表现：
# - 菜单：焦点所在头像即当前主角，油画与资料即时切换；“确认”或在头像上确认回答该主角的选项值。
# - 出航确认（用户 10-26 选方案 A）：第一次“可以了吗？”到达时盖上 DeparturePanel，名、姓预填可改；
#   “出航”回答 1，随后的名、姓两次输入与第二次“可以了吗？”按面板里的值依次自动回答；
#   “重选主角”（或 Esc/B、右键）回答 0，规则层按原版回到选择。规则与存档语义不变。
# - 独立的主角介绍卡已取消（A4 定稿）：主线侧重并进资料卡；目标条“查看主角介绍”只放这张资料卡。
# 坐标按 1920×1080 设计稿，整体等比放进安全区并居中。
class_name HeroSelectView
extends UiScreen

const MENU: StringName = &"app.heroes"
const CONFIRM: StringName = &"ui:new_game.hero_confirm"
const NAME_CONFIRM: StringName = &"ui:new_game.name_confirm"
const DESIGN: Vector2 = Vector2(1920, 1080)
## 资料卡（人物在右时；人物在左时按画面中线对调）与底栏（固定在底部居中，切人时头像不跳）。
const CARD: Rect2 = Rect2(60, 66, 620, 718)
const TRAY: Rect2 = Rect2(380, 804, 1160, 188)
## 资料卡内容左右留边。
const INSET: float = 60.0
const TITLE: Rect2 = Rect2(0, 40, 316, 62)
const TITLE_SIDE: float = 64.0
const TAG_Y: float = 100.0
const RULE_Y: Array[float] = [166.0, 576.0]
const FIELD_Y: float = 178.0
const FIELD_PITCH: float = 50.0
const ROW: float = 44.0
const FLAG: Vector2 = Vector2(40, 28)
const ABILITY_Y: float = 334.0
const ABILITY_PITCH: float = 54.0
const BAR: Rect2 = Rect2(160, 12, 320, 20)
const FOCUS_Y: float = 502.0
const FOCUS_CELL: Vector2 = Vector2(108, 44)
const FOCUS_X: float = 202.0
const FOCUS_PITCH: float = 124.0
const SUMMARY_Y: float = 590.0
const SUMMARY_LINES: int = 4
const SUMMARY_PITCH: float = 40.0
## 底栏：一排头像（COLUMNS 个一行），按钮叠在另一端。
const COLUMNS: int = 6
const CELL: Vector2 = Vector2(130, 156)
const CELL_PITCH: float = 140.0
const CELL_LEAD: float = 30.0
const CELL_TOP: float = 20.0
const FRAME: float = 104.0
const BUTTON: Vector2 = Vector2(208, 58)
const BUTTON_Y: Array[float] = [28.0, 110.0]
const BUTTON_SIDE: float = 36.0
const BUST: Rect2 = Rect2(960, 220, 860, 860)
## 没有专属油画的主角（扩展包）：标题插画压暗，垫半身立绘。
const DIM: float = 0.45
## 出航确认打开时背后画面的压暗色。
const SHADED: Color = Color(0.45, 0.45, 0.45)
const LARGE_ART_HEIGHT: float = 1200.0
const OFF_FOCUS: Color = Color(1, 1, 1, 0.55)

var labeler: Callable
## 组合根注入：读当前存档的主角资料（选主角菜单到达前、目标条打开资料卡时用）。
var profiles_from: Callable
## 右上角设置齿轮：本画面在场时收起（定稿帧没有，这一屏用不上设置）。
var gear: Callable
## 目标条打开的单张资料卡：只有油画、资料卡和“返回”，看完整个收起（#667 评审 02）。
var _card_only: bool = false
var _solo: HeroProfile
## 出航后待自动回答的名、姓（空串为保留原名）与第二次确认。
var _pending_names: Array[String] = []
var _pending_confirm: bool = false
var _departure: DeparturePanel
var _art: ArtResolver
var _backdrop: Texture2D
var _profiles: Array[HeroProfile] = []
var _selected: int = 0
var _confirming: bool = false
var _background: TextureRect
var _dim: ColorRect
var _bust: TextureRect
var _grid_panel: PanelContainer
var _cells: Array[Button] = []
var _info_panel: PanelContainer
var _info_title: Label
var _summary_tag: Label
var _rules: Array[TextureRect] = []
var _field_names: Array[Label] = []
var _field_values: Array[Label] = []
var _flag: TextureRect
var _ability_names: Array[Label] = []
var _ability_bars: Array[Control] = []
var _ability_values: Array[Label] = []
var _focus_label: Label
var _focus_cells: Array[Label] = []
var _summary: Label
var _accept: Button
var _back: Button
var _hints: HdKeyHints
var _scale: float = 1.0
var _dressed: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_background = _picture(TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, DIM)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	_bust = _picture(TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	_info_panel = _panel()
	_grid_panel = _panel()
	_info_title = _label(HORIZONTAL_ALIGNMENT_CENTER)
	_summary_tag = _label(HORIZONTAL_ALIGNMENT_CENTER)
	_summary_tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for index: int in RULE_Y.size():
		var rule: TextureRect = _picture(TextureRect.STRETCH_SCALE)
		_rules.append(rule)
	for index: int in 3:
		_field_names.append(_label())
		_field_values.append(_label(HORIZONTAL_ALIGNMENT_RIGHT))
	_flag = _picture(TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	for index: int in HeroProfile.ABILITIES.size():
		_ability_names.append(_label())
		var bar: Control = Control.new()
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.draw.connect(_draw_bar.bind(bar))
		add_child(bar)
		_ability_bars.append(bar)
		_ability_values.append(_label(HORIZONTAL_ALIGNMENT_RIGHT))
	_focus_label = _label()
	for kind: StringName in HeroProfile.FOCUS_KINDS:
		_focus_cells.append(_label(HORIZONTAL_ALIGNMENT_CENTER))
	_summary = _label()
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_summary.max_lines_visible = SUMMARY_LINES
	_summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_accept = _button(func() -> void: _answer(_current_value()))
	_back = _button(_go_back)
	_hints = HdKeyHints.new()
	_hints.min_width = 0.0
	_hints.follows_input = true
	add_child(_hints)
	_departure = DeparturePanel.new()
	_departure.labeler = labeler
	_departure.depart.connect(_depart)
	_departure.reselect.connect(_go_back)
	add_child(_departure)
	UiScale.listen(_layout)
	visibility_changed.connect(_toggle_gear)
	hide()


## background：标题画面当前的插画（HdTitleScreen.background），没有专属油画的主角垫它。
func set_art(art: ArtResolver, background: Texture2D) -> void:
	_art = art
	_backdrop = background
	_dressed = 0.0
	_hints.set_art(art)
	_departure.set_art(art)
	_refresh()
	_layout()


func _toggle_gear() -> void:
	var button: Control = gear.call() if gear.is_valid() else null
	if is_instance_valid(button):
		button.visible = not visible


func refresh_profiles(menu: MenuSpec) -> void:
	if menu.id == MENU and profiles_from.is_valid():
		var profiles: Array[HeroProfile] = profiles_from.call()
		set_profiles(profiles)


## 目标条第二行“点此查看主角介绍”：只放本主角的油画和资料卡，“返回”收起。
func open_intro_for(hero_id: int) -> void:
	if visible or not profiles_from.is_valid():
		return
	var profiles: Array[HeroProfile] = profiles_from.call()
	for profile: HeroProfile in profiles:
		if profile.id != hero_id:
			continue
		_solo = profile
		_card_only = true
		_confirming = false
		_departure.hide()
		_refresh()
		show()
		_layout()
		_back.grab_focus()
		return


func is_intro_open() -> bool:
	return visible and _card_only


func _close_card() -> void:
	_card_only = false
	_solo = null
	hide()


## 单张资料卡打开时 GameUi 不在作答：确认、取消都收起，其余键吃掉，不让城市行走收到。
func _input(event: InputEvent) -> void:
	if not _card_only or not visible or event is InputEventMouse:
		return
	get_viewport().set_input_as_handled()
	for action: StringName in [&"app_confirm", &"app_cancel"]:
		if GameInputActions.pressed(event, action):
			_close_card()
			return


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if _card_only and click != null and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT:
		_close_card()


func set_profiles(profiles: Array[HeroProfile]) -> void:
	_profiles = profiles
	_selected = clampi(_selected, 0, maxi(0, profiles.size() - 1))
	_rebuild()
	if visible:
		_refresh()
		_layout()


## 规则层的 app.heroes 菜单到达：可用时打开浏览状态并返回 true，否则交回文字菜单。
func present(menu: MenuSpec) -> bool:
	if menu.id != MENU or _art == null or _profiles.size() != menu.options.size():
		return false
	_card_only = false
	_solo = null
	_confirming = false
	_pending_names.clear()
	_pending_confirm = false
	_departure.hide()
	_departure.labeler = labeler
	_departure.missing_glyphs = host.missing_glyphs if host != null else Callable()
	_refresh()
	show()
	_layout()
	_cells[_selected].grab_focus()
	return true


## 选主角之后的“可以了吗？”：盖上出航确认面板。出航后第二次“可以了吗？”自动答“是”。
## 只接这两句，其余确认照常弹框。
func ask(question: TextRef) -> bool:
	if question == null or _profiles.is_empty() or _card_only:
		return false
	if question.id == NAME_CONFIRM and _pending_confirm:
		_pending_confirm = false
		show()
		_answer.call_deferred(1)
		return true
	if question.id != CONFIRM:
		return false
	_confirming = true
	_refresh()
	show()
	_departure.open(_profiles[_selected])
	_layout()
	return true


## 出航后的名、姓输入：按面板里的值自动回答（空串按空提交 3 保留原名，否则 1）。没有待答值时交回 GameUi。
func answer_name() -> bool:
	if _pending_names.is_empty() or host == null:
		return false
	var text: String = _pending_names.pop_front()
	var answer: Choice = Choice.answer(3 if text.is_empty() else 1)
	answer.text = text
	show()
	host.submit.call_deferred(answer)
	return true


func is_confirming() -> bool:
	return visible and _confirming


func departure() -> DeparturePanel:
	return _departure


func selected_index() -> int:
	return _selected


## 方向键在头像与按钮间移动；其余输入（确认、取消）交给 GameUi 照常处理。
func handle_input(event: InputEvent) -> bool:
	if _departure.visible:
		return _departure.handle_input(event)
	var moves: Dictionary = {
		&"app_left": Vector2i(-1, 0),
		&"app_right": Vector2i(1, 0),
		&"app_up": Vector2i(0, -1),
		&"app_down": Vector2i(0, 1),
	}
	for action: StringName in moves:
		if GameInputActions.pressed(event, action, true):
			var delta: Vector2i = moves[action]
			_move(delta)
			return true
	return false


## 头像一排左右循环；下到“确认”、再下到“返回”；按钮上左右或“确认”上按上回到当前头像。
func _move(delta: Vector2i) -> void:
	if _cells.is_empty():
		return
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus == _accept or focus == _back:
		if delta.y > 0:
			_back.grab_focus()
		elif delta.y < 0 and focus == _back:
			_accept.grab_focus()
		else:
			_cells[_selected].grab_focus()
		return
	if delta.y > 0:
		_accept.grab_focus()
	elif delta.x != 0:
		_cells[posmod(_selected + delta.x, _cells.size())].grab_focus()


func _rebuild() -> void:
	for cell: Button in _cells:
		cell.queue_free()
	_cells.clear()
	for index: int in _profiles.size():
		var cell: Button = Button.new()
		cell.flat = true
		cell.clip_contents = false
		# 选中由下垫的金底表示，不要主题里菜单行的选中条和三角；悬停只给浅金边提示，不切换已选主角。
		var hover_box: StyleBoxFlat = StyleBoxFlat.new()
		hover_box.bg_color = Color(0.95, 0.85, 0.55, 0.22)
		hover_box.border_color = Color(0.75, 0.55, 0.22, 0.65)
		hover_box.set_border_width_all(2)
		hover_box.set_corner_radius_all(4)
		for state: StringName in [&"normal", &"pressed", &"focus", &"hover_pressed"]:
			cell.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		cell.add_theme_stylebox_override(&"hover", hover_box)
		cell.focus_entered.connect(_select.bind(index))
		cell.gui_input.connect(_cell_input.bind(cell))
		cell.pressed.connect(_cell_pressed.bind(cell))
		var plate: Panel = Panel.new()
		plate.name = "Selected"
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(plate)
		for part: String in ["Face", "Slot"]:
			var picture: TextureRect = TextureRect.new()
			picture.name = part
			picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(picture)
		var name_label: Label = Label.new()
		name_label.name = "Name"
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(name_label)
		add_child(cell)
		_cells.append(cell)
	for last: Control in [_accept, _back, _departure, _hints]:
		move_child(last, -1)
	_dressed = 0.0


func _select(index: int) -> void:
	if _confirming or index == _selected:
		return
	_selected = index
	_refresh()
	_layout()


## 当前显示的主角：目标条打开时是本主角，否则是焦点头像那位。
func _shown() -> HeroProfile:
	if _card_only:
		return _solo
	return _profiles[_selected] if not _profiles.is_empty() else null


func _refresh() -> void:
	var profile: HeroProfile = _shown()
	if profile == null:
		return
	var painting: Texture2D = _illustration(profile)
	_background.texture = painting if painting != null else _backdrop
	_dim.visible = painting == null
	_bust.visible = painting == null
	_bust.texture = (
		_art.resolve(StringName("original:person:%d:bust" % profile.id), &"shared") as Texture2D
		if _art != null and painting == null
		else null
	)
	var browsing: bool = not _card_only
	_grid_panel.visible = browsing
	_accept.visible = browsing
	for index: int in _cells.size():
		var cell: Button = _cells[index]
		var chosen: bool = index == _selected
		cell.visible = browsing
		(cell.get_node(^"Selected") as Panel).visible = chosen
		if _art != null:
			(cell.get_node(^"Slot") as TextureRect).texture = UiSkinHd.texture(
				_art, "portrait.frame_square"
			)
			(cell.get_node(^"Face") as TextureRect).texture = UiSkinHd.hero_face(
				_art, _profiles[index].id
			)
		var name_label: Label = cell.get_node(^"Name")
		name_label.text = _profiles[index].short_name
		name_label.add_theme_color_override(&"font_color", ParchmentSkin.INK)
		name_label.add_theme_font_override(&"font", UiSkinHd.font(chosen))
		cell.focus_mode = Control.FOCUS_NONE if _confirming else Control.FOCUS_ALL
	_info_title.text = profile.full_name
	_summary_tag.text = profile.tag
	_summary_tag.visible = not profile.tag.is_empty()
	_summary.text = profile.summary
	_summary.visible = not profile.summary.is_empty()
	var keys: Array[String] = ["hero_select.nation", "hero_select.age", "hero_select.port"]
	var values: Array[String] = [
		profile.nation, _text(TextRef.ui("hero_select.age_value", [profile.age])), profile.port
	]
	for index: int in keys.size():
		_field_names[index].text = _text(TextRef.ui(keys[index]))
		_field_values[index].text = values[index]
		_field_names[index].visible = not values[index].is_empty()
		_field_values[index].visible = not values[index].is_empty()
	_flag.texture = (
		UiSkinHd.texture(_art, "flag." + profile.nation_key)
		if _art != null and not profile.nation_key.is_empty()
		else null
	)
	_flag.visible = _flag.texture != null and _field_values[0].visible
	for index: int in _ability_names.size():
		var ability: Array = (
			profile.abilities[index] if index < profile.abilities.size() else ["", 0]
		)
		var caption: String = ability[0]
		var amount: int = ability[1]
		_ability_names[index].text = caption
		_ability_values[index].text = str(amount)
		_ability_bars[index].set_meta(&"ratio", clampf(amount / 100.0, 0.0, 1.0))
		_ability_bars[index].queue_redraw()
	_focus_label.text = _text(TextRef.ui("hero_intro.focus"))
	var focused: bool = not profile.focus.is_empty()
	_focus_label.visible = focused
	for index: int in _focus_cells.size():
		var kind: StringName = HeroProfile.FOCUS_KINDS[index]
		var cell: Label = _focus_cells[index]
		var lit: bool = profile.focus.has(kind)
		cell.visible = focused
		cell.text = _text(TextRef.ui("hero_intro.kind." + String(kind)))
		cell.set_meta(&"lit", lit)
		cell.add_theme_font_override(&"font", UiSkinHd.font(lit))
	_accept.text = _text(TextRef.ui("hero_select.confirm"))
	_back.text = _text(TextRef.ui("common.back"))
	for button: Button in [_accept, _back]:
		button.focus_mode = Control.FOCUS_NONE if _confirming else Control.FOCUS_ALL
	_show_hints()
	# 出航确认是模态（#667 评审 01）：背后的油画、资料卡与底栏一并压暗。
	for child: Node in get_children():
		if child is CanvasItem and child != _departure and child != _hints:
			var item: CanvasItem = child
			item.modulate = SHADED if _confirming else Color.WHITE
	if not _confirming:
		for cell: Label in _focus_cells:
			cell.modulate = Color.WHITE if cell.get_meta(&"lit", false) else OFF_FOCUS


## 左下操作提示条（定稿帧）：选人、确认、返回；资料卡单开时只有返回。
func _show_hints() -> void:
	var select: String = _text(TextRef.ui("hud.hint.select"))
	var confirm: String = _text(TextRef.ui("hud.hint.confirm"))
	var back: String = _text(TextRef.ui("preferences.hint.back"))
	var click: String = _text(TextRef.ui("hud.hint.left_click"))
	var sets: Dictionary = {
		&"mouse":
		[["mouse_left", click, select], ["enter", "Enter", confirm], ["esc", "Esc", back]],
		&"keyboard": [["", "←→", select], ["enter", "Enter", confirm], ["esc", "Esc", back]],
		&"controller": [["", "←→", select], ["a", "A", confirm], ["b", "B", back]],
	}
	if _card_only:
		for device: StringName in sets:
			var groups: Array = sets[device]
			sets[device] = [groups[groups.size() - 1]]
	if _confirming:
		var go: String = _text(TextRef.ui("new_game.depart.go"))
		var again: String = _text(TextRef.ui("new_game.depart.reselect"))
		var keys: Array = [["enter", "Enter", go], ["esc", "Esc", again]]
		sets = {
			&"mouse": keys, &"keyboard": keys, &"controller": [["a", "A", go], ["b", "B", again]]
		}
	_hints.steady = true
	_hints.show_hints(sets)


func _illustration(profile: HeroProfile) -> Texture2D:
	if profile.key.is_empty() or _art == null:
		return null
	var key: String = "title:hero_" + profile.key
	if get_viewport().get_visible_rect().size.y >= LARGE_ART_HEIGHT:
		var large: Texture2D = _art.resolve(StringName(key + ":2560"), &"shared") as Texture2D
		if large != null:
			return large
	return _art.resolve(StringName(key), &"shared") as Texture2D


func _layout() -> void:
	var profile: HeroProfile = _shown()
	if not visible or profile == null:
		return
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	_scale = minf(UiScale.factor / 1.5, minf(safe.size.x / DESIGN.x, safe.size.y / DESIGN.y))
	var origin: Vector2 = safe.position + (safe.size - DESIGN * _scale) * 0.5
	_dress()
	_background.position = Vector2.ZERO
	_background.size = viewport
	_dim.position = Vector2.ZERO
	_dim.size = viewport
	var flip: bool = profile.figure_left
	var card: Rect2 = _mirror(CARD, flip)
	var tray: Rect2 = TRAY
	_place(_bust, _mirror(BUST, flip), origin)
	# 用户 2026-11-08：立绘只画到腰，截断边不能露出来；设计区居中后底下空出的一条由立绘下移补上。
	_bust.position.y = maxf(_bust.position.y, viewport.y - _bust.size.y)
	_place(_info_panel, card, origin)
	_place(_grid_panel, tray, origin)
	_layout_card(card, origin)
	var lead: float = tray.position.x + CELL_LEAD
	for index: int in _cells.size():
		var cell: Button = _cells[index]
		var at: Vector2 = Vector2(
			lead + (index % COLUMNS) * CELL_PITCH,
			tray.position.y + CELL_TOP + floori(float(index) / COLUMNS) * CELL.y
		)
		_place(cell, Rect2(at, CELL), origin)
		var plate: Panel = cell.get_node(^"Selected")
		plate.position = Vector2.ZERO
		plate.size = CELL * _scale
		var frame: Rect2 = Rect2((CELL.x - FRAME) * 0.5, 12, FRAME, FRAME)
		var slot: TextureRect = cell.get_node(^"Slot")
		slot.position = frame.position * _scale
		slot.size = frame.size * _scale
		var face: TextureRect = cell.get_node(^"Face")
		var inner: Rect2 = frame.grow(-FRAME * 0.09)
		face.position = inner.position * _scale
		face.size = inner.size * _scale
		var name_label: Label = cell.get_node(^"Name")
		_ink(name_label, 26)
		name_label.position = Vector2(-10, frame.end.y + 2) * _scale
		name_label.size = Vector2(CELL.x + 20, CELL.y - frame.end.y - 4) * _scale
	var button_x: float = tray.end.x - BUTTON_SIDE - BUTTON.x
	_place(_accept, Rect2(Vector2(button_x, tray.position.y + BUTTON_Y[0]), BUTTON), origin)
	_place(_back, Rect2(Vector2(button_x, tray.position.y + BUTTON_Y[1]), BUTTON), origin)
	if _card_only:
		var under: Vector2 = Vector2(card.get_center().x - BUTTON.x * 0.5, tray.position.y + 8)
		_place(_back, Rect2(under, BUTTON), origin)
	_hints.fit_left(safe, _scale, origin.x + 30.0 * _scale)
	if _departure.visible:
		_departure.layout(origin, _scale)


func _layout_card(card: Rect2, origin: Vector2) -> void:
	var left: float = card.position.x + INSET
	var width: float = card.size.x - INSET * 2
	_ink(_info_title, 32, ParchmentSkin.INK, true)
	var title_font: Font = _info_title.get_theme_font(&"font")
	var title_size: int = _info_title.get_theme_font_size(&"font_size")
	var wanted: float = (
		(
			(
				title_font
				. get_string_size(_info_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size)
				. x
			)
			/ _scale
		)
		+ TITLE_SIDE * 2
	)
	var title_width: float = clampf(wanted, TITLE.size.x, card.size.x + 40)
	_place(
		_info_title,
		Rect2(card.get_center().x - title_width * 0.5, TITLE.position.y, title_width, TITLE.size.y),
		origin
	)
	_ink(_summary_tag, 26, ParchmentSkin.MUTED, true)
	_place(_summary_tag, Rect2(left, TAG_Y, width, ROW), origin)
	for index: int in _rules.size():
		_place(_rules[index], Rect2(left - 4, RULE_Y[index], width + 8, 4), origin)
	var y: float = FIELD_Y
	for index: int in _field_names.size():
		_ink(_field_names[index], 26, ParchmentSkin.MUTED, true)
		_ink(_field_values[index], 26)
		_place(_field_names[index], Rect2(left, y, 160, ROW), origin)
		_place(_field_values[index], Rect2(left + 160, y, width - 160, ROW), origin)
		y += FIELD_PITCH
	var nation: Label = _field_values[0]
	var nation_width: float = (
		(
			nation
			. get_theme_font(&"font")
			. get_string_size(
				nation.text, HORIZONTAL_ALIGNMENT_LEFT, -1, nation.get_theme_font_size(&"font_size")
			)
			. x
		)
		/ _scale
	)
	_place(
		_flag,
		Rect2(
			Vector2(left + width - nation_width - 12 - FLAG.x, FIELD_Y + (ROW - FLAG.y) * 0.5), FLAG
		),
		origin
	)
	for index: int in _ability_names.size():
		var row: float = ABILITY_Y + index * ABILITY_PITCH
		_ink(_ability_names[index], 26, ParchmentSkin.MUTED, true)
		_ink(_ability_values[index], 26, ParchmentSkin.INK, true)
		_place(_ability_names[index], Rect2(left, row, 100, ROW), origin)
		_place(
			_ability_bars[index],
			Rect2(card.position.x + BAR.position.x, row + BAR.position.y, BAR.size.x, BAR.size.y),
			origin
		)
		_place(_ability_values[index], Rect2(left + width - 80, row, 80, ROW), origin)
	_ink(_focus_label, 24, ParchmentSkin.MUTED, true)
	_place(_focus_label, Rect2(left, FOCUS_Y, 140, ROW), origin)
	for index: int in _focus_cells.size():
		var cell: Label = _focus_cells[index]
		var lit: bool = cell.get_meta(&"lit", false)
		_ink(cell, 24, ParchmentSkin.INK if lit else ParchmentSkin.MUTED, lit)
		_place(
			cell,
			Rect2(Vector2(card.position.x + FOCUS_X + index * FOCUS_PITCH, FOCUS_Y), FOCUS_CELL),
			origin
		)
	_ink(_summary, 24)
	_place(_summary, Rect2(left, SUMMARY_Y, width, SUMMARY_PITCH * SUMMARY_LINES), origin)
	var line_height: float = _summary.get_theme_font(&"font").get_height(
		_summary.get_theme_font_size(&"font_size")
	)
	_summary.add_theme_constant_override(
		&"line_spacing", maxi(0, roundi(SUMMARY_PITCH * _scale - line_height))
	)


## 羊皮纸切图按当前倍率换一次（倍率或素材变了才重做）。
func _dress() -> void:
	if _art == null or is_equal_approx(_dressed, _scale):
		return
	_dressed = _scale
	var paper: StyleBoxTexture = HdPaper.panel(_art, _scale, Vector2.ZERO)
	_info_panel.add_theme_stylebox_override(&"panel", paper)
	_grid_panel.add_theme_stylebox_override(&"panel", paper)
	_info_title.add_theme_stylebox_override(&"normal", HdPaper.scroll(_art, _scale, TITLE_SIDE))
	for rule: TextureRect in _rules:
		rule.texture = UiSkinHd.texture(_art, "parchment.rule")
	for cell: Label in _focus_cells:
		var plate: StyleBoxTexture = UiSkin.box(_art, &"hd2d.tag.paper")
		plate.set_content_margin_all(0)
		cell.add_theme_stylebox_override(&"normal", plate)
	for cell: Button in _cells:
		(cell.get_node(^"Selected") as Panel).add_theme_stylebox_override(
			&"panel", HdPaper.row(_art, "list.row.selected", _scale, 0.0)
		)
	ParchmentSkin.button(_accept, _art, "primary", TextFit.font_size(30, _scale))
	ParchmentSkin.button(_back, _art, "step", TextFit.font_size(30, _scale))
	for button: Button in [_accept, _back]:
		button.set_meta(&"ui_logical_font", TextFit.font_size(30, _scale) / UiScale.factor)


## 人物在左的主角：版式按画面中线左右对调。
func _mirror(rect: Rect2, flip: bool) -> Rect2:
	if not flip:
		return rect
	return Rect2(Vector2(DESIGN.x - rect.end.x, rect.position.y), rect.size)


func _place(control: Control, rect: Rect2, origin: Vector2) -> void:
	control.position = origin + rect.position * _scale
	control.size = rect.size * _scale


## 羊皮纸上的字：design 为 1920 设计字号。登记逻辑字号，宿主换倍率时
## UiScale.rescale_controls 按 ui_logical_font 重算，不登记会在排好之后再被放大一次。
func _ink(label: Label, design: int, color: Color = ParchmentSkin.INK, bold: bool = false) -> void:
	var pixels: int = TextFit.font_size(design, _scale)
	ParchmentSkin.text(label, color, pixels, bold)
	label.set_meta(&"ui_logical_font", pixels / UiScale.factor)


func _draw_bar(bar: Control) -> void:
	if _art == null:
		return
	var area: Rect2 = Rect2(Vector2.ZERO, bar.size)
	UiSkin.box(_art, &"hd2d.progress.track").draw(bar.get_canvas_item(), area)
	var ratio: float = bar.get_meta(&"ratio", 0.0)
	var inset: float = 3.0 * _scale
	var fill: Rect2 = Rect2(
		Vector2(inset, inset), Vector2((area.size.x - inset * 2) * ratio, area.size.y - inset * 2)
	)
	var style: StyleBoxTexture = UiSkin.box(_art, &"hd2d.progress.fill.gold")
	if fill.size.x > style.get_margin(SIDE_LEFT) + style.get_margin(SIDE_RIGHT):
		style.draw(bar.get_canvas_item(), fill)


## 鼠标单击只换主角，双击才确认；键盘、手柄确认由 GameUi 按焦点按钮触发 pressed，直接确认。
func _cell_input(event: InputEvent, cell: Button) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT or not click.pressed:
		return
	if _confirming:
		return
	cell.set_meta(&"mouse_click", true)
	if click.double_click:
		cell.set_meta(&"mouse_click", false)
		var idx: int = _cells.find(cell)
		if idx >= 0:
			_select(idx)
		_answer(_current_value())


func _cell_pressed(cell: Button) -> void:
	var by_mouse: bool = cell.get_meta(&"mouse_click", false)
	cell.set_meta(&"mouse_click", false)
	if _confirming:
		return
	if by_mouse:
		cell.grab_focus()
	else:
		_answer(_current_value())


func _current_value() -> int:
	return _profiles[_selected].value if not _profiles.is_empty() else -1


func _answer(value: int) -> void:
	if visible and host != null and not _card_only:
		host.submit(Choice.answer(value))


## 出航：记下名、姓，回答第一次“可以了吗？”为 1；其后三问由 answer_name 与 ask 依次自动回答。
func _depart(first: String, last: String) -> void:
	if not _confirming:
		return
	_pending_names.assign([first, last])
	_pending_confirm = true
	_answer(1)


## 浏览时“返回”回标题（与 Esc/B 相同，交 GameUi 取消）；出航确认时“重选主角”回答 0，规则层按原版回到选择；
## 资料卡单开时只是收起。
func _go_back() -> void:
	if _card_only:
		_close_card()
	elif _confirming:
		_departure.hide()
		_answer(0)
	elif visible and host != null:
		host.cancel()


func _panel() -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	return panel


func _picture(stretch: TextureRect.StretchMode) -> TextureRect:
	var picture: TextureRect = TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = stretch
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)
	return picture


func _label(alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label: Label = Label.new()
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


func _button(callback: Callable) -> Button:
	var button: Button = Button.new()
	button.clip_text = true
	MenuFocus.follow_pointer(button)
	button.pressed.connect(callback)
	add_child(button)
	return button


func _text(ref: TextRef) -> String:
	if labeler.is_valid():
		var shown: String = labeler.call(ref)
		return shown
	return String(ref.id)
