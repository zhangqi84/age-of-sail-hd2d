# gdlint: disable=max-public-methods
# 只把UI/视图回答转成契约值；等待统一按单调微秒时钟换算。
class_name GameInteraction
extends Interaction
signal step_input_changed(kind: StringName)
## 每句正文与确认题在显示前发出（只读）；界面据此画附带的画面，如酒馆赌桌（CITY-8）。
signal presenting(ref: TextRef)

## 对白等居中卡收起的上限（卡停 1.8 秒，加弹入）。
const HOLD_TEXT_MS: int = 2500
## 被袭三选期间像章的缩放（A2 海上帧 12）。
const ECHO_MEDAL: float = 0.8

var ui: GameUi
var text_box: GameTextBox
var city_view: CityViewBase
var sea_view: SeaViewBase
var battle_view: BattleViewBase
var duel_view: DuelViewBase
## 剧情导演组件（#204）；为空时沿用 #203 的最小文字页实现。
var story: StoryDirector
var clock: Callable
## 关程序时由 GameShutdown 置真：撤掉的等待不是玩家作答，不保底 1 个单位（不在关闭时制造空转随机）。
var timing_abandoned: bool = false
var step_input_kind: StringName = &""
## 契约 29（ART-12）：(类别, 编号) → 立绘 ID，由组合根按当前状态现算；未注入时不显示立绘。
var portrait_key: Callable
## C4：(类别, 编号, 文本键, 变体号) → 核心 StageCue（StageResolver.facility_line）；组合根注入。
## 设施名签与逐句换人（RC-175）都照它，不在表现层认人。
var facility_cue: Callable
## C4：StageCue → 名签文字（名字键经语言包，自定义名原样）；组合根注入。
var cue_label: Callable
## 共用地图面板：宝图等画面（组合根注入）。
var map_panel: MapPanel
## RC-260：环境设定入口打开的设置面板（由组合根给）；为空时 open_settings 直接返回。
var settings_panel: PreferencesPanel
var portraits: DialogPortraits
## func(ref: TextRef) -> bool：这句由界面就地提示（海上“从那无法登陆。”纸签），返回 true 就不进对白框。
var toast: Callable
## func() -> bool：为真时对白先等（道具店买卖居中卡还在，卖空后店主那句排在卡后，RC-401）。
var hold_text: Callable
## func(id: StringName)：海上选格开始（MapPickSpec.id）与结束（空串），HUD 底边提示条用。
var pick_cue: Callable
var _map_warned: bool = false
## RCW-0039：齿轮菜单确认“返回标题”后待交的逐步命令（return_title）。下一次城市、海上逐步输入
## 直接取走，不靠那一刻输入门正好开着（海上自动航行两步之间门是关着的）。
var _queued_step_action: StringName = &""
## 有 C8 追加文字尚未经 C7 确认。
var _page_open: bool = false
## 追加页正留在菜单上方（缺口 #3）。
var _lingering: bool = false
## 最近一次追加的台词（舰队人事一屏就地作答时，面板代替对白框写出来；逐字显示中 text_box 还没打全）。
var _appended: TextRef
## 下一次确认或文字用的账册清单确认卡。
var _confirm_card: ConfirmCardSpec
## A3 ⑧ 改造舱室一屏的作答中继（CabinRelay）；没有时照常逐个问。
var _cabins: CabinRelay
var _flow_from: int = 0
var _flow_frame: int = -1


func _init(host: GameUi, box: GameTextBox, timer: Callable = Callable()) -> void:
	ui = host
	text_box = box
	clock = timer if timer.is_valid() else Time.get_ticks_usec


static func wait_units(elapsed_us: int) -> int:
	@warning_ignore("integer_division")
	return maxi(0, elapsed_us) * 182 / 10000000


func _stamp(choice: Choice, start: int) -> Choice:
	var now: int = clock.call()
	choice.wait_units = wait_units(now - start)
	return choice


## 菜单、是/否、姓名、地图选格：原版取键例程 1fea:336c 的轮询先取 R100 再取键，键已在缓冲里也要转一轮，
## 所以作答再快也至少 1 个等待单位（docs/research/input-wait-rng.md §1，主导 10-29 选方案 B）。
## 取不取随机仍由 UiPort 按种类决定；这里只保证换算出的单位不为 0。
func _stamp_polled(choice: Choice, start: int) -> Choice:
	choice.wait_units = _polled_units(start)
	return choice


