# 单挑甲板读招（docs/design/duel-deck.md §9）的出牌界面，照用户 2026-11-10 选定的 B 羊皮纸方案关键帧分区；
# 各区版式与开局、出招、亮牌、终局的动画见 docs/art/duel-deck-ui.md。叠在单挑画面上，按 1920×1080 设计稿
# 等比缩放（_k）。文字取内容表 text 段（原型期，正式版并入文本表交线 3 审校）。
class_name HdDuelDeckBoard
extends Control

signal answered(command: DuelCommand)
## 开局发牌动画放完（自己的牌翻开前）。
signal dealt

const DESIGN: Vector2 = Vector2(1920, 1080)
const PURPLE: Color = Color("8a4fd0")
const INK: Color = Color("f3e6c8")
const DARK_INK: Color = Color("2a1d12")
const PARCHMENT: Color = Color("ead8ae")
const PARCHMENT_EDGE: Color = Color("8a6a3c")
const WOOD: Color = Color(0.2, 0.13, 0.08, 0.92)
const BRASS: Color = Color("b8913f")
const WIN: Color = Color("f2c14e")
const LOSE: Color = Color("b8483a")
const RAIL: Color = Color("9e2b25")
## 翻牌、滑入各约 0.3 秒（主导 11-10 定）。
const SLIDE_SECONDS: float = 0.3
const FLIP_SECONDS: float = 0.3
## 最小字号（720 档按 16 像素，主导 11-10 定）。
const MIN_FONT: int = 16
## 桌中间两张扣牌的位置（设计稿，左上角）。
const SLOT_YOU: Vector2 = Vector2(692, 418)
const SLOT_ENEMY: Vector2 = Vector2(1000, 418)
## 对手头顶起手标签的中心 x（贴身、一步之外、两步之外时对手站位不同）与上沿 y。
const TELL_X: Array[float] = [1250.0, 1390.0, 1530.0]
const TELL_Y: float = 300.0
## 一手结束：结算停留多久再收（两张牌缩小飞到已出列、结算消失）。RC-096 用户 12-08 定：原 0.9 秒缩到约 0.45 倍。
const SETTLE_HOLD: float = 0.4
## 亮牌那一拍：两张牌翻开、赢的金光输的变暗，停这么久再进结算那一拍（B/09 → B/10）。RC-096：原 0.8 秒。
const REVEAL_HOLD: float = 0.36
## 算无遗策亮出奥义牌面后停多久再换牌（用户 11-12 要停顿长一点）。
const AUTO_HOLD: float = 1.2
## 详情卡宽度：不超过两张手牌。
const SLOT_SIZE: Vector2 = Vector2(210, 294)
const BACK_SIZE: Vector2 = HdDuelDeckFoe.BACK
const MINI_SIZE: Vector2 = Vector2(44, 62)
## 左下状态飘带的左缘（设计坐标）；说明卡靠左夹回时与它对齐。
const STATUS_LEFT: float = 30.0
## 状态条下沿贴在手牌托盘左上（B/05、B/06），多一行背靠船舷原因时往上长。
const STATUS_BOTTOM: float = 786.0
## 终局大字字号（设计像素）；卷轴上下边距 21、91（纸面可用区再上提 11，字框上空）。
const RESULT_TITLE_PT: float = 88.0
const USED_AT: Vector2 = HdDuelDeckFoe.USED.position  # 已出木框（底板下、牌背右侧）
const MOMENTUM_AT: Vector2 = Vector2(1500, 192)  # 对手气势飘带（底板内、名牌下）

## 本次运行里已经完整看过一次开局（之后的单挑摊牌停 1 秒自动继续）。
static var _intro_seen: bool = false
var catalog: DeckDuelCatalog
var waiting: bool = false
var paused: bool = false:
	set(value):
		paused = value
		if hand != null:
			hand.paused = value
## 开局亮牌、洗牌、发牌期间为真；出牌询问要等它放完。
var dealing: bool = false
## 亮着整副牌、等玩家点“洗牌发牌”。
var deal_waiting: bool = false
var hand: HdDuelDeckHand
var pool: HdDuelDeckPool
var frame: HdDuelDeckFrame
## 新手引导的教学层（DeckDuelSpec.tutorial 不空时摆出来）。
var tutorial: HdDuelDeckTutorial
## 一手的结算卡（顶部羊皮纸：谁赢、原因、推位、标签）；引导课名条据它是否显示让位（RC-297）。
var plate: HdDuelDeckSettle
## 背靠船舷时屏幕左缘的红光（B/12）。
var rail_glow: HdDuelDeckRailGlow
## 舞台不是甲板（剧情单挑借港内街景）：讲“船舷”的几句换成陆上说法（RC-340），视图换舞台时置位。
var ashore: bool = false
## RC-096：hold 手亮牌后两张牌挪到屏幕左右两边（HdDuelDeckAside）；收牌、下一手摊牌时复原。
var aside: HdDuelDeckAside = HdDuelDeckAside.new()
## 悬停中的牌或圆钮：详情卡摆在它正上方（牌）或左边（圆钮）。
var _shuffle_asked: bool = false
var _focus: Control
var _spec: DeckDuelSpec
var _deal: Dictionary = {}
var _turn: Label
var _tug: HdDuelDeckTug
var _enemy_backs: Control
var _enemy_used: Control
var _used_title: Label
var _enemy_momentum: PanelContainer
var _enemy_gems: RichTextLabel
var _tell: PanelContainer
var _tell_text: Label
var _tell_icon: TextureRect
var _status: PanelContainer
var _sink: HdDuelDeckSink = HdDuelDeckSink.new()
var _status_line: RichTextLabel
var _status_hint: Label
var _detail: HdDuelDeckDetail
var _slots: Array[HdDuelDeckCard] = []
var _table: HdDuelDeckTable
var _result: PanelContainer
var _result_title: Label
var _result_button: Button
var _flying: Control
var _tell_fallback: StyleBox = HdDuelDeckFrame.flat_paper(6)
var _plate_fallback: StyleBox = HdDuelDeckFrame.flat_paper(8)
var _result_fallback: StyleBox = HdDuelDeckFrame.paper(24)
var _slide: Tween
var _retiring: bool = false
var _settle_at: int = 0
var _tell_distance: int = 3
var _enemy_count: int = 0
var _player_count: int = 0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = HdDuelDeckFrame.serif_theme()
	_build()


