# gdlint: disable=max-file-lines
# 验收：ACC-M09-VM（航行自然通关：港口之间走真实航海流程）#322 第 9 项口径 B（主导 2026-10-20）：路线推进器在 travel = "sail" 时不传送，
# 而是像玩家一样经港务所补给、确认出港，在海上用原版“自动到港”（副官需会测量）或
# 锚泊等候，由 VoyageFlow 推进海上日、遭遇、天气与补给消耗，靠港后才进建筑。这里只回答规则提出的问题（菜单、数量、海上指令），不写状态、不抽随机。
class_name RouteVoyage
extends RefCounted

enum Mode { IDLE, PORT, LINGER, INTERCEPT, LAND }

## 补给目标天数：食水各补到 TARGET_DAYS × 船员；货舱放不下时按 HarborSupplyFlow 给的上限截断。
const TARGET_DAYS: int = 60
## 单次航行的海上指令上限（防死循环）；超出即判路线失败。
const MAX_SEA_INPUTS: int = 20000
## 自动到港菜单连续多少次没能接上自动航行即放弃（副官不会测量等）。
const MAX_AUTO_ATTEMPTS: int = 3
## 香油（原版物品 42 号）：暴风开始（提示 352，发言人“另一口吻”时为 353）后经海上菜单“道具”使用。
const BALM_ITEM: String = "original:item:42"
const STORM_BEGIN: Array[int] = [352, 353]
const SEA_MENU_ITEMS: int = 4
const ITEM_USE: int = 1
## 分段航行：每段按“食水可撑天数 − RESUPPLY_MARGIN”× 航速估算可达航程。
const RESUPPLY_MARGIN: int = 2
## 饿死防线的航程余量（主导 12-08）：实际航段天数比规划（剩余航程 ÷ 实测航速）长。l2-jia10、l2-jia11 六条
## 场景 144 段直达航段的实际/规划比：中位 0.77、P90 1.29、P95 1.64、最大 6.31；按 P95 向上取 5/3。
const SUPPLY_SLACK_NUM: int = 5
const SUPPLY_SLACK_DEN: int = 3
## 拦截日志（只记不改行为）：海上每隔这么多天记一次目标与补给状况。
const CHASE_LOG_DAYS: int = 5
## 尚无实测时的航速估计（格/日）；只用于挑补给港，不影响航行。
const DEFAULT_PACE: int = 10
## 中途港至少要让剩余航程缩短这么多格才算推进。
const MIN_PROGRESS: int = 24
## 船员不足最低船员数时在港内最多等几天招募。
const CREW_WAIT_DAYS: int = 10
## 拦截目标还没出海（停在港内、尚未出动）时在港内逐日等它出海，最多等这么多天。
const TARGET_WAIT_DAYS: int = 90
## 挑补给港时允许的绕路比例（1/DETOUR_DIVISOR）。
const DETOUR_DIVISOR: int = 5
## 拦截或登陆目标离出发港航程超过此值时，先分段航行到离目标最近的港口。
const APPROACH_DISTANCE: int = 150
## prep_gap 的距离哨兵：目标正在追主角（它会自己来）。-1 表示目标不在海上。
const PURSUING: int = -2
## 遭遇非目标舰队撤退脱身后，回最近的港口躲避，在港内等这么多天再出港。
const EVADE_DAYS: int = 7
## 海战结果：玩家旗舰撤退脱离（ResultRules.check：5 − 2，旗舰带撤退令 0x40）。
const RESULT_PLAYER_RETREATED: int = 3
const RESULT_SUNSET: int = 1  # 日落收兵（BattleRoundFlow tick >= 63），未分胜负
## 手动航行时连续这么多个海上步船位都没变，视为靠不上该港，改挑别的港。逆风时最低航速 2（MoveRules 按 60 进位）约 30 步才挪一格，阈值取 5 格的量。
const STUCK_INPUTS: int = 150
## 同一格同一方向连续手动开这么多步都没挪动，才记为此方向走不动（MoveRules 按 60 进位，最低航速 2 时一格要 30 步）。
const MOVE_TRIES: int = 60
## 拦截目标一步内挪动超过这么多格：不是航行，是被剧情改派到港口直接摆放（StoryFleetOrder 中文38B21／NpcPortFlow.arrival）。
const RELOCATE_CELLS: int = 3
## VoyageControl.anomaly：2 为无风。
const ANOMALY_CALM: int = 2
## 拦截时目标舰队移动超过这么多格才重建海上距离场。
const FIELD_REBUILD: int = 8

var ctx_provider: Callable
## 本次出港的补给目标天数；口径 A 贸易航段只补够本段航程（RouteGrowth），其余时候为 TARGET_DAYS。
var supply_days: int = TARGET_DAYS
## 推进器注入：记摘要动作、判失败、等建筑开门。
var action: Callable
var fail: Callable
var visit: Callable
var wait: Callable
## 每个海上指令前调用一次（推进器注入：船队数量变化日志）。
var tick: Callable
## 本步剧情阶段已推进到步骤要求（推进器注入；拦截途中别的海战后剧情钩子推进了阶段即算本步完成）。
var stage_reached: Callable
## 甲′：驶近目标、在港内准备出港拦截时调用（参数：与目标的估算航程、触发原因），施加推迟的整备并重写战前存档。
var battle_prep: Callable
var mode: Mode = Mode.IDLE
var target_port: int = -1
var linger_days: int = 0
var inputs: int = 0
var auto_attempts: int = 0
var failure: String = ""
## 拦截：目标舰队槽、交战后前往的港口、目标是否已交战、本次航行中的全部遭遇。
var target_slot: int = -1
var attack: bool = false
var after_port: int = -1
var target_fought: bool = false
var keep_crew: bool = false  # 本步有海战（海战步或舰队整备构造）：整备补满的船员不解雇
var encounters: Array[Dictionary] = []
## 登陆：海上站位与要选的陆地格；登陆后前往 after_port。
var land_stand: Vector2i = Vector2i(-1, -1)
var land_point: Vector2i = Vector2i(-1, -1)
var landed: bool = false
## 本次出港补给的作答记录（进入路线摘要）。
var supplies: Array[Dictionary] = []
## 本次招募的作答记录（进入路线摘要）。
var recruits: Array[Dictionary] = []
## 拦截目标正追击主角：不去追，出港抛锚等它来。
var _awaiting: bool = false
var _pursuer_at: Vector2i = Vector2i(-1, -1)
var _pursuer_day: int = 0
## 驶近（非等候）拦截时上一步看到的目标位置，用来认出目标被剧情直接摆到远处港口。
var _chase_seen: Vector2i = Vector2i(-1, -1)
## 拦截目标连续不在海上的海上步数（每步一 tick）。
var _missing_inputs: int = 0
## 饿死防线每天只算一次（找最近港要遍历全部港口的海路图航程）：当天的结果与最近港。
var _starve_day: int = -1
var _starve_hit: bool = false
var _starve_port: int = -1
## 拦截追击途中改道补给：补给后接着拦截（不是“等候”，不置 _awaiting）。
var _resume_intercept: bool = false
var _chase_log_day: int = -1
var _supplying: bool = false
## 出港前在酒馆招募水手：酒馆菜单选“招募水手”(0)，人数取上限，再逐船分配到满员。
var _recruiting: bool = false
var _dismissing: bool = false
## 酒馆正在分配船员的船。
var _crew_ship_uid: int = -1
## 本次招到、尚未分配的水手数。
var _crew_pool: int = 0
## 出港前在造船厂修理受损的船：造船厂菜单选“修理”(2)，逐艘修到满。
var _repairing: bool = false
var _shipyard_queue: Array[int] = []
var _pub_queue: Array[int] = []
## 出港时港务所菜单依次选“补给”(1)、“出港”(0)。
var _harbor_queue: Array[int] = []
var _cells_done: Dictionary = {}
var _menu_pending: bool = false
## 已接上自动到港的港口；目标改变时要重新经海上菜单选择。
var _armed_port: int = -1
## 海上菜单“自动”连试 MAX_AUTO_ATTEMPTS 次仍接不上的港口，改为手动驶去。
var _auto_unavailable: Dictionary = {}
## 实测有效航速：每段按计划靠港时，累计该段在终点距离场里缩短的航程与实际航行日。只算朝目标的推进（逆风之字、绕暴风都摊进天数里），不算船实际挪动的格数。
var _paced_distance: int = 0
var _paced_days: int = 0
## 当前这段计划缩短的航程与出发时的航行日；改港补给后作废（记 0）。
var _leg_distance: int = 0
## 刚离开的港口：分段规划不再选它（它的靠港格可能比船位略近，会原地打转）。
var _departed_port: int = -1
## 暴风开始公告后待处理；_balm_phase：0 无，1 待开海上菜单，2 待选道具，3 已选使用，4 已用待退出。
var _storm_seen: bool = false
var _balm_phase: int = 0
## 本次拦截已做过海战前整备（甲′）。
var _prepped: bool = false
## 追不上判定（主导 12-08 定乙）：补给改港记为（出港港, 改去的港）；最近两次正好是同一对港口来回
## （A→B 之后 B→A），说明在补给航程内到不了目标，记 target_out_of_range。
var _bounces: Array[Vector2i] = []
var _out_of_range: bool = false
## 拦截途中（含先分段驶近）才在港内等目标回到航程内；普通去港追不上直接判失败。
var _chasing_slot: int = -1
## 最近一次规划航段时食水可达的格数（港内等目标时据此判断目标是否回到航程内）。
var _last_reach: int = 0
var _leg_start_day: int = 0
var _leg_start_remaining: int = 0
## 撤退脱身后待躲避；躲避港（到港后先等 EVADE_DAYS 天）。
var _evade: bool = false
var _evade_port: int = -1
## 食水告急、正改去最近港口补给。
var _resupplying: bool = false
## 靠不上的港口（手动选点卡住）；分段规划时跳过。
var _refused: Dictionary = {}
var _stuck: int = 0
var _stuck_pos: Vector2i = Vector2i(-1, -1)
## 手动开船的方向（MoveRules 方向表：0 北，顺时针到 7 西北）。
var _move_heading: int = 0
## 手动航行用的海上距离场（首次用到时按世界地图建可通行表）。
var _sea: SeaDistance = null
var _final_sea: SeaDistance = null
## 实测走不动的手动方向（格 → 方向列表），以及上一次手动开船的格与方向。
var _blocked_moves: Dictionary = {}
var _last_move_cell: Vector2i = Vector2i(-1, -1)
var _last_move_heading: int = -1
var _move_tries: int = 0