## 海战命令/移动/转向与单挑攻防同样走菜单轮询（1fea:4684、4571→442D），与 _stamp_polled 同一保底。
func _polled_units(start: int) -> int:
	var now: int = clock.call()
	var units: int = wait_units(now - start)
	return units if timing_abandoned else maxi(units, 1)


func choose(menu: MenuSpec) -> Choice:
	# A3 ⑧ 工作台一屏盖住对白框：上一页台词不留着（否则会从面板上透出来）。
	var echoed: bool = false
	if A3Screens.covers(menu):
		_clear_page()
	else:
		echoed = _echo(menu)
		_linger_page()
	_set_step_input(&"")
	await _drain_combat()
	_stop_travel()
	var start: int = clock.call()
	if is_instance_valid(battle_view):
		var local: Choice = await battle_view.choose_here(menu)
		if local != null:
			_close_lingering()
			return _stamp_polled(local, start)
	var result: Choice = await _choose(menu)
	_close_lingering()
	if echoed and portraits != null:
		portraits.medal_factor = 1.0
		portraits.set_recast(false)
	# DEC-CREW-ASSIGN-SCREEN：定总人数等同原版输数，不走取键轮询，不补最低 1 个单位。
	if menu is CrewAssignSpec and (result.cancelled or result.value >= 0):
		return _stamp(result, start)
	return _stamp_polled(result, start)


## A2 海上 12：菜单带的 context.line（被袭三选的敌方开场白）重新挂回底部对白框，说话人换成
## context.speaker_id（敌方提督）；只读留着，作答后收起并还原说话人。只是表现，HD 皮肤才有。
func _echo(menu: MenuSpec) -> bool:
	var value: Variant = menu.context.get("line")
	if not value is TextRef or text_box == null:
		return false
	var line: TextRef = value
	_close_page()
	if portraits != null:
		var speaker: int = menu.context.get("speaker_id", -1)
		var kind: DialogPortrait.Kind = DialogPortrait.Kind.PERSON
		var key: StringName = portrait_key.call(kind, speaker) if portrait_key.is_valid() else &""
		portraits.set_narrating(false)
		# 用户 11-19：三选期间只留像章、不挂名牌（谁在说话由遭遇卡交代）；像章缩一档让定稿宽度的按钮。
		portraits.medal_factor = ECHO_MEDAL
		portraits.set_recast(true, key, "")
	text_box.append(ui.format_text(line))
	_page_open = true
	return true


## RC-260：环境设定打开设置面板“游戏”页，关上才返回；停留时间按菜单轮询计等待（同原版环境设定菜单 266CF）。
func open_settings() -> Choice:
	_linger_page()
	_set_step_input(&"")
	await _drain_combat()
	_stop_travel()
	var start: int = clock.call()
	ui.preferences_requested.emit()
	if settings_panel != null and settings_panel.visible:
		await settings_panel.closed
	_close_lingering()
	return _stamp_polled(Choice.cancel(), start)


func confirm(question: TextRef) -> Choice:
	var relayed: Choice = await _relay(&"confirm", question)
	if relayed != null:
		_take_card()
		return relayed
	# RC-231：追加页就是这句问句时不留在下方，免得是/否窗和对白框写两遍。
	if story != null and story.page_says(ui.label(question)):
		_close_page()
	else:
		_linger_page()
	_set_step_input(&"")
	await _drain_combat()
	_stop_travel()
	var start: int = clock.call()
	presenting.emit(question)
	var answer: Choice = null
	if is_instance_valid(battle_view):
		answer = await battle_view.confirm_here(question)
		if answer != null:
			_close_lingering()
			return _stamp_polled(answer, start)
	_narrate(question)
	var card: ConfirmCardSpec = _take_card()
	if card == null:
		card = HdConfirmLayout.business_card(ui, question)
	if card != null and card.layout == ConfirmCardSpec.LAYOUT_DEAL:
		# A3 船-05（定稿帧 23）：议价卡上不写问句，工匠的报价句（194/256）留在对白框里，作答后收起。
		await append_text(question)
	if card != null:
		answer = await ui.choose(card)
	else:
		answer = await ui.confirm(question)
	if card != null and card.layout == ConfirmCardSpec.LAYOUT_DEAL:
		_close_page()
	_close_lingering()
	return _stamp_polled(answer, start)


## A3 ⑧：HD 设施画面里把改造舱室几问并成一屏（CabinView）；其他情况照常逐个问。
func set_cabins(spec: CabinSpec) -> void:
	var desk: bool = HdMenuLayout.art != null
	_cabins = CabinRelay.new(spec) if desk and ui.facility_view.visible else null


