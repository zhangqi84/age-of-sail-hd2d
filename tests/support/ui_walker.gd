# P0 界面可达性走查：像玩家一样用键盘或鼠标操作真实的 GameUi 与文字框，跑生产流程。
# 每一步检查可见文字有没有占位（未绑定原文、裸文案键、未替换的参数），面板能不能用当前设备退出，
# 流程有没有卡住（既没有菜单也没有文字在等，流程却没结束）。
# 选哪一项由调用方的策略决定：策略收到走查器，返回一条动作字典 {op, value/text}（op 见下列常量）。
class_name UiWalker
extends RefCounted

## 策略动作：pick 选第 index 项；cancel 返回；yes/no 回答确认题；number 输入数值；name 输入名字。
const PICK: StringName = &"pick"
const CANCEL: StringName = &"cancel"
const YES: StringName = &"yes"
const NO: StringName = &"no"
const NUMBER: StringName = &"number"
const NAME: StringName = &"name"
## 自定义步骤：action["call"] 是一个可等待的 Callable，用于菜单之外的面板（设置页、帮助等）。
const CALL: StringName = &"call"
## 玩家看得到就算问题的文字。
const BAD_TEXT: Array[String] = ["尚未完成原文绑定", "ui:", "dos-zh:", "{0", "{1", "<null>", "Nil"]
## 既没有菜单也没有文字在等、流程却没结束，超过这么多帧算卡住。
const IDLE_FRAMES: int = 240
## 鼠标专项悬停前等排版稳定的上限：菜单刚出来几帧行宽还在逐帧微调（情报菜单 277→281 像素约 4 帧）。
const SETTLE_LIMIT: int = 30
## 悬停期间排版又变了时最多重试几次。
const HOVER_TRIES: int = 3
## RC-475：甲板读招牌桌上两次等玩家之间的动画（开场标题、摊牌洗牌发牌、亮牌结算、走位）最多放这么久，过了才算卡住。
## 按游戏秒计（GameTimeBudget）：原先按处理帧数计（3600 帧，60 fps 下约 60 秒），无头帧率不封顶时
## 本机每帧只过约 0.2 毫秒，3600 帧不到 1 秒就用尽，开场动画还没放完就判卡住。
const DECK_IDLE_SECONDS: float = 60.0

## 首帧探针（FirstFrameCensus）用：新建走查器时的默认 on_wait（每个停顿点多等几帧，让面板活满比对帧数）。
static var default_wait: Callable = Callable()
## 首帧探针用：非空时走查器每步改等这个节点的 ticked 信号（处理顺序排在协调器之后），复现“流程在协调器本帧之后推进”的实机时机。
static var late_driver: Node = null

var main: GameMain
var tree: SceneTree
## &"keyboard" 或 &"mouse"。
var mode: StringName = &"keyboard"
var issues: Array[String] = []
var trail: Array[String] = []
## 当前所在的位置说明，出问题时写进记录。
var where: String = ""
## 策略可以置真提前收手（例如海战不必打完），run 随即返回假。
var stopped: bool = false
## 每次停在文字、菜单或战斗面板上、动手之前调用（可等待），参数为走查器本身；截图脚本用。
var on_wait: Callable = Callable()
## RC-260：环境设定入口打开设置面板的次数（面板开着时查一遍文字、按返回键关上）。
var settings_opened: int = 0
## RC-475：牌桌在场、没等玩家这段已过的游戏时间；牌桌等玩家时重新计。
var deck_idle: GameTimeBudget = GameTimeBudget.new(DECK_IDLE_SECONDS)
var _seen: Dictionary = {}


func _init(host: GameMain, scene_tree: SceneTree, device: StringName) -> void:
	main = host
	tree = scene_tree
	mode = device
	on_wait = default_wait
	# 带窗口跑时 GUT 的输出面板压在游戏画面正中，推到正中的右键（海战取消）被它吃掉，走格面板退不出来；
	# 无头时不挡。与 RealInput 同一做法，发任何输入前先藏起来。
	var gut_layer: CanvasLayer = tree.root.get_node_or_null(^"GutRunner/GutLayer") as CanvasLayer
	if gut_layer != null:
		gut_layer.visible = false


