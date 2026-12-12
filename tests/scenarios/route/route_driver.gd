# gdlint: disable=max-returns,max-file-lines
# 验收：ACC-M09-VM（路线推进与本次卡点证据；摘要仅用于实现回归）
# M6-A T2（#231）：无头路线推进器。按路线 JSON 的步骤逐个满足剧情入口的场所、日期与遭遇条件，
# 由游戏自身的剧情、海战、登陆与结局流程执行事件。驱动能做的事只有：
# - 传送：到港口（进建筑触发剧情）、到海上（航行日）、到目标舰队所在格（开战）、到发现物地点（登陆）；
# - 经日历服务推进时间（日结、月结与世界模拟照常运行）；
# - 构造玩家成长条件（名声、金钱、能力、装备、船员、船队），逐条登记旧值、新值与理由。
# 驱动不写剧情标志位或剧情变量（标志只能由事件自然写入）；只读剧情变量来取台词里告知的港口。
# 摘要只用于实现回归，不是原版 oracle。
class_name RouteDriver
extends RefCounted

const BlockedEvidence = preload("res://tests/scenarios/route/blocked_evidence.gd")
const DuelPolicy = preload("res://tests/scenarios/route/duel_policy.gd")

const WAIT_SOURCE: StringName = &"test.route_driver.wait"
## 进建筑时间窗不满足时，最多推进的时隙数（一天 64 时隙）。
const MAX_OPEN_WAIT: int = 64
## 边界海战拒绝初始化后最多读档重试几次（每次多等一天）。
## 海战回合在 tick 63 判时限；开战前把时钟推进到当日清晨，留出完整的回合余量。
const BATTLE_TICK: int = 18
## 剧情海战被击沉后最多读档重打几次。
const BATTLE_RETRIES: int = 3
## 剧情海战前存档用的槽。
const BATTLE_SLOT: String = "slot_08"
## 推迟到驶近目标时才施加的整备构造字段（甲′）。
const PREP_FIELD: String = "fleet.armament"
## 船队数量变化日志：最近事件只留 RECENT_EVENTS 条。
const RECENT_EVENTS: int = 16
## 海战判负的游戏结束码（OutcomeFlow.run）。
const BATTLE_LOST: int = 0x1a

## 可构造字段与合法值域：[[下限, 上限], 说明]。值域取自原版模型字段（data-fields.md）与成长规则上限。
const LEGAL: Dictionary = {
	"hero_fame.trade": [[0, 65535], "0..65535（HeroFame.trade 字段值域）"],
	"hero_fame.piracy": [[0, 65535], "0..65535（HeroFame.piracy 字段值域）"],
	"hero_fame.adventure": [[0, 65535], "0..65535（HeroFame.adventure 字段值域）"],
	"money": [[0, 2147483647], "0..2^31-1（PlayerState.money 值域 0..2^32-1，付款判定按有符号 32 位）"],
	"hero.leadership": [[0, 100], "0..100（Person.leadership 值域，GrowthRules 成长上限 100）"],
	"hero.seamanship": [[0, 100], "0..100（Person.seamanship 值域，GrowthRules 成长上限 100）"],
	"hero.courage": [[0, 100], "0..100（Person.courage 值域，GrowthRules 成长上限 100）"],
	"hero.swordplay": [[0, 100], "0..100（Person.swordplay 值域，GrowthRules 成长上限 100）"],
	"hero.luck": [[0, 100], "0..100（Person.luck 值域，GrowthRules 成长上限 100）"],
	"hero.battle_level": [[0, 100], "0..100（GrowthRules 战斗等级升到 100 封顶）"],
	"hero.nav_level": [[0, 100], "0..100（GrowthRules 航海等级升到 100 封顶）"],
	"fleet.armament":
	[[1, 7], "火炮型 1..7、门数 = 炮位上限；船员 = 船员容量；弹药 <= 货舱剩余空间；耐久修到耐久上限，耐久上限不改（买入船为船型基础值）"],
	"hero.equip": [[0, 255], "原版物品表内的物品，放入空道具栏后经 FleetService.equip_item 装备"],
	"party.hire": [[1, 10], "酒馆待聘（pub_visible、无岗位）的航海者，经 RosterRules.recruit 雇用"],
	"fleet.flagship": [[0, 9], "玩家现役船槽0..9，经FleetService.assign_post将主角设为该船船长，保留岗位交换规则"],
	"world.allied_ports":
	[
		[0, 100],
		"同盟港（PortLocation.nation_id = 主角国籍）数 0..普通港数；经 WorldService.set_port_owner 改港口归属，不动他国首都与补给港"
	],
	"party.item": [[0, 255], "原版物品表内的物品放入空道具栏（共 PartyState.item_ids 格，每份占一格），只补不减到 count 份"],
	"fleet.add_ship": [[0, 255], "原版船型表内的船型，经 ShipRules.acquire 创建（耐久上限、舵、帆取船型基础值），现役 <= 10 艘"],
}

var session: GameSession
var input: RouteInteraction
## 表现层等价性测试可注入兼容应答器；正式路线保持默认应答。
var interaction_factory: Callable
var session_ready: Callable
var scenario: Dictionary
## 逐条记录：剧情入口、驱动动作、构造条件、海战结果；全部进入摘要。
var events: Array[Dictionary] = []
var actions: Array[Dictionary] = []
var constructs: Array[Dictionary] = []
var battles: Array[Dictionary] = []
var problems: Array[String] = []
var ending: Dictionary = {}
var status: String = "running"
var blocked: Dictionary = {}
var _step: int = -1
var _ending_saved: Dictionary = {}
var _ending_started: Dictionary = {}
var _combat_counts: Dictionary = {}
var _retreat_steps: Array[int] = []
## 航行自然通关（travel = "sail"）：港口之间走真实航海流程，不传送。
var _voyage: RouteVoyage
## 口径 A 纯自然抽样（growth = "natural"）：不施加 construct，改由 RouteGrowth 按玩家打法去攒。
var _growth: RouteGrowth
## 航行模式：本步海战对目标舰队用的战术；遭遇其他舰队时用路线策略 voyage_tactic（默认撤退）。
var _step_tactic: String = ""
## 上一个实际执行步骤开始时的事件下标（航行版判断“前步已完成本步”用）。
var _last_run_mark: int = 0
var _last_run_step: int = 0
var _battle_saved: Error = ERR_UNAVAILABLE
## 构造 party.hire 招来的航海者（fleet.add_ship 先让他们任船长）。
var _hired: Array[int] = []
var _battle_problems: int = 0
## 本步剧情海战已读档重打几次（日期窗口起点随之后移）。
var _battle_tries: int = 0
## 船队数量变化日志的状态（见 _check_fleet）。
var _recent_events: Array[String] = []
var _fleet_known: bool = false
var _fleet_uids: Array[int] = []
var _fleet_crews: Array[String] = []
## 读档进行中：读档恢复触发的事件不算船队变化，读完由 _fleet_baseline 重定基线。
var _fleet_suspend: bool = false
## 甲″（主导 12-08）：航行版剧情海战步的舰队整备构造（fleet.armament，补满船员、装炮、补弹药），
## 本步开头估算满员时粮水到不了目标（RouteVoyage.prep_gap）才推迟到驶近目标时在港内再做，追击途中按远航口径
## 带船员；整备后立刻重写战前存档，重打读回的是已整备的档。到得了就照旧一开头整备（途中被袭也有整备）。
var _deferred_prep: Array[Dictionary] = []
## 整备后重写的战前存档的标识（存档时间＋游戏日历）。状态跟着存档走：读回时标识相同才算“整备档”。
var _prep_mark: String = ""
## 这次读回的是整备档（_battle_restore 按存档标识判定，只给紧接着的重打用）：沿用已整备，不推迟、不解雇、不再构造。
var _from_prep_save: bool = false


func _init(definition: Dictionary) -> void:
	scenario = definition


## 返回 0 表示路线达到 JSON 声明的终点（结局或登记的卡点），否则 1。
## 跑完（不论从哪个出口返回）拆掉指回驱动器的回调：会话的事件信号连着 _event，交互、航行、成长助手里的
## Callable 与 lambda 都攥着驱动器，驱动器又攥着会话，引用环让整局会话泄漏到进程退出（11-12 查 gut 分片
## 退出泄漏：rc166 单跑 4264 个对象、67 个资源）。拆掉后驱动器只单向持有会话，调用方读完 session 即释放。
func run(data: GameData, directory: String) -> int:
	var code: int = await _run_route(data, directory)
	_release_hooks()
	return code


func _release_hooks() -> void:
	if session != null and session.events != null and session.events.emitted.is_connected(_event):
		session.events.emitted.disconnect(_event)
	if input != null:
		input.autopilot = Callable()
		input.retreat = Callable()
		input.directed = Callable()
		input.directed_pick = Callable()
		input.ship_of_type = Callable()
		input.stock_of_type = Callable()
		input.voyage = null
		input.growth = null
	if _voyage != null:
		_voyage.ctx_provider = Callable()
		_voyage.action = Callable()
		_voyage.fail = Callable()
		_voyage.visit = Callable()
		_voyage.wait = Callable()
		_voyage.tick = Callable()
		_voyage = null
	if _growth != null:
		_growth.driver = null
		_growth = null


