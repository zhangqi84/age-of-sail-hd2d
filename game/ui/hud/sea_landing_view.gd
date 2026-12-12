# 验收：无（A2 海上 16、17、19 定稿帧：登陆后的村落／无人陆地面板；只换表现，作答仍经 GameUi.submit）
# 登陆菜单（world.village、world.land）在 hd 皮肤下换成底部羊皮纸面板：卷轴标题、头条（村落写友好度）、
# 带图标的指令。村落（帧 16）一排指令钮（当前项金钮，其余细线框）加底部一行当前项说明；无人陆地（帧 19，
# 主导 11-21 定）竖排一列，行不带框、当前项金色选中条加左侧小三角，不要说明行；找到泉水后卷轴写“泉水”，
# 补水表贴在菜单右侧、同一底边。
# 登陆搜到东西时的发现物卡（world.discovery_card，帧 18）也在这里：压暗画面，居中一张横卡，任意键或点击收起。
# 友好度来自规则层事件 sea.landing_menu（SeaLandingCue）；赠礼后读数写成“0 → 5”并浮出“友好度 +5 ▲”纸签。
class_name SeaLandingView
extends UiScreen

const MENUS: Array[StringName] = [&"world.village", &"world.land"]
const DISCOVERY: StringName = &"world.discovery_card"
## 用居中发现物卡画的发现物详情：海上登陆发现，以及 A3 酒-11 女侍讲述见闻（分镜 4.7“居中出发现物卡（现有）”）。
const DISCOVERY_CARDS: Array[StringName] = [DISCOVERY, &"pub.waitress.discovery"]
## 面板里点出的确认卡问句：赠礼、出航（卡片版一句问句）；掠夺用原文 436。
const PANEL_ASKS: Array[StringName] = [&"ui:sea.gift.ask", &"ui:sea.depart.ask"]
const PLUNDER: int = 436
## 补水选船菜单（帧 19）：画成一张表，各船数量定好后逐船交回。
const WATER_MENU: StringName = &"world.water.ship"
const DIM: Color = Color(0, 0, 0, 0.45)
## 1920 设计值：面板底边、左边线（舰队栏右侧），按钮与间距。
const LEFT: float = 680.0
const BOTTOM: float = 14.0
const PAD: Vector2 = Vector2(28, 24)
const BUTTON: Vector2 = Vector2(180, 64)
const GAP: float = 18.0
const TITLE_HEIGHT: float = 56.0
const TITLE_SIZE: int = 30
const HEAD_SIZE: int = 25
const HEAD_ICON: float = 36.0
const BUTTON_SIZE: int = 26
const BUTTON_ICON: float = 34.0
const NOTE_SIZE: int = 21
## 无人陆地竖排（帧 19，1920 设计值）：行宽高、行距、面板底边（与舰队卡同底）、补水表与菜单的间隔。
const ROW: Vector2 = Vector2(250, 52)
const ROW_GAP: float = 6.0
const LAND_BOTTOM: float = 22.0
const TABLE_GAP: float = 14.0
## 竖排当前项左侧小三角（同海上被袭三选，帧 12）。
const CARET_SIZE: Vector2 = Vector2(16, 22)
const CARET_INSET: float = 12.0
const CARET_FILL: Color = Color8(238, 189, 72)
const CARET_EDGE: Color = Color8(188, 141, 51)
const TAG_SECONDS: float = 2.4
## 指令在 world.landing.command 里的变体名 → 图标键。
const ICONS: Dictionary[StringName, String] = {
	&"search": "verb.gossip",
	&"gift": "verb.treat",
	&"plunder": "sea.battle",
	&"sail": "sail.depart",
	&"wait": "verb.rest",
	&"repair": "verb.repair",
	&"water": "verb.supply",
}