## 跑一个流程直到结束；期间每遇到菜单或确认就问策略。返回流程是否正常结束。
## 总上限默认按处理帧数 limit 计；给了 seconds（游戏秒）就改按 GameTimeBudget 计、不看 limit——
## 按真实时间播长动画的流程（甲板读招单挑）在无头帧率不封顶的快机器上会先把帧数用尽。
## 其余调用仍按帧数计：这次只改了本机已确认会因帧数先用尽而误判的单挑走查；别处遇到同样的“超时/卡住”再改传 seconds。
func run(task: Callable, policy: Callable, limit: int = 4000, seconds: float = 0.0) -> bool:
	var done: Array[bool] = [false]
	var wrapper: Callable = func() -> void:
		await task.call()
		done[0] = true
	wrapper.call()
	var idle: int = 0
	var budget: GameTimeBudget = GameTimeBudget.new(seconds) if seconds > 0.0 else null
	var step: int = 0
	while budget.left() if budget != null else step < limit:
		step += 1
		await _frame()
		if budget != null:
			budget.spend(main)
		if done[0]:
			return true
		if stopped:
			return false
		if main.text_box.active and not main.text_box.lingering:
			idle = 0
			_scan_text()
			await _wait_hook()
			await _advance_text()
		elif UiDeckWalk.waiting(self):
			idle = 0
			deck_idle = GameTimeBudget.new(DECK_IDLE_SECONDS)
			check_tree("单挑牌桌", UiDeckWalk.board(self))
			await _wait_hook()
			var deck_action: Dictionary = policy.call(self)
			await act(deck_action)
		elif _combat_waiting():
			idle = 0
			_scan_combat()
			await _wait_hook()
			var combat_action: Dictionary = policy.call(self)
			await act(combat_action)
		elif main.presentation.preferences_panel.visible:
			idle = 0
			settings_opened += 1
			check_tree("settings", main.presentation.preferences_panel)
			await key(&"app_cancel")
		elif _hero_view() != null and _hero_view().is_intro_open():
			idle = 0
			await _close_hero_intro(_hero_view())
		elif main.ui.active:
			idle = 0
			_scan_ui()
			await _wait_hook()
			_debug("mouse-check")
			await _check_mouse_menu()
			_debug("policy")
			if not main.ui.active:
				continue
			var action: Dictionary = policy.call(self)
			await act(action)
		elif _combat_animating():
			# 交锋动画按真实时间播放，无头时帧跑得快，播完前不算卡住。
			idle = 0
		elif UiDeckWalk.board(self) != null and deck_idle.left():
			# RC-475：牌桌上开场标题、摊牌、发牌、亮牌、结算、走位都按真实时间播，单独放宽到 DECK_IDLE_SECONDS（游戏秒）。
			idle = 0
			deck_idle.spend(main)
		else:
			idle += 1
			if idle > IDLE_FRAMES:
				_issue("卡住：没有菜单或文字在等，流程也没结束")
				return false
	if budget != null:
		_issue("超时：%d 游戏秒内流程没有结束" % roundi(seconds))
	else:
		_issue("超时：%d 帧内流程没有结束" % limit)
	return false


## 海战或单挑视图还在排空事件（播交锋动画）。
func _combat_animating() -> bool:
	var host: CombatViewHost = main.combat_host
	if host == null:
		return false
	for view: Node in [host.duel, host.battle]:
		if is_instance_valid(view) and view.get(&"_draining") == true:
			return true
	return false


func _debug(step: String) -> void:
	if OS.has_environment("NK2_WALK_DEBUG"):
		print("WALKER ", step, " ", where, " ", menu_id())


func _wait_hook() -> void:
	if on_wait.is_valid():
		await on_wait.call(self)


## 当前菜单 id 与类型（menu/confirm/number/name）。
func menu_id() -> StringName:
	return main.ui.menu_id


func kind() -> StringName:
	if not main.ui.active and UiDeckWalk.waiting(self):
		return &"deck"
	if not main.ui.active and _combat_waiting():
		return &"map_pick" if battle_pick() != null else &"combat"
	if _loot_asking():
		return &"confirm"
	if _departure() != null:
		return &"departure"
	return main.ui._kind


## 正在等指令的海战或单挑面板；没有就是空。
func combat_hud() -> HdCombatHud:
	var host: CombatViewHost = main.combat_host
	if host == null:
		return null
	for hud: HdCombatHud in [host.battle_hud, host.duel_hud]:
		if is_instance_valid(hud) and hud.root.is_visible_in_tree() and hud.is_waiting():
			return hud
	return null