func _ctx() -> FlowContext:
	return ctx_provider.call()


## 港务所补给：逐格选择水、粮食，每格只买一次；全部买过后取消离开补给网格。
func _begin_supply() -> void:
	_supplying = true
	_cells_done = {}
	supplies = []
	_harbor_queue = [1, 0]


func _end_supply() -> void:
	_supplying = false
	_harbor_queue = []


func answers_menu(menu: MenuSpec) -> bool:
	if menu.id in [&"facility.pub", &"pub.crew.ship", CrewAssignSpec.MENU]:
		return _recruiting
	if menu.id in [&"facility.shipyard", &"shipyard.repair.ship"]:
		return _repairing
	if menu.id in [&"harbor.supply", &"facility.harbor"]:
		return _supplying
	if menu.id in [&"sea.29", &"sea.46", &"voyage.auto_port", &"item.pick", &"item.action"]:
		# 道具表与使用菜单只在用香油时出现（_balm_menu）。
		return mode != Mode.IDLE or _balm_phase > 0
	if menu.id in [&"sea.menu28", &"sea.attack.target"]:
		return mode == Mode.INTERCEPT and attack
	return false


func choose(menu: MenuSpec) -> int:
	var queue: Array[int] = []
	match menu.id:
		&"facility.pub":
			queue = _pub_queue
		&"facility.harbor":
			queue = _harbor_queue
		&"pub.crew.ship":
			return _crew_ship(menu)
		&"pub.crew.assign":
			# DEC-CREW-ASSIGN-SCREEN：分配画面直接答总人数，与原先输数同一算法。
			var assign: CrewAssignSpec = menu as CrewAssignSpec
			return number(assign.prompt, assign.maximum)
		&"facility.shipyard":
			queue = _shipyard_queue
		&"shipyard.repair.ship":
			return _repair_ship(menu)
		&"harbor.supply":
			return _supply_cell(menu)
		&"sea.29", &"sea.46":
			# 中文6项海上菜单第0项“自动”；用香油时由 _balm_menu 答“道具”。
			queue = [0]
			if _balm_phase > 0:
				queue = [_balm_menu(menu)]
		&"item.pick", &"item.action":
			queue = [_balm_menu(menu)]
		&"voyage.auto_port":
			_armed_port = target_port
			return target_port
		&"sea.menu28", &"sea.attack.target":
			queue = [RouteSeaChart.attack_choice(menu.id, _ctx().state, _target_fleet(_ctx()))]
	return queue.pop_front() if not queue.is_empty() else -1


## 第一艘未满员、本次还没分配过的现役船；每艘只分配一次，剩余人数按原版确认后退款。
func _crew_ship(menu: MenuSpec) -> int:
	var ctx: FlowContext = _ctx()
	for option: MenuOption in menu.options:
		var ship: Ship = ctx.state.ship(option.value)
		var desc: FleetShip = ctx.services.fleet.descriptor(option.value)
		if _cells_done.has(option.value) or ship == null or desc == null:
			continue
		var target: int = RouteSeaChart.crew_target(ctx, option.value)
		if desc.crew != target and (desc.crew > target) == _dismissing:
			_cells_done[option.value] = true
			_crew_ship_uid = option.value
			return option.value
	return -1


## 下一艘需要修理、本次还没修过的现役船。
func _repair_ship(menu: MenuSpec) -> int:
	for option: MenuOption in menu.options:
		if (
			not _cells_done.has(option.value)
			and RouteSeaChart.repair_cost(_ctx(), option.value) > 0
		):
			_cells_done[option.value] = true
			return option.value
	return -1


## 船体受损时先去造船厂修理（暴风会把耐久打到 0，旗舰沉没即游戏结束，WorldWeatherFlow 0x18）。只在普通港（有造船厂）且现金够付时修。
func _repair() -> FlowResult:
	var ctx: FlowContext = _ctx()
	var port: int = ctx.state.world.current_port_id
	if NationDomain.ordinal(ctx.data, port) >= NationDomain.REGULAR_PORTS:
		return FlowResult.make()
	var needed: bool = false
	for desc: FleetShip in SupplyRules.active(ctx.state):
		needed = needed or RouteSeaChart.repair_cost(ctx, desc.ship_uid) > 0
	if not needed:
		return FlowResult.make()
	_repairing = true
	_cells_done = {}
	_shipyard_queue = [2]
	var before: int = ctx.services.economy.get_money()
	var result: FlowResult = await visit.call(port, 2)
	_repairing = false
	_shipyard_queue = []
	action.call(
		{"op": "repair", "port": port, "cost": before - _ctx().services.economy.get_money()}
	)
	return result


## 下一个还没买过的水或粮食格。
func _supply_cell(menu: MenuSpec) -> int:
	for option: MenuOption in menu.options:
		if option.value < 0 or not option.enabled or _cells_done.has(option.value):
			continue
		var kind: StringName = option.label.args[1]
		if kind in [&"water", &"food"]:
			_cells_done[option.value] = true
			return option.value
	return -1


func answers_number(prompt: TextRef) -> bool:
	if _recruiting:
		return (
			prompt.id
			in [
				&"ui:facility.say.pub.recruit_ask",
				&"ui:pub.crew.total",
				&"ui:facility.say.pub.dismiss_ask"
			]
		)
	return _supplying and prompt.id == &"ui:harbor.quantity"


## 补到 supply_days 天：按该船现有船员计算所需库存，库存单位 10，向上取整；水的上限见 water_cap。
func number(prompt: TextRef, max_v: int) -> int:
	if _recruiting:
		var amount: int = max_v
		if prompt.id == &"ui:facility.say.pub.recruit_ask":
			amount = mini(max_v, RouteSeaChart.crew_shortfall(_ctx()))
			_crew_pool = amount
		elif prompt.id == &"ui:pub.crew.total" and _crew_ship_uid >= 0:
			amount = mini(max_v, _crew_allot(_ctx(), _crew_ship_uid))
		elif prompt.id == &"ui:facility.say.pub.dismiss_ask" and _crew_ship_uid >= 0:
			# 解雇问的是留下几人（#1452 起改用这个提示）：留到推进器目标；以前没认这一问，
			# 落到默认作答 0，整船船员都被解雇（joao 第 61 步 9 艘船 350→0）。
			amount = clampi(RouteSeaChart.crew_target(_ctx(), _crew_ship_uid), 0, max_v)
		recruits.append({"prompt": String(prompt.id), "value": amount})
		return amount
	var ctx: FlowContext = _ctx()
	var uid: int = prompt.args[0]
	var kind: StringName = prompt.args[1]
	var crew: int = 0
	for desc: FleetShip in ctx.state.player_fleet().ships:
		if desc.ship_uid == uid:
			crew = desc.crew
	var inventory: ShipInventory = ShipRules.inventory(ctx.state, uid)
	var stock: int = inventory.get(kind) if inventory != null else 0
	var need: int = maxi(0, supply_days * crew - stock)
	var units: int = IntOps.div_trunc(need + HarborRules.unit(kind) - 1, HarborRules.unit(kind))
	var cap: int = max_v
	if kind == &"water":
		cap = mini(max_v, RouteSeaChart.water_cap(ctx, uid, inventory))
	var amount: int = clampi(units, 0, cap)
	supplies.append({"ship_uid": uid, "kind": String(kind), "units": amount, "stock": stock})
	return amount