func _run_route(data: GameData, directory: String) -> int:
	Diagnostics.clear()
	input = interaction_factory.call() if interaction_factory.is_valid() else RouteInteraction.new()
	input.policy = scenario.get("policy", {})
	input.autopilot = _autopilot
	input.retreat = _retreat_input
	if scenario.get("travel", "") == "sail":
		_voyage = RouteVoyage.new()
		_voyage.ctx_provider = func() -> FlowContext: return session.ctx
		_voyage.action = _action
		_voyage.fail = _fail
		_voyage.visit = _visit
		_voyage.wait = _wait
		_voyage.tick = _check_fleet
		input.voyage = _voyage
		input.strict_prompts = true
		if scenario.get("growth", "") == "natural":
			_growth = RouteGrowth.new(self)
			input.growth = _growth
	session = GameSession.new(data, input, EventBus.new(), directory, func() -> int: return 0)
	var duel_policy: DuelPolicy = DuelPolicy.new(session)
	input.directed = duel_policy.input
	input.directed_pick = duel_policy.pick
	input.ship_of_type = _fleet_ship_of_type
	input.stock_of_type = _stock_slot_of_type
	session.events.emitted.connect(_event)
	session.save_store = SaveStore.new(MemorySaveBackend.new(), data, session.events)
	# 摘要录自原版三按钮单挑的路线在 JSON 里写 "duel_rules": "classic"。
	var duel_rules: String = scenario.get("duel_rules", String(CombatService.DUEL_DECK))
	session.duel_rules = StringName(duel_rules)
	if session_ready.is_valid():
		session_ready.call(session)
	if not session.reset_title():
		return _fail("初始状态装配失败")
	session.session_rng.main.seed_state = scenario.get("seed", 0)
	var hero_id: int = scenario.get("hero", -1)
	var ordinal: int = -1
	var heroes: Array[Dictionary] = data.selectable_heroes()
	for index: int in heroes.size():
		if heroes[index]["id"] == hero_id:
			ordinal = index
	if ordinal < 0:
		return _fail("主角编号不在可选列表")
	input.policy["app.heroes"] = ordinal
	var started: FlowResult = await NewGameFlow.run(session)
	if started.kind != FlowResult.Kind.OK or started.value == 0:
		return _fail("新游戏流程未完成")
	if session.ctx.state.player.hero_id != hero_id:
		return _fail("新游戏主角与路线不符")
	var steps: Array = scenario.get("steps", [])
	var resume_at: int = _debug_step("NEWKOUKAI2_ROUTE_RESUME_AT")
	if resume_at > 0 and not _debug_load():
		return _fail("调试续跑读档失败")
	for index: int in steps.size():
		_step = index
		if index < resume_at:
			continue
		if index == _debug_step("NEWKOUKAI2_ROUTE_SAVE_AT"):
			_debug_save()
		var step: Dictionary = steps[index]
		var answers: Dictionary = step.get("answers", {})
		input.begin_step(answers)
		if step.has("blocked"):
			var diagnostic_start: int = Diagnostics.history().size()
			# 登记的卡点：先核对卡住时的阶段，再停止推进。
			var declared: Dictionary = step["blocked"]
			blocked = declared.duplicate(true)
			blocked["step"] = index
			blocked["phase"] = _phase_text(session.ctx.state.story.personal_phase)
			if blocked.get("stage", blocked["phase"]) != blocked["phase"]:
				return _fail("卡点阶段不符：期望 %s，实际 %s" % [blocked["stage"], blocked["phase"]])
			if declared.has("attempt"):
				var declared_entry: Variant = declared.get("entry")
				if not declared_entry is String:
					return _fail("卡点含attempt时必须提供非空entry")
				var entry: String = declared_entry
				if entry.strip_edges().is_empty():
					return _fail("卡点含attempt时必须提供非空entry")
				# 卡住的那一步照常尝试一次，记下结果，证明确实推进不了。
				var attempt: Dictionary = declared["attempt"]
				var tried: FlowResult = await _execute(attempt)
				if status == "failed":
					return 1
				blocked["attempt_result"] = tried.kind
				var attempted_path: Array = tried.data.get("path", [])
				var reached_entry: bool = false
				for node: String in attempted_path:
					reached_entry = reached_entry or _short(node) == entry
				if not reached_entry:
					return _fail("卡点尝试未抵达声明的指令 %s" % entry)
				blocked["phase_after_attempt"] = _phase_text(session.ctx.state.story.personal_phase)
				if blocked["phase_after_attempt"] != blocked["phase"]:
					return _fail("卡点尝试后阶段竟已推进")
			var evidence: String = await _blocked_evidence(blocked, diagnostic_start)
			if not evidence.is_empty():
				return _fail("卡点证据不成立：" + evidence)
			status = "blocked"
			break
		if _voyage != null and _already_done(step):
			# 航行版：上一步的航程里已触发本步入口并推进到本步阶段（海上日、港务所等入口不限港口），
			# 玩家不必再走一遍；传送版逐步传送，不会出现这种情况。
			var reached: String = _phase_text(session.ctx.state.story.personal_phase)
			_action({"op": "step_already_done", "phase": reached})
			continue
		var before: int = events.size()
		if step.get("at", "") != "wait":
			# 港内等候步不出港、不触发入口；前一步航程里已触发的后步入口不能因中间夹一个等候步就看不到
			# （RC-214：若昂第 23 步航程已触发第 25、26 步入口，第 24 步等候 60 天后第 25 步仍强行出港）。
			_last_run_mark = before
			_last_run_step = index
		print(
			(
				"SCENARIO_ROUTE_STEP %d %s"
				% [index, _phase_text(session.ctx.state.story.personal_phase)]
			)
		)
		# 航行版（口径 A、B）：玩家在剧情海战前存档；传送版逐步传送，海战结果与航程无关，不读档。
		# 步骤写 reroll = N 时同样存档：王宫分派委托等随机入口没走到 expect 就读档，隔几天再来，最多 N 次。
		var reroll: int = step.get("reroll", 0)
		var sortie: bool = _sortie(step)
		var checkpoint: bool = (
			_voyage != null and (step.get("at", "") == "battle" or reroll > 0 or sortie)
		)
		if checkpoint:
			_battle_checkpoint()
		_prep_mark = ""
		_from_prep_save = false
		_battle_tries = 0
		var result: FlowResult = await _repeat(step)
		while (
			checkpoint
			and _battle_tries < maxi(BATTLE_RETRIES, reroll)
			and (
				(
					result.kind == FlowResult.Kind.GAME_OVER
					and result.data.get("reason", "") != "ending"
					and (
						step.get("at", "") == "battle" or reroll > 0 or result.value == BATTLE_LOST
					)
				)
				or (reroll > 0 and not _expected_seen(step, before))
				or _battle_short(step, result, index == steps.size() - 1) != ""
			)
		):
			# 玩家在剧情海战前存档，被击沉就读档、隔一天再打（原版随机未改）。
			# 非海战步要离港时同样存档：途中遇上随机舰队、海战判负（0x1a）就读档隔天再出港（sail_al 第 25 步）。
			# RC-214：奥托第 25 步旗舰接舷前被炮击到只剩 15 人，单挑门不过、接舷战失船。
			_battle_tries += 1
			# 重打原因写进步骤日志：剧情海战阶段未达标的重打（stage_short）不能悄悄盖住真回归，三次都没推进照实失败。
			var why: String = "game_over"
			if result.kind != FlowResult.Kind.GAME_OVER:
				why = (
					"expect_missing"
					if reroll > 0 and not _expected_seen(step, before)
					else _battle_short(step, result, index == steps.size() - 1)
				)
			_action({"op": "battle_retry", "reason": why, "try": _battle_tries})
			if not await _battle_restore():
				break
			if step.has("reroll_via"):
				# 分派委托用的随机结果由别的建筑入口（SNR0:005E）抽，读档后先走一趟再来。
				var detour: Dictionary = step["reroll_via"]
				var via: FlowResult = await _execute(detour)
				if via.kind != FlowResult.Kind.OK:
					break
			input.begin_step(answers)  # 上一次已把本步答案用掉
			before = events.size()
			result = await _repeat(_retry_step(step))
		_battle_tries = 0
		if status == "failed":
			return 1
		if not _check_step(step, before):
			return 1
		if not input.unexpected.is_empty():
			return _fail("意外输入：" + JSON.stringify(input.unexpected))
		if result.kind == FlowResult.Kind.GAME_OVER:
			if result.data.get("reason", "") != "ending":
				return _fail("非结局终止：%s" % JSON.stringify(result.data))
			status = "ending"
			if not await _finish_ending(result, step):
				return 1
			break
		if result.kind != FlowResult.Kind.OK:
			return _fail("步骤返回 %d：%s" % [result.kind, JSON.stringify(result.data)])
	if status == "running":
		# #253：修复旧卡点的局部路线可显式止于阶段里程碑；不是结局或新卡点。
		var target_stage: String = scenario.get("target_stage", "")
		if (
			not target_stage.is_empty()
			and _phase_text(session.ctx.state.story.personal_phase) == target_stage
		):
			status = "checkpoint"
		else:
			return _fail("路线步骤用尽仍未到达结局、卡点或登记的阶段里程碑")
	if not input.unexpected.is_empty():
		return _fail("意外输入：" + JSON.stringify(input.unexpected))
	return 0


## 仅供本地调试：长航线整条重跑太慢，可在第 N 步前存档（NEWKOUKAI2_ROUTE_SAVE_AT=N），
## 下次从该步读档续跑（NEWKOUKAI2_ROUTE_RESUME_AT=N）。存档在 user://route_debug/<场景名>/step_<N>，
## 走生产存档与读档采用流程。续跑结果不是验收证据，正式验证必须整条运行。
static func _debug_step(variable: String) -> int:
	var text: String = OS.get_environment(variable)
	return text.to_int() if text.is_valid_int() else -1