var panel: PanelContainer = PanelContainer.new()
var title: Label = Label.new()
var head: Label = Label.new()
var head_icon: TextureRect = TextureRect.new()
var note: Label = Label.new()
var buttons: Array[Button] = []
var gain: PanelContainer
var card: HdDiscoveryCard = HdDiscoveryCard.new()
var dim: ColorRect = ColorRect.new()
var water: SeaWaterTable = SeaWaterTable.new()
## RC-319：名胜首次发现的全屏演出（有全幅图的 15 处）；其余发现物用 card。
var reveal: HdLandmarkReveal = HdLandmarkReveal.new()
var village: bool = false
## 本次登陆已找到泉水（规则层 sea.landing_menu 的 spring）：卷轴标题写“泉水”。
var spring: bool = false
var friendship: int = 0
## 确认卡亮着期间保持按下态的那个指令钮（帧 17）。
var held: Button
var _row: HBoxContainer = HBoxContainer.new()
## 无人陆地的竖排指令列（帧 19）。
var _list: VBoxContainer = VBoxContainer.new()
## 当前面板是竖排（建面板时记下；补水表打开时菜单换成选船，版式仍按面板）。
var _columned: bool = false
var _menu: MenuSpec
var _shown: int = 0
var _commands: Array[StringName] = []
## 面板只作确认卡的背景留着（帧 17、20），不收输入。
var _backdrop: bool = false
## 最近选中的指令钮序号；作背景时它保持按下态（held），卡收起后复原。
var _picked: int = -1
var _held_style: StyleBox
## 规则层报来的各船淡水与空位；确定后待逐船交回的 [uid, 数量]；交完后下一次选船即取消。
var _water_rows: Array = []
var _water_queue: Array[Vector2i] = []
var _water_done: bool = false


func _init() -> void:
	name = "SeaLandingView"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	dim.name = "Dim"
	dim.color = DIM
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.hide()
	add_child(dim)
	panel.name = "Panel"
	add_child(panel)
	add_child(card)
	water.name = "WaterTable"
	water.hide()
	add_child(water)
	add_child(reveal)
	var column: VBoxContainer = VBoxContainer.new()
	panel.add_child(column)
	var top: HBoxContainer = HBoxContainer.new()
	column.add_child(top)
	head_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	head_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top.add_child(head_icon)
	head.name = "Head"
	head.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(head)
	_row.name = "Commands"
	column.add_child(_row)
	_list.name = "CommandList"
	column.add_child(_list)
	note.name = "Note"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_OFF
	note.clip_text = true
	column.add_child(note)
	title.name = "Title"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(title)
	hide()


func _ready() -> void:
	UiScale.listen(_place)
	panel.resized.connect(_place)
	card.resized.connect(_place)
	water.resized.connect(_place)
	water.confirmed.connect(_water_confirmed)
	water.cancelled.connect(func() -> void: host.submit(Choice.cancel()))
	if host != null:
		host.confirm_card.visibility_changed.connect(_card_toggled)


## 规则层事件：登陆菜单打开前报村落与友好度。
func on_event(event: GameEvent) -> void:
	if event.type == SeaLandingCue.WATER:
		_water_rows = event.data.get("rows", [])
		return
	if event.type != SeaLandingCue.MENU:
		return
	village = event.data.get("village", false)
	spring = event.data.get("spring", false)
	var value: int = event.data.get("friendship", 0)
	# 新一次登陆从 0 起：只有比上回读数高才算“刚涨”。
	_shown = friendship if value > friendship else value
	friendship = value


## 帧 17、20：面板里点出的确认卡（赠礼、掠夺、出航）亮着时，面板留在原处作背景；卡收起就撤。
func _card_toggled() -> void:
	var asked: ConfirmCardSpec = host.confirm_card.spec()
	if host.confirm_card.visible:
		if visible or _menu == null or _menu.id not in MENUS or not _asked_here(asked):
			return
		_backdrop = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		for button: Button in buttons:
			button.mouse_filter = Control.MOUSE_FILTER_IGNORE
			button.focus_mode = Control.FOCUS_NONE
		_hold(true)
		show()
	elif _backdrop:
		_backdrop = false
		_hold(false)
		hide()


## 帧 17：点出确认卡的那个指令钮在卡亮着期间保持按下态。
func _hold(on: bool) -> void:
	if not on:
		if is_instance_valid(held) and _held_style != null:
			held.add_theme_stylebox_override(&"normal", _held_style)
		held = null
		_held_style = null
		return
	if _picked < 0 or _picked >= buttons.size():
		return
	held = buttons[_picked]
	_held_style = held.get_theme_stylebox(&"normal")
	held.add_theme_stylebox_override(&"normal", held.get_theme_stylebox(&"pressed"))