## 海上指令：去港口先接上自动到港，之后不输入（原版无键照常航行）；锚泊等满日数再去目标港。
func sea_command() -> SeaCommand:
	inputs += 1
	if tick.is_valid():
		tick.call("sea")
	var command: SeaCommand = SeaCommand.new()
	if _storm_seen and _balm_phase == 0:
		_storm_seen = false
		var ctx: FlowContext = _ctx()
		var decision: StringName = balm_decision(ctx.state.voyage.anomaly, _balm_count(ctx))
		if decision == &"use":
			_balm_phase = 1
			command.action = &"menu"
			return command
		if decision == &"none":
			_storm_log("storm_no_balm")
	var chosen: StringName = _next_action(_ctx())
	if chosen == &"":
		command.cancelled = true
	else:
		command.action = chosen
		if chosen == &"move":
			command.value = _move_heading
	return command


## 空字符串表示本步不输入（原版无键时照常航行一步）。
func _next_action(ctx: FlowContext) -> StringName:
	if inputs > MAX_SEA_INPUTS:
		failure = "单次航行海上指令超过 %d 次" % MAX_SEA_INPUTS
		return &""
	var control: VoyageControl = ctx.state.voyage
	if _evade:
		_evade = false
		if mode == Mode.PORT:
			_evade_port = _nearest_port(ctx)
			target_port = _evade_port
			action.call({"op": "evade", "port": _evade_port})
	if mode == Mode.INTERCEPT and _awaiting and not attack:
		var pursuer: Fleet = _target_fleet(ctx)
		if pursuer != null and not RouteSeaChart.pursuing_hero(ctx, pursuer):
			_pursuer_gave_up(pursuer)
	if (
		mode == Mode.INTERCEPT
		and not _awaiting
		and not target_fought
		and stage_reached.is_valid()
		and stage_reached.call()
	):
		# 驶近拦截途中剧情阶段已推进到本步要求（等候追击者时仍按 RC-214 看它是否放弃追击；如若昂第 60 步：与 65 号舰队海战后剧情钩子 SNR1:37B4 推进到 5.7、
		# 并由剧情把 60 号舰队撤下）：玩家不会再去找已撤下的目标，前往 after_port。
		action.call({"op": "stage_reached", "slot": target_slot})
		_awaiting = false
		mode = Mode.PORT
		target_port = _plan_leg(after_port)
	if mode == Mode.INTERCEPT and not _awaiting and not attack and not target_fought:
		var chased: Fleet = _target_fleet(ctx)
		if chased != null:
			var seen: Vector2i = NpcRules.position(chased)
			if _chase_seen.x >= 0 and _relocated(_chase_seen, seen):
				_pursuer_gave_up(chased)
			_chase_seen = seen
	if mode in [Mode.INTERCEPT, Mode.LAND]:
		var done: bool = target_fought if mode == Mode.INTERCEPT else landed
		if not done:
			return _intercept_action(ctx) if mode == Mode.INTERCEPT else _land_action(ctx)
		_awaiting = false
		mode = Mode.PORT
		target_port = _plan_leg(after_port)
	if mode == Mode.LINGER:
		if ctx.state.party.days_at_sea < linger_days:
			return &"" if control.anchored else &"stop"
		mode = Mode.PORT
		target_port = _plan_leg(after_port)
	if mode == Mode.PORT:
		_check_supplies(ctx)
		return _port_action(ctx, target_port)
	_menu_pending = false
	auto_attempts = 0
	return &""


## 已知港口且副官会测量时用“自动到港”，否则沿航路手动选点驶去（“任意点”不要求测量，见 AutoPilotFlow.qualified）。
func _port_action(ctx: FlowContext, port: int) -> StringName:
	if (
		not RouteSeaChart.known(ctx, port)
		or not AutoPilotFlow.qualified(ctx.state)
		or _auto_unavailable.has(port)
	):
		var definition: PortDef = ctx.data.port(port)
		var point: Vector2i = Vector2i(definition.world_x, definition.world_y)
		return _chart_action(ctx, point, RouteSeaChart.port_seeds(point))
	if ctx.state.voyage.auto_navigation and _armed_port == port:
		_menu_pending = false
		auto_attempts = 0
		return &""
	return _auto_action()


## 实测不足 3 个航行日时用 DEFAULT_PACE。
func _pace() -> int:
	if _paced_days < 3:
		return DEFAULT_PACE
	return maxi(1, IntOps.div_trunc(_paced_distance, _paced_days))


## 海上规划下一段：食水够到 final 就直接去，否则在可达航程内挑沿航路离 final 最近的普通港（不选补给港 100..129）。
func _plan_leg(final: int) -> int:
	var ctx: FlowContext = _ctx()
	var here: Vector2i = NpcRules.position(ctx.state.player_fleet())
	var goal: Vector2i = RouteSeaChart.port_point(ctx, final)
	var days: int = HarborRules.departure(ctx.state).days
	var reach: int = maxi(0, days - RESUPPLY_MARGIN) * _pace()
	_last_reach = maxi(_last_reach, reach)
	var final_field: SeaDistance = _final_field(ctx, final, here)
	var remaining: int = RouteSeaChart.remaining(ctx, final_field, here, goal)
	var leg: int = final
	# 现金买不起粮食时中途靠港补不上（水免费也只补水），直接驶向终点。
	if remaining > reach and ctx.services.economy.get_money() > 0:
		leg = -1
		var best: int = remaining
		for identifier: int in ctx.data.ids(&"ports"):
			if (
				NationDomain.ordinal(ctx.data, identifier) >= NationDomain.REGULAR_PORTS
				or _refused.has(identifier)
			):
				continue
			if identifier == _departed_port:
				continue
			var point: Vector2i = RouteSeaChart.port_point(ctx, identifier)
			var left: int = RouteSeaChart.port_left(final_field, point)
			if left < 0 or left + MIN_PROGRESS > remaining:
				continue
			var hop: int = maxi(RouteSeaChart.estimate(ctx, here, point), remaining - left)
			if hop > reach:
				continue
			# 不绕远：经该港的总航程不超过剩余航程的 1 + 1/DETOUR_DIVISOR 倍。
			if hop + left > remaining + IntOps.div_trunc(remaining, DETOUR_DIVISOR):
				continue
			if left < best:
				best = left
				leg = identifier
		if leg < 0:
			# 航速估计偏低（尚无实测）时可达范围内可能没有港口：退而取航程最近、能缩短剩余航程的港口。
			leg = _closest_progress_port(ctx, here, final_field, remaining)
		if leg < 0:
			# 航程估计偏保守：选不到补给港就直驶终点，途中食水告急再由 _check_supplies 改港。
			leg = final
	_leg_start_remaining = remaining
	_leg_distance = remaining
	if leg != final:
		_leg_distance = maxi(
			0,
			(
				remaining
				- maxi(0, RouteSeaChart.port_left(final_field, RouteSeaChart.port_point(ctx, leg)))
			)
		)
	_leg_start_day = ctx.state.party.days_at_sea
	action.call(
		{
			"op": "plan_leg",
			"final": final,
			"leg": leg,
			"supply_days": days,
			"pace": _pace(),
			"remaining": remaining
		}
	)
	return leg


func _closest_progress_port(
	ctx: FlowContext, here: Vector2i, final_field: SeaDistance, remaining: int
) -> int:
	var best: int = 1 << 30
	var chosen: int = -1
	for identifier: int in ctx.data.ids(&"ports"):
		if (
			NationDomain.ordinal(ctx.data, identifier) >= NationDomain.REGULAR_PORTS
			or _refused.has(identifier)
			or identifier == _departed_port
		):
			continue
		var point: Vector2i = RouteSeaChart.port_point(ctx, identifier)
		var length: int = RouteSeaChart.estimate(ctx, here, point)
		var left: int = RouteSeaChart.port_left(final_field, point)
		if length > 0 and length < best and left >= 0 and left + MIN_PROGRESS <= remaining:
			best = length
			chosen = identifier
	return chosen


func _auto_action() -> StringName:
	if _menu_pending:
		auto_attempts += 1
	if auto_attempts >= MAX_AUTO_ATTEMPTS:
		# 菜单里接不上自动到港：玩家改为手动驶去。
		_auto_unavailable[target_port] = true
		action.call({"op": "auto_unavailable", "port": target_port})
		_menu_pending = false
		auto_attempts = 0
		return &""
	_menu_pending = true
	return &"menu"