func _build() -> void:
	frame = HdDuelDeckFrame.new()
	add_child(frame)
	_turn = _label(34, DARK_INK)
	_turn.add_theme_color_override(&"font_outline_color", Color(PARCHMENT, 0.9))
	_turn.add_theme_constant_override(&"outline_size", 8)
	add_child(_turn)
	_tug = HdDuelDeckTug.new()
	add_child(_tug)
	_enemy_backs = _layer()
	_used_title = _label(22, DARK_INK)
	add_child(_used_title)
	_enemy_used = _layer()
	_enemy_gems = HdDuelDeckFrame.rich(DARK_INK)
	_enemy_momentum = _box(_enemy_gems, HdDuelDeckFrame.flat_paper(4))
	add_child(_enemy_momentum)
	# 发牌前还没有询问：已出、对手气势先藏起来。
	_used_title.hide()
	_enemy_momentum.hide()
	# 起手标签：对手头顶的小纸条（切图 stance_tag，尖角朝下），左侧攻、守、步图标。
	var tell_row: HBoxContainer = HBoxContainer.new()
	_tell_icon = TextureRect.new()
	_tell_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tell_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tell_row.add_child(_tell_icon)
	_tell_text = _label(22, DARK_INK)
	tell_row.add_child(_tell_text)
	_tell = _box(tell_row, HdDuelDeckFrame.flat_paper(6))
	_tell.hide()
	add_child(_tell)
	_build_status()
	_build_detail()
	_flying = _layer()
	_build_plate()
	hand = HdDuelDeckHand.new()
	hand.play.connect(_on_play)
	hand.focus_changed.connect(_on_focus)
	hand.table_toggled.connect(_toggle_table)
	add_child(hand)
	_table = HdDuelDeckTable.new()
	_table.hide()
	_table.cover([_tell, _status] as Array[Control])
	add_child(_table)
	pool = HdDuelDeckPool.new()
	pool.shuffle_pressed.connect(start_shuffle)
	pool.skip_pressed.connect(func() -> void: pool.skip())
	add_child(pool)
	_build_result()
	tutorial = HdDuelDeckTutorial.new(self)
	tutorial.continued.connect(_answer.bind(DeckDuelSpec.PLAY, 0))
	tutorial.skipped.connect(_answer.bind(DeckDuelTutorial.SKIP, 0))
	tutorial.ended.connect(func(value: int) -> void: _answer(DeckDuelSpec.PLAY, value))
	add_child(tutorial)
	resized.connect(_layout)


func _build_status() -> void:
	rail_glow = HdDuelDeckRailGlow.new()
	add_child(rail_glow)
	var column: VBoxContainer = VBoxContainer.new()
	_status_line = HdDuelDeckFrame.rich(DARK_INK)
	column.add_child(_status_line)
	_status_hint = _label(22, LOSE)
	_status_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	column.add_child(_status_hint)
	_status = _box(column, HdDuelDeckFrame.flat_paper(6))
	_status.hide()
	add_child(_status)


func _build_detail() -> void:
	_detail = HdDuelDeckDetail.new()
	add_child(_detail)


func _build_plate() -> void:
	for index: int in 2:
		var slot: HdDuelDeckCard = HdDuelDeckCard.new()
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.hide()
		_flying.add_child(slot)
		_slots.append(slot)
	plate = HdDuelDeckSettle.new()
	add_child(plate)


func _build_result() -> void:
	var column: VBoxContainer = VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	_result_title = _label(RESULT_TITLE_PT, DARK_INK)
	column.add_child(_result_title)
	_result_button = HdDuelDeckFrame.button(30)
	_result_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_result_button.pressed.connect(_answer.bind(DeckDuelSpec.PLAY, 0))
	column.add_child(_result_button)
	_result = _box(column, HdDuelDeckFrame.paper(24))
	_result.hide()
	add_child(_result)


## 设计稿坐标（1920×1080）→ 屏幕：等比缩放后居中。
func _k() -> float:
	return minf(size.x / DESIGN.x, size.y / DESIGN.y)


func _origin() -> Vector2:
	return (size - DESIGN * _k()) * 0.5


func _at(x: float, y: float) -> Vector2:
	return _origin() + Vector2(x, y) * _k()


func _place(control: Control, x: float, y: float, w: float, h: float = 0.0) -> void:
	control.position = _at(x, y)
	control.size = Vector2(w, h) * _k()