func _debug_store(step: int) -> SaveStore:
	var name: String = scenario.get("name", "route")
	var directory: String = "user://route_debug/%s/step_%d" % [name, step]
	return SaveStore.new(UserDirSaveBackend.new(directory), session.data, session.events)


func _debug_save() -> void:
	var production: SaveStore = session.save_store
	session.save_store = _debug_store(_step)
	var error: Error = SaveEntryFlow.write(session, "slot_10", &"manual", &"port")
	session.save_store = production
	print("SCENARIO_ROUTE_DEBUG_SAVE %d %d" % [_step, error])


func _debug_load() -> bool:
	var loaded: SaveLoadResult = _debug_store(_debug_step("NEWKOUKAI2_ROUTE_RESUME_AT")).load(
		"slot_10"
	)
	print("SCENARIO_ROUTE_DEBUG_LOAD %d" % loaded.error)
	_fleet_suspend = true
	var adopted: bool = SaveEntryFlow.adopt_loaded(session, loaded)
	_fleet_baseline()
	return adopted


## 卡点证据只读核对：缺口修好后证据消失，本场景随即失败，提醒更新路线。
func _blocked_evidence(declared: Dictionary, diagnostic_start: int = -1) -> String:
	return BlockedEvidence.check(session, declared, diagnostic_start)


func summary() -> Dictionary:
	var state: GameState = session.ctx.state if session != null and session.ctx != null else null
	var personal: Array[int] = []
	var public: Array[int] = []
	if state != null:
		for index: int in state.story.personal_flags.size():
			if state.story.personal_flags[index]:
				personal.append(index)
		for index: int in state.story.public_flags.size():
			if state.story.public_flags[index]:
				public.append(index)
	var errors: Array[String] = []
	for issue: Dictionary in Diagnostics.history():
		if issue["level"] == &"error":
			var code_name: StringName = issue["code"]
			var code: String = String(code_name)
			if not errors.has(code):
				errors.append(code)
	var party: Array[Dictionary] = []
	if state != null:
		for person_id: int in state.party.person_ids:
			var mate: Person = state.person(person_id)
			if mate != null:
				party.append({"id": person_id, "post": mate.post})
	# 剧情内与设施菜单里的选择逐条列出；海战等其余作答（数量大）只记条数与散列。
	var decisions: Array[Dictionary] = input.decisions if input != null else []
	var story_decisions: Array[Dictionary] = []
	for row: Dictionary in decisions:
		if row["entry"] != "":
			story_decisions.append(row)
	var entries: Array[String] = []
	var personal_count: int = 0
	for row: Dictionary in events:
		if row["op"] == "event":
			var entry: String = row["entry"]
			entries.append(entry)
			if not entry.begins_with("SNR0"):
				personal_count += 1
	var result: Dictionary = {
		"name": scenario.get("name"),
		"hero": scenario.get("hero"),
		"status": status,
		"blocked": blocked,
		"ending": ending,
		"entries": entries,
		"personal_events": personal_count,
		"events": events,
		"actions": actions,
		"constructs": constructs,
		"battles": battles,
		"story_decisions": story_decisions,
		"decision_count": decisions.size(),
		"decisions_digest": JSON.stringify(decisions).sha256_text(),
		"texts": input.texts if input != null else 0,
		"final_phase": _phase_text(state.story.personal_phase) if state != null else "",
		"final_personal_flags": personal,
		"final_public_flags": public,
		"final_party": party,
		"diagnostic_errors": errors,
		"problems": problems
	}
	add_voyage_fields(result, _voyage != null, input.unknown_prompts if input != null else {})
	if _growth != null:
		# 口径 A 专有字段；其他路线不加键，摘要保持原样。
		result["growth"] = _growth.gates
		result["trades"] = _growth.trades
		result["raids"] = _growth.raids
		result["adventures"] = _growth.adventures
	return result


## 入口内含随机或“换一个港口再来”的条件时，按 repeat 声明轮换港口重试，直到读到的
## 阶段或旗标达到 until（只读判定，不写）；每次尝试都照常记入动作与事件。
func _repeat(step: Dictionary) -> FlowResult:
	var plan: Dictionary = step.get("repeat", {})
	if plan.is_empty():
		return await _execute(step)
	var ports: Array = plan.get("ports", [step.get("port", -1)])
	var limit: int = plan.get("max", 1)
	var gap: int = plan.get("gap_ticks", 1)
	var until: Dictionary = plan.get("until", {})
	var result: FlowResult = FlowResult.make()
	for attempt: int in limit:
		var trial: Dictionary = step.duplicate(true)
		var next_port: int = ports[attempt % ports.size()]
		trial["port"] = next_port
		if attempt > 0:
			trial.erase("construct")
			if next_port >= 0:
				result = await _go_port(next_port)
				if result.kind != FlowResult.Kind.OK:
					return result
			result = await _advance(gap, "retry")
			if result.kind != FlowResult.Kind.OK:
				return result
		result = await _execute(trial)
		if result.kind != FlowResult.Kind.OK or status == "failed" or _reached(until):
			_action({"op": "repeat_done", "attempts": attempt + 1})
			return result
	_fail("重试 %d 次仍未满足 %s" % [limit, JSON.stringify(until)])
	return FlowResult.make(FlowResult.Kind.CANCELLED)


func _reached(until: Dictionary) -> bool:
	var story: StoryState = session.ctx.state.story
	if until.has("stage"):
		return _phase_text(story.personal_phase) == until["stage"]
	if until.has("flag"):
		var index: int = until["flag"]
		return index < story.personal_flags.size() and story.personal_flags[index]
	return true


func _execute(source: Dictionary) -> FlowResult:
	var step: Dictionary = source
	if source.has("port_var"):
		# 台词里告知的港口（如“约翰去了 X 港”）由剧情变量格式化而来；只读该变量当作玩家看到的港名。
		step = source.duplicate(true)
		var name: String = source["port_var"]
		var value: Variant = StoryVars.new(session.ctx.state.story, "personal").read(name)
		var told: int = value if value is int else -1
		step["port"] = told
		_action({"op": "port_from_dialogue", "var": name, "port": told})
	# construct_at = "arrival"：抵港后、进建筑前才构造。会被时间推进改回的世界状态（如港口归属每日
	# 按支持度重算，daily.support）在航行途中不能保持，只能紧贴剧情检查构造。
	var on_arrival: bool = step.get("construct_at", "") == "arrival"
	_deferred_prep = []
	if _voyage != null and _growth == null and step.get("at", "") == "battle":
		# 甲″：满员时粮水到不了目标（估算航程 > 满员可达格数）才推迟整备，否则照旧一开头整备。
		var armament: Array[Dictionary] = []
		for change: Dictionary in step.get("construct", []):
			if change.get("field", "") == PREP_FIELD:
				armament.append(change)
		var prep_slot: int = step.get("fleet_slot", -1)
		var gap: Vector2i = _voyage.prep_gap(prep_slot)
		if not armament.is_empty() and RouteVoyage.defer_prep(gap.x, gap.y, _from_prep_save):
			_deferred_prep = armament
			_action(
				{"op": "battle_prep_deferred", "slot": prep_slot, "dist": gap.x, "reach": gap.y}
			)
	if _voyage != null:
		_voyage.keep_crew = step.get("at", "") == "battle"
		for change: Dictionary in step.get("construct", []):
			var field: String = change.get("field", "")
			_voyage.keep_crew = _voyage.keep_crew or field.begins_with("fleet.")
		if not _deferred_prep.is_empty():
			# 整备推迟：追击途中照远航口径解雇到推进器目标，驶近后整备再补满。
			_voyage.keep_crew = false
		_voyage.battle_prep = _battle_prep if not _deferred_prep.is_empty() else Callable()
	if _growth != null:
		# 口径 A：构造全部改为自然积累；可刷的门槛没攒到时补上构造继续跑（记为卡点后补构造），
		# 属性、船只、装备等不刷的项照常不施加。
		for change: Dictionary in step.get("construct", []):
			var gate: Dictionary = await _growth.reach(change)
			if status == "failed":
				return FlowResult.make(FlowResult.Kind.CANCELLED)
			if gate["result"] in ["budget_exhausted", "no_progress", "no_move"]:
				_action({"op": "construct_after_stall", "field": change.get("field", "")})
				if not _construct(change):
					return FlowResult.make(FlowResult.Kind.CANCELLED)
	elif not on_arrival:
		for change: Dictionary in step.get("construct", []):
			if change.get("field", "") == PREP_FIELD and not _deferred_prep.is_empty():
				continue
			if not _construct(change):
				return FlowResult.make(FlowResult.Kind.CANCELLED)
	var window: Dictionary = step.get("calendar", {})
	if step.get("at", "") in ["town", "visit"]:
		var destination: int = step["port"]
		var arrived: FlowResult = await _go_port(destination)
		if arrived.kind != FlowResult.Kind.OK:
			return arrived
	if on_arrival and _growth == null:
		for change: Dictionary in step.get("construct", []):
			if not _construct(change):
				return FlowResult.make(FlowResult.Kind.CANCELLED)
	if not window.is_empty():
		var placed: FlowResult = await _calendar_window(window)
		if placed.kind != FlowResult.Kind.OK:
			return placed
	var kind: String = step.get("at", "")
	var port: int = step.get("port", -1)
	var building: int = step.get("building", -1)
	var day: int = step.get("day", 0)
	var slot: int = step.get("fleet_slot", -1)
	var ticks: int = step.get("ticks", 0)
	var days: int = step.get("days", 0)
	match kind:
		"town":
			return await _town(port, building)
		"visit":
			return await _visit(port, building)
		"sea":
			if _voyage != null:
				var back: int = step.get("to", session.ctx.state.world.current_port_id)
				return await _voyage.linger(day, back)
			return await _sea(day)
		"battle":
			var initiator: String = step.get("initiator", "player")
			var start_tick: int = step.get("battle_tick", -1)
			input.tactic = step.get("tactic", "autopilot")
			if _voyage != null:
				var after: int = step.get("to", session.ctx.state.world.current_port_id)
				_step_tactic = input.tactic
				if slot < 0 and step.get("target", "") == "nearest":
					# 剧情只要求“任意一场海战”：玩家挑离自己最近的可攻击舰队主动开战。
					slot = RouteSeaChart.nearest_fleet(session.ctx.state, session.ctx.data)
					_action({"op": "attack_target", "slot": slot})
				var stage: String = step.get("stage_after", "")
				var before: String = _phase_text(session.ctx.state.story.personal_phase)
				_voyage.stage_reached = func() -> bool:
					var now: String = _phase_text(session.ctx.state.story.personal_phase)
					return (
						not stage.is_empty()
						and _stage_cmp(before, stage) < 0
						and _stage_cmp(now, stage) >= 0
					)
				var fought: FlowResult = await _voyage.intercept(slot, after, initiator != "enemy")
				_voyage.stage_reached = Callable()
				_voyage.battle_prep = Callable()
				return fought
			return await _battle(slot, initiator == "enemy", start_tick)
		"wait":
			return await _wait(ticks + CalendarRules.TICKS_PER_DAY * days)
		"land":
			var content: int = step.get("content", -1)
			if _voyage != null:
				var site: int = _site_of(content)
				if site < 0:
					_fail("没有内容为 %d 的发现地点" % content)
					return FlowResult.make(FlowResult.Kind.CANCELLED)
				var back: int = step.get("to", session.ctx.state.world.current_port_id)
				return await _voyage.land(site, back)
			return await _land(content)
		"construct":
			return FlowResult.make()
	_fail("未知步骤：" + kind)
	return FlowResult.make(FlowResult.Kind.CANCELLED)