## 拦截：按目标舰队当前位置手动驶去（同 _chart_action），目标移动超过 FIELD_REBUILD 格重建距离场。
func _intercept_action(ctx: FlowContext) -> StringName:
	var fleet: Fleet = _target_fleet(ctx)
	if (
		ctx.state.party.days_at_sea != _chase_log_day
		and ctx.state.party.days_at_sea % CHASE_LOG_DAYS == 0
	):
		_chase_log_day = ctx.state.party.days_at_sea
		_chase_status(ctx, "day")
	# 港外等目标也不许等到 days_left 0：到饿死防线就进港等（l2-jia11 catalina 第 2、3 次 days_left 0 才回港）。
	var low: bool = HarborRules.departure(ctx.state).days <= RESUPPLY_MARGIN + 1 or _starving(ctx)
	if fleet == null:
		return _wait_missing(ctx, low)
	_missing_inputs = 0
	var goal: Vector2i = NpcRules.position(fleet)
	var pursued: bool = _awaiting and RouteSeaChart.pursuing_hero(ctx, fleet)
	var order: StringName = RouteSeaChart.attack_action(ctx, fleet) if attack else &""
	if order == &"command":
		return order
	# 目标已在攻击候选内、只是入夜或过了时刻不能开战：原地等次日开战，食水只剩 1 天才回港补给
	# （按 RESUPPLY_MARGIN 回港会错过目标：奥托第 25 步入夜时剩 3 天，回港后再遇 60 号舰队打输）。
	var waiting: bool = attack and RouteSeaChart.attack_index(ctx.state, fleet) >= 0
	if waiting and HarborRules.departure(ctx.state).days > 1:
		return order
	var here: Vector2i = NpcRules.position(ctx.state.player_fleet())
	var seeds: Array[Vector2i] = RouteSeaChart.attack_seeds(ctx, goal, attack)
	var near: bool = RouteSeaChart.beside(ctx, here, goal, attack)
	# 等候（追击者来袭、目标停在港内或入夜）时食水只剩 RESUPPLY_MARGIN + 1 天：先回最近港补给，
	# _awaiting 让 _run_until 补给后出港接着拦截（小船满载只够约 5 天，门槛高会刚出港就回港）。
	var holding: bool = pursued or near or waiting
	if low and (holding or ctx.services.economy.get_money() > 0):
		# 等候时回港补给后出来接着等；追击途中到了饿死防线，补给后接着拦截。
		if holding:
			_resupply_to_wait(ctx, str(goal))
		else:
			_resupply_for_chase(ctx)
		return &""
	if pursued:
		# 目标正追击主角（NpcReactionRules.pursuit）：港外抛锚等它来；它停住满一天（被陆地挡住等）就驶近。
		var day: int = ctx.state.party.days_at_sea
		if goal != _pursuer_at or day < _pursuer_day:
			_pursuer_at = goal
			_pursuer_day = day
		# 停住满一天的追击者：驶上它所在格（追击遭遇按同格判定，NpcRules.encounter_target）。
		near = day - _pursuer_day < 1 or here == goal
		seeds = [goal]
	if near or (not pursued and not attack and _field_for(ctx, goal, here, seeds).value(here) == 0):
		# 已到目标身边或距离场终点（目标在附近来回、仍在港内）：抛锚等它来袭或出港，遭遇由 NpcFlow 判定。
		return &"" if ctx.state.voyage.anchored else &"stop"
	return _chart_action(ctx, goal, seeds)


## 目标刚进港（不在海上）：玩家在港外抛锚等它再出港，食水见底先回港补给再出来等；等满 TARGET_WAIT_DAYS 天仍不出海才算失败
## （RC-474 修复后若昂第 60 步早到 18 天，60 号舰队在主角离开 56 号港时进港）。
func _wait_missing(ctx: FlowContext, low: bool) -> StringName:
	_missing_inputs += 1
	if _missing_inputs > TARGET_WAIT_DAYS * CalendarRules.TICKS_PER_DAY:
		failure = "拦截目标舰队 %d 不在海上（已等 %d 天）" % [target_slot, TARGET_WAIT_DAYS]
		return &""
	if low:
		_resupply_to_wait(ctx, "in_port")
		return &""
	return &"" if ctx.state.voyage.anchored else &"stop"


## 等候拦截目标时食水见底：回最近港补给，_awaiting 让 _run_until 补给后出港接着拦截。
func _resupply_to_wait(ctx: FlowContext, at: String) -> void:
	mode = Mode.PORT
	_awaiting = true
	_resupplying = true
	_leg_distance = 0
	target_port = _nearest_port(ctx)
	var left: int = HarborRules.departure(ctx.state).days
	action.call({"op": "resupply", "port": target_port, "days_left": left, "at": at})


## 目标在相邻两步之间挪动超过 RELOCATE_CELLS 格（东西向按 2160 绕回取近）。
func _relocated(before: Vector2i, after: Vector2i) -> bool:
	var dx: int = absi(after.x - before.x)
	dx = mini(dx, 2160 - dx)
	return maxi(dx, absi(after.y - before.y)) > RELOCATE_CELLS


## 等候的追击者不再追击主角（剧情推进后被改派回港等）：玩家不会一直等下去，回 after_port；
## 本步剧情阶段由步骤检查核对（RC-214：若昂第 46 步剧情已推进到 3.13，26 号舰队改回港后
## 停在原地，推进器在旁边等了几个月直到钱耗光）。驶近拦截时目标被剧情直接摆到远处港口同样按此处理
## （RC-474 修复后若昂第 46 步出港晚 23 天：26 号舰队在船旁被改派、摆到伊斯坦布尔，推进器一路追去，
## 26 天不靠港补给，船员耗尽 0x19）。
func _pursuer_gave_up(fleet: Fleet) -> void:
	action.call({"op": "pursuer_gave_up", "slot": target_slot, "objective": fleet.objective})
	_awaiting = false
	mode = Mode.PORT
	target_port = _plan_leg(after_port)


## 未知港口、没有测量副官或视野外的目标：玩家只能手动驶去。按海上距离场（SeaDistance，
## 8 邻、东西绕回、绕开暴风区）每个海上步用方向键（ControlRules.manual）把船头对准下降最快的
## 方向；船头没变就不输入（原版无键时照常沿船头航行）。seeds 是终点格：港口取ArrivalRules.PORT_NEIGHBORS 的靠港格，到达后发“靠港”；登陆取海上站位。
## 不用“任意点”：其自动航向在窄水道里会来回摆（MoveRules.step 只试船头与左右 45°）。
func _chart_action(ctx: FlowContext, goal: Vector2i, seeds: Array[Vector2i] = []) -> StringName:
	var here: Vector2i = NpcRules.position(ctx.state.player_fleet())
	_stuck = _stuck + 1 if here == _stuck_pos else 0
	_stuck_pos = here
	if _stuck >= STUCK_INPUTS and mode == Mode.PORT and target_port != after_port:
		_refused[target_port] = true
		# 只记不改行为：卡住时的船位、风、天气、锚泊与船员，区分“推进器找不到路”与“船真的动不了”。
		var control: VoyageControl = ctx.state.voyage
		action.call(
			{
				"op": "port_unreachable",
				"port": target_port,
				"pos": [here.x, here.y],
				"heading": ctx.state.player_fleet().heading,
				"move_heading": _move_heading,
				"wind_speed": control.wind_speed,
				"anomaly": control.anomaly,
				"anchored": control.anchored,
				"supply_days": HarborRules.departure(ctx.state).days,
				"crews": RouteSeaChart.crews(ctx),
				"blocked": _blocked_moves.get(here, [])
			}
		)
		_stuck = 0
		target_port = _plan_leg(after_port)
		return &""
	var field: SeaDistance = _field_for(ctx, goal, here, seeds)
	if field.value(here) == 0 and mode == Mode.PORT:
		return &"port_call"
	if ctx.state.voyage.anomaly == ANOMALY_CALM:
		# 无风：没有桨的船航速为 0（NpcRules.speed），等风来，不把方向记为走不动。
		_last_move_heading = -1
		return &""
	return _steer(ctx, field, goal, here, seeds)


## 按方向键对准下降方向；船头已对准、未锚泊也未自动航行时不输入（原版无键时照常沿船头航行）。
func _steer(
	ctx: FlowContext, field: SeaDistance, goal: Vector2i, here: Vector2i, seeds: Array[Vector2i]
) -> StringName:
	var heading: int = _manual_heading(ctx, goal, here, seeds)
	if heading < 0 and _blocked_moves.has(here):
		# 下降方向都试过走不动：清掉记录原地等一步再试（逆风或分数进位未满时会误判）。
		_blocked_moves.erase(here)
		return &""
	if heading < 0:
		var around: Array[int] = []
		for direction: Vector2i in SeaDistance.DIRECTIONS:
			around.append(field.value(here + direction))
		failure = (
			"海上距离场里找不到驶向目标 %s 的方向（船位 %s 值 %d，邻格 %s，走不动 %s，模式 %d）"
			% [goal, here, field.value(here), around, _blocked_moves.get(here, []), mode]
		)
		return &""
	var control: VoyageControl = ctx.state.voyage
	if (
		heading == ctx.state.player_fleet().heading
		and not control.anchored
		and not control.auto_navigation
	):
		return &""
	_move_heading = heading
	return &"move"