func _layout() -> void:
	if size.x <= 0.0:
		return
	var k: float = _k()
	_scale_fonts(self)
	hand.set_frame(_origin(), k)
	frame.set_frame(_origin(), k)
	_place(_turn, 700, 26, 520, 44)
	_tug.position = _at_v(_tug.rect().position)
	_tug.size = _tug.rect().size * k
	_tug.k = k
	_lay_backs()
	_lay_used()
	HdDuelDeckFoe.dress_used(_used_title, _origin(), k)
	HdDuelDeckFoe.layout_enemy(_enemy_momentum, self, _spec, catalog, _origin(), k)
	_place(_status, STATUS_LEFT, 0, 470, 0)
	_status.reset_size()
	_status.position.y = _at(0, STATUS_BOTTOM).y - _status.size.y
	HdDuelDeckFoe.seal_status(_status, k)
	rail_glow.place(size, k)
	_place_detail()
	plate.place(_origin(), k)
	pool.set_frame(_origin(), k)
	_skin_parts(k)
	_place_tell()  # 换底之后再摆：提示牌尖角位置挂在新的九宫底上（第二批 8）
	_table.place(_origin(), k)
	_scale_button(_result_button)
	tutorial.set_frame(_origin(), k)
	_place_result()
	for index: int in 2:
		var slot: HdDuelDeckCard = _slots[index]
		if not _sliding():
			slot.position = aside.position(self, index)
			slot.size = aside.size() * k


func _at_v(point: Vector2) -> Vector2:
	return _at(point.x, point.y)


## 名牌：[玩家, 对手] 的名字与头像（视图从单挑面板取）。
func set_fighters(names: Array[String], faces: Array[Texture2D]) -> void:
	frame.set_fighters(names, faces)
	call_deferred(&"_layout")


## 发牌事件：一副实物牌落到甲板中央摊开（分镜 2.1 a），等玩家点击或按确认键洗牌；本次运行里第一场之后的单挑摊开后停 1 秒自动继续。
func show_deal(data: Dictionary, table: DeckDuelCatalog) -> void:
	catalog = table
	_deal = data
	_spec = null
	hand.clear()
	_sink.stop(hand)
	# 开局先清桌：第 2 课讲解条留着亮牌、这时跳过教学，两张牌会一直留到正式单挑发完牌（RC-390）。
	_reset_slots()
	for part: Control in [plate, _tell, _table, _status, _used_title, _enemy_used, _enemy_momentum]:
		part.hide()
	HdDuelDeckFoe.sync_empty_tag(self, null, null, Vector2.ZERO, 1.0)
	hand.table_button.visible = data.get("arranged", false)
	if data.get("arranged", false):
		# 新手引导：手牌已理好，不摊牌不发牌，托盘直接升起。
		frame.tray_drop = 0.0
		_enemy_count = data.get("enemy_count", 0)
		var start: int = data.get("balance", 100)
		_set_balance(start, 0)
		return
	dealing = true
	deal_waiting = true
	_texts()
	# 开局亮牌时底部托盘和牌表按钮收起（空托盘突兀），发牌时一起升起（RC-309：重练时按钮曾回不来）。
	frame.tray_drop = 1.0
	_status.hide()
	rail_glow.hide()
	_enemy_count = 0
	_player_count = 0
	var balance: int = data.get("balance", 100)
	_set_balance(balance, 0)
	call_deferred(&"_layout")
	# 名牌名字由视图在发牌事件之后才填，等一帧再读。
	await get_tree().process_frame
	var names: Array[String] = frame.fighter_names()
	var gap: String = catalog.say("ui", "title_versus")
	var rule: String = catalog.say_place(ashore, "ui", "title_rule")
	var title: Array[String] = [catalog.say("ui", "title_duel"), gap.join(names), rule]
	await frame.show_title(title, 1.2 if not _intro_seen else 0.6)
	var deck: Array = data.get("deck", [])
	var hint: String = catalog.say("ui", "shuffle_hint")
	await pool.show_deck(deck, catalog, hint, catalog.say("ui", "shuffle_badge"))
	if _shuffle_asked and deal_waiting:
		start_shuffle()
	elif _intro_seen and deal_waiting:
		await get_tree().create_timer(HdDuelDeckPool.auto_hold).timeout
		start_shuffle()


## 扣牌、收牌、洗牌（分镜 2.1 b–d），再从牌摞顶上先对手后自己轮流发（e）；放完发 dealt，理牌（f）在第一次出牌询问时做。
func start_shuffle() -> void:
	if not deal_waiting or paused:
		return
	# 开场标题期间整副牌还没摊开（第 11 课点“跳过教学”）：先记下，摊好再洗；牌堆空着洗牌会挂死。
	_shuffle_asked = not pool.waiting
	if _shuffle_asked:
		return
	deal_waiting = false
	_intro_seen = true
	await pool.shuffle()
	create_tween().tween_property(frame, "tray_drop", 0.0, SLIDE_SECONDS)
	hand.table_button.show()
	var sizes: Array[Vector2] = [BACK_SIZE * _k(), HdDuelDeckCard.BASE * _k()]
	var each: int = _deal.get("enemy_count", 10)
	await pool.deal(each * 2, _enemy_target, _player_target, sizes, _on_dealt_card)
	dealing = false
	dealt.emit()


func _enemy_target(serial: int) -> Vector2:
	return _at_v(_back_spot(serial))


func _player_target(serial: int) -> Vector2:
	return _at(HdDuelDeckHand.TRAY.position.x + 60 + serial * 140, HdDuelDeckHand.TRAY.position.y)


func _on_dealt_card(to_player: bool) -> void:
	if to_player:
		_player_count += 1
	else:
		_enemy_count += 1
		_lay_backs()


## f 理牌：手牌从落在托盘里的牌背位置依次翻开，再由手牌区滑到各自位置（同名叠放）。
func _sort_in() -> void:
	var landed: Array[Vector2] = pool.landed()
	for index: int in hand.cards.size():
		var card: HdDuelDeckCard = hand.cards[index]
		if index < landed.size():
			card.position = landed[index]
		card.flip_to(true, index * 0.05)
	pool.hide()


