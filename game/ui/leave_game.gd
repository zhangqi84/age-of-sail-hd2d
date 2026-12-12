# 主导 10-27（用户“进了游戏就退不出来”）：游戏中齿轮菜单的“返回标题画面”“退出游戏”，以及桌面关窗、Cmd+Q。
# 都先弹居中是/否小窗（QuitPrompt）。退出走原有的挂起保护与 GameShutdown；返回标题在城市、海上逐步输入
# 等待时交一个 return_title 步命令，与原版功能菜单第 4 项同一出口 88h。在设施或菜单里时先逐层取消回到
# 逐步输入，再交命令。遭遇、海战、单挑、剧情演出、结局、新游戏途中“返回标题”灰掉（甲规则写原因）。原版“功能”里的
# 返回标题不动。只改表现与入口，不改规则。
# RC-261（用户 11-10）：“退出游戏”随时可用（含海战、单挑、设施剧情），与关窗、Cmd+Q 同一条路径；
# 写不了保护档时问句写明从哪次自动存档继续。
class_name LeaveGame
extends Node

## 逐层取消最多试这么多次（每次隔几帧），回不到逐步输入就放弃，不硬切。
const UNWIND_TRIES: int = 40
const UNWIND_FRAMES: int = 4
## RC-447：不认取消的登陆菜单（村落、陆地；原版只能选出航或待机离开），退层交 Choice.to_title() 直接回标题。
const TITLE_EXIT_MENUS: Array[StringName] = [&"world.village", &"world.land"]

var host: GameUiCoordinator
## 组合根注入 GameInteraction.queue_step_action：确认返回标题时把 return_title 排给下一次逐步输入。
var queue_action: Callable
## 组合根注入 GameMain.suspend_point：返回空表示现在关窗写不了保护档（RC-142）。
var suspend_point: Callable
var _unwinding: int = 0
var _wait: int = 0
## 本次退层里问过的话（TextRef.id）；又问一遍说明答“否”退不出去（酒馆分配水手“不用了吗？”）。
var _asked: Array[StringName] = []
var _asked_again: bool = false


func _init(coordinator: GameUiCoordinator) -> void:
	host = coordinator
	name = "LeaveGame"


## 齿轮菜单打开前给偏好面板的状态。
func state() -> Dictionary:
	var session: GameSession = host.session
	if session == null or session.phase == GameFlow.Phase.TITLE:
		return {"show": false}
	var title_allowed: bool = (
		session.phase in [GameFlow.Phase.PORT, GameFlow.Phase.SEA] and not _scene_busy()
	)
	return {
		"show": true,
		"title_allowed": title_allowed,
		"quit_allowed": true,
		"reason": host.ui.label(TextRef.ui("preferences.leave_locked")),
	}


## 遭遇、海战、单挑、设施剧情正在进行（返回标题要等它结束，退出时也写不了保护档）。
## RC-385：海战视图要到选定交战才建，之前的战前对白、三选、撤离与投降也算；这些对白翻过去、菜单取消
## 都会替玩家选（三选取消＝交战），退层不能碰。
func _scene_busy() -> bool:
	var ctx: FlowContext = host.session.ctx if host.session != null else null
	var combat: CombatService = (
		ctx.services.combat as CombatService if ctx != null and ctx.services != null else null
	)
	if combat != null and combat.is_battle_running():
		return true
	# RC-464（RCW-0257）：剧情演出中。协调器的 _facility_story_active 在剧情开始时置位，但剧情跑在设施会话建立之前
	# （进门的建筑剧情、入港剧情等）时，协调器每帧投影“无设施”又把它清回 false，置灰只撑一帧；设施内店员对白
	# 不发开始事件，根本不置位。直接查剧情执行器是否在跑，入口都覆盖。
	var story: StoryService = ctx.services.story if ctx != null and ctx.services != null else null
	if story != null and story.runner.running > 0:
		return true
	if host._facility_story_active:
		return true
	return (
		is_instance_valid(host.combat_host)
		and (is_instance_valid(host.combat_host.battle) or is_instance_valid(host.combat_host.duel))
	)


func ask_title() -> void:
	_close_modal_panels()
	host._open_quit_prompt(TextRef.ui("title.return_confirm"), &"title")


func ask_quit() -> void:
	_close_modal_panels()
	host._open_quit_prompt(quit_question())


## RC-142：现在退出写不了保护档时，问句写明会回到哪一次自动档，不悄悄丢进度；能写时用默认问句。
func quit_question() -> TextRef:
	var session: GameSession = host.session
	if session == null or session.phase in [GameFlow.Phase.TITLE, GameFlow.Phase.QUIT]:
		return null
	if not suspend_point.is_valid():
		return null
	# 港内、海上逐步输入或存档列表停着时能写保护档，用默认问句；海战、单挑、剧情演出（都在这两个阶段里）、
	# 结局与新游戏途中写不了（RC-261）。
	var point: StringName = suspend_point.call()
	if (
		session.phase in [GameFlow.Phase.PORT, GameFlow.Phase.SEA]
		and not point.is_empty()
		and not _scene_busy()
	):
		return null
	var date: GameDate = SuspendFlow.rollback_date(session)
	if date == null:
		return TextRef.ui("app.quit_prompt_unsaved")
	return TextRef.ui("app.quit_prompt_rollback", [date.year, date.month, date.day])