## 目标变动（拦截时目标舰队在移动）超过 FIELD_REBUILD 格才重建距离场。
func _field_for(
	ctx: FlowContext, goal: Vector2i, here: Vector2i, seeds: Array[Vector2i] = []
) -> SeaDistance:
	if _sea == null:
		_sea = SeaDistance.new(ctx.data.world_map())
	var stale: bool = _sea.goal != goal and _sea.value(here) == 0  # 移动目标已到旧终点
	if stale or _sea.goal.x < 0 or _gap(_sea.goal, goal) > FIELD_REBUILD or _sea.value(here) < 0:
		_sea.build(goal, here, RouteSeaChart.storm_regions(ctx), seeds)
	return _sea


## 手动方向：同一方向连续 MOVE_TRIES 步船位都没变，就把那个方向记为此格走不动（MoveRules.step 对斜向与跨区另有判定），换次优方向。
func _manual_heading(
	ctx: FlowContext, goal: Vector2i, here: Vector2i, seeds: Array[Vector2i] = []
) -> int:
	if _last_move_cell == here and _last_move_heading >= 0:
		_move_tries += 1
		if _move_tries >= MOVE_TRIES:
			var failed: Array = _blocked_moves.get(here, [])
			if not failed.has(_last_move_heading):
				failed.append(_last_move_heading)
			_blocked_moves[here] = failed
			_move_tries = 0
	else:
		_move_tries = 0
	var blocked: Array = _blocked_moves.get(here, [])
	var heading: int = RouteSeaChart.fastest_descent(
		ctx, _field_for(ctx, goal, here, seeds), here, blocked
	)
	_last_move_cell = here
	_last_move_heading = heading
	return heading


## 终点港的海上距离场（同手动航行规则），分段规划与食水告急判断用它估剩余航程；NpcGraph 航路图只作兜底。
func _final_field(ctx: FlowContext, final: int, here: Vector2i) -> SeaDistance:
	var point: Vector2i = RouteSeaChart.port_point(ctx, final)
	if _final_sea == null:
		if _sea == null:
			_sea = SeaDistance.new(ctx.data.world_map())
		_final_sea = SeaDistance.new(ctx.data.world_map(), _sea)
	if _final_sea.goal != point or _final_sea.value(here) < 0:
		_final_sea.build(
			point, here, RouteSeaChart.storm_regions(ctx), RouteSeaChart.port_seeds(point)
		)
	return _final_sea


## 驶到站位后发“登陆”；站位与陆地格由 plan_landing 按 SeaLandingFlow 的八邻格算出。
func _land_action(ctx: FlowContext) -> StringName:
	if NpcRules.position(ctx.state.player_fleet()) == land_stand:
		return &"landing"
	return _chart_action(ctx, land_stand, [land_stand])


## 宝物点 site：取 2×2 内可登陆格，站位取“陆地格 − SeaLandingFlow.OFFSETS”中可通行、离船队最近的海格。
func _plan_landing(site_id: int) -> bool:
	var ctx: FlowContext = _ctx()
	var definition: DiscoveryDef = ctx.data.discovery(site_id)
	var map: WorldMapDef = ctx.data.world_map()
	var here: Vector2i = NpcRules.position(ctx.state.player_fleet())
	var best: int = 1 << 30
	land_stand = Vector2i(-1, -1)
	for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		var point: Vector2i = Vector2i(definition.world_x, definition.world_y) + corner
		if not ArrivalRules.land_tile(map.tile(point)):
			continue
		for offset: Vector2i in SeaLandingFlow.OFFSETS:
			var stand: Vector2i = point - offset
			var gap: int = _gap(stand, here)
			if MoveRules.passable(map, stand) and gap < best:
				best = gap
				land_stand = stand
				land_point = point
	return land_stand.x >= 0


func _target_fleet(ctx: FlowContext) -> Fleet:
	for fleet: Fleet in ctx.state.fleets:
		if fleet.slot == target_slot and fleet.status_condition_0 and not fleet.ships.is_empty():
			return fleet
	return null


## 与 AutoPilotFlow.destination 相同的选点窗口原点。
func answers_pick(spec: MapPickSpec) -> bool:
	if spec.id == &"voyage.landing":
		return mode == Mode.LAND
	return mode != Mode.IDLE and spec.id == &"voyage.destination"


func pick(spec: MapPickSpec) -> int:
	if spec.id == &"voyage.landing":
		for option: MenuOption in spec.options:
			var x: int = option.label.args[0]
			var y: int = option.label.args[1]
			if Vector2i(x, y) == land_point:
				landed = true
				return option.value
		return -1
	# 手动航行不用“任意点”；自动航行到点后重开的选点一律取消（入口已置锚，下一步照常输入）。
	return -1


## 海战开始：记下对手槽号；对手是拦截目标时本次航行转为前往 after_port。
func note_battle(attacker_uid: int, defender_uid: int) -> int:
	var ctx: FlowContext = _ctx()
	var player: int = ctx.state.player_fleet().uid
	var other: int = defender_uid if attacker_uid == player else attacker_uid
	var slot: int = -1
	for fleet: Fleet in ctx.state.fleets:
		if fleet.uid == other:
			slot = fleet.slot
	encounters.append({"slot": slot, "player_attacked": attacker_uid == player})
	if slot == target_slot and slot >= 0:
		target_fought = true
		if battle_prep.is_valid() and not _prepped:
			# 推迟整备后还没整备就与目标打上：交给现有重打，单独计数，不静默。
			action.call({"op": "battle_unprepared", "slot": slot})
	return slot


## 饿死防线：剩余可航天数 ≤ 到最近可补给港的规划天数 × 5/3 ＋ RESUPPLY_MARGIN 就该改道补给。
static func must_resupply(days_left: int, port_distance: int, pace: int) -> bool:
	var planned: int = IntOps.div_trunc(maxi(0, port_distance) + pace - 1, maxi(1, pace))
	var slack: int = IntOps.div_trunc(
		planned * SUPPLY_SLACK_NUM + SUPPLY_SLACK_DEN - 1, SUPPLY_SLACK_DEN
	)
	return days_left <= slack + RESUPPLY_MARGIN


## 普通航段（非拦截追击、非港外等候）只在剩余可航天数 <= RESUPPLY_MARGIN + 3 时才查补给（jia11 原做法）。
static func leg_needs_check(days_left: int) -> bool:
	return days_left <= RESUPPLY_MARGIN + 3


## 每个航行日查一次饿死防线；当天已查过沿用结果。命中时 _starve_port 为最近可补给港。
func _starving(ctx: FlowContext) -> bool:
	var day: int = ctx.state.party.days_at_sea
	if day == _starve_day:
		return _starve_hit
	_starve_day = day
	_starve_port = _nearest_port(ctx)
	var here: Vector2i = NpcRules.position(ctx.state.player_fleet())
	var distance: int = RouteSeaChart.route_length(
		ctx, here, RouteSeaChart.port_point(ctx, _starve_port)
	)
	var days: int = HarborRules.departure(ctx.state).days
	_starve_hit = must_resupply(days, distance, _pace())
	return _starve_hit


## 拦截途中（目标在海上、正在追它）到了饿死防线：改道最近港补给，补给后接着拦截。
func _resupply_for_chase(ctx: FlowContext) -> void:
	mode = Mode.PORT
	_resume_intercept = true
	_resupplying = true
	_leg_distance = 0
	target_port = _starve_port if _starve_port >= 0 else _nearest_port(ctx)
	var left: int = HarborRules.departure(ctx.state).days
	action.call({"op": "resupply", "port": target_port, "days_left": left, "at": "chase"})


## 拦截日志：目标坐标、与我方航程、离目标最近的可招人普通港及其到目标的航程、船员与可航天数。
func _chase_status(ctx: FlowContext, why: String) -> void:
	if _chasing_slot < 0:
		return
	var fleet: Fleet = null
	for row: Fleet in ctx.state.fleets:
		if row.slot == _chasing_slot:
			fleet = row
	var here: Vector2i = NpcRules.position(ctx.state.player_fleet())
	var row: Dictionary = {
		"op": "chase_status",
		"why": why,
		"slot": _chasing_slot,
		"crews": RouteSeaChart.crews(ctx),
		"days_left": HarborRules.departure(ctx.state).days,
		"day": ctx.state.party.days_at_sea
	}
	if fleet != null and fleet.status_condition_0:
		var goal: Vector2i = NpcRules.position(fleet)
		row["target"] = [goal.x, goal.y]
		row["in_port"] = fleet.status_condition_4
		row["dist"] = RouteSeaChart.route_length(ctx, here, goal)
		var best: int = 1 << 30
		var port: int = -1
		for identifier: int in ctx.data.ids(&"ports"):
			if NationDomain.ordinal(ctx.data, identifier) >= NationDomain.REGULAR_PORTS:
				continue
			var gap: int = RouteSeaChart.route_length(
				ctx, RouteSeaChart.port_point(ctx, identifier), goal
			)
			if gap < best:
				best = gap
				port = identifier
		row["recruit_port"] = port
		row["recruit_port_dist"] = best
	action.call(row)