## 海战选目标（炮击、接舷等）时的选择规格。
func battle_pick() -> MapPickSpec:
	var host: CombatViewHost = main.combat_host
	if host == null or not host.battle is Hd2dBattleView:
		return null
	return (host.battle as Hd2dBattleView)._pick


## 战斗面板可按的指令（按钮下标）。
func combat_values() -> Array[int]:
	var result: Array[int] = []
	var hud: HdCombatHud = combat_hud()
	if hud != null:
		for index: int in hud.buttons.size():
			if not hud.buttons[index].disabled:
				result.append(index)
	return result


func _combat_waiting() -> bool:
	return combat_hud() != null or battle_pick() != null


## 已由专屏接管的行不在通用菜单容器中。
func _rows() -> Array[Button]:
	var pages: A3Screens = A3Screens.of(main.ui)
	if pages.ledger.visible:
		return pages.ledger.rows()
	if pages.choice.visible:
		return pages.choice.rows()
	return main.ui._buttons


## 可选的菜单项（值 → 按钮），按显示顺序。
func options() -> Array[Button]:
	var result: Array[Button] = []
	for button: Button in _rows():
		if button.has_meta(&"option"):
			result.append(button)
	return result


func enabled_values() -> Array[int]:
	var result: Array[int] = []
	var hero: HeroSelectView = _hero_view()
	if hero != null and not hero.is_confirming():
		for profile: HeroProfile in hero._profiles:
			result.append(profile.value)
		return result
	for button: Button in options():
		if not button.disabled:
			var option: MenuOption = button.get_meta(&"option")
			result.append(option.value)
	return result


func is_table() -> bool:
	return is_instance_valid(main.ui._table_panel) or is_instance_valid(main.ui._slot_list)


func act(action: Dictionary) -> void:
	var op: StringName = action.get("op", CANCEL)
	var value: int = action.get("value", 0)
	var text: String = action.get("text", "")
	trail.append("%s %s %s" % [where, menu_id(), action])
	if OS.has_environment("NK2_WALK_DEBUG"):
		print("ACT ", trail[-1])
	match op:
		PICK:
			await _pick(value)
		YES:
			await _answer_confirm(1)
		NO:
			await _answer_confirm(0)
		NUMBER:
			await _number(value)
		NAME:
			await _name(text)
		CALL:
			var callback: Callable = action.get("call", Callable())
			await callback.call()
		_:
			await _cancel()


func _pick(value: int) -> void:
	var hero: HeroSelectView = _hero_view()
	if hero != null and not hero.is_confirming():
		await _hero_pick(hero, value)
		return
	if not main.ui.active and UiDeckWalk.waiting(self):
		await UiDeckWalk.pick(self, value)
		return
	if not main.ui.active and _combat_waiting():
		await _combat_pick(value)
		return
	if is_table():
		# 表格：键盘上下移动到目标行再确认；鼠标点行。
		await _table_pick(value)
		return
	var target: Button = null
	for button: Button in options():
		var option: MenuOption = button.get_meta(&"option")
		if option.value == value:
			target = button
	if target == null or target.disabled:
		_issue("要选的第 %d 项不存在或不可选" % value)
		await _cancel()
		return
	await _press_button(target)


func _answer_confirm(value: int) -> void:
	if _loot_asking():
		# RC-262 战利品清单上的问句：鼠标点卡上的是/否；键盘确认为是、取消为否。
		if mode == &"mouse":
			var desk: LootDeskView = main.ui.loot_desk
			var button: Control = desk.find_child(
				"LootYes" if value == 1 else "LootNo", true, false
			)
			await click(button)
		else:
			await key(&"app_confirm" if value == 1 else &"app_cancel")
		return
	var departure: DeparturePanel = _departure()
	if departure != null:
		await _press_button(departure.go if value == 1 else departure.back)
		return
	# 确认题按钮依次是“是”“否”；账册确认卡的按钮在卡片上。
	var target: Button = null
	var index: int = 0 if value == 1 else 1
	var card: ConfirmCardView = main.ui.confirm_card
	var duel: HdDuelChallengeView = main.ui.duel_challenge
	if card.visible:
		target = card._yes if value == 1 else card._no
	elif duel.visible:
		# 海战单挑卡（A2 第 13～15 帧）：是/否（或只有“应战”）在卡上；第 14 帧没有按钮，点卡收起（刚亮出的一小段点击不算）。
		if duel.spec() is DuelChallengeCard and duel.spec().kind == DuelChallengeCard.BLOCKED:
			while duel.visible and not duel.closable():
				await _frame()
			await click(duel._panel)
			return
		target = duel._yes if value == 1 else duel._no
	elif index < main.ui._buttons.size():
		target = main.ui._buttons[index]
	if target == null or target.disabled:
		_issue("确认题没有可按的%s" % ("是" if value == 1 else "否"))
		await _cancel()
		return
	await _press_button(target)