## 一手询问：上一手的亮牌与结算留着（出下一张牌时才收），刷新顶栏、对手区、状态条与手牌；终局确认时只显示结果牌。
func show_spec(spec: DeckDuelSpec) -> void:
	_spec = spec
	catalog = spec.catalog
	waiting = true
	_texts()
	_fill_top(spec)
	_hide_detail()
	var lesson: Dictionary = spec.tutorial
	var still: bool = tutorial.show_step(spec)
	if not lesson.is_empty():
		_table.visible = _table.visible and (lesson.has("open_table") or lesson.has("close_table"))
	# 选牌阶段中央只留舞台和对手头顶的标签（分镜第 11 步）：上一手若还没收，立刻收掉。
	plate.hide()
	if not _retiring and not tutorial.keeps_plate():
		_reset_slots()
	if spec.finished != 2:
		_reset_slots()
		plate.hide()
		# 终局（定稿 B/17、B/18）：手牌连托盘一起收下去，结果卷轴单独在画面正中（RC-336）。
		hand.clear()
		hand.table_button.hide()
		_table.hide()
		_sink.stop(hand)
		create_tween().tween_property(frame, "tray_drop", 1.0, SLIDE_SECONDS)
		_show_result(spec)
		call_deferred(&"_layout")
		_result_button.grab_focus.call_deferred()
		return
	_result.hide()
	if not tutorial.keeps_plate():
		aside.on = false
	sink_hand(false)
	_fill_status(spec)
	_fill_hand(spec)
	if tutorial.hides_hand():
		hand.clear()
	if pool.visible:
		_sort_in()
	_fill_tell(spec)
	call_deferred(&"_layout")
	if still:
		hand.freeze()
		tutorial.lighten(hand.items)
	else:
		hand.focus_first.call_deferred(tutorial.focus_key())


## 一次交锋分两拍（必修第一批，定稿 B/09、B/10）：亮牌——等扣牌滑到位，两张同时翻开（各 0.15 秒收、0.15 秒展），赢的金光、输的变暗，停 REVEAL_HOLD；
## 结算——两张牌收走，舞台中央大字写谁赢下这一手，下面原因、双方各被推多少、紫色效果标签。返回时结论还亮着，视图接着放人物动作，下一次询问前 settled() 收掉。
func show_exchange(report: Dictionary) -> void:
	if catalog == null:
		return
	_tell.hide()
	if _sliding():
		await _slide.finished
	# RC-483：两张牌落到台中后托盘就收下（牌从托盘飞出时托盘还在原位），交锋、受击、走位全程收着，
	# 下一手摊牌时升起（show_spec）。新手引导要停在亮牌讲解的那一手不收，讲解条下面的托盘照旧。
	if not (_spec != null and _spec.tutorial.get("hold", false)):
		sink_hand(true)
	var push_enemy: int = report.get("push_enemy", 0)
	var push_player: int = report.get("push_player", 0)
	var lead: Array = report.get("advantage", [false, false])
	var winner: int = 0
	if push_enemy != push_player:
		winner = 1 if push_enemy > push_player else -1
	elif lead.size() == 2 and lead[0] != lead[1]:
		winner = 1 if lead[0] else -1
	var names: Array[String] = [
		str(report.get("player_name", "")), str(report.get("enemy_name", ""))
	]
	var whos: Array[String] = [catalog.say("ui", "you_play"), catalog.say("ui", "enemy_play")]
	for index: int in 2:
		var slot: HdDuelDeckCard = _slots[index]
		if not slot.visible:
			slot.position = aside.position(self, index)
			slot.size = aside.size() * _k()
			slot.show_back()
			slot.show()
		slot.set_who(whos[index])
	# 算无遗策（恩斯特奥义，用户 11-12 定）：先翻出金框奥义牌面，停一下，再翻成实际出的那张。只是演出。
	var shown: Array[String] = [
		str(report.get("player_shown", "")), str(report.get("enemy_shown", ""))
	]
	if shown != ["", ""]:
		await _flip(
			[names[0] if shown[0] == "" else shown[0], names[1] if shown[1] == "" else shown[1]]
		)
		await get_tree().create_timer(AUTO_HOLD).timeout
		await _flip(names, shown)
	else:
		await _flip(names)
	for index: int in 2:
		_slots[index].outcome = winner if index == 0 else -winner
		_slots[index].queue_redraw()
	var balance: int = report.get("balance", 100)
	var exchange: int = report.get("exchange", 0)
	_set_balance(balance, exchange)
	plate.fill(catalog, report, winner, ashore)
	# 新手引导讲解条要接着讲为什么：两张牌留在桌上，结算照旧写在顶部横幅，讲解条点掉后再收。
	var hold: bool = _spec != null and _spec.tutorial.get("hold", false)
	plate.set_stage(not hold)
	if hold:
		_show_plate()
		_step_aside()
		return
	# 亮牌一拍（B/09）停一下，再收牌、舞台中央出结论（B/10）；结论留到人物动作放完（settled）。
	_stage(HdDuelDeckFrame.REVEAL)
	await get_tree().create_timer(REVEAL_HOLD).timeout
	_retire()
	_stage(HdDuelDeckFrame.SETTLE)
	_show_plate()


## 托盘换摆法（定稿 B/09、B/10），亮牌、结算两拍不显示状态条（定稿这两拍没有）。
func _stage(value: int) -> void:
	frame.set_stage(value, hand)
	_sink.refit(frame, hand, _sink_depth())  # RC-483：收着时按新摆法的手牌区重算下沉深度
	_status.visible = value == HdDuelDeckFrame.PLAY


func _show_plate() -> void:
	plate.show()
	_settle_at = Time.get_ticks_msec()
	tutorial.give_way()  # RC-297：课名条同一帧让开，不留淡出残影。
	call_deferred(&"_layout")