## 剩余食水只够 RESUPPLY_MARGIN + 3 天、目标港又不在可达范围内时，改去最近的港口补给（分段规划按海路图与直线估航程，绕开暴风区或逆风时会估短）。
func _check_supplies(ctx: FlowContext) -> void:
	var days: int = HarborRules.departure(ctx.state).days
	# 没钱买粮时靠港也补不上（同 plan_leg），只能继续驶向目标。
	# 普通航段按 jia11 原做法：剩余 <= RESUPPLY_MARGIN + 3 天才查补给（主导 12-08 收窄饿死防线，只留拦截追击与港外等候两处）。
	if not leg_needs_check(days) or _resupplying or ctx.services.economy.get_money() <= 0:
		return
	var here: Vector2i = NpcRules.position(ctx.state.player_fleet())
	var left: int = RouteSeaChart.estimate(ctx, here, RouteSeaChart.port_point(ctx, target_port))
	if target_port == after_port:
		left = RouteSeaChart.remaining(
			ctx,
			_final_field(ctx, after_port, here),
			here,
			RouteSeaChart.port_point(ctx, after_port)
		)
	if left <= days * _pace():
		return
	_account_failed_leg(ctx, here)
	_resupplying = true
	_leg_distance = 0
	_evade_port = -1
	target_port = _nearest_port(ctx)
	action.call({"op": "resupply", "port": target_port, "days_left": days})
	var bounce: Vector2i = Vector2i(_departed_port, target_port)
	if not _bounces.is_empty() and _bounces[-1] == Vector2i(bounce.y, bounce.x):
		_out_of_range = true
		action.call(
			{
				"op": "target_out_of_range",
				"slot": _chasing_slot,
				"ports": [bounce.y, bounce.x],
				"final": after_port
			}
		)
	_bounces.append(bounce)


## 这段没按计划靠港就要改港补给：把它实际缩短的剩余航程与天数也计入有效航速，否则航速只按顺利的航段算，会一直偏高，分段规划反复选够不着的港口。
func _account_failed_leg(ctx: FlowContext, here: Vector2i) -> void:
	if _leg_distance <= 0:
		return
	var days: int = ctx.state.party.days_at_sea - _leg_start_day
	var now: int = _final_field(ctx, after_port, here).value(here)
	if days <= 0 or now < 0:
		return
	_paced_distance += maxi(0, _leg_start_remaining - now)
	_paced_days += days


## 遭遇其他舰队并撤退脱身：下一个海上步改去最近的港口躲避（只在前往港口时）。
func note_battle_end(slot: int, code: int) -> void:
	if (slot != target_slot or slot < 0) and code == RESULT_PLAYER_RETREATED:
		_evade = true
	if slot == target_slot and slot >= 0 and attack and code == RESULT_SUNSET:
		# 主动开战打到日落未分胜负：目标还在，接着拦截、次日上午再打。目标停在港格上开战时，防守方旗舰
		# 可能被部署进港内水面放大成的内湖，与玩家隔开打到日落（catalina-zero-shot.md）。
		target_fought = false


## 沿海路图航程最近的普通港（不含拒绝入港的港与刚离开的港）。
func _nearest_port(ctx: FlowContext) -> int:
	return RouteSeaChart.nearest_port(ctx, _refused, _departed_port, target_port)


func _reset(next_mode: Mode, port: int, days: int = 0) -> void:
	mode = next_mode
	target_port = port
	linger_days = days
	_chase_seen = Vector2i(-1, -1)
	_missing_inputs = 0
	inputs = 0
	auto_attempts = 0
	failure = ""
	_menu_pending = false
	target_fought = false
	landed = false
	_evade = false
	_evade_port = -1
	_resupplying = false
	_stuck = 0
	_awaiting = false
	_resume_intercept = false
	_starve_day = -1
	_balm_phase = 0


## 到港口：在港时先出港，再分段航行直到靠上目标港。
func go_port(port: int) -> FlowResult:
	if _chasing_slot < 0:
		# 普通去港：上一次拦截留下的追不上标记与改港记录不带进来（12-08 catalina 第 37 步误判）。
		_bounces = []
		_out_of_range = false
	if _ctx().state.world.current_port_id == port:
		return FlowResult.make()
	if _ctx().state.world.current_port_id >= 0:
		var left: FlowResult = await _depart()
		if left.kind != FlowResult.Kind.OK:
			return left
	_reset(Mode.PORT, -1)
	after_port = port
	target_port = _plan_leg(port)
	return await _run_until(port)


## 出海第 day 天的入口：出港后锚泊等候到航行日 day，再前往 to 港（默认回出发港）。
func linger(day: int, to: int) -> FlowResult:
	if _ctx().state.world.current_port_id >= 0:
		var left: FlowResult = await _depart()
		if left.kind != FlowResult.Kind.OK:
			return left
	_reset(Mode.LINGER, -1, day)
	after_port = to
	return await _run_until(to)


## 现役船未满员时去酒馆招募（与玩家一样经酒馆剧情钩子与招募流程；当天已招过则跳过）。
func _crew_up() -> FlowResult:
	var result: FlowResult = await _recruit_once(true)
	if result.kind in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
		result = await _recruit_once()
	var waited: int = 0
	# 船员低于船型最低船员数时航速只剩 2（SpeedRules 按船员比例折减）；酒馆一次招不满，玩家会在港内等一天再招，直到够数或等满 CREW_WAIT_DAYS 天。
	while (
		result.kind in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]
		and RouteSeaChart.undermanned(_ctx())
		and waited < CREW_WAIT_DAYS
	):
		waited += 1
		var passed: FlowResult = await wait.call(CalendarRules.TICKS_PER_DAY)
		if passed.kind != FlowResult.Kind.OK:
			return passed
		action.call({"op": "crew_wait", "port": _ctx().state.world.current_port_id, "day": waited})
		result = await _recruit_once()
	return result


## dismiss：先把超过 crew_target 的船员在酒馆解雇（海战整备构造补满的船员远航时食水只够几天）。
func _recruit_once(dismiss: bool = false) -> FlowResult:
	var ctx: FlowContext = _ctx()
	var need: int = RouteSeaChart.crew_excess(ctx) if dismiss else RouteSeaChart.crew_shortfall(ctx)
	if dismiss and keep_crew:
		need = 0
	if need <= 0 or (ctx.state.daily.action_condition_1 and not dismiss):
		return FlowResult.make()
	var port: int = ctx.state.world.current_port_id
	_recruiting = true
	_dismissing = dismiss
	_cells_done = {}
	_pub_queue = [1 if dismiss else 0]
	recruits = []
	var result: FlowResult = await visit.call(port, 1)
	_recruiting = false
	_dismissing = false
	_pub_queue = []
	var op: String = "dismiss_crew" if dismiss else "recruit_crew"
	action.call(
		{
			"op": op,
			"port": port,
			"answers": recruits.duplicate(true),
			"crews": RouteSeaChart.crews(_ctx())
		}
	)
	return result


## 本船分到的总人数：招到的水手按各船（本船与其余还没分配的船）离目标的缺口比例分，最后一艘拿剩余；酒馆招不满时也不会让某艘船空着出不了港（HarborRules.departure 0x39）。
func _crew_allot(ctx: FlowContext, uid: int) -> int:
	if _dismissing:
		return RouteSeaChart.crew_target(ctx, uid)
	var desc: FleetShip = ctx.services.fleet.descriptor(uid)
	var crew: int = desc.crew if desc != null else 0
	var own: int = maxi(0, RouteSeaChart.crew_target(ctx, uid) - crew)
	var total: int = own
	for other: FleetShip in SupplyRules.active(ctx.state):
		if other.ship_uid != uid and not _cells_done.has(other.ship_uid):
			total += maxi(0, RouteSeaChart.crew_target(ctx, other.ship_uid) - other.crew)
	var give: int = own if total == own else IntOps.div_trunc(_crew_pool * own, maxi(1, total))
	give = clampi(give, 0, _crew_pool)
	_crew_pool -= give
	return crew + give