## 到港口：传送模式直接改坐标；航行模式由 RouteVoyage 经港务所出港、自动到港靠港。
func _go_port(port: int) -> FlowResult:
	if _voyage == null:
		_teleport_port(port)
		return FlowResult.make()
	return await _voyage.go_port(port)


## 传送到港口：只改所在港和船队坐标（取港口世界坐标），不经航行、不触发入港流程。
func _teleport_port(port: int) -> void:
	var state: GameState = session.ctx.state
	if state.world.current_port_id == port:
		return
	var definition: PortDef = session.data.port(port)
	var fleet: Fleet = state.player_fleet()
	if definition != null and fleet != null:
		fleet.world_x = definition.world_x
		fleet.world_y = definition.world_y
	state.world.current_port_id = port
	_action({"op": "teleport_port", "port": port})


func _town(port: int, building: int) -> FlowResult:
	if _voyage != null and session.ctx.state.world.current_port_id != port:
		_fail("航行模式下未在港口 %d" % port)
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	_teleport_port(port)
	var opened: FlowResult = await _wait_open(building)
	if opened.kind != FlowResult.Kind.OK:
		return opened
	_action({"op": "enter_building", "port": port, "building": building})
	return await session.ctx.services.story.run_building_hooks(session.ctx, port, building)


## 进建筑并使用设施：与 PortFlow.visit 相同的顺序，先跑剧情钩子，钩子正常返回（旅馆总是）
## 再经 PortFlow.default_facility 走设施准入与设施菜单（菜单按步骤 answers 作答）。
## 不经城镇行走，所以不抽行走的 R3+2 时间，日历仍由推进器显式推进。王宫任务、请客邀请都只经这条路。
func _visit(port: int, building: int) -> FlowResult:
	var hooks: FlowResult = await _town(port, building)
	if hooks.kind != FlowResult.Kind.OK:
		return hooks
	if building != 4 and not hooks.data.get("normal_return", true):
		return hooks
	_action({"op": "use_facility", "port": port, "building": building})
	# 设施菜单里的作答也逐条进入摘要（记为 facility:港口:建筑）。
	input.idle_entry = "facility:%d:%d" % [port, building]
	input.current_entry = input.idle_entry
	var result: FlowResult = await PortFlow.default_facility(session.ctx, port, building)
	input.idle_entry = ""
	input.current_entry = ""
	return result


func _wait_open(building: int) -> FlowResult:
	var waited: int = 0
	while not PortFlow.is_open(building, session.ctx.state.calendar.tick):
		var advanced: FlowResult = await _advance(1, "open_hours")
		if advanced.kind != FlowResult.Kind.OK:
			return advanced
		waited += 1
		if waited > MAX_OPEN_WAIT:
			_fail("建筑 %d 一整天都不开放" % building)
			return FlowResult.make(FlowResult.Kind.CANCELLED)
	return FlowResult.make()


## 出海第 day 天：离港到海上（坐标保持在出发港），航行日数取 day，再跑海上日钩子。
func _sea(day: int) -> FlowResult:
	var state: GameState = session.ctx.state
	if state.world.current_port_id != -1:
		_action({"op": "teleport_sea", "from": state.world.current_port_id})
		state.world.current_port_id = -1
	state.party.days_at_sea = day
	_action({"op": "sea_day", "day": day})
	return await session.ctx.services.story.run_periodic_hooks(session.ctx)


## 遭遇：传送到目标舰队所在格（海上），由海战服务开战；战前/战后剧情钩子在海战流程内触发。
## start_tick：遭遇发生的时隙；黄昏前开战时海战按 tick 63 的时限结束（原版日落规则）。
func _battle(slot: int, enemy_first: bool = false, start_tick: int = -1) -> FlowResult:
	var state: GameState = session.ctx.state
	var target: Fleet = null
	for fleet: Fleet in state.fleets:
		if fleet.slot == slot:
			target = fleet
	if target == null or not target.status_condition_0 or target.ships.is_empty():
		_fail("目标舰队 %d 未在海上出现" % slot)
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var start: int = BATTLE_TICK if start_tick < 0 else start_tick
	if state.calendar.tick != start:
		var wait: int = start - state.calendar.tick
		if wait < 0:
			wait += CalendarRules.TICKS_PER_DAY
		var advanced: FlowResult = await _advance(wait, "battle_clock")
		if advanced.kind != FlowResult.Kind.OK:
			return advanced
	var player: Fleet = state.player_fleet()
	state.world.current_port_id = -1
	player.world_x = target.world_x
	player.world_y = target.world_y
	_action(
		{
			"op": "encounter",
			"fleet_slot": slot,
			"initiator": "enemy" if enemy_first else "player",
			"tick": session.ctx.state.calendar.tick,
			"tactic": input.tactic,
			"admiral": target.admiral_id,
			"position": [target.world_x, target.world_y]
		}
	)
	_combat_counts = {}
	var own_ships: int = player.ships.size()
	var enemy_ships: int = target.ships.size()
	var setup: BattleSetup = BattleSetup.new()
	# enemy_first：剧情写明对方来袭（追捕、拦截）时由对方发起，玩家在遭遇对话里选择应战或撤退。
	setup.attacker_fleet_uid = target.uid if enemy_first else player.uid
	setup.defender_fleet_uid = player.uid if enemy_first else target.uid
	var outcome: BattleOutcome = await (session.ctx.services.combat as CombatService).run_battle(
		session.ctx, setup
	)
	var admiral: Person = session.ctx.state.person(target.admiral_id)
	battles.append(
		{
			"step": _step,
			"fleet_slot": slot,
			"result_code": outcome.result_code,
			"ships": [own_ships, enemy_ships],
			"combat_events": _combat_counts.duplicate(),
			"admiral_raw_fleet_index": admiral.raw_fleet_index if admiral != null else -1
		}
	)
	return outcome.flow_result


## 入口要求的日期窗口（月内日 day、时隙 tick，闭区间）：只向后推进日历直到落入窗口。
func _calendar_window(window: Dictionary) -> FlowResult:
	var calendar: Calendar = session.ctx.state.calendar
	var days: Array = window.get("day", [])
	if not days.is_empty():
		# 剧情海战读档重打时，每重打一次窗口起点后移一天（不越过终点）：日期窗口会把读档后多等的一天
		# 吃掉，不后移就每次在同一天、同一随机状态出港，打出同样的结果。
		var first: int = days[0]
		var last: int = days[1]
		days = [mini(first + _battle_tries, last), last]
	var guard: int = 0
	while not days.is_empty() and (calendar.day < days[0] or calendar.day > days[1]):
		var advanced: FlowResult = await _advance(CalendarRules.TICKS_PER_DAY, "date_window")
		if advanced.kind != FlowResult.Kind.OK:
			return advanced
		calendar = session.ctx.state.calendar
		guard += 1
		if guard > 40:
			_fail("日期窗口无法满足")
			return FlowResult.make(FlowResult.Kind.CANCELLED)
	var ticks: Array = window.get("tick", [])
	if not ticks.is_empty():
		var low: int = ticks[0]
		var high: int = ticks[1]
		if calendar.tick < low:
			return await _advance(low - calendar.tick, "tick_window")
		if calendar.tick > high:
			if not days.is_empty():
				_fail("同日时隙窗口已过")
				return FlowResult.make(FlowResult.Kind.CANCELLED)
			return await _advance(CalendarRules.TICKS_PER_DAY - calendar.tick + low, "tick_window")
	return FlowResult.make()