## 供自定义步骤使用：按当前设备按下控件（鼠标点；键盘移焦点后确认）。
func press(target: Button) -> void:
	await _press_button(target)


## 供自定义步骤使用：按下一个动作对应的键（如 app_cancel）。
func key(action: StringName) -> void:
	await _key(action)
	await _settle()


func raw_key(code: Key) -> void:
	await _raw_key(code)
	await _settle()


func click(target: Control) -> void:
	await _click(target)
	await _settle()


## 检查一个面板里所有可见的文字。
func check_tree(part: String, root: Node) -> void:
	for node: Node in root.find_children("*", "", true, false):
		var control: Control = node as Control
		if control == null or not control.is_visible_in_tree():
			continue
		if control is Label:
			_check(part, (control as Label).text)
		elif control is Button:
			_check(part, (control as Button).text)
		elif control is RichTextLabel:
			_check(part, (control as RichTextLabel).get_parsed_text())


func issue(message: String) -> void:
	_issue(message)


func _press_button(target: Button) -> void:
	if mode == &"mouse":
		await _click(target)
	else:
		await _focus_with_keys(target)
		await _key(&"app_confirm")
	await _settle()


## 键盘：按上下直到焦点落在目标上。
func _focus_with_keys(target: Button) -> void:
	var ledger: HdLedgerView = A3Screens.of(main.ui).ledger
	if ledger.visible and target in ledger.rows():
		var delta: int = ledger.rows().find(target) - ledger.current()
		for i: int in absi(delta):
			await _key(&"app_up" if delta < 0 else &"app_down")
		return
	var viewport: Viewport = main.get_viewport()
	for step: int in 60:
		if viewport.gui_get_focus_owner() == target:
			return
		await _key(&"app_down")
	_issue("键盘移不到“%s”" % target.text)
	target.grab_focus()


func _table_pick(value: int) -> void:
	if mode == &"mouse":
		var rows: Array[Control] = _table_rows()
		if value < rows.size():
			await _click(rows[value])
			await _settle()
			return
	for step: int in value:
		await _key(&"app_down")
	await _key(&"app_confirm")
	await _settle()


func _table_rows() -> Array[Control]:
	var result: Array[Control] = []
	var panel: Control = (
		main.ui._table_panel if is_instance_valid(main.ui._table_panel) else main.ui._slot_list
	)
	if panel == null:
		return result
	for node: Node in panel.find_children("*", "BaseButton", true, false):
		var button: BaseButton = node as BaseButton
		if button.is_visible_in_tree() and not button.disabled:
			result.append(button)
	return result


func _number(value: int) -> void:
	var spin: SpinBox = main.ui._number
	if spin == null:
		_issue("数字输入框不在")
		await _cancel()
		return
	var target: int = clampi(value, int(spin.min_value), int(spin.max_value))
	if mode == &"mouse":
		# 滚轮：在数字框上滚一下应加一（到上限除外），再滚回。
		var start: int = int(spin.value)
		if start < int(spin.max_value):
			await _mouse_button(spin.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_UP)
			if int(spin.value) <= start:
				_issue("滚轮调不了数字（%d）" % start)
			await _mouse_button(spin.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN)
		# 鼠标：点“+”按到目标值（最多 30 下），再点确认。
		var plus: BaseButton = _plus_button()
		if plus == null:
			_issue("数字输入没有可点的“+”")
		else:
			for step: int in mini(30, target - int(spin.value)):
				await _click(plus)
		if int(spin.value) != target and plus != null:
			_issue("点“+”后数值是 %d，想要 %d" % [int(spin.value), target])
		var accept: Button = _accept_button()
		if accept != null:
			await _click(accept)
		else:
			_issue("数字输入没有确认按钮")
			await _key(&"app_confirm")
	else:
		var edit: LineEdit = spin.get_line_edit()
		edit.grab_focus()
		edit.select_all()
		for character: String in str(target):
			await _type(character)
		await _raw_key(KEY_ENTER)
	await _settle()