## 桌面关窗、Cmd+Q：随时可问；已在问时不重复弹。
func request_close() -> void:
	if host.quit_prompt.visible:
		return
	ask_quit()


## 确认返回标题后调用：逐层取消到逐步输入，再交 return_title。
## 问句开着时局面可能已变（来袭、剧情开始），答“是”当场再查一次。
func start_return() -> void:
	if _scene_busy():
		_finish()
		return
	_unwinding = UNWIND_TRIES
	_asked.clear()
	_asked_again = false
	_wait = 0
	if queue_action.is_valid():
		queue_action.call(&"return_title")


## 组合根接 GameInteraction.presenting：退层时记下每句问话，看有没有取消后又问一遍。
func note_question(question: TextRef) -> void:
	if _unwinding <= 0 or question == null:
		return
	_asked_again = question.id in _asked
	_asked.append(question.id)


func _process(_delta: float) -> void:
	if _unwinding <= 0:
		return
	# RC-385：退层途中遇到来袭、剧情就停手，留给玩家自己选。
	if (
		host.session == null
		or host.session.phase not in [GameFlow.Phase.PORT, GameFlow.Phase.SEA]
		or _scene_busy()
	):
		_finish()
		return
	if _wait > 0:
		_wait -= 1
		return
	var controls: TravelInput = host.view.get("controls") if is_instance_valid(host.view) else null
	_unwinding -= 1
	_wait = UNWIND_FRAMES
	if _unwinding <= 0:
		(
			Diagnostics
			. warn(
				&"ui.return_title_unwind_exhausted",
				{
					"phase": host.session.phase,
					"menu": host.ui.menu_id if host.ui.active else &"",
					"text": host.text_box.active,
					"waiting": controls.waiting if controls != null else false,
				}
			)
		)
		# RC-386：停在菜单、对话里退不出来，排好的命令不留着，免得玩家过一阵回到逐步输入时突然回标题。
		if host.ui.active or host.text_box.active:
			_finish()
			return
	_step(controls)


## 退一层：选格、逐步输入、文字页、问句、菜单各按各的出口。
func _step(controls: TravelInput) -> void:
	if not host.ui.active and not host.text_box.active:
		# RC-302（RCW-0039 RC9）：自动航行到达选定点后原版重开任意点选格（CH368CC），这时 waiting 为真
		# 但 submit 不收命令，排好的 return_title 一直交不上。先取消选格（与选格时按取消同一出口），
		# 流程回到逐步输入后再交。
		if controls != null and controls.is_map_mode():
			controls.map_cancelled.emit()
			return
		# 不在菜单、对话里：门开着就直接交；关着（海上自动航行两步之间、动画中）就等，下一次逐步输入
		# 会取走排好的 return_title。这里不能补发取消：海上不在等输入时的取消会被记下（RC-056），
		# 下一步补交成“打开功能菜单”，菜单一开又被取消关掉，来回转圈交不上（RCW-0039）。
		if host.is_outermost() and controls != null and controls.waiting:
			# 刚从设施退出时 waiting 可能还是进设施前的旧值，这一交会落空；阶段真的换了才算完。
			controls.submit(&"return_title", 0)
		return
	# RC-302（RCW-0039 RC9）：只等确认的文字页（点海面后“找不到通往目的港的航路。”等）不认取消键，
	# 发取消翻不过去，试满次数就放弃、一直停在海图上。文字页直接推进（与玩家点一下同一出口）。
	if host.text_box.active and not host.ui.active and not host.text_box.lingering:
		host.text_box.advance()
		return
	if host.ui.active and host.ui.menu_id in TITLE_EXIT_MENUS:
		host.ui.submit(Choice.to_title())
		return
	if _asked_again and host.ui.active and host.ui._kind == &"confirm":
		# RC-386：同一句又问一遍，答“否”只会绕回来，这次答“是”（未保存的进度玩家已同意放弃）。
		_asked_again = false
		host.ui.submit(Choice.answer(1))
		return
	for pressed: bool in [true, false]:
		var cancel: InputEventAction = InputEventAction.new()
		cancel.action = &"app_cancel"
		cancel.pressed = pressed
		get_viewport().push_input(cancel)


## 离开游戏前收起帮助页与偏好面板（帮助页关闭会先回到偏好面板）。
func _close_modal_panels() -> void:
	if host.help_panel.visible:
		host.help_panel.hide()
		host.help_panel.closed.emit()
	if host.preferences_panel.visible:
		host.preferences_panel.hide()
		host.preferences_panel.closed.emit()


## 阶段已离开城市、海上（回到标题或别处）：停止重试，清掉没用上的排队命令，不带进下一局。
func _finish() -> void:
	_unwinding = 0
	if queue_action.is_valid():
		queue_action.call(&"")