## 登陆：按地图道具所指的宝物（发现物 content）找到地点，传送到其坐标后由登陆流程处理。
## 地点只读查找；登陆菜单的选择由步骤 answers 给出。
func _land(content: int) -> FlowResult:
	var state: GameState = session.ctx.state
	var site: DiscoveryState = null
	for row: DiscoveryState in state.discoveries:
		if row.content == content:
			site = row
	if site == null:
		_fail("没有内容为 %d 的发现地点" % content)
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var definition: DiscoveryDef = session.data.discovery(site.id)
	var fleet: Fleet = state.player_fleet()
	state.world.current_port_id = -1
	fleet.world_x = definition.world_x
	fleet.world_y = definition.world_y
	_action({"op": "teleport_land", "site": site.id, "state": site.to_dict()})
	var world: WorldService = session.ctx.services.world as WorldService
	var result: FlowResult = await world.run_landing(session.ctx, site.id, 1)
	_action(
		{
			"op": "landed",
			"site": site.id,
			"state": site.to_dict(),
			"items": session.ctx.state.party.item_ids.duplicate()
		}
	)
	return result


func _site_of(content: int) -> int:
	for row: DiscoveryState in session.ctx.state.discoveries:
		if row.content == content:
			return row.id
	return -1


func _wait(ticks: int) -> FlowResult:
	if session.ctx.state.world.current_port_id < 0:
		_fail("推进日历只在港口内进行")
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	return await _advance(ticks, "wait")


## 经日历服务推进：日结、月结与世界模拟照常运行。
func _advance(ticks: int, reason: String) -> FlowResult:
	if ticks <= 0:
		return FlowResult.make()
	var before: Dictionary = session.ctx.state.calendar.to_dict()
	var result: FlowResult = await session.ctx.services.calendar.run_advance(
		session.ctx, ActionCost.make(ActionCost.Kind.CUSTOM, ticks, WAIT_SOURCE)
	)
	_action(
		{
			"op": "advance_calendar",
			"reason": reason,
			"ticks": ticks,
			"from": before,
			"to": session.ctx.state.calendar.to_dict()
		}
	)
	return result


## 玩家成长条件构造：只允许登记过的字段，值必须落在原版模型与规则可达的合法值域内；
## 逐条记录旧值、新值、理由与对应的合法值域。不构造爵位等剧情授予的身份。
func _construct(change: Dictionary) -> bool:
	var state: GameState = session.ctx.state
	var field: String = change.get("field", "")
	var value: int = change.get("value", 0)
	if not LEGAL.has(field):
		return _fail_bool("未登记的构造字段：" + field)
	var bounds: Array = LEGAL[field][0]
	var low: int = bounds[0]
	var high: int = bounds[1]
	if value < low or value > high:
		return _fail_bool("构造值 %d 超出 %s 的合法值域 %d..%d" % [value, field, low, high])
	var old: Variant = null
	var applied: Variant = value
	match field:
		"hero_fame.trade", "hero_fame.piracy", "hero_fame.adventure":
			var fame: HeroFame = _hero_fame()
			if fame == null:
				return _fail_bool("主角名声记录缺失")
			var key: String = field.get_slice(".", 1)
			old = fame.get(key)
			fame.set(key, value)
		"money":
			var money: int = session.ctx.services.economy.get_money()
			old = money
			# at_least：只补不减，现金不足 value 才补到 value，够就不动。
			var at_least: bool = change.get("at_least", false)
			if at_least and money >= value:
				applied = money
			else:
				session.ctx.services.economy.add_money(
					value - money, &"test.route_driver.construct"
				)
		"hero.leadership", "hero.seamanship", "hero.courage", "hero.swordplay", "hero.luck":
			old = _set_hero(field, value)
		"hero.battle_level", "hero.nav_level":
			old = _set_hero(field, value)
		"fleet.armament":
			# 舰队整备（等同船厂修理、装炮与码头补给）：每艘现役船补满船员、装满 value 型火炮、
			# 弹药补到 ammunition（不超过货舱剩余空间）、耐久修到耐久上限；耐久上限不改。
			var rows: Array[Dictionary] = []
			for desc: FleetShip in SupplyRules.active(state):
				var wanted: int = change.get("ammunition", -1)
				var row: Variant = _arm(desc.ship_uid, value, wanted)
				if row == null:
					return false
				rows.append(row)
			old = rows
		"hero.equip":
			# 购入并装备道具（原版物品序号 value），放入第一个空道具栏，经装备规则装上。
			var item_id: int = session.data.id_of(StringName("original:item:%d" % value))
			var free: int = state.party.item_ids.find(-1)
			if item_id < 0 or free < 0:
				return _fail_bool("道具栏已满或物品不存在")
			old = state.party.item_ids.duplicate()
			state.party.item_ids[free] = item_id
			if not session.ctx.services.fleet.equip_item(item_id):
				return _fail_bool("装备失败：%d" % value)
		"party.item":
			# 随身物品（原版物品序号 value）补到 count 份，只补不减；每份占一格空道具栏，空栏不够当步失败。
			var wanted_item: int = change.get("count", 1)
			var carried: int = session.data.id_of(StringName("original:item:%d" % value))
			if carried < 0:
				return _fail_bool("物品不存在：%d" % value)
			var have: int = state.party.item_ids.count(carried)
			var free_slots: int = state.party.item_ids.count(-1)
			var need: int = maxi(0, wanted_item - have)
			if need > free_slots:
				return _fail_bool("道具栏空格不够：需 %d 格、空 %d 格" % [need, free_slots])
			for _index: int in need:
				state.party.item_ids[state.party.item_ids.find(-1)] = carried
			old = have
			applied = {"count": have + need, "added": need, "free_before": free_slots}
		"party.hire":
			# 酒馆招募：雇用 value 名正在酒馆待聘（pub_visible、无岗位、无舰队）的航海者，按编号顺序，工资 5 档。
			var hired: Array[int] = []
			for person: Person in state.persons:
				if (
					hired.size() < value
					and person.post == Person.Post.UNEMPLOYED
					and person.fleet_link == Person.FleetLink.NONE
					and person.pub_visible
					and session.ctx.services.fleet.recruit(person.id, 5)
				):
					hired.append(person.id)
			if hired.size() < value:
				return _fail_bool("酒馆待聘人数不足")
			_hired.append_array(hired)
			old = hired
		"fleet.add_ship":
			# 船队扩充（等同船厂买船）：经 ShipRules.acquire 创建 count 艘 value 型船，耐久、舵、帆取船型基础值，
			# 由尚未任职的同伴任船长，再按整备补满船员、7 型火炮与弹药。给出 fleet_size 时只补到这么多艘现役船
			# （航行版暴风沉船与否因运行而异，补船数不能写死）。
			var added: Array[Dictionary] = []
			var fleet_service: FleetService = session.ctx.services.fleet
			var count: int = change.get("count", 1)
			if change.has("fleet_size"):
				var size: int = change["fleet_size"]
				count = maxi(0, size - SupplyRules.active(state).size())
			for index: int in count:
				var captain: int = -1
				# captain = "hired" 时先让构造招来的人上任：剧情同行者当了船长会挡住后续剧情（若昂第 46 步：
				# SNR1:2CEB 要求 70 号不是船长，RC-214）。默认仍取第一个空闲同伴（同行者能力强，海战更稳）。
				var candidates: Array[int] = []
				if change.get("captain", "") == "hired":
					candidates.append_array(_hired)
				candidates.append_array(state.party.person_ids)
				for person_id: int in candidates:
					if not state.party.person_ids.has(person_id):
						continue
					var mate: Person = state.person(person_id)
					if (
						captain < 0
						and mate != null
						and person_id != state.player.hero_id
						and mate.post not in [Person.Post.ADMIRAL, Person.Post.CAPTAIN]
					):
						captain = person_id
				if captain < 0:
					return _fail_bool("没有可任船长的同伴")
				if SupplyRules.active(state).size() >= ShipRules.ACTIVE_CAPACITY:
					return _fail_bool("现役船已满 %d 艘" % ShipRules.ACTIVE_CAPACITY)
				var uid: int = fleet_service.acquire_ship(value, &"test.route_driver.construct")
				if uid < 0 or not fleet_service.assign_post(captain, Person.Post.CAPTAIN, uid):
					return _fail_bool("船队扩充失败")
				var shells: int = change.get("ammunition", 30)
				var row: Variant = _arm(uid, 7, shells)
				if row == null:
					return false
				added.append({"ship_uid": uid, "type": value, "captain": captain})
			old = added
		"fleet.flagship":
			var selected: FleetShip = ShipSlotRules.at_slot(state, value)
			if selected == null or selected.activity != 1:
				return _fail_bool("指定旗舰槽不是玩家现役船")
			var cargo: ShipInventory = ShipRules.inventory(state, selected.ship_uid)
			if cargo == null or state.ship(selected.ship_uid) == null:
				return _fail_bool("指定旗舰船引用无效")
			old = {"captain": cargo.captain_id, "ship_uid": selected.ship_uid}
			if not session.ctx.services.fleet.assign_post(
				state.player.hero_id, Person.Post.CAPTAIN, selected.ship_uid
			):
				return _fail_bool("主角旗舰岗位交换失败")
			applied = {"captain": cargo.captain_id, "ship_uid": selected.ship_uid, "slot": value}
		"world.allied_ports":
			# 同盟港：按港口序号把非同盟的普通港（不含他国首都）改为主角国籍，直到同盟港达到 value 个。
			var hero: Person = state.person(state.player.hero_id)
			var capitals: Array[int] = []
			for nation: NationState in state.nations:
				if nation.id != hero.nation_id:
					capitals.append(nation.capital_port_id)
			var allied: Array[int] = []
			var candidates: Array[int] = []
			for port_id: int in NationDomain.ports(session.data):
				var location: PortLocation = NationDomain.location(state, port_id)
				if location == null:
					continue
				if location.nation_id == hero.nation_id:
					allied.append(port_id)
				elif port_id not in capitals:
					candidates.append(port_id)
			old = allied.size()
			var changed: Array[int] = []
			var world: WorldService = session.ctx.services.world
			while allied.size() + changed.size() < value and not candidates.is_empty():
				var port_id: int = candidates.pop_front()
				world.set_port_owner(port_id, hero.nation_id, &"test.route_driver.construct")
				changed.append(port_id)
			if allied.size() + changed.size() < value:
				return _fail_bool("可改为同盟的普通港不足 %d 个" % value)
			applied = {"count": allied.size() + changed.size(), "changed": changed}
	var entry: Dictionary = {
		"step": _step,
		"field": field,
		"old": old,
		"new": applied,
		"legal": LEGAL[field][1],
		"reason": change.get("reason", "")
	}
	for extra: String in ["ammunition", "count", "at_least"]:
		if change.has(extra):
			entry[extra] = change[extra]
	constructs.append(entry)
	return true