## 结算那一拍至少留 SETTLE_HOLD 秒（人物动作、走位在这期间放），然后收掉；视图在下一次询问前等它。
func settled() -> void:
	if plate.visible and plate.stage and is_inside_tree():
		var left: float = SETTLE_HOLD - (Time.get_ticks_msec() - _settle_at) / 1000.0
		if left > 0.0:
			await get_tree().create_timer(left).timeout
		plate.hide()
		_stage(HdDuelDeckFrame.PLAY)
	# RC-483：人物动作、走位都放完，摊下一手之前把托盘升起来并等它升到位；
	# 不在上升途中摊牌，玩家一看到手牌就能点（鼠标走查曾点在还在上升的牌上落空）。
	# 上一手剩下的牌先清掉，空托盘升起、升到位再由 show_spec 摊新一手（主导 12-09：不要旧牌升上来再一闪换新牌）。
	# 托盘收着时清，屏幕上看不到；“结算时不要空托盘”（主导 11-10）说的是托盘升着的时候，这里不冲突。
	if _sink.sunk and is_inside_tree():
		hand.clear()
		sink_hand(false)
		await _sink.wait(self)


## RC-096、RC-483：托盘连手牌收到底（down）或升起（HdDuelDeckSink）；已在目标状态时不动。
func sink_hand(down: bool) -> void:
	_sink.run(self, frame, hand, down, _sink_depth())


## 手牌要下沉的像素：当前摆法的手牌排布区上沿到屏幕下沿，再多 8 像素。
func _sink_depth() -> float:
	return get_viewport_rect().size.y - (_origin().y + hand.area.position.y * _k()) + 8.0


## 一手结束（分镜第 11 步）：两张牌缩小飞走——对手的飞进右上“已出”列，你的落回托盘左端。
func _retire() -> void:
	if not is_inside_tree() or not _slots[0].visible:
		return
	_retiring = true
	var tween: Tween = create_tween().set_parallel(true)
	var targets: Array[Vector2] = [_at(130, 900), _at_v(HdDuelDeckFoe.used_spot(1))]
	for index: int in 2:
		var slot: HdDuelDeckCard = _slots[index]
		slot.set_who("")
		tween.tween_property(slot, "position", targets[index], SLIDE_SECONDS)
		tween.tween_property(slot, "size", MINI_SIZE * _k(), SLIDE_SECONDS)
		tween.tween_property(slot, "modulate:a", 0.0, SLIDE_SECONDS)
	await tween.finished
	_retiring = false
	_reset_slots()


func clear_input() -> void:
	waiting = false
	hand.clear()
	_hide_detail()
	_result.hide()


## 两张扣牌同时翻开：横向收窄到 0、换牌面、再展开。only 不为空时只翻 only 里非空那一侧（算无遗策换牌）。
func _flip(names: Array[String], only: Array[String] = []) -> void:
	var half: float = FLIP_SECONDS * 0.5
	var turning: Array[HdDuelDeckCard] = []
	for index: int in 2:
		if only.is_empty() or only[index] != "":
			turning.append(_slots[index])
	var tween: Tween = create_tween().set_parallel(true)
	for slot: HdDuelDeckCard in turning:
		slot.pivot_offset = Vector2(slot.size.x * 0.5, 0)
		tween.tween_property(slot, "scale:x", 0.0, half)
	await tween.finished
	for slot: HdDuelDeckCard in turning:
		var title: String = names[_slots.find(slot)]
		slot.dress_named(title, _spec.cards if _spec != null else {}, catalog)
		slot.show_face(title, "", 1)
	var back: Tween = create_tween().set_parallel(true)
	for slot: HdDuelDeckCard in turning:
		back.tween_property(slot, "scale:x", 1.0, half)
	await back.finished


## 出招：选中的牌（或圆钮变出的一张牌）扣着滑到“你”的位置，对手最右一张牌背同时滑到“对手”的位置；不等动画放完就回答，流程那头同时算结果，亮牌时再等滑到位。
func _on_play(item: Control) -> void:
	if not waiting or paused:
		return
	var action: int = item.get(&"action")
	if item is HdDuelDeckRound and action < 0:
		# 特技（看破、推演）不出牌：流程补上结果后再问一次。
		_answer(DeckDuelSpec.SKILL, 0)
		return
	_reset_slots()
	plate.hide()
	var you: HdDuelDeckCard = _slots[0]
	var enemy: HdDuelDeckCard = _slots[1]
	var start: Vector2 = item.global_position - global_position
	var card: HdDuelDeckCard = item as HdDuelDeckCard
	you.size = card.size if card != null else BACK_SIZE * _k()
	if card != null:
		hand.take(card)
		card.queue_free()
	you.position = start
	you.rotation = 0.0
	you.scale = Vector2.ONE
	you.show_back()
	you.show()
	var from: Vector2 = _at_v(_back_spot(maxi(_enemy_count - 1, 0)))
	enemy.size = BACK_SIZE * _k()
	enemy.position = from
	enemy.show_back()
	enemy.show()
	_enemy_count = maxi(_enemy_count - 1, 0)
	_lay_backs()
	_slide = create_tween().set_parallel(true)
	for pair: Array in [[you, SLOT_YOU], [enemy, SLOT_ENEMY]]:
		var slot: HdDuelDeckCard = pair[0]
		var spot: Vector2 = pair[1]
		_slide.tween_property(slot, "position", _at_v(spot), SLIDE_SECONDS)
		_slide.tween_property(slot, "size", SLOT_SIZE * _k(), SLIDE_SECONDS)
	_answer(DeckDuelSpec.PLAY, action)