func _plus_button() -> BaseButton:
	var best: BaseButton = null
	for node: Node in main.ui._list.find_children("*", "BaseButton", true, false):
		var button: BaseButton = node as BaseButton
		if (
			(button is Button and (button as Button) in main.ui._buttons)
			or not button.is_visible_in_tree()
		):
			continue
		if button is Button and (button as Button).text == "−":
			continue
		if best == null or button.get_global_rect().position.x > best.get_global_rect().position.x:
			best = button
	return best


func _accept_button() -> Button:
	for button: Button in _rows():
		if button.is_visible_in_tree() and not button.disabled:
			return button
	return null


func _name(text: String) -> void:
	if _departure() != null:
		await _departure_names(text)
		return
	var edit: LineEdit = main.ui._edit
	if edit == null:
		_issue("姓名输入框不在")
		await _cancel()
		return
	edit.text = text
	edit.text_changed.emit(text)
	if mode == &"mouse":
		var accept: Button = _accept_button()
		if accept != null:
			await _click(accept)
	else:
		edit.grab_focus()
		await _raw_key(KEY_ENTER)
	await _settle()


## 退出当前面板：键盘按 Esc；鼠标点“返回”（设施返回钮、带返回值的选项），点不到就记问题再按 Esc。
func _cancel() -> void:
	if not main.ui.active and UiDeckWalk.waiting(self):
		await UiDeckWalk.cancel(self)
		return
	if not main.ui.active and _combat_waiting():
		if mode == &"mouse":
			await _right_click(main.get_viewport().get_visible_rect().get_center())
		else:
			await _key(&"app_cancel")
		await _settle()
		return
	if mode == &"mouse" and main.ui._cancel:
		# 右键在各层统一为“返回/取消”：在面板正中按右键，没反应才记问题再点返回钮。
		var marker: Object = _menu_marker()
		await _right_click(_panel_center())
		await _settle()
		if not main.ui.active or _menu_marker() != marker:
			return
		_issue("右键不能返回：%s（%s）" % [menu_id(), kind()])
	if mode == &"mouse":
		var back: Control = _back_button()
		if back != null:
			await _click(back)
			await _settle()
			return
		if main.ui._cancel:
			_issue("鼠标找不到返回：%s（%s）" % [menu_id(), kind()])
	await _key(&"app_cancel")
	await _settle()


## RC-262：战利品清单正在问“放弃剩余”一类问句（叠在清单上的是/否卡）。
func _loot_asking() -> bool:
	var desk: LootDeskView = main.ui.loot_desk
	return main.ui.active and desk.visible and desk.spec() != null and desk.spec().ask != null


## 当前菜单的身份：重建菜单时按钮会换新，用第一个按钮判断是否已离开。
func _menu_marker() -> Object:
	if not main.ui.active:
		return null
	# 整屏战利品清单每次作答后重排一块新板，用它判断是否已离开。
	if main.ui.loot_desk.visible:
		return main.ui.loot_desk.find_child("LootBoard", false, false)
	if not _rows().is_empty():
		return _rows()[0]
	return main.ui._table_panel if is_instance_valid(main.ui._table_panel) else main.ui._slot_list


func _panel_center() -> Vector2:
	var ui: GameUi = main.ui
	for candidate: Control in [ui._table_panel, ui._slot_list, ui._scroll]:
		if is_instance_valid(candidate) and candidate.is_visible_in_tree():
			return candidate.get_global_rect().get_center()
	return main.get_viewport().get_visible_rect().get_center()


func _back_button() -> Control:
	var ui: GameUi = main.ui
	var screens: A3Screens = A3Screens.of(ui)
	if screens.ledger.visible:
		return screens.ledger.back_button()
	if screens.choice.visible:
		return screens.choice.back_button()
	return _standard_back(ui)


func _standard_back(ui: GameUi) -> Control:
	if kind() == &"confirm" and not ui._buttons.is_empty():
		return ui._buttons[-1]
	if is_instance_valid(ui._facility_back) and ui._facility_back.is_visible_in_tree():
		return ui._facility_back
	var back: String = _label("common.back")
	for node: Node in ui.find_children("*", "BaseButton", true, false):
		var button: BaseButton = node as BaseButton
		if not button.is_visible_in_tree() or button.disabled:
			continue
		if button.has_meta(&"option"):
			var option: MenuOption = button.get_meta(&"option")
			if option.value == 255:
				return button
		elif button is Button and (button as Button).text == back:
			return button
	return null