## 单船整备：船员补到船员容量、火炮换成 cannon_type 型并装满炮位、弹药补到 shells
## （受货舱剩余空间限制，见 TradeRules.used_space）、耐久修到耐久上限。耐久上限一律不改：
## 买入的船取船型基础值；剧情赠船（如奥托 F9/FA）可能高于基础值，那是剧情自身写入，保留原值。
## 返回整备前的记录；不合法时返回 null。
func _arm(ship_uid: int, cannon_type: int, shells: int) -> Variant:
	var state: GameState = session.ctx.state
	var ship: Ship = state.ship(ship_uid)
	var desc: FleetShip = ShipRules.descriptor(state, ship_uid)
	var cargo: ShipInventory = ShipRules.inventory(state, ship_uid)
	var definition: ShipTypeDef = session.data.ship_type(ship.type_id) if ship != null else null
	if ship == null or desc == null or cargo == null or definition == null:
		_fail("整备对象缺失：船 %d" % ship_uid)
		return null
	var row: Dictionary = {
		"ship_uid": ship_uid,
		"type": ship.type_id,
		"crew": [desc.crew, ship.crew_capacity],
		"cannons": [desc.cannon_type, desc.cannons, ship.cannon_capacity],
		"ammunition": cargo.ammunition,
		"durability": [desc.durability, desc.max_durability, definition.base_durability]
	}
	var fleet_service: FleetService = session.ctx.services.fleet
	fleet_service.set_crew(ship_uid, ship.crew_capacity)
	desc.cannons = 0
	if not fleet_service.set_cannon(ship_uid, cannon_type, ship.cannon_capacity):
		_fail("船 %d 装炮失败" % ship_uid)
		return null
	if shells >= 0:
		var room: int = ship.cargo_capacity - (TradeRules.used_space(cargo) - cargo.ammunition)
		var loaded: int = clampi(shells, 0, maxi(room, 0))
		fleet_service.set_supply(ship_uid, &"ammunition", loaded)
		row["ammunition_loaded"] = loaded
	fleet_service.apply_ship_condition(ship_uid, {"durability": desc.max_durability})
	return row


## 主角能力值构造：返回旧值。
func _set_hero(field: String, value: int) -> Variant:
	var hero: Person = session.ctx.state.person(session.ctx.state.player.hero_id)
	var key: String = field.get_slice(".", 1)
	var old: Variant = hero.get(key)
	hero.set(key, value)
	return old


func _hero_fame() -> HeroFame:
	var state: GameState = session.ctx.state
	for fame: HeroFame in state.hero_fame:
		if fame.id == state.player.hero_id:
			return fame
	return null


## 结局流程：存档机会 → 结局过场 → 回标题；再读回结局存档核对主角与阶段。
func _finish_ending(trigger: FlowResult, step: Dictionary) -> bool:
	var state: GameState = session.ctx.state
	var phase: String = _phase_text(state.story.personal_phase)
	var flow: FlowResult = await EndingFlow.run(session, trigger)
	if flow.kind != FlowResult.Kind.RETURN_TO_TITLE:
		return _fail_bool("结局流程没有回到标题：%d" % flow.kind)
	if _ending_started.is_empty():
		return _fail_bool("结局过场未开始")
	ending = {
		"kind": trigger.value,
		"stage": phase,
		"node": session.ctx.services.story.runner.last_ending_node.rsplit(":", true, 1)[-1],
		"started": _ending_started.get("kind", ""),
		"returned_to_title": true
	}
	# 存档机会：写入 → 读回 → 核对主角、阶段与个人剧情开关。
	var outcome: Dictionary = {"written": _ending_saved.get("error", FAILED) == OK}
	if not _ending_saved.is_empty():
		outcome["save_error"] = _ending_saved.get("error")
	if outcome["written"]:
		var slot: String = _ending_saved["slot"]
		var loaded: SaveLoadResult = session.save_store.load(slot)
		outcome["slot"] = slot
		outcome["load_reason"] = String(loaded.reason)
		if loaded.error == OK and loaded.state != null:
			var saved: GameState = loaded.state
			outcome["loaded"] = true
			outcome["hero_ok"] = saved.player.hero_id == scenario.get("hero")
			outcome["phase_ok"] = _phase_text(saved.story.personal_phase) == phase
			outcome["personal_story_off"] = not saved.settings.enabled_option_6
			outcome["save_kind"] = String(loaded.data.kind)
		else:
			outcome["loaded"] = false
	var ok: bool = (
		outcome.get("loaded", false)
		and outcome.get("hero_ok", false)
		and outcome.get("phase_ok", false)
		and outcome.get("personal_story_off", false)
	)
	# 登记的结局存档卡点：核对失败方式与悬空引用证据；缺口修好后本场景失败，提醒更新。
	var declared: Dictionary = step.get("ending_save_blocked", {})
	outcome["dangling_admiral_fleets"] = _dangling_admiral_fleets()
	outcome["invalid_ship_types"] = _invalid_ship_types()
	ending["save"] = outcome
	if ok:
		if not declared.is_empty():
			return _fail_bool("登记的结局存档卡点已不存在，请更新路线")
		return true
	if declared.is_empty():
		return _fail_bool("结局存档不可用：" + JSON.stringify(outcome))
	for key: String in ["written", "save_error", "load_reason"]:
		if declared.has(key) and not EntrySelector._equal(declared[key], outcome.get(key)):
			return _fail_bool("结局存档卡点证据不成立：%s" % JSON.stringify(outcome))
	ending["save_blocked_reason"] = declared.get("reason", "")
	status = "ending_save_blocked"
	return true


## 场景答案里的 "stock_type:N" 换成本港二手库存里第一条 N 型船的槽号（0 起）；"stock_best"（型号 -1）
## 只在不怕暴风的船型里挑（ShipyardUi storm_prone：template_navigation_condition_64 为假的船暴风受损 ×5，远航撑不住），
## 取耐久最高、同耐久载重大的一条；库存里一条都没有就如实失败。RC-326 起普通港进港按三港 LRU 维护二手库存
## （命中沿用、未命中才重新生成），库存随前面的航程而变，想要的型号未必有货。
func _stock_slot_of_type(type_id: int) -> int:
	var port: int = session.ctx.state.world.current_port_id
	for stock: UsedShipStock in session.ctx.state.used_ship_stock:
		if stock.port_id != port:
			continue
		var slot: int = (
			stock.ship_type_ids.find(type_id) if type_id >= 0 else _sturdiest(stock.ship_type_ids)
		)
		if slot >= 0:
			return slot
		if type_id < 0:
			_fail("%d 号港本港二手库存无防暴风船型：%s" % [port, stock.ship_type_ids])
		else:
			_fail("%d 号港二手库存 %s 里没有 %d 型船" % [port, stock.ship_type_ids, type_id])
		return -1
	_fail("%d 号港没有二手库存" % port)
	return -1


func _sturdiest(types: Array[int]) -> int:
	var best: int = -1
	var score: int = -1
	for slot: int in types.size():
		var definition: ShipTypeDef = session.ctx.data.ship_type(types[slot])
		if definition == null or not definition.template_navigation_condition_64:
			continue
		var value: int = definition.base_durability * 10000 + definition.capacity
		if value > score:
			score = value
			best = slot
	return best


## 场景答案里的 "ship_type:N" 换成玩家舰队中第一艘 N 型船的 uid（船 uid 随前面步骤买船、
## 补船的次数变化，写死会选不中）。
func _fleet_ship_of_type(type_id: int) -> int:
	if type_id < 0:
		return _fleet_largest_ship()
	for desc: FleetShip in session.ctx.state.player_fleet().ships:
		var ship: Ship = session.ctx.state.ship(desc.ship_uid)
		if ship != null and ship.type_id == type_id:
			return ship.uid
	_fail("场景答案找不到玩家舰队中的 %d 型船" % type_id)
	return -1