static func _asked_here(asked: ConfirmCardSpec) -> bool:
	if asked == null or asked.ask == null:
		return false
	if asked.ask.id in PANEL_ASKS:
		return true
	if asked.ask.id != &"ui:world.confirm" or asked.ask.args.is_empty():
		return false
	var message: int = asked.ask.args[0]
	return message == PLUNDER


func present(menu: MenuSpec) -> bool:
	if HdMenuLayout.art == null:
		return false
	_backdrop = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var found: InfoPanelSpec = menu as InfoPanelSpec
	if menu.id in DISCOVERY_CARDS and found != null and found.discovery_id >= 0:
		_menu = menu
		_show_discovery(found)
	elif menu.id == WATER_MENU:
		_menu = menu
		_present_water(menu)
	elif menu.id in MENUS:
		_menu = menu
		_hold(false)
		water.hide()
		_water_done = false
		_water_queue.clear()
		reveal.hide()
		village = menu.id == &"world.village"
		card.hide()
		dim.hide()
		panel.show()
		title.show()
		_build(menu)
	else:
		return false
	show()
	_place()
	return true


## 发现物卡（或名胜全屏演出）正亮着。
func showing_card() -> bool:
	return visible and _menu != null and _menu.id in DISCOVERY_CARDS and not _backdrop


## 补水表（帧 19）：第一次打开建表，面板留在后面（“搜索”钮保持按下）；确定后规则层每问一次船，
## 就交回队列里的下一条（数量放在 Choice.text），交完再问时取消，流程回到登陆菜单。
func _present_water(menu: MenuSpec) -> void:
	if not _water_queue.is_empty() or _water_done:
		var answer: Choice = Choice.cancel()
		if not _water_queue.is_empty():
			var next: Vector2i = _water_queue.pop_front()
			answer = Choice.answer(next.x)
			answer.text = str(next.y)
			_water_done = true
		host.submit.call_deferred(answer)
		return
	var entries: Array[Dictionary] = []
	for option: MenuOption in menu.options:
		var entry: Dictionary = {"uid": option.value, "name": host.label(option.label)}
		for row: Dictionary in _water_rows:
			if row.get("uid", -1) == option.value:
				entry["water"] = row.get("water", 0)
				entry["space"] = row.get("space", 0)
		entries.append(entry)
	var texts: Dictionary = {}
	for key: String in ["title", "ship", "have", "space", "fill"]:
		texts[key] = host.label(TextRef.ui("sea.water." + key))
	texts["confirm"] = host.label(TextRef.ui("common.confirm"))
	texts["back"] = host.label(TextRef.ui("common.back"))
	water.build(HdMenuLayout.art, _k(), entries, texts)
	water.show()
	card.hide()
	reveal.hide()
	dim.hide()
	for button: Button in buttons:
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.focus_mode = Control.FOCUS_NONE
	_hold(true)


func _water_confirmed() -> void:
	_water_queue = water.amounts()
	if _water_queue.is_empty():
		host.submit(Choice.cancel())
		return
	var first: Vector2i = _water_queue.pop_front()
	var answer: Choice = Choice.answer(first.x)
	answer.text = str(first.y)
	_water_done = true
	host.submit(answer)


func handle_input(event: InputEvent) -> bool:
	if _menu == null or _backdrop:
		return false
	if _menu.id == WATER_MENU:
		return water.visible and water.handle_input(event)
	if _menu.id in DISCOVERY_CARDS:
		return _discovery_input(event)
	for action: StringName in [&"app_left", &"app_right", &"app_up", &"app_down"]:
		if GameInputActions.pressed(event, action, true):
			_step(1 if action in [&"app_right", &"app_down"] else -1)
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		var focused: Button = get_viewport().gui_get_focus_owner() as Button
		if focused in buttons and not focused.disabled:
			focused.pressed.emit()
		return true
	# 登陆菜单不能取消（要走“出航”或“等待”）：取消键吃掉，不落到通用菜单。
	return GameInputActions.pressed(event, &"app_cancel")