func _on_focus(item: Control) -> void:
	# 新手引导只在讲快慢那课（第 3 课）和放手打时出说明卡，别的课不让它挡住气泡（原型第二轮）。
	# 只在玩家自己挪焦点时出：鼠标悬停，或键盘、手柄左右移；询问开始默认停在第一张不出（必修第一批）。
	if item == null or _spec == null or not hand.announced or not tutorial.shows_detail():
		_hide_detail()
		return
	var k: float = _k()
	var card: HdDuelDeckCard = item as HdDuelDeckCard
	var disc: HdDuelDeckRound = item as HdDuelDeckRound
	if card != null:
		_detail.show_facts(card.title(), _facts(card.key, card.far), k)
	elif disc.locked:
		_detail.show_card(
			disc.text(), [], [], [], catalog.say_place(ashore, "ui", "cant_back"), "", k
		)
	elif disc.action < 0:
		var skill: String = catalog.say("ui", "detail_skill", [_spec.skill_uses])
		_detail.show_card(disc.text(), [], [], [], "", skill, k)
	elif _spec.actions[disc.action] == DeckDuelSide.ULTIMATE:
		var row: Dictionary = _spec.cards.get(DeckDuelSide.ULTIMATE, {})
		var name: String = str(row.get("name", disc.text()))
		_detail.show_facts(name, _facts(DeckDuelSide.ULTIMATE, false), k)
	else:
		_detail.show_card(disc.text(), [], [], [], "", catalog.say("ui", "detail_move"), k)
	_focus = item
	call_deferred(&"_layout")


func _hide_detail() -> void:
	_detail.hide()
	_status.modulate.a = 1.0


## 说明卡跟着悬停或选中的那张牌（圆钮同理）：摆在它升起后的正上方、不低于托盘上沿，靠屏幕左右边缘时夹回屏内，下沿小尖角指向那张牌（用户 11-10 定）。
func _place_detail() -> void:
	_detail.reset_size()
	if _focus == null or not is_instance_valid(_focus) or not _focus.is_inside_tree():
		return
	var k: float = _k()
	var size_now: Vector2 = _detail.get_combined_minimum_size()
	var target: Rect2 = hand.goal_rect(_focus)
	var center: float = target.get_center().x
	var tray_top: float = _at(0, HdDuelDeckFrame.TRAY.position.y).y
	# 卡下沿到牌顶只留尖角那一截（尖角伸出卡下沿约 12）。
	var bottom: float = minf(target.position.y, tray_top) - 12 * k
	var view: Vector2 = get_viewport_rect().size
	# 夹回屏内时左缘与左下状态飘带的左缘对齐（右边对称留同样的边）。
	var margin: float = _at(STATUS_LEFT, 0).x
	var left: float = clampf(
		center - size_now.x * 0.5, margin, maxf(margin, view.x - margin - size_now.x)
	)
	# 说明卡或升起的牌会压到状态飘带时，飘带整条藏起来（悬停离开再露出），不半压半露（主导 11-20）；说明卡压到时左缘对齐飘带左缘。
	var ribbon: Rect2 = _status.get_global_rect()
	var over: bool = bottom > ribbon.position.y and left < ribbon.end.x
	if over:
		left = margin
	_status.modulate.a = 0.0 if over or target.intersects(ribbon) else 1.0
	_detail.position = _detail.clear_of(Vector2(left, bottom - size_now.y), margin)
	_detail.point_at(center - _detail.position.x)


## 说明卡内容：这一手的牌（含名器、特技改过的数值），对照内容表原样写改动。
func _facts(key: StringName, far: bool) -> Dictionary:
	var row: Dictionary = _spec.cards.get(key, catalog.card(key))
	return HdDuelDeckDetail.facts(catalog, row, catalog.card(key), key, far, _spec.distance)


func _texts() -> void:
	_result_button.text = catalog.say("ui", "continue")
	_used_title.text = catalog.say("ui", "used_short")
	hand.confirm_button.text = catalog.say("ui", "play")
	hand.cancel_button.text = catalog.say("ui", "cancel")
	hand.table_button.text = catalog.say("ui", "table")
	_fill_table()


func _set_balance(balance: int, exchange: int) -> void:
	_tug.value = balance
	if catalog != null:
		_tug.top = catalog.param("max_balance", 200)
		_tug.rail = catalog.param("rail_zone", 40)
		_turn.text = catalog.say("ui", "turn", [maxi(exchange, 1)])
	_tug.queue_redraw()


func _fill_top(spec: DeckDuelSpec) -> void:
	_tug.value = spec.balance
	_tug.warn = spec.finished == 2 and spec.tutorial.get("step", &"") != DeckDuelTutorial.END
	_tug.top = spec.max_balance
	_tug.rail = spec.rail_zone
	_tug.queue_redraw()
	var shown: int = spec.exchange + (1 if spec.finished == 2 else 0)
	_turn.text = catalog.say("ui", "turn", [maxi(shown, 1)])
	_enemy_count = spec.enemy_hand_count
	_lay_backs()
	_clear(_enemy_used)
	var start: int = maxi(spec.enemy_used.size() - 2, 0)
	for index: int in range(start, spec.enemy_used.size()):
		var small: HdDuelDeckCard = HdDuelDeckCard.new()
		small.mouse_filter = Control.MOUSE_FILTER_IGNORE
		small.dress_named(spec.enemy_used[index], spec.cards, catalog)
		small.show_face(spec.enemy_used[index], "", 1)
		_enemy_used.add_child(small)
	# 终局对手的牌背扇形与已出列跟手牌一起收（定稿 B/17、B/18）。
	_enemy_backs.visible = spec.finished == 2
	_enemy_used.visible = spec.finished == 2
	_used_title.visible = spec.finished == 2
	var enemy_dots: String = _dots(spec.momentum[1], spec.ultimate_need[1])
	_gem(_enemy_gems, HdDuelDeckFoe.enemy_momentum_text(spec, catalog, enemy_dots))
	_enemy_momentum.show()
	HdDuelDeckFoe.layout_enemy(_enemy_momentum, self, spec, catalog, _origin(), _k())