func _relay(kind: StringName, ref: TextRef) -> Choice:
	if _cabins == null:
		return null
	var relay: CabinRelay = _cabins
	# 一屏盖住对白框，上一页台词不留着（同 choose 里的 A3Screens.covers）。
	_clear_page()
	var start: int = clock.call()
	var result: Choice = await relay.answer(kind, ref, ui)
	if relay.done and _cabins == relay:
		_cabins = null
	if result == null:
		return null
	# 等待单位与原来逐个问时同一口径：确认按轮询保底，数量与文字按实际时长。
	return _stamp_polled(result, start) if kind == &"confirm" else _stamp(result, start)


func trade_desk() -> bool:
	return HdMenuLayout.art != null and ui.facility_view.visible


## RC-262：HD 皮肤用战利品清单（一屏走完俘获与分货）。
func loot_desk() -> bool:
	return HdMenuLayout.art != null


func set_confirm_card(card: ConfirmCardSpec) -> void:
	_confirm_card = card


## 取走待用的确认卡。
func _take_card() -> ConfirmCardSpec:
	var card: ConfirmCardSpec = _confirm_card
	_confirm_card = null
	return card


## RC-058：单价大于 0 时，下一次 HD 数量面板显示“单价，合计”行。
func set_number_unit(unit: int) -> void:
	if unit <= 0:
		HdNumberInput.total_text = Callable()
		return
	HdNumberInput.total_text = func(count: int) -> String:
		return ui.label(TextRef.ui("number.total", [unit, unit * count]))


## 下一次数量面板的标题、“现有”说明和随数量变化的一行（RC-228），建面板时用掉即清空。
func set_number_heading(title: TextRef, status: TextRef, result_line: Callable) -> void:
	HdNumberInput.heading = ui.label(title) if title != null else ""
	HdNumberInput.status = ui.label(status) if status != null else ""
	HdNumberInput.result_text = Callable()
	if result_line.is_valid():
		HdNumberInput.result_text = func(count: int) -> String:
			var ref: TextRef = result_line.call(count)
			return ui.label(ref) if count > 0 else ""


## A3 船-05：下一次数量面板标题下的两栏行，建面板时用掉即清空。
func set_number_rows(rows: Array[Array]) -> void:
	HdNumberInput.rows.clear()
	for row: Array in rows:
		var label: TextRef = row[0]
		var value: TextRef = row[1]
		var shown: Array = [ui.label(label) if label != null else "", ui.label(value)]
		if row.size() > 2:
			shown.append(row[2])
		HdNumberInput.rows.append(shown)


## RC-064：下一次数量面板的初值，建面板时用掉即清空。
func set_number_initial(value: int) -> void:
	HdNumberInput.initial = value


## RC-074：上限为 0 时数量面板写的说明；没给原因用通用说明。建面板时用掉即清空。
func set_number_limit_note(note: TextRef) -> void:
	HdNumberInput.limit_text = ui.label(note if note != null else TextRef.ui("number.limit_zero"))


## DEC-CREW-ASSIGN-SCREEN：没有整屏视图接管分配画面（缺切图）时退回原版样式：
## 2A8EB 面板加输数，作答的数就是总人数。
func _choose(menu: MenuSpec) -> Choice:
	if menu is CrewAssignSpec and not CrewAssignView.covers(menu):
		var assign: CrewAssignSpec = menu as CrewAssignSpec
		PromptPanel.open(ui, assign.panel)
		return await ui.input_number(assign.prompt, assign.minimum, assign.maximum)
	return await ui.choose(menu)


## RC-155/156：确认或数量输入附带的只读面板，立即画出；紧接着的确认或数量输入作答后收起。
func set_prompt_panel(panel: InfoPanelSpec) -> void:
	PromptPanel.open(ui, panel)