## 发现物卡：确认、取消或点任意处收起。
func _discovery_input(event: InputEvent) -> bool:
	var click: InputEventMouseButton = event as InputEventMouseButton
	var closing: bool = click != null and click.pressed
	for action: StringName in [&"app_confirm", &"app_cancel"]:
		closing = closing or GameInputActions.pressed(event, action)
	if closing:
		host.submit(Choice.answer(0))
	return closing


## 本视图铺满全屏接鼠标：真实点击先到这里（不经 handle_input）。
func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if _menu != null and _menu.id in DISCOVERY_CARDS and click != null and click.pressed:
		accept_event()
		host.submit(Choice.answer(0))


func _show_discovery(found: InfoPanelSpec) -> void:
	var texts: Dictionary = {
		"kicker": host.label(TextRef.ui("sea.discovery.kicker")),
		"name": host.label(found.title) if found.title != null else "",
		"body": "",
	}
	for field: Dictionary in found.fields:
		var key: StringName = field.get("key", &"")
		var value: TextRef = field.get("value")
		if key == &"description" and value != null:
			texts["body"] = host.label(value)
	panel.hide()
	title.hide()
	if is_instance_valid(gain):
		gain.queue_free()
	gain = null
	var wide: Texture2D = HdLandmarkReveal.picture_for(InfoWindow.art, found.discovery_id)
	if wide != null:
		# RC-319：名胜铺满全屏，不出羊皮纸卡。
		dim.hide()
		card.hide()
		reveal.show_reveal(texts, wide, _k(), DisplayServer.get_name() == "headless")
		return
	reveal.hide()
	dim.show()
	var image: Texture2D = InfoWindow.discovery_picture(found.discovery_id)
	card.show_card(texts, image, HdMenuLayout.art, _k())


func _step(delta: int) -> void:
	var live: Array[Button] = buttons.filter(func(b: Button) -> bool: return not b.disabled)
	if live.is_empty():
		return
	var at: int = live.find(get_viewport().gui_get_focus_owner() as Button)
	live[posmod(maxi(at, 0) + (delta if at >= 0 else 0), live.size())].grab_focus()


func _build(menu: MenuSpec) -> void:
	for old: Button in buttons:
		old.get_parent().remove_child(old)
		old.queue_free()
	buttons.clear()
	_commands.clear()
	var art: ArtResolver = HdMenuLayout.art
	var k: float = _k()
	var paper: StyleBoxTexture = HdPaper.panel(art, k, PAD)
	# 顶上骑着卷轴标题：头条让到卷轴下面。
	paper.content_margin_top = (TITLE_HEIGHT * 0.5 + 12) * k
	panel.add_theme_stylebox_override(&"panel", paper)
	var column: VBoxContainer = panel.get_child(0) as VBoxContainer
	column.add_theme_constant_override(&"separation", roundi(14 * k))
	var top: HBoxContainer = head.get_parent() as HBoxContainer
	top.add_theme_constant_override(&"separation", roundi(10 * k))
	var vertical: bool = _vertical()
	_columned = vertical
	_row.visible = not vertical
	_list.visible = vertical
	note.visible = not vertical
	_list.add_theme_constant_override(&"separation", roundi(ROW_GAP * k))
	var heading: String = "sea.landing.spring" if vertical and spring else "menu." + String(menu.id)
	title.text = host.label(TextRef.ui(heading))
	ParchmentSkin.text(title, ParchmentSkin.INK, TextFit.font_size(TITLE_SIZE, k), true)
	if HdWidgets.has_cut(art, "panel.title_scroll"):
		title.add_theme_stylebox_override(&"normal", HdPaper.scroll(art, k))
	head_icon.texture = UiSkinHd.icon_or_blank(art, "facility.lodge" if village else "status.water")
	head_icon.custom_minimum_size = Vector2(HEAD_ICON, HEAD_ICON) * k
	head.text = _head_text()
	ParchmentSkin.text(head, ParchmentSkin.INK, TextFit.font_size(HEAD_SIZE, k), true)
	ParchmentSkin.text(note, ParchmentSkin.MUTED, TextFit.font_size(NOTE_SIZE, k))
	_row.add_theme_constant_override(&"separation", roundi(GAP * k))
	for index: int in menu.options.size():
		var option: MenuOption = menu.options[index]
		var command: StringName = _command(option)
		_commands.append(command)
		var button: Button = Button.new()
		button.name = "Command%d" % index
		button.text = UiSkinHd.tighten(host.label(option.label))
		button.disabled = not option.enabled
		button.custom_minimum_size = (ROW if vertical else BUTTON) * k
		if vertical:
			_dress_row(button, art, k)
		else:
			_dress(button, art, k)
		var icon_key: String = ICONS.get(command, "")
		button.icon = UiSkinHd.icon_or_blank(art, icon_key)
		button.pressed.connect(host.submit.bind(Choice.answer(option.value)))
		button.mouse_entered.connect(button.grab_focus)
		button.focus_entered.connect(_noted.bind(index))
		(_list if vertical else _row).add_child(button)
		buttons.append(button)
	if not buttons.is_empty():
		buttons[0].grab_focus.call_deferred()
		_noted(0)
	_show_gain(art, k)