## 港务所出港：同 PortFlow.visit 先跑剧情钩子，再进港务所补给、确认出港（HarborSailFlow 调 VoyageService.depart）。
func _depart() -> FlowResult:
	var ctx: FlowContext = _ctx()
	var port: int = ctx.state.world.current_port_id
	_departed_port = port
	_starve_day = -1  # 出港后航行日从 0 重计，前一段的当天结果不能沿用
	var repaired: FlowResult = await _repair()
	if repaired.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
		return repaired
	var crewed: FlowResult = await _crew_up()
	if crewed.kind not in [FlowResult.Kind.OK, FlowResult.Kind.CANCELLED]:
		return crewed
	_begin_supply()
	var result: FlowResult = await visit.call(port, 3)
	_end_supply()
	action.call(
		{
			"op": "depart",
			"port": port,
			"supplies": supplies.duplicate(true),
			"money": ctx.services.economy.get_money(),
			"hulls": RouteSeaChart.hulls(_ctx()),
			"crews": RouteSeaChart.crews(_ctx()),
			"calendar": _ctx().state.calendar.to_dict()
		}
	)
	if result.kind == FlowResult.Kind.GAME_OVER:
		return result
	if _ctx().state.world.current_port_id != -1:
		fail.call("港口 %d 出港未成功：%s" % [port, JSON.stringify(result.data)])
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	_armed_port = -1
	return FlowResult.make()


## 跑航海循环直到靠上目标港；海上剧情、遭遇、天气、补给消耗都由游戏流程处理。
func _run_until(port: int) -> FlowResult:
	var ctx: FlowContext = _ctx()
	var ending: VoyageEnd = await ctx.services.voyage.run_voyage(ctx, -1)
	while failure.is_empty() and _ctx() == ctx:
		if ending.kind == VoyageEnd.Kind.LANDED:
			# 中文3A2B7：登陆菜单返回后直接回航海指令循环（同 SeaPhaseFlow）。
			action.call({"op": "landed", "site": ending.site_id})
		elif (
			ending.kind == VoyageEnd.Kind.ARRIVED
			and (ending.port_id != port or _awaiting)
			and ending.port_id == target_port
		):
			# 中途补给港：补给后规划下一段；躲避港先在港内等几天。
			if _out_of_range:
				# 追不上：拦截途中停在这个补给港，交给 intercept 在港内等目标回到航程内；
				# 普通去港没有可等的目标，照实失败。
				_resupplying = false
				if _chasing_slot < 0:
					failure = (
						"前往 %d 号港超出补给航程：在 %d、%d 号港之间来回补给" % [port, ending.port_id, _departed_port]
					)
				break
			_log_end(ending, port)
			if not _resupplying:
				_bounces = []  # 按计划靠港：前一次补给改港不再算“连续”
			_resupplying = false
			if ending.port_id == _evade_port:
				_evade_port = -1
				var waited: FlowResult = await wait.call(EVADE_DAYS * CalendarRules.TICKS_PER_DAY)
				if waited.kind != FlowResult.Kind.OK:
					return waited
			var left: FlowResult = (
				await _prep_and_depart(_chasing_slot) if _chasing_slot >= 0 else await _depart()
			)
			if left.kind != FlowResult.Kind.OK:
				return left
			if _awaiting or _resume_intercept:
				# 等待追击者途中回港补给：出港后接着在港外抛锚等；追击途中补给：出港后接着追。
				_resume_intercept = false
				mode = Mode.INTERCEPT
			else:
				mode = Mode.PORT
				target_port = _plan_leg(port)
		else:
			break
		ending = await ctx.services.voyage.run_voyage(ctx, -1)
	if not failure.is_empty():
		fail.call(failure)
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	_log_end(ending, port)
	var parked: bool = _out_of_range and _chasing_slot >= 0 and ending.port_id == target_port
	if ending.kind == VoyageEnd.Kind.ARRIVED and (ending.port_id == port or parked):
		return FlowResult.make()
	if ending.kind == VoyageEnd.Kind.INTERRUPTED:
		return ending.flow_result
	fail.call("航行未靠上目标港 %d：结束类型 %d，港口 %d" % [port, ending.kind, ending.port_id])
	return FlowResult.make(FlowResult.Kind.CANCELLED)


func _log_end(ending: VoyageEnd, port: int) -> void:
	var state: GameState = _ctx().state
	if (
		ending.kind == VoyageEnd.Kind.ARRIVED
		and ending.port_id == target_port
		and _leg_distance > 0
	):
		var days: int = state.party.days_at_sea - _leg_start_day
		if days > 0:
			_paced_distance += _leg_distance
			_paced_days += days
	_leg_distance = 0
	if ending.kind == VoyageEnd.Kind.ARRIVED:
		_chase_status(_ctx(), "port")
	action.call(
		{
			"op": "voyage_end",
			"kind": ending.kind,
			"port": ending.port_id,
			"target": port,
			"result": [ending.flow_result.kind, ending.flow_result.data, ending.flow_result.value],
			"days_at_sea": state.party.days_at_sea,
			"crews": RouteSeaChart.crews(_ctx()),
			"inputs": inputs,
			"calendar": state.calendar.to_dict()
		}
	)


## 拦截目标舰队：从港口出港，按目标位置追踪，直到与之交战，再前往 to 港。strike：玩家主动开战。
func intercept(slot: int, to: int, strike: bool = false) -> FlowResult:
	_prepped = false
	var fleet: Fleet = null
	for row: Fleet in _ctx().state.fleets:
		if row.slot == slot:
			fleet = row
	var awaiting: bool = not strike and RouteSeaChart.pursuing_hero(_ctx(), fleet)  # 主动开战不等
	if _ctx().state.world.current_port_id >= 0:
		var left: FlowResult = await _prep_and_depart(slot)
		if left.kind != FlowResult.Kind.OK:
			return left
	if awaiting:
		action.call({"op": "await_pursuer", "slot": slot, "at": str(NpcRules.position(fleet))})
	target_slot = slot  # 接近途中就与目标交战（遭遇时应战）也算本步海战，重置后保留战果
	target_fought = false
	_chasing_slot = slot
	_bounces = []
	_out_of_range = false
	_last_reach = 0
	if fleet != null and not awaiting:
		var near: FlowResult = await _approach(NpcRules.position(fleet))
		if near.kind == FlowResult.Kind.OK:
			near = await _wait_in_range(slot)
		if near.kind != FlowResult.Kind.OK:
			_chasing_slot = -1
			return near
	# 目标还没出海：玩家不会出港追一支不在海上的舰队，在港内逐日等它出动
	# （RC-474 修复后若昂第 60 步早到 18 天，60 号舰队尚未出海）。
	var waited: int = 0
	while (
		_ctx().state.world.current_port_id >= 0
		and fleet != null
		and _target_fleet(_ctx()) == null
		and waited < TARGET_WAIT_DAYS
	):
		waited += 1
		var passed: FlowResult = await wait.call(CalendarRules.TICKS_PER_DAY)
		if passed.kind != FlowResult.Kind.OK:
			_chasing_slot = -1
			return passed
	if waited > 0:
		action.call({"op": "target_wait", "slot": slot, "days": waited})
	if _ctx().state.world.current_port_id >= 0:
		var out: FlowResult = await _prep_and_depart(slot)
		if out.kind != FlowResult.Kind.OK:
			_chasing_slot = -1
			return out
	var fought: bool = target_fought
	_reset(Mode.INTERCEPT, -1)
	_awaiting = awaiting
	target_fought = fought
	attack = strike
	after_port = to
	var result: FlowResult = await _chase_until(to, awaiting, strike)
	_chasing_slot = -1
	_out_of_range = false
	_bounces = []
	return result


## 甲″：本步开头判断是否推迟整备。x＝到目标舰队的估算航程（格，-1 表示不推迟：目标不在海上或正在追主角，
## 它会自己来），y＝满员可达格数：每船（载货余量×10＋现有粮＋现有水）平分给粮与水，各船合计后除以全部船的
## 船员上限得天数，减 RESUPPLY_MARGIN 天，乘实测航速 _pace()。x > y 才推迟。
func prep_gap(slot: int) -> Vector2i:
	var ctx: FlowContext = _ctx()
	var fleet: Fleet = null
	for row: Fleet in ctx.state.fleets:
		if row.slot == slot and row.status_condition_0:
			fleet = row
	if fleet == null:
		return Vector2i(-1, 0)
	if RouteSeaChart.pursuing_hero(ctx, fleet):
		return Vector2i(PURSUING, 0)
	var stock: int = 0
	var crew: int = 0
	for desc: FleetShip in SupplyRules.active(ctx.state):
		var inventory: ShipInventory = ShipRules.inventory(ctx.state, desc.ship_uid)
		var ship: Ship = ctx.state.ship(desc.ship_uid)
		if inventory == null or ship == null:
			continue
		var room: int = ctx.services.economy.free_space(desc.ship_uid) * HarborRules.unit(&"food")
		stock += IntOps.div_trunc(room + inventory.food + inventory.water, 2)
		crew += ship.crew_capacity
	var days: int = IntOps.div_trunc(stock, maxi(1, crew))
	var reach: int = maxi(0, days - RESUPPLY_MARGIN) * _pace()
	var here: Vector2i = NpcRules.position(ctx.state.player_fleet())
	return Vector2i(RouteSeaChart.route_length(ctx, here, NpcRules.position(fleet)), reach)