func input_number(prompt: TextRef, min_v: int, max_v: int) -> Choice:
	var relayed: Choice = await _relay(&"number", prompt)
	if relayed != null:
		return relayed
	# A3 酒-04（样板 Q12）：刚追加、没确认过的问句留在对白框里（同菜单，缺口 #3），卡上不再重复写。
	_linger_page()
	HdNumberInput.spoken = _lingering
	_set_step_input(&"")
	await _drain_combat()
	_stop_travel()
	var start: int = clock.call()
	# A3 船-14：问句留在对白框时（紧凑卡），名牌按对白框里那句判（原版工匠台词挂名牌），不按流程问句。
	_narrate(_appended if _lingering and _appended != null else prompt)
	# A3 ⑩：舰队人事一屏在场时就地用滑条与圆钮作答（答案仍是数量）。
	var panel: FleetNumberSpec = A3Screens.of(ui).number_spec(prompt, min_v, max_v)
	if panel != null:
		# 一屏盖住对白框（同 choose 里的 A3Screens.covers）：刚说的问句（如会计问薪）交给面板写，对白框收起。
		panel.spoken = ui.label(_appended).strip_edges() if _lingering and _appended != null else ""
		_clear_page()
	var result: Choice = (
		await ui.choose(panel) if panel != null else await ui.input_number(prompt, min_v, max_v)
	)
	_close_lingering()
	return _stamp(result, start)


func input_name(prompt: TextRef, max_cells: int, initial: TextRef = null) -> Choice:
	_close_page()
	_set_step_input(&"")
	await _drain_combat()
	_stop_travel()
	var start: int = clock.call()
	return _stamp_polled(await ui.input_name(prompt, max_cells, initial), start)


func show_text(ref: TextRef) -> Choice:
	var relayed: Choice = await _relay(&"text", ref)
	if relayed != null:
		return relayed
	_close_page()
	_set_step_input(&"")
	await _drain_combat()
	_stop_travel()
	# 等待放在计时之前：不计入原版菜单轮询的等待单位；最多等 HOLD_TEXT_MS，卡出不来也不卡住对白。
	var until: int = Time.get_ticks_msec() + HOLD_TEXT_MS
	while hold_text.is_valid() and hold_text.call() and ui.is_inside_tree():
		if Time.get_ticks_msec() > until:
			break
		await ui.get_tree().process_frame
	var start: int = clock.call()
	presenting.emit(ref)
	_narrate(ref)
	var card: ConfirmCardSpec = _take_card()
	# 卡片只有 HD 皮肤画得出；经典皮肤照旧走对白框整页文字。
	if card != null and HdMenuLayout.art != null:
		var picked: Choice = await ui.choose(card)
		# A3 码-03：卡上的文字钮（粮食分配）照答回去，流程据此另开面板；其余照旧当“看过了”。
		var linked: bool = (
			card.link != null and not picked.cancelled and picked.value == ConfirmCardSpec.LINK
		)
		return _stamp(Choice.answer(ConfirmCardSpec.LINK) if linked else Choice.answer(), start)
	if toast.is_valid() and toast.call(ref):
		return _stamp(Choice.answer(), start)
	var formatted: FormattedText = ui.format_text(ref)
	await text_box.present(formatted)
	ConfirmHold.hold(ui)
	return _stamp(Choice.answer(), start)


## RC-165：旁白与结算提示不挂说话人的名牌和像章（DialogNarration）；每句印出前告诉立绘层。
func _narrate(ref: TextRef) -> void:
	if portraits == null:
		return
	_recast(ref)
	portraits.set_narrating(DialogNarration.is_narration(ref))


## RC-175：原版画错了人的台词（逐句换人表，content/story/speaker_overrides.json），这句的像章与名牌
## 换成真正说话的人；C4 起由核心 StageResolver 解析。按旁白显示的剧情句不在设施层换人。
func _recast(ref: TextRef) -> void:
	var cue: StageCue = _cue(DialogPortrait.Kind.NONE, -1, ref)
	if (
		cue == null
		or cue.source != StageCue.SOURCE_OVERRIDE
		or (cue.kind != StageCue.Kind.TITLE and cue.dialog_kind == DialogPortrait.Kind.NONE)
	):
		portraits.set_recast(false)
		return
	var display_name: String = _label(cue)
	if cue.kind == StageCue.Kind.TITLE:
		portraits.set_recast(true, &"", display_name)
		return
	var key: StringName = (
		portrait_key.call(cue.dialog_kind, cue.dialog_id) if portrait_key.is_valid() else &""
	)
	portraits.set_recast(true, key, display_name)


## 这一句（ref 为空时只看立绘调用）的核心解析；未注入时为 null。
func _cue(kind: DialogPortrait.Kind, id: int, ref: TextRef) -> StageCue:
	if not facility_cue.is_valid():
		return null
	var text_key: String = String(ref.id) if ref != null else ""
	var variant: int = -1
	if ref != null and not ref.args.is_empty() and ref.args[0] is int:
		variant = ref.args[0]
	var cue: Variant = facility_cue.call(kind, id, text_key, variant)
	return cue if cue is StageCue else null