## 当前项金钮（悬停与焦点同款），其余细线框；字一律深墨。
func _dress(button: Button, art: ArtResolver, k: float) -> void:
	HdWidgets.style_button(button, art, &"quiet", k)
	# 定稿帧 16：细线框是直角。
	for state: StringName in [&"normal", &"disabled"]:
		var line: StyleBoxFlat = button.get_theme_stylebox(state) as StyleBoxFlat
		if line != null:
			line.set_corner_radius_all(0)
	for state: StringName in [&"hover", &"focus"]:
		var gold: StyleBoxTexture = ParchmentSkin.box(art, "primary.normal")
		gold.set_content_margin_all(roundi(8 * k))
		button.add_theme_stylebox_override(state, gold)
	for state: StringName in [&"pressed", &"hover_pressed"]:
		var down: StyleBoxTexture = ParchmentSkin.box(art, "primary.pressed")
		down.set_content_margin_all(roundi(8 * k))
		button.add_theme_stylebox_override(state, down)
	button.add_theme_font_size_override(&"font_size", TextFit.font_size(BUTTON_SIZE, k))
	button.add_theme_constant_override(&"h_separation", roundi(14 * k))
	button.add_theme_constant_override(&"icon_max_width", roundi(BUTTON_ICON * k))
	button.focus_mode = Control.FOCUS_ALL


## 无人陆地竖排（帧 19）：一列，行不带框；当前项（悬停与焦点同款）金色选中条，条内左侧小三角；字一律深墨。
func _dress_row(button: Button, art: ArtResolver, k: float) -> void:
	var plain: StyleBoxEmpty = StyleBoxEmpty.new()
	plain.content_margin_left = roundi((CARET_INSET + CARET_SIZE.x + 12) * k)
	plain.content_margin_right = roundi(12 * k)
	for state: StringName in [&"normal", &"disabled"]:
		button.add_theme_stylebox_override(state, plain)
	for state: StringName in [&"hover", &"focus", &"pressed", &"hover_pressed"]:
		var bar: MenuSelectionStyle = MenuSelectionStyle.new(UiSkin.box(art, &"hd2d.select.bar"))
		bar.arrow_inside = true
		bar.arrow_inset = CARET_INSET * k
		bar.arrow_size = CARET_SIZE * k
		bar.triangle_outward = true
		bar.triangle_fill = CARET_FILL
		bar.triangle_edge = CARET_EDGE
		for side: int in 4:
			bar.set_content_margin(side, plain.get_content_margin(side))
		button.add_theme_stylebox_override(state, bar)
	for color: StringName in [
		&"font_color",
		&"font_hover_color",
		&"font_focus_color",
		&"font_pressed_color",
		&"font_hover_pressed_color"
	]:
		button.add_theme_color_override(color, ParchmentSkin.INK)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override(&"font_size", TextFit.font_size(BUTTON_SIZE, k))
	button.add_theme_constant_override(&"h_separation", roundi(14 * k))
	button.add_theme_constant_override(&"icon_max_width", roundi(BUTTON_ICON * k))
	button.focus_mode = Control.FOCUS_ALL