## 对手牌背扇形与已出木框见 HdDuelDeckFoe（第二批 1，主导 11-21）。
func _back_spot(index: int) -> Vector2:
	return HdDuelDeckFoe.back_spot(index, _enemy_count)


func _lay_backs() -> void:
	var k: float = _k()
	while _enemy_backs.get_child_count() > _enemy_count:
		var last: Node = _enemy_backs.get_child(_enemy_backs.get_child_count() - 1)
		_enemy_backs.remove_child(last)
		last.queue_free()
	while _enemy_backs.get_child_count() < _enemy_count:
		var back: HdDuelDeckCard = HdDuelDeckCard.new()
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_enemy_backs.add_child(back)
	for index: int in _enemy_backs.get_child_count():
		var back: Control = _enemy_backs.get_child(index)
		back.size = BACK_SIZE * k
		back.pivot_offset = Vector2(back.size.x * 0.5, back.size.y)
		back.position = _at_v(_back_spot(index))
		back.rotation = HdDuelDeckFoe.back_tilt(index, _enemy_count)


func _lay_used() -> void:
	var k: float = _k()
	for index: int in _enemy_used.get_child_count():
		var small: Control = _enemy_used.get_child(index)
		small.size = MINI_SIZE * k
		small.position = _at_v(HdDuelDeckFoe.used_spot(index))


func _fill_status(spec: DeckDuelSpec) -> void:
	var parts: Array[String] = []
	var distances: Variant = _ui_rows().get("distance", [])
	if distances is Array:
		var names: Array = distances
		parts.append(str(names[clampi(spec.distance - 1, 0, names.size() - 1)]))
	parts.append(catalog.say("ui", "momentum", [_dots(spec.momentum[0], spec.ultimate_need[0])]))
	parts.append(catalog.say("ui", HdDuelDeckFoe.lead_key(spec.advantage)))
	_gem(_status_line, catalog.say("ui", "status_gap").join(parts))
	_status_hint.text = catalog.say_place(ashore, "ui", "cant_back") if _stuck(spec) else ""
	_status_hint.visible = not _status_hint.text.is_empty()
	_status.show()
	rail_glow.visible = _stuck(spec)


## 气势圆点换成宝石切图，字号随界面缩放。
func _gem(target: RichTextLabel, text: String) -> void:
	var points: int = maxi(MIN_FONT, roundi(22 * _k()))
	target.set_meta(&"line", text)
	target.add_theme_font_size_override(&"normal_font_size", points)
	var on: String = catalog.say("ui", "dot_on")
	var off: String = catalog.say("ui", "dot_off")
	HdDuelDeckFrame.gem_line(target, text, on, off, roundi(points * 1.1))


func _dots(have: int, need: int) -> String:
	var on: String = catalog.say("ui", "dot_on")
	var off: String = catalog.say("ui", "dot_off")
	return on.repeat(mini(have, need)) + off.repeat(maxi(need - have, 0))


## 手牌：同名叠成一张标 ×N，进步、退步、奥义、特技做成圆钮（HdDuelDeckHandFill）。
func _fill_hand(spec: DeckDuelSpec) -> void:
	var parts: Array = HdDuelDeckHandFill.build(spec, catalog, tutorial, _stuck(spec))
	var cards: Array[HdDuelDeckCard] = parts[0]
	var discs: Array[HdDuelDeckRound] = parts[1]
	hand.fill(cards, discs)


## 对手一侧的气泡：起手动作（约七成准）；用过看破、推演后改写结果。
func _fill_tell(spec: DeckDuelSpec) -> void:
	var parts: Array[String] = []
	if spec.tell != &"":
		parts.append(catalog.say("tells", String(spec.tell)))
	if not spec.revealed_names.is_empty():
		var effect: String = "reveal" if spec.revealed_names.size() == 1 else "narrow"
		parts.append(catalog.say("effects", effect, spec.revealed_names))
	_tell_text.text = catalog.say("ui", "status_gap").join(parts)
	var icons: Dictionary = {
		&"attack": "stance_attack", &"guard": "stance_guard", &"move": "stance_step"
	}
	_tell_icon.texture = HdDuelDeckArt.tex(str(icons.get(spec.tell, "stance_attack")))
	_tell_distance = spec.distance
	_tell.visible = not parts.is_empty()


## 起手标签摆在对手头顶（按实际头部，取不到按距离常量），宽度随字；让开右上那一排（HdDuelDeckFrame.tell_at）。
func _place_tell() -> void:
	var x: float = TELL_X[clampi(_tell_distance - 1, 0, TELL_X.size() - 1)]
	_tell.size = Vector2(maxf(_tell.get_combined_minimum_size().x, 260 * _k()), 0)
	HdDuelDeckFrame.aim_tell(_tell, plate.bodies(), _at(x, TELL_Y), _origin(), _k())


func _show_result(spec: DeckDuelSpec) -> void:
	_tell.hide()
	_status.hide()
	rail_glow.hide()
	var titles: Dictionary = {1: "result_win", -1: "result_lose", 0: "result_draw"}
	var title: String = titles.get(spec.finished, "result_draw")
	_result_title.text = catalog.say("ui", title)
	# 终局只写“你赢了／你输了”和继续钮，不写原因（用户 11-20；同 11-12“不写后果说明”）。
	_result.show()
	_place_result()