## 现役船里载重最大的一艘（口径 A：推进器自己买的船型因运行而异，场景不能写死型号）。
func _fleet_largest_ship() -> int:
	var best: int = -1
	var room: int = -1
	for desc: FleetShip in SupplyRules.active(session.ctx.state):
		var ship: Ship = session.ctx.state.ship(desc.ship_uid)
		var definition: ShipTypeDef = (
			session.ctx.data.ship_type(ship.type_id) if ship != null else null
		)
		if definition != null and definition.capacity > room:
			room = definition.capacity
			best = desc.ship_uid
	return best


## #251：只有缺失的有效类型才是悬空；原版-1/255已核空值单列为合法。
func _invalid_ship_types() -> Array[int]:
	var result: Array[int] = []
	var known: PackedInt32Array = session.data.ids(&"ship_types")
	for ship: Ship in session.ctx.state.ships:
		if ship.type_id not in [-1, StateReferences.NONE_BYTE] and not known.has(ship.type_id):
			result.append(ship.uid)
	return result


## #251：合法空提督不能再被报告为悬空引用。
func _dangling_admiral_fleets() -> Array[int]:
	var result: Array[int] = []
	var state: GameState = session.ctx.state
	for fleet: Fleet in state.fleets:
		if (
			fleet.admiral_id not in [-1, StateReferences.NONE_BYTE]
			and state.person(fleet.admiral_id) == null
		):
			result.append(fleet.slot)
	return result


func _check_step(step: Dictionary, before: int) -> bool:
	var started: Array[String] = []
	for row: Dictionary in events.slice(before):
		if row["op"] == "event":
			started.append(row["entry"])
	var cursor: int = 0
	for expected: String in step.get("expect", []):
		while cursor < started.size() and started[cursor] != expected:
			cursor += 1
		if cursor >= started.size():
			return _fail_bool("步骤未触发预期入口 %s，实际 %s" % [expected, JSON.stringify(started)])
		cursor += 1
	var stage: String = step.get("stage_after", "")
	var phase: String = _phase_text(session.ctx.state.story.personal_phase)
	if not stage.is_empty() and stage != phase and status != "failed":
		if _voyage != null and _stage_cmp(phase, stage) > 0:
			# 航行版：航程中途已触发后续步骤的入口、阶段超前；后续步骤由 _already_done 判定跳过。
			_action({"op": "stage_ahead", "expected": stage, "phase": phase})
			return true
		return _fail_bool("步骤后阶段不符：期望 %s，实际 %s" % [stage, phase])
	return status != "failed"


## 航行版非海战步要离开所在港（出海、登陆、去别的港）：途中可能遇上随机舰队，玩家会先存档。
func _sortie(step: Dictionary) -> bool:
	var here: int = session.ctx.state.world.current_port_id
	if _growth != null or here < 0:
		return false
	var kind: String = step.get("at", "")
	return kind in ["sea", "land"] or (kind in ["town", "visit"] and step.get("port", -1) != here)


## 剧情海战打完而本步阶段没推进到 stage_after（如目标带撤退令逃脱，剧情要求击溃它）：玩家会读战前存档再打一次
## （卡塔丽娜第 34 步：SNR2:1D15 只在佩罗已无舰队 raw_fleet_index==255 时推进到 6.0，结果码 2 敌旗舰撤退则不推进）。
func _stage_short(step: Dictionary) -> bool:
	var stage: String = step.get("stage_after", "")
	if stage.is_empty() or status == "failed":
		return false
	return _stage_cmp(_phase_text(session.ctx.state.story.personal_phase), stage) < 0


## 剧情海战步打完而剧情没推进：阶段没到 stage_after 返回 "stage_short"；场景最后一步的海战打完没出结局
## （终局目标带撤退令逃脱，结局要击溃它；卡塔丽娜第 49 步对 61 号）返回 "ending_short"；都不是返回 ""。
func _battle_short(step: Dictionary, result: FlowResult, last: bool) -> String:
	if step.get("at", "") != "battle" or status == "failed":
		return ""
	if _stage_short(step):
		return "stage_short"
	var ended: bool = (
		result.kind == FlowResult.Kind.GAME_OVER and result.data.get("reason", "") == "ending"
	)
	if last and not ended:
		return "ending_short"
	return ""


## 本步 expect 的入口是否都已在 before 之后出现。
func _expected_seen(step: Dictionary, before: int) -> bool:
	var started: Array[String] = []
	for row: Dictionary in events.slice(before):
		if row["op"] == "event":
			started.append(row["entry"])
	for expected: String in step.get("expect", []):
		if not started.has(expected):
			return false
	return true


## 甲′：推进器驶近目标、在港内准备出港拦截时调用：施加推迟的整备构造，再重写战前存档。
func _battle_prep(distance: int, reach: int) -> bool:
	for change: Dictionary in _deferred_prep:
		if not _construct(change):
			return false
	_voyage.keep_crew = true  # 整备补满的船员出港时不再解雇
	_battle_checkpoint()
	_prep_mark = ""
	if _battle_saved == OK:
		_prep_mark = _save_mark(session.save_store.load(BATTLE_SLOT))
	_action(
		{
			"op": "battle_prep_at",
			"dist": distance,
			"reach": reach,
			"saved": _battle_saved == OK,
			"crews": RouteSeaChart.crews(session.ctx)
		}
	)
	return true


## 重打用的步骤：读回的是整备档时，全部构造（加船、雇人、资金、主角属性、整备）都已在档里，不再施加；
## 整备前就失败（读回步首档）的照原步骤重来。
func _retry_step(step: Dictionary) -> Dictionary:
	if not _from_prep_save:
		return step
	var again: Dictionary = step.duplicate(true)
	again["construct"] = []
	return again


## 存档标识：存档时间（秒）＋游戏日历。用来认出“读回的是不是整备后重写的那份档”。
static func _save_mark(loaded: SaveLoadResult) -> String:
	if loaded == null or loaded.error != OK or loaded.data == null or loaded.state == null:
		return ""
	return "%d %s" % [loaded.data.saved_at_unix, JSON.stringify(loaded.state.calendar.to_dict())]


## 剧情海战前存档（海战步骤前调用；不在港内时存不了，不重试）。
func _battle_checkpoint() -> void:
	_battle_saved = SaveEntryFlow.write(session, BATTLE_SLOT, &"manual", &"port")
	_battle_problems = problems.size()


## 读回海战前存档，按已重打次数多等几天（第 n 次等 n 天：每次都等一天的话，读回的是同一份存档，
## 几次重打从同一天、同一随机状态出港，结果完全一样）；读档失败返回 false。
func _battle_restore() -> bool:
	if _battle_saved != OK:
		return false
	var loaded: SaveLoadResult = session.save_store.load(BATTLE_SLOT)
	_from_prep_save = not _prep_mark.is_empty() and _save_mark(loaded) == _prep_mark
	_fleet_suspend = true
	if not SaveEntryFlow.adopt_loaded(session, loaded):
		_fleet_suspend = false
		return false
	_fleet_baseline()
	_voyage.failure = ""
	status = "running"
	var dropped: Array[String] = problems.slice(_battle_problems)
	problems.resize(_battle_problems)
	_action({"op": "battle_reloaded", "dropped": dropped})
	var waited: FlowResult = await _wait(CalendarRules.TICKS_PER_DAY * _battle_tries)
	return waited.kind == FlowResult.Kind.OK


## 航行版：本步阶段已达到、期望入口都在上一个实际执行步骤之后出现过，即本步已由前步航程完成。
## 无入口的海战步：开始时阶段已达到 stage_after 就算完成（剧情已由前步推进，目标舰队常被剧情撤下或改派到远港，
## 玩家不会再去找它打；若昂第 46、60 步）；不再要求上一步与本步目标交过战。
func _already_done(step: Dictionary) -> bool:
	var stage: String = step.get("stage_after", "")
	var expected: Array = step.get("expect", [])
	var phase: String = _phase_text(session.ctx.state.story.personal_phase)
	if stage.is_empty() or _stage_cmp(phase, stage) < 0:
		return false
	if expected.is_empty():
		if step.get("at", "") == "battle":
			return true
		# 没有登记入口的其他步：上一个实际执行步骤里已与本步目标舰队交过战。
		var slot: int = step.get("fleet_slot", -1)
		for row: Dictionary in battles:
			if slot >= 0 and row.get("step", -1) == _last_run_step and row["fleet_slot"] == slot:
				return true
		return false
	var seen: Array[String] = []
	for row: Dictionary in events.slice(_last_run_mark):
		if row["op"] == "event":
			seen.append(row["entry"])
	for entry: String in expected:
		if not seen.has(entry):
			return false
	return true


## 阶段文本“章.节”按数值比较（4.10 > 4.8）。
static func _stage_cmp(a: String, b: String) -> int:
	for index: int in 2:
		var left: int = a.get_slice(".", index).to_int()
		var right: int = b.get_slice(".", index).to_int()
		if left != right:
			return 1 if left > right else -1
	return 0