func _label(key: String) -> String:
	return main.ui.label(TextRef.ui(key))


func _advance_text() -> void:
	var box: GameTextBox = main.text_box
	# 推进后紧接着出下一条时框仍是打开的；换了一条也算前进。
	var page: FormattedText = box._text
	for attempt: int in 6:
		if not box.active or box._text != page:
			return
		if mode == &"mouse":
			# 左键点文字框任意处推进；点不动时记问题，之后点“继续”钮。
			if (
				attempt < 2
				or not is_instance_valid(box._next)
				or not box._next.is_visible_in_tree()
			):
				await _mouse_button(box._panel.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
			else:
				if attempt == 2:
					_issue(
						"左键点文字框不前进（点处是 %s）" % _control_at(box._panel.get_global_rect().get_center())
					)
				await _click(box._next)
		else:
			await _key(&"app_confirm")
		# 第一下只让文字打完；等打完、停顿走完再按下一下（玩家也是看完再点）。
		for frame: int in 600:
			if not box.active or not _typing(box):
				break
			await _frame()
		await _settle()
	if box.active and box._text == page:
		_issue("文字框按了 6 次仍不前进：%s" % main.text_box.rendered.left(40))


## 诊断：鼠标停在 position 时命中的控件路径。
func _control_at(position: Vector2) -> String:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = position
	event.global_position = position
	main.get_viewport().push_input(event)
	var hovered: Control = main.get_viewport().gui_get_hovered_control()
	return str(hovered.get_path()) if hovered != null else "无"


func _typing(box: GameTextBox) -> bool:
	return (
		box._cursor < box._text.text.length()
		or box._controls < box._text.controls.size()
		or box.pending_wait > 0.0
	)


func _settle() -> void:
	for frame: int in 3:
		await _frame()


func _key(action: StringName) -> void:
	# 像玩家一样等对白关闭后的保护期过去再按确认（RC-174），否则这一下会被吞掉。
	while action == &"app_confirm" and ConfirmHold.active(main.ui):
		await _frame()
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key: InputEventKey = event as InputEventKey
			await _raw_key(key.physical_keycode if key.keycode == KEY_NONE else key.keycode)
			return
	var fallback: InputEventAction = InputEventAction.new()
	fallback.action = action
	fallback.pressed = true
	main.get_viewport().push_input(fallback)
	await _frame()


func _raw_key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		main.get_viewport().push_input(event)
		await _frame()


func _type(character: String) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.unicode = character.unicode_at(0)
		event.keycode = OS.find_keycode_from_string(character)
		event.pressed = pressed
		main.get_viewport().push_input(event)
		await _frame()


## 战斗：选目标时 value 是目标选项下标（鼠标点那艘船所在的格，键盘直接答）；否则是面板按钮下标。
func _combat_pick(value: int) -> void:
	var spec: MapPickSpec = battle_pick()
	if spec != null:
		var view: Hd2dBattleView = main.combat_host.battle as Hd2dBattleView
		var option: MenuOption = spec.options[clampi(value, 0, spec.options.size() - 1)]
		var cell: Vector2i = Vector2i(-1, -1)
		for unit: BattleUnit in view.units:
			if unit.id() == option.value:
				cell = unit.position
		if mode == &"mouse" and cell.x >= 0:
			await _mouse_button(view.cell_screen_position(cell), MOUSE_BUTTON_LEFT)
		else:
			view.select_map_cell(cell)
		await _settle()
		if battle_pick() == spec:
			_issue("点目标船没有选中（格 %s）" % cell)
		return
	var hud: HdCombatHud = combat_hud()
	if hud == null or value >= hud.buttons.size():
		_issue("战斗指令第 %d 项不存在" % value)
		return
	var button: Button = hud.buttons[value]
	if mode == &"mouse":
		await _click(button)
	else:
		for step: int in hud.buttons.size() + 1:
			if button.has_focus():
				break
			await _key(&"app_down")
		if not button.has_focus():
			_issue("键盘移不到战斗指令“%s”" % button.text)
			button.grab_focus()
		await _key(&"app_confirm")
	await _settle()


func _scan_combat() -> void:
	var hud: HdCombatHud = combat_hud()
	if hud != null:
		for button: Button in hud.buttons:
			_check("战斗指令", button.text)
		check_tree("战斗面板", hud.root)


## HD 选主角画面（不是 GameUi 的按钮菜单）；没打开时为空。
func _hero_view() -> HeroSelectView:
	var hero: HeroSelectView = main.ui.hero_select
	return hero if is_instance_valid(hero) and hero.visible else null


## 出航确认面板（新游戏方案 A）；没打开时为空。
func _departure() -> DeparturePanel:
	var hero: HeroSelectView = _hero_view()
	return hero.departure() if hero != null and hero.departure().visible else null


## 出航确认面板里名、姓都改成 text 再出航：鼠标点输入框、点“出航”；
## 键盘上移到名，回车到姓、再回车到“出航”，最后按确认。手柄没有键盘，只走 YES。
func _departure_names(text: String) -> void:
	var panel: DeparturePanel = _departure()
	check_tree("出航确认", panel)
	var edits: Array[LineEdit] = panel.edits()
	if mode == &"mouse":
		for edit: LineEdit in edits:
			await _click(edit)
			if not edit.has_focus():
				_issue("鼠标点不进出航确认的姓名栏")
			edit.text = text
			edit.text_changed.emit(text)
		await _click(panel.go)
	else:
		await _key(&"app_up")
		await _key(&"app_up")
		for edit: LineEdit in edits:
			if not edit.has_focus():
				_issue("键盘移不到出航确认的姓名栏")
				edit.grab_focus()
			edit.text = text
			edit.text_changed.emit(text)
			await _raw_key(KEY_ENTER)
		if not panel.go.has_focus():
			_issue("姓里回车后焦点不在“出航”")
			panel.go.grab_focus()
		await _key(&"app_confirm")
	await _settle()


## 资料卡单开（目标条）：鼠标点“返回”，键盘按确认。
func _close_hero_intro(hero: HeroSelectView) -> void:
	check_tree("主角资料卡", hero)
	if mode == &"mouse":
		await _click(hero._back)
	else:
		await _key(&"app_confirm")
	await _settle()
	if hero.is_intro_open():
		_issue("主角资料卡关不掉")
		hero._close_card()


## 选主角：鼠标单击头像再点“确认”；键盘移到头像后按确认。
func _hero_pick(hero: HeroSelectView, value: int) -> void:
	var index: int = 0
	for at: int in hero._profiles.size():
		if hero._profiles[at].value == value:
			index = at
	var cell: Button = hero._cells[index]
	if mode == &"mouse":
		await _click(cell)
		await _click(hero._accept)
	else:
		for step: int in hero._cells.size() + 2:
			if cell.has_focus():
				break
			await _key(&"app_right")
		if not cell.has_focus():
			_issue("键盘移不到主角头像 %d" % index)
			cell.grab_focus()
		await _key(&"app_confirm")
	await _settle()


func _right_click(position: Vector2) -> void:
	await _mouse_button(position, MOUSE_BUTTON_RIGHT)


func _mouse_button(position: Vector2, button: MouseButton) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = button
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else 0
		event.position = position
		event.global_position = position
		event.pressed = pressed
		main.get_viewport().push_input(event)
		await _frame()


func _hover(target: Control) -> void:
	var center: Vector2 = target.get_global_transform_with_canvas() * (target.size * 0.5)
	# RC-120：静止鼠标下重建的行要等鼠标真的移动过才让悬停改焦点；先在行内左侧落一下再移到中心。
	var start: Vector2 = target.get_global_transform_with_canvas() * Vector2(4, target.size.y * 0.5)
	for point: Vector2 in [start, center]:
		var event: InputEventMouseMotion = InputEventMouseMotion.new()
		event.position = point
		event.global_position = point
		event.relative = point - start
		main.get_viewport().push_input(event)
		await _frame()


## 等控件的全局矩形连续 2 帧不变；超过 SETTLE_LIMIT 帧或控件没了返回 false。
func _rect_settled(target: Control) -> bool:
	var last: Rect2 = target.get_global_rect()
	var still: int = 0
	for frame: int in SETTLE_LIMIT:
		await _frame()
		if not is_instance_valid(target) or not target.is_visible_in_tree():
			return false
		var now: Rect2 = target.get_global_rect()
		if now == last:
			still += 1
			if still >= 2:
				return true
		else:
			still = 0
			last = now
	return false


## 鼠标专项（每个菜单只查一次）：悬停有高亮、滚轮能滚长列表。
func _check_mouse_menu() -> void:
	var id: String = "mouse|%s|%s" % [menu_id(), kind()]
	if mode != &"mouse" or _seen.has(id):
		return
	_seen[id] = true
	var buttons: Array[Button] = options()
	if not buttons.is_empty():
		var first: Button = buttons[0]
		# 无头时推入的鼠标移动不改真实光标；排版一变引擎按真实光标重算悬停会丢，先等第一项不再挪动。
		var label: String = first.text
		# 行宽会停一帧又接着变（279、279、280）：悬停期间矩形变过才重等再试；矩形没变仍悬停不到照报。
		var hovered: bool = false
		for attempt: int in HOVER_TRIES:
			if not await _rect_settled(first):
				_issue("第一项“%s”%d 帧内排版没稳定或已关闭" % [label, SETTLE_LIMIT])
				return
			var at_rest: Rect2 = first.get_global_rect()
			await _hover(first)
			hovered = first.is_hovered()
			if hovered or first.get_global_rect() == at_rest:
				break
		if not hovered:
			_issue("鼠标悬停不到第一项“%s”" % first.text)
		elif (
			# 纯文字行的高亮是悬停后焦点跟过来画的选中条（RC-026 起悬停色随焦点）。
			not first.has_focus()
			and first.get_theme_stylebox(&"hover") == first.get_theme_stylebox(&"normal")
			and first.get_theme_color(&"font_hover_color") == first.get_theme_color(&"font_color")
		):
			_issue("悬停没有高亮：“%s”" % first.text)
	# 表格与存档槽有自己的滚动区；其余菜单滚整列。
	var scroll: ScrollContainer = main.ui._scroll
	for panel: Control in [main.ui._table_panel, main.ui._slot_list]:
		if is_instance_valid(panel):
			var inner: Array[Node] = panel.find_children("*", "ScrollContainer", true, false)
			scroll = inner[0] if not inner.is_empty() else null
	if not is_instance_valid(scroll) or not scroll.is_visible_in_tree():
		return
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	if bar.max_value - bar.page <= 1.0:
		return
	var before: int = scroll.scroll_vertical
	await _mouse_button(scroll.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	await _frame()
	if scroll.scroll_vertical <= before:
		_issue("滚轮滚不动列表")
	scroll.scroll_vertical = before


func _click(target: Control) -> void:
	if not target.is_visible_in_tree():
		_issue("要点的控件不可见：%s" % target.name)
		return
	# 像玩家一样先把目标滚进可见区（设置页、长菜单）。
	var parent: Node = target.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			(parent as ScrollContainer).ensure_control_visible(target)
			await _frame()
			break
		parent = parent.get_parent()
	var center: Vector2 = target.get_global_transform_with_canvas() * (target.size * 0.5)
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = center
		event.global_position = center
		event.pressed = pressed
		main.get_viewport().push_input(event)
		await _frame()


func _scan_text() -> void:
	_check("文字框", main.text_box.rendered)
	if is_instance_valid(main.text_box._text):
		_check("文字框全文", main.text_box._text.text)


func _scan_ui() -> void:
	var ui: GameUi = main.ui
	_check("标题", ui._title.text if is_instance_valid(ui._title) else "")
	for button: Button in ui._buttons:
		_check("按钮", button.text)
	if is_instance_valid(ui._table_panel):
		for node: Node in ui._table_panel.find_children("*", "Label", true, false):
			_check("表格", (node as Label).text)
	if ui.facility_view.visible:
		_check("名签", ui.facility_view.nameplate.text)


func _check(part: String, text: String) -> void:
	for bad: String in BAD_TEXT:
		if bad in text:
			var key: String = "%s|%s|%s" % [where, part, text]
			if not _seen.has(key):
				_seen[key] = true
				_issue("%s 出现“%s”：%s" % [part, bad, text.left(60)])
			return


func _issue(message: String) -> void:
	issues.append("[%s %s %s] %s" % [mode, where, menu_id(), message])


## 走查器的等一帧：平时等 process_frame，挂了 late_driver 就等它发信号。
func _frame() -> void:
	if is_instance_valid(late_driver):
		var tick: Signal = Signal(late_driver, &"ticked")
		await tick
	else:
		await tree.process_frame