## 步首决策（主导 12-08 定）：读回的是整备档就沿用“已整备”，不推迟、不解雇；否则估算航程超过满员可达
## 格数才推迟。距离 < 0（目标不在海上，或正追主角）不推迟。
static func defer_prep(distance: int, reach: int, from_prep_save: bool) -> bool:
	return not from_prep_save and distance >= 0 and distance > reach


## 港内决策：推迟后只在估算航程不超过满员可达格数时整备（不再因“最后一次靠港”远也整备）；
## 目标正追主角也整备；目标不在海上不整备。整备后目标又跑出可达范围走追不上判定（港内等）。
static func prep_now(distance: int, reach: int) -> bool:
	return distance == PURSUING or (distance >= 0 and distance <= reach)


## 推迟整备时，每次在港内出港前（拦截出港、拦截途中补给港、分段驶近的中途港）按 prep_now 判断是否整备。
func _prep_and_depart(slot: int) -> FlowResult:
	if battle_prep.is_valid() and not _prepped:
		var gap: Vector2i = prep_gap(slot)
		if prep_now(gap.x, gap.y):
			_prepped = true
			var done: bool = battle_prep.call(gap.x, gap.y)
			if not done:
				return FlowResult.make(FlowResult.Kind.CANCELLED)
	return await _depart()


## 拦截航行；途中判定追不上就在补给港等目标回到航程内，再出港接着追。
func _chase_until(to: int, awaiting: bool, strike: bool) -> FlowResult:
	var result: FlowResult = await _run_until(to)
	while _out_of_range and result.kind == FlowResult.Kind.OK and not target_fought:
		result = await _wait_in_range(target_slot)
		if result.kind == FlowResult.Kind.OK:
			result = await _prep_and_depart(target_slot)
		if result.kind != FlowResult.Kind.OK:
			break
		var fought: bool = target_fought
		_reset(Mode.INTERCEPT, -1)
		_awaiting = awaiting
		target_fought = fought
		attack = strike
		after_port = to
		result = await _run_until(to)
	return result


## 追不上目标（_out_of_range）后停在补给港内逐日等，直到目标回到食水可达范围（_last_reach 格）内；
## 等满 TARGET_WAIT_DAYS 天仍不回来按失败报，不无限等。没有触发追不上时直接返回。
func _wait_in_range(slot: int) -> FlowResult:
	if not _out_of_range:
		return FlowResult.make()
	var ctx: FlowContext = _ctx()
	var waited: int = 0
	while true:
		var fleet: Fleet = null
		for row: Fleet in ctx.state.fleets:
			if row.slot == slot:
				fleet = row
		if fleet == null or not fleet.status_condition_0:
			break  # 目标不在了：交回拦截流程按原有规则处理（放弃追击或步骤校验）
		var here: Vector2i = NpcRules.position(ctx.state.player_fleet())
		if RouteSeaChart.estimate(ctx, here, NpcRules.position(fleet)) <= _last_reach:
			break
		if waited >= TARGET_WAIT_DAYS:
			fail.call("拦截目标舰队 %d 超出补给航程，港内已等 %d 天仍未回到航程内" % [slot, TARGET_WAIT_DAYS])
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		waited += 1
		var passed: FlowResult = await wait.call(CalendarRules.TICKS_PER_DAY)
		if passed.kind != FlowResult.Kind.OK:
			return passed
	action.call({"op": "target_range_wait", "slot": slot, "days": waited})
	_out_of_range = false
	_bounces = []
	return FlowResult.make()


## 登陆宝物点：出港后驶到站位登陆（登陆菜单按步骤 answers），再前往 to 港。
func land(site_id: int, to: int) -> FlowResult:
	if _ctx().state.world.current_port_id >= 0:
		var left: FlowResult = await _depart()
		if left.kind != FlowResult.Kind.OK:
			return left
	var site: DiscoveryDef = _ctx().data.discovery(site_id)
	var near: FlowResult = await _approach(Vector2i(site.world_x, site.world_y))
	if near.kind != FlowResult.Kind.OK:
		return near
	if _ctx().state.world.current_port_id >= 0:
		var out: FlowResult = await _depart()
		if out.kind != FlowResult.Kind.OK:
			return out
	_reset(Mode.LAND, -1)
	after_port = to
	if not _plan_landing(site_id):
		fail.call("发现地点 %d 旁没有可停靠的海格" % site_id)
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	action.call({"op": "plan_landing", "site": site_id, "stand": land_stand, "point": land_point})
	return await _run_until(to)


## 目标点离当前港航程过远时，先分段航行到离它最近的普通港。
func _approach(point: Vector2i) -> FlowResult:
	var ctx: FlowContext = _ctx()
	var here: Vector2i = NpcRules.position(ctx.state.player_fleet())
	if RouteSeaChart.route_length(ctx, here, point) <= APPROACH_DISTANCE:
		return FlowResult.make()
	var nearest: int = -1
	var best: int = 1 << 30
	for identifier: int in ctx.data.ids(&"ports"):
		if (
			NationDomain.ordinal(ctx.data, identifier) >= NationDomain.REGULAR_PORTS
			or _refused.has(identifier)
		):
			continue
		var gap: int = RouteSeaChart.route_length(
			ctx, RouteSeaChart.port_point(ctx, identifier), point
		)
		if gap < best:
			best = gap
			nearest = identifier
	return await go_port(nearest)


func _gap(a: Vector2i, b: Vector2i) -> int:
	return RouteSeaChart.gap(_ctx().data.world_map().width, a, b)


## 推进器遇暴风用香油（主导 12-08）：暴风开始公告 352/353 记下，下一次海上输入时若暴风仍在（anomaly 1）、
## 背包有香油，就经海上菜单“道具”→ 选香油 → “使用”走正式道具流程（ItemUseFlow._use → apply_cure），
## 不直接改 balm_days 或天气。公告与首轮伤害在同一次天气检查里，首轮伤害躲不掉。
static func storm_begin(ref: TextRef) -> bool:
	if ref == null or ref.id != &"ui:world.weather_begin" or ref.args.is_empty():
		return false
	var code: Variant = ref.args[0]
	return code is int and STORM_BEGIN.has(code)


## anomaly 不是 1（暴风已结束或换成别的天气）不用；有香油返回 use，没有返回 none（记 storm_no_balm）。
static func balm_decision(anomaly: int, bottles: int) -> StringName:
	if anomaly != 1:
		return &""
	return &"use" if bottles > 0 else &"none"


func note_storm_begin() -> void:
	_storm_seen = true


func _balm_count(ctx: FlowContext) -> int:
	var balm: int = ctx.data.id_of(StringName(BALM_ITEM))
	return ctx.state.party.item_ids.count(balm) if balm >= 0 else 0


## 用香油的菜单作答：海上菜单选“道具”→ 道具表选第一瓶香油 → “使用”；用完回到道具表与海上菜单时退出。
func _balm_menu(menu: MenuSpec) -> int:
	var ctx: FlowContext = _ctx()
	match _balm_phase:
		1:
			if menu.id in [&"sea.29", &"sea.46"]:
				_balm_phase = 2
				return SEA_MENU_ITEMS
		2:
			if menu.id == &"item.pick":
				var balm: int = ctx.data.id_of(StringName(BALM_ITEM))
				for option: MenuOption in menu.options:
					var slot: int = option.value
					if slot >= 0 and slot < ctx.state.party.item_ids.size():
						if ctx.state.party.item_ids[slot] == balm:
							_balm_phase = 3
							return slot
		3:
			if menu.id == &"item.action":
				_balm_phase = 4
				return ITEM_USE
		4:
			if menu.id == &"item.pick":
				return -1
			if menu.id in [&"sea.29", &"sea.46"]:
				_balm_phase = 0
				_storm_log("storm_balm_used")
				return -1
	# 流程与预期不符：退出并照实记录，不默认作答。
	action.call({"op": "storm_balm_unexpected", "menu": String(menu.id), "phase": _balm_phase})
	_balm_phase = 0
	return -1


func _storm_log(op: String) -> void:
	var ctx: FlowContext = _ctx()
	var here: Vector2i = NpcRules.position(ctx.state.player_fleet())
	action.call(
		{
			"op": op,
			"calendar": ctx.state.calendar.to_dict(),
			"pos": [here.x, here.y],
			"anomaly": ctx.state.voyage.anomaly,
			"balm_days": ctx.state.voyage.balm_days,
			"bottles": _balm_count(ctx)
		}
	)