func _autopilot(spec: BattleInputSpec) -> void:
	var combat: CombatService = session.ctx.services.combat as CombatService
	var unit: BattleUnit = combat.get_battle_unit(spec.unit_uid)
	var battle: BattleState = combat.get_battle_state()
	if unit == null or battle == null:
		problems.append("自动驾驶取不到旗舰")
		return
	var proxy: BattleSession = BattleSession.new(session.ctx, battle)
	await AiTurnFlow.run(proxy, unit)
	if proxy.result.kind != FlowResult.Kind.OK:
		problems.append("自动驾驶回合异常：%d" % proxy.result.kind)


## 撤退：按移动规则（MovePlan，与玩家移动同一规则）贪心选择离战场边缘最近的一格，
## 到边缘后选“撤退”。只产生玩家可下的命令，不改战斗状态。
func _retreat_input(spec: BattleInputSpec) -> BattleCommand:
	var command: BattleCommand = BattleCommand.new()
	var combat: CombatService = session.ctx.services.combat as CombatService
	var unit: BattleUnit = combat.get_battle_unit(spec.unit_uid)
	var battle: BattleState = combat.get_battle_state()
	if unit == null or battle == null:
		command.cancelled = true
		return command
	match spec.id:
		&"combat.command":
			if spec.options.size() > 7 and spec.options[7].enabled:
				command.action = &"retreat"
				return command
			var stats: CombatStats = CombatStats.for_captain(session.ctx.state, unit.captain_id)
			var plan: MovePlan = MovePlan.new(
				unit, battle.map, battle.wind_strength, battle.wind_direction, stats
			)
			_retreat_steps = []
			while not CombatGeometry.edge(plan.point):
				var best: int = -1
				var best_gap: int = _edge_gap(plan.point)
				for turn: int in [0, 5, 1]:
					var heading: int = (plan.direction + turn) % 6
					var next: Vector2i = CombatGeometry.neighbor(plan.point, heading)
					if CombatGeometry.inside(next) and _edge_gap(next) < best_gap:
						best_gap = _edge_gap(next)
						best = heading
				if best < 0 or not plan.append(best):
					break
				_retreat_steps.append(best)
			command.action = &"move"
		&"combat.move":
			if _retreat_steps.is_empty():
				command.action = &"commit"
			else:
				command.action = &"step"
				command.value = _retreat_steps.pop_front()
		&"combat.turn":
			var choice: int = spec.options[0].value
			var gap: int = 255
			for option: MenuOption in spec.options:
				var ahead: int = _edge_gap(CombatGeometry.neighbor(unit.position, option.value))
				if ahead < gap:
					gap = ahead
					choice = option.value
			command.value = choice
		_:
			command.cancelled = true
	return command


static func _edge_gap(point: Vector2i) -> int:
	return mini(mini(point.x, 51 - point.x), mini(point.y, 47 - point.y))


func _event(event: GameEvent) -> void:
	if _voyage != null:
		var payload: String = JSON.stringify(event.data)
		_recent_events.append("%s %s" % [event.type, payload.left(160)])
		if _recent_events.size() > RECENT_EVENTS:
			_recent_events.pop_front()
		_check_fleet(String(event.type))
	# combat.started 改在战前对话选定交战后才发（A2 海上 12）；开战入口是 combat.preparing。
	# 不数新加的 combat.preparing；战前逃跑、取消的场次因此不再有 combat.started 计数（摘要散列随之更新）。
	if String(event.type).begins_with("combat.") and event.type != &"combat.preparing":
		var name: String = String(event.type)
		_combat_counts[name] = _combat_counts.get(name, 0) + 1
	if _voyage != null and event.type == &"combat.preparing":
		_combat_counts = {}
		var attacker: int = event.data.get("attacker", -1)
		var defender: int = event.data.get("defender", -1)
		var slot: int = _voyage.note_battle(attacker, defender)
		var policy: Dictionary = scenario.get("policy", {})
		var fallback: String = policy.get("voyage_tactic", "retreat")
		input.tactic = _step_tactic if slot == _voyage.target_slot and slot >= 0 else fallback
		battles.append(
			{
				"step": _step,
				"fleet_slot": slot,
				"initiator":
				"player" if attacker == session.ctx.state.player_fleet().uid else "enemy",
				"tactic": input.tactic,
				"tick": session.ctx.state.calendar.tick
			}
		)
	if _voyage != null and event.type == &"combat.ended" and not battles.is_empty():
		battles[-1]["result_code"] = event.data.get("result_code", -1)
		battles[-1]["combat_events"] = _combat_counts.duplicate()
		var fought: int = battles[-1]["fleet_slot"]
		var code: int = battles[-1]["result_code"]
		_voyage.note_battle_end(fought, code)
		if _growth != null:
			# 口径 A：记下战后我方各船船员与耐久，判断能否开回港。
			battles[-1]["fleet_after"] = _growth.fleet_snapshot()
	match event.type:
		&"story.event_started":
			var entry: String = _short(str(event.data.get("entry", "")))
			input.current_entry = entry
			var state: GameState = session.ctx.state
			events.append(
				{
					"op": "event",
					"step": _step,
					"entry": entry,
					"phase": _phase_text(state.story.personal_phase),
					"public_phase": _phase_text(state.story.public_phase)
				}
			)
		&"story.event_finished":
			var kind: int = event.data.get("kind", 0)
			if kind != FlowResult.Kind.OK and kind != FlowResult.Kind.GAME_OVER:
				problems.append("入口 %s 结束于 %d" % [_short(str(event.data.get("entry"))), kind])
			input.current_entry = input.idle_entry
		&"app.ending_saved":
			_ending_saved = event.data.duplicate()
		&"app.ending_started":
			_ending_started = event.data.duplicate()
		&"story.ending":
			_action({"op": "story_ending", "kind": event.data.get("kind")})


## 船队数量变化日志（主导 12-08 第四轮）：每次玩家舰队船数变化记日期、位置、增减的船与前后数，
## 附最近的事件与文字键（原因只按其中的事件归类，不猜）。读档后重定基线，不算变化。
func _check_fleet(where: String) -> void:
	if _fleet_suspend or session == null or session.ctx == null or session.ctx.state == null:
		return
	var state: GameState = session.ctx.state
	var fleet: Fleet = state.player_fleet()
	if fleet == null:
		return
	var uids: Array[int] = []
	for desc: FleetShip in fleet.ships:
		uids.append(desc.ship_uid)
	if not _fleet_known:
		_fleet_known = true
		_fleet_uids = uids
		return
	if uids == _fleet_uids:
		if where == "sea":
			_fleet_crews = RouteSeaChart.crews(session.ctx)
		return
	var lost: Array[int] = []
	for uid: int in _fleet_uids:
		if not uids.has(uid):
			lost.append(uid)
	var gained: Array[int] = []
	for uid: int in uids:
		if not _fleet_uids.has(uid):
			gained.append(uid)
	var position: Vector2i = NpcRules.position(fleet)
	_action(
		{
			"op": "fleet_size",
			"from": _fleet_uids.size(),
			"to": uids.size(),
			"lost": lost,
			"gained": gained,
			"cause": _fleet_cause(),
			"where": where,
			"calendar": state.calendar.to_dict(),
			"days_at_sea": state.party.days_at_sea,
			"pos": [position.x, position.y],
			"port": state.world.current_port_id,
			"supply_days": HarborRules.departure(state).days,
			"crews_before": _fleet_crews,
			"crews_after": RouteSeaChart.crews(session.ctx),
			"events": _recent_events.duplicate(),
			"texts": input.recent_texts.duplicate()
		}
	)
	_fleet_uids = uids
	_fleet_crews = RouteSeaChart.crews(session.ctx)


## 只按最近事件归类：有沉没、释放、拆解、出售事件就记其类型，否则 unknown。
func _fleet_cause() -> String:
	for index: int in range(_recent_events.size() - 1, -1, -1):
		var line: String = _recent_events[index]
		for kind: String in [
			"combat.ship_sunk",
			"fleet.ship_released",
			"fleet.ship_scrapped",
			"fleet.ship_reserved",
			"shipyard.ship_sold",
			"fleet.ship_acquired",
			"shipyard.ship_acquired"
		]:
			if line.begins_with(kind + " "):
				return kind
	return "unknown"


func _fleet_baseline() -> void:
	_fleet_suspend = false
	_fleet_known = false
	_check_fleet("baseline")


## 航行版专有摘要字段：只在航行版加，非航行版 route_* 摘要保持原样（散列冻结在场景 expect.digest 里；
## l2-full1 六条 route_* 因无条件加 unknown_prompts 而散列不符）。
static func add_voyage_fields(result: Dictionary, voyage: bool, prompts: Dictionary) -> void:
	if voyage:
		result["unknown_prompts"] = prompts


func _action(row: Dictionary) -> void:
	row["step"] = _step
	actions.append(row)
	if _growth != null and row.get("op", "") != "advance_calendar":
		# 口径 A 一条要跑几小时：动作随跑随打，卡住时不必等摘要。
		print("SCENARIO_ROUTE_ACTION " + JSON.stringify(row))


static func _short(identifier: String) -> String:
	# dos-zh:SNR1.DAT:event:000009B9 → SNR1:000009B9
	var parts: PackedStringArray = identifier.split(":")
	if parts.size() < 4:
		return identifier
	return parts[1].get_slice(".", 0) + ":" + parts[3]


static func _phase_text(phase: int) -> String:
	return "%d.%d" % [phase & 255, phase >> 8]


func _fail(message: String) -> int:
	if status != "failed":
		problems.append("步骤 %d：%s" % [_step, message])
	status = "failed"
	return 1


func _fail_bool(message: String) -> bool:
	_fail(message)
	return false