func _label(cue: StageCue) -> String:
	if cue == null or not cue_label.is_valid():
		return ""
	var shown: String = cue_label.call(cue)
	return shown


## A3 ⑥ 王宫拦截：先收起上一句对白，整屏淡出、停顿、淡入（ScreenBlackout），演完才返回。
func blackout(_kind: StringName, delay: int) -> void:
	if text_box != null:
		text_box.dismiss()
	if ui != null:
		await ScreenBlackout.play(ui, delay)


## 契约 29（ART-12）：立绘留到同一位置收到 NONE（原版关窗）为止。
func show_portrait(kind: DialogPortrait.Kind, id: int, slot: DialogPortrait.Slot) -> void:
	if portraits == null:
		return
	var present: bool = kind != DialogPortrait.Kind.NONE
	var key: StringName = &""
	var display_name: String = ""
	if present and portrait_key.is_valid():
		key = portrait_key.call(kind, id)
	if present:
		display_name = _label(_cue(kind, id, null))
	portraits.show_portrait(slot, key, display_name, present)


## CONTRACT 18：剧情 C8。有导演组件时由它承接版式、A 级改写与逐拍演出（#204）。
func append_text(ref: TextRef) -> void:
	_set_step_input(&"")
	await _drain_combat()
	_stop_travel()
	_narrate(ref)
	_appended = ref
	if story != null:
		story.append_text(ref, ui.format_text(story.display_ref(ref)))
		return
	text_box.append(ui.format_text(ref))
	_page_open = true


func wait_continue(_page: Array[TextRef]) -> Choice:
	_set_step_input(&"")
	await _drain_combat()
	_stop_travel()
	var start: int = clock.call()
	# 宝图（world.map_fragment）开着时，这次等待就是等玩家关掉地图。
	if map_panel != null and map_panel.is_open():
		await map_panel.closed
		ConfirmHold.hold(ui)
		return _stamp(Choice.answer(), start)
	if story != null:
		await story.wait_continue()
		ConfirmHold.hold(ui)
		return _stamp(Choice.answer(), start)
	_page_open = false
	await text_box.wait_confirm()
	ConfirmHold.hold(ui)
	return _stamp(Choice.answer(), start)


func pick_on_map(_spec: MapPickSpec) -> Choice:
	_close_page()
	clear_portraits()
	_set_step_input(&"")
	await _drain_combat()
	if is_instance_valid(battle_view):
		var start: int = clock.call()
		return _stamp_polled(await battle_view.pick_on_map(_spec), start)
	if is_instance_valid(sea_view) and sea_view.has_method("pick_on_map"):
		var start: int = clock.call()
		if pick_cue.is_valid():
			pick_cue.call(_spec.id)
		var result: Choice = await sea_view.call("pick_on_map", _spec)
		if pick_cue.is_valid():
			pick_cue.call(&"")
		return _stamp_polled(result, start)
	# 空视图没有可点选地图，不把无效坐标转换成有效实体。
	if not _map_warned:
		_map_warned = true
		Diagnostics.warn(&"view.map_pick_pending")
	return Choice.cancel()


func _stop_travel() -> void:
	for view: Node in [city_view, sea_view]:
		if is_instance_valid(view) and view.has_method("stop_path"):
			view.call("stop_path")


func city_input() -> CityCommand:
	_close_page()
	clear_portraits()
	if _queued_step_action != &"":
		var queued: CityCommand = CityCommand.new()
		queued.action = _take_queued_step_action()
		return queued
	if is_instance_valid(city_view):
		var start: int = clock.call()
		_set_step_input(&"city")
		var waiting_view: CityViewBase = city_view
		waiting_view.set_input_waiting(true)
		var command: CityCommand = await waiting_view.request_input()
		if is_instance_valid(waiting_view):
			waiting_view.set_input_waiting(false)
		_set_step_input(&"")
		var now: int = clock.call()
		command.wait_units = wait_units(now - start)
		return command
	var answer: CityCommand = CityCommand.new()
	answer.action = &"unavailable"
	answer.cancelled = true
	return answer


## RC-443 逐帧日志：交出海上命令到同帧再要命令记 sea_flow（这一 tick 的规则、事件、界面处理合计；
## 中途等过对话等跨了帧的不记）。sea_flow 减 main_event 约为规则侧耗时。
func sea_input() -> SeaCommand:
	if _flow_from > 0 and Engine.get_process_frames() == _flow_frame:
		FrameLog.lap(&"sea_flow", _flow_from)
	var command: SeaCommand = await _sea_input()
	_flow_from = FrameLog.begin()
	_flow_frame = Engine.get_process_frames()
	return command