## 结果卷轴：大小照旧版不收紧；大字放大，与继续钮成组在纸面可用区居中（用户 11-20）；让开倒地者（11-21）。
func _place_result() -> void:
	var bottom: float = HdDuelDeckEndArt.dress(_result, _result_title, _result_button, _k())
	HdDuelDeckFrame.center(_result, _result.custom_minimum_size.x, size, _at(0, bottom).y)
	if HdDuelDeckEndArt.ready():
		_result.position.x = _at(HdDuelDeckEndArt.GROUP.position.x, 0).x
	_result.position = plate.end_spot(_result.get_rect(), _origin(), _k())


func _fill_table() -> void:
	if catalog != null:
		_table.fill(catalog, _spec, _k())


## 背靠船舷不能后退（新手引导会只开放几种行动，所以按余额判断，不看 actions 里有没有后退）。
static func _stuck(spec: DeckDuelSpec) -> bool:
	return spec.balance <= spec.rail_zone


func _toggle_table() -> void:
	_table.visible = not _table.visible
	if _table.visible:
		_fill_table()
		_table.pick(hand, _spec)
	if _table.visible and tutorial.waits_for_table():
		_answer(DeckDuelSpec.PLAY, 0)


## 切图底随界面缩放重设（九宫边宽、内容边距都按设计像素乘 k）。
func _skin_parts(k: float) -> void:
	_tell.add_theme_stylebox_override(
		&"panel", HdDuelDeckFrame.cut("stance_tag", k, [20, 8, 26, 30], _tell_fallback, 64.0)
	)
	_tell_icon.custom_minimum_size = Vector2(34, 34) * k
	var banner: StyleBox = HdDuelDeckFrame.cut(
		"result_banner", k, [140, 10, 140, 12], _plate_fallback
	)
	plate.skin(k, banner)
	var scroll: StyleBox = HdDuelDeckFrame.cut("end_scroll", k, [44, 21, 44, 91], _result_fallback)
	_result.add_theme_stylebox_override(&"panel", scroll)
	# 状态条与对手气势：羊皮纸飘带（借结算横幅缩小），深墨字。
	var ribbon: StyleBox = HdDuelDeckFrame.cut(
		"result_banner", k, [60, 4, 60, 6], HdDuelDeckFrame.flat_paper(6), 0.0, 0.4
	)
	_status.add_theme_stylebox_override(&"panel", ribbon)
	_enemy_momentum.add_theme_stylebox_override(&"panel", ribbon)
	for line: RichTextLabel in [_status_line, _enemy_gems]:
		if line.has_meta(&"line"):
			_gem(line, str(line.get_meta(&"line")))
	var panel: StyleBox = HdDuelDeckFrame.cut(
		"table_panel", k, [44, 34, 44, 28], HdDuelDeckFrame.paper(20), 0.0, 0.8
	)
	_table.panel.add_theme_stylebox_override(&"panel", panel)


func _reset_slots() -> void:
	if _slide != null and _slide.is_valid():
		_slide.kill()
	_slide = null
	aside.on = false
	for slot: HdDuelDeckCard in _slots:
		slot.hide()
		slot.outcome = 0
		slot.scale = Vector2.ONE
		slot.modulate.a = 1.0
		slot.set_who("")


## RC-096：hold 手翻开后两张牌挪到两人外侧；排版随之按两侧摆，中途重新排版也不会摆回台中。
func _step_aside() -> void:
	aside.step(self)
	if not is_inside_tree():
		_layout()
		return
	var tween: Tween = create_tween().set_parallel(true)
	for index: int in 2:
		var slot: HdDuelDeckCard = _slots[index]
		tween.tween_property(slot, "position", aside.position(self, index), aside.SECONDS)
		tween.tween_property(slot, "size", aside.size() * _k(), aside.SECONDS)
	# 挪动途中换了窗口尺寸时，补间的终点还是旧倍率：放完再按当前排版摆一次。
	tween.chain().tween_callback(_layout)


func _sliding() -> bool:
	return _slide != null and _slide.is_valid() and _slide.is_running()


func _answer(action: StringName, value: int) -> void:
	if not waiting or paused:
		return
	var command: DuelCommand = DuelCommand.new()
	command.action = action
	command.value = value
	waiting = false
	hand.freeze()
	_hide_detail()
	_result.hide()
	answered.emit(command)


func _scale_button(button: Button) -> void:
	var k: float = _k()
	var points: float = button.get_meta(&"pt", 26.0)
	button.add_theme_font_size_override(&"font_size", maxi(MIN_FONT, roundi(points * k)))
	button.custom_minimum_size = Vector2(240, 64) * k


func _scale_fonts(node: Node) -> void:
	var k: float = _k()
	for child: Node in node.get_children():
		if child == hand:
			continue
		var label: Label = child as Label
		if label != null and label.has_meta(&"pt"):
			var points: float = label.get_meta(&"pt")
			label.add_theme_font_size_override(&"font_size", maxi(MIN_FONT, roundi(points * k)))
		_scale_fonts(child)


func _layer() -> Control:
	var layer: Control = Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)
	return layer


func _box(content: Control, style: StyleBox) -> PanelContainer:
	var holder: PanelContainer = PanelContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_theme_stylebox_override(&"panel", style)
	holder.add_child(content)
	return holder


func _label(points: float, color: Color, text: String = "") -> Label:
	var label: Label = Label.new()
	label.text = text
	label.set_meta(&"pt", points)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_font_size_override(&"font_size", roundi(points))
	return label


func _ui_rows() -> Dictionary:
	var rows: Variant = catalog.text.get("ui", {})
	return rows if rows is Dictionary else {}


static func _clear(box: Node, keep: Array = []) -> void:
	for child: Node in box.get_children():
		if child in keep:
			continue
		box.remove_child(child)
		child.queue_free()