## 无人陆地走竖排（帧 19）；村落（帧 16）保持横排。
func _vertical() -> bool:
	return _menu != null and _menu.id == &"world.land"


## 选项文字是 world.landing.command 的变体：取变体名当指令名。
func _command(option: MenuOption) -> StringName:
	if option.label == null or option.label.args.is_empty():
		return &""
	var first: Variant = option.label.args[0]
	return first if first is StringName else StringName(str(first))


func _noted(index: int) -> void:
	if index < 0 or index >= _commands.size():
		return
	_picked = index
	var command: String = String(_commands[index])
	if command == "search" and not village:
		command = "water"
	var args: Array = [SupplyRules.shown(ExploreRules.GIFT_FOOD)] if command == "gift" else []
	note.text = UiSkinHd.tighten(host.label(TextRef.ui("sea.landing.note." + command, args)))


func _head_text() -> String:
	if not village:
		return host.label(TextRef.ui("sea.landing.land"))
	if friendship > _shown:
		return host.label(TextRef.ui("sea.landing.friendship_up", [_shown, friendship]))
	return host.label(TextRef.ui("sea.landing.friendship", [friendship]))


## 友好度刚涨：面板上方浮出“友好度 +N ▲”纸签，过一会儿自己收。
func _show_gain(art: ArtResolver, k: float) -> void:
	if is_instance_valid(gain):
		gain.queue_free()
	gain = null
	if not village or friendship <= _shown:
		return
	var text: String = host.label(TextRef.ui("sea.landing.friendship_gain", [friendship - _shown]))
	gain = HdWidgets.tag(self, art, text, &"paper", k)
	gain.name = "Gain"
	# 到时自己收：补间挂在纸签本身，纸签先被换掉或随界面释放时补间一起没了，不会再回调。
	# 不用 SceneTree 计时器加 lambda 捕获节点：节点先释放时引擎在调用前报
	# “Lambda capture at index 0 was freed”，is_instance_valid 拦不住（结局过场用例偶发失败的来源）。
	var expire: Tween = gain.create_tween()
	expire.tween_interval(TAG_SECONDS)
	expire.tween_callback(gain.queue_free)
	_shown = friendship


func _place() -> void:
	if not is_inside_tree() or not visible:
		return
	var k: float = _k()
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	if card.visible:
		card.reset_size()
		card.position = safe.position + ((safe.size - card.size) * 0.5).max(Vector2.ZERO)
		return
	panel.reset_size()
	var vertical: bool = _columned
	var bottom: float = (LAND_BOTTOM if vertical else BOTTOM) * k
	var x: float = minf(safe.position.x + LEFT * k, safe.end.x - panel.size.x)
	panel.position = Vector2(maxf(x, safe.position.x), safe.end.y - bottom - panel.size.y)
	title.reset_size()
	var width: float = title.get_combined_minimum_size().x
	title.size = Vector2(width, TITLE_HEIGHT * k)
	title.position = panel.position + Vector2((panel.size.x - width) * 0.5, -TITLE_HEIGHT * k * 0.5)
	if is_instance_valid(gain):
		gain.reset_size()
		gain.position = panel.position + Vector2(220 * k, -(TITLE_HEIGHT * 0.5 + 44) * k)
	if water.visible and vertical:
		# 帧 19（主导 11-21 定）：补水表贴在竖排菜单右侧、同一底边。
		water.reset_size()
		water.position = Vector2(
			minf(panel.position.x + panel.size.x + TABLE_GAP * k, safe.end.x - water.size.x),
			maxf(safe.position.y, panel.position.y + panel.size.y - water.size.y)
		)
	elif water.visible:
		# 补水表在面板上方、贴安全区右沿：旗舰停在画面中间偏下，表靠右才不把船盖住。
		water.reset_size()
		water.position = Vector2(
			maxf(safe.position.x, safe.end.x - BOTTOM * k - water.size.x),
			maxf(safe.position.y, panel.position.y - (TITLE_HEIGHT * 0.5 + 14) * k - water.size.y)
		)


func _k() -> float:
	return UiScale.factor / 1.5