func _sea_input() -> SeaCommand:
	_close_page()
	clear_portraits()
	if _queued_step_action != &"":
		var queued: SeaCommand = SeaCommand.new()
		queued.action = _take_queued_step_action()
		return queued
	if is_instance_valid(sea_view):
		var start: int = clock.call()
		_set_step_input(&"sea")
		var waiting_view: SeaViewBase = sea_view
		waiting_view.set_input_waiting(true)
		var command: SeaCommand = await waiting_view.request_input()
		if is_instance_valid(waiting_view):
			waiting_view.set_input_waiting(false)
		_set_step_input(&"")
		var now: int = clock.call()
		command.wait_units = wait_units(now - start)
		return command
	var answer: SeaCommand = SeaCommand.new()
	answer.cancelled = true
	return answer


func battle_input(spec: BattleInputSpec) -> BattleCommand:
	_close_page()
	clear_portraits()
	_set_step_input(&"")
	await _drain_combat()
	if is_instance_valid(battle_view):
		var start: int = clock.call()
		var command: BattleCommand = await battle_view.request_input(spec)
		command.wait_units = _polled_units(start)
		return command
	Diagnostics.warn(&"view.battle_unwired")
	await ui.get_tree().process_frame
	var answer: BattleCommand = BattleCommand.new()
	answer.cancelled = true
	return answer


func duel_input(spec: DuelInputSpec) -> DuelCommand:
	_close_page()
	clear_portraits()
	_set_step_input(&"")
	await _drain_combat()
	if is_instance_valid(duel_view):
		var start: int = clock.call()
		var command: DuelCommand = await duel_view.request_input(spec)
		command.wait_units = _polled_units(start)
		return command
	if not is_instance_valid(ui) or not ui.is_inside_tree():
		# 退出收尾已拆掉界面（ToolQuit 中途退出拍图夹具）：不再作答，挂起这条协程等进程退出。
		# 否则 await 已释放的 ui 报错后立即返回，流程同一帧里反复再问，主循环卡死、退不出去。
		await (Engine.get_main_loop() as SceneTree).create_timer(3600.0).timeout
	else:
		Diagnostics.warn(&"view.duel_unwired")
		await ui.get_tree().process_frame
	var answer: DuelCommand = DuelCommand.new()
	answer.cancelled = true
	return answer


func _close_page() -> void:
	if story != null:
		story.close_page()
	_lingering = false
	if _page_open:
		_page_open = false
		text_box.dismiss()


## 缺口 #3：菜单或是/否窗打开时，没确认过的追加页留在上方只读显示，作答后才收起（原版窗口叠放）。
## 剧情演出里的追加页仍按导演收页。
func _linger_page() -> void:
	if story != null and story.linger_page():
		_lingering = true
	if not _page_open:
		return
	_page_open = false
	if text_box.active:
		_lingering = true
		text_box.linger()


## 留着的页和当前页都收起（先收留着的：_close_page 会清掉留着的标记）。
func _clear_page() -> void:
	_close_lingering()
	_close_page()


func _close_lingering() -> void:
	if not _lingering:
		return
	_lingering = false
	if text_box.lingering:
		text_box.dismiss()


## 回到地图、海战、单挑输入时原版窗口栈已全部关闭；防止漏关的立绘留在地图上。
func clear_portraits() -> void:
	if portraits != null:
		portraits.clear()


## 排一条逐步命令（目前只有 return_title）；空串清掉。正在等逐步输入时由调用方另行直接交给视图。
func queue_step_action(action: StringName) -> void:
	_queued_step_action = action


func _take_queued_step_action() -> StringName:
	var action: StringName = _queued_step_action
	_queued_step_action = &""
	return action


func _set_step_input(kind: StringName) -> void:
	step_input_kind = kind
	step_input_changed.emit(kind)


func _drain_combat() -> void:
	if is_instance_valid(duel_view):
		await duel_view.drain_events()
	if is_instance_valid(battle_view):
		await battle_view.drain_events()


## #135：保护点是已结算步骤后的输入协程等待，包含演出、自动路径与偏好暂停。
func is_waiting_step_input() -> bool:
	if step_input_kind == &"city" and is_instance_valid(city_view):
		return city_view.is_input_waiting()
	if step_input_kind == &"sea" and is_instance_valid(sea_view):
		return sea_view.is_input_waiting()
	return false
