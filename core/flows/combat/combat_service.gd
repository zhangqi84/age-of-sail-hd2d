# #72/#74 中文14A4D、14EF9、15DDF：会话只活于本次调用，不进入存档。
class_name CombatService
extends RefCounted

enum TerrainClass { WATER, COAST, LAND }

const DUEL_CLASSIC: StringName = &"classic"
const DUEL_CARDS: StringName = &"cards"
## 甲板读招（docs/design/duel-deck.md，用户 11-09 定 v3），玩家的单挑规则。
const DUEL_DECK: StringName = &"deck"

## 默认甲板读招，与组合根 GameMain._duel_rules 一致（RC-475：之前默认暗牌交锋，自建会话的用例与场景一直在打退役路径）。
## 暗牌交锋（DUEL_CARDS，DuelClashFlow）已退役，只剩专测用例显式设置；原版三按钮 20 交换（DuelFlow）作为开关保留：
## 置 DUEL_CLASSIC 走旧规则，供按原版轨迹核对余额、随机取用与剧情分支的用例使用。
var duel_rules: StringName = DUEL_DECK
## 卡表注入（测试与将来的内容表）；空则用规格默认值。
var duel_catalog: DuelClashCatalog
## 甲板读招试玩与测试注入：玩家额外装上的名器键（实拍“效果标签生效”用）；正式流程为空。
var deck_extra_gear: Array[StringName] = []
## 甲板读招单挑前先走一遍新手引导（DeckDuelTutorial）；走完或跳过后自动关掉。由组合根按偏好设置。
var deck_tutorial: bool = false
## 即将开战（交涉敌意句在 run_battle 之前就说）：只供表现层判断，不进存档、规则不读。
var about_to_fight: bool = false

var _battle: BattleState
var _running: bool = false
var _duel_running: bool = false
var _duel_balance: int = 0
var _duel_outcome: DuelOutcome
var _duel_owner: GameState
var _duel_services: WeakRef
var _duel_clock: Calendar


# selector6只读同一状态会话的最近余额；初值0，直接单挑/海战开始置100。
# 不存档；状态、日历或Services替换即无效，新服务自然清零。
func get_duel_balance(ctx: FlowContext) -> int:
	if (
		ctx.state != _duel_owner
		or (_duel_services == null or ctx.services != _duel_services.get_ref())
		or ctx.state.calendar != _duel_clock
	):
		return 0
	if _duel_running and _duel_outcome != null:
		return _duel_outcome.balance
	return _battle.duel_balance if _battle != null else _duel_balance


func run_duel(ctx: FlowContext, setup: DuelSetup) -> DuelOutcome:
	var rejected: DuelOutcome = DuelOutcome.new()
	rejected.flow_result = FlowResult.make(FlowResult.Kind.CANCELLED)
	if _duel_running or setup == null or ctx.services.combat != self:
		Diagnostics.warn(&"duel.invalid_entry")
		return rejected
	if setup.mode not in [0, 1] or (setup.naval and (setup.battle == null or setup.target == null)):
		Diagnostics.warn(&"duel.invalid_setup")
		return rejected
	var hero: Person = ctx.state.person(
		setup.player_id if setup.naval else ctx.state.player.hero_id
	)
	var enemy: Person = ctx.state.person(setup.opponent_id)
	if hero == null or enemy == null:
		Diagnostics.warn(&"duel.person_missing")
		return rejected
	# 先验证装备与写回服务，再消耗任何随机。
	if setup.naval and ctx.services.fleet == null:
		Diagnostics.warn(&"duel.fleet_unwired")
		return rejected
	var player: DuelFighter = DuelEquipment.build(ctx.state, ctx.data, hero, true)
	var opponent: DuelFighter = DuelEquipment.build(ctx.state, ctx.data, enemy, false)
	if player == null or opponent == null:
		return rejected
	_duel_owner = ctx.state
	_duel_services = weakref(ctx.services)
	_duel_clock = ctx.state.calendar
	_duel_running = true
	_duel_balance = 100
	if setup.naval:
		if setup.battle.duel_opponent_id != setup.opponent_id:
			setup.battle.duel_balance = 100
			setup.battle.duel_opponent_id = setup.opponent_id
		_duel_balance = setup.battle.duel_balance
	var session: BattleSession = BattleSession.new(ctx, setup.battle)
	_duel_outcome = DuelOutcome.new()
	_duel_outcome.balance = _duel_balance
	ctx.events.emit(
		&"combat.duel_started",
		{
			"player_id": hero.id,
			"opponent_id": enemy.id,
			"naval": setup.naval,
			"mode": setup.mode,
			"player_side": setup.player_side()
		}
	)
	var outcome: DuelOutcome
	if duel_rules == DUEL_DECK:
		player.item_keys.append_array(deck_extra_gear)
		if deck_tutorial:
			deck_tutorial = not await DeckDuelTutorial.run(session)
		outcome = await DeckDuelFlow.run(session, setup, player, opponent, _duel_outcome)
	elif duel_rules == DUEL_CARDS:
		outcome = await DuelClashFlow.run(
			session, setup, player, opponent, _duel_outcome, duel_catalog
		)
	else:
		outcome = await DuelFlow.run(session, setup, player, opponent, _duel_outcome)
	if session.owns():
		_duel_balance = outcome.balance
		if setup.naval:
			setup.battle.duel_balance = outcome.balance
	else:
		outcome.flow_result = session.result
	_duel_running = false
	_duel_outcome = null
	ctx.events.emit(
		&"combat.duel_ended", {"balance": outcome.balance, "result_code": outcome.result_code}
	)
	return outcome


func get_battle_state() -> BattleState:
	return _battle


## 中文149E3/FA0A：只读逻辑视窗；表现层不得扩展舰船可见范围。
func list_visible_units() -> Array[BattleUnit]:
	var visible: Array[BattleUnit] = []
	if _battle == null:
		return visible
	for side: BattleSide in _battle.sides:
		for unit: BattleUnit in side.units:
			# 撤出战场（orders 0x40）的船已离场，不再画在海面上（A2 帧 12）。
			if (
				unit.durability > 0
				and (unit.orders & 0x40) == 0
				and _battle.viewport.has_point(unit.position)
			):
				visible.append(unit)
	return visible


## RC-270：与玩家同阵营（BattleInitializer 按 side.index % 2 分边）：玩家自己的一方与友军援军。
## 找不到玩家一方时只认 is_player。
func is_player_camp(side: BattleSide) -> bool:
	if side == null:
		return false
	if _battle != null:
		for other: BattleSide in _battle.sides:
			if other.is_player:
				return side.index % 2 == other.index % 2
	return side.is_player


## 单位所在一方是否与玩家同阵营（越界的边号算否）。
func is_player_camp_unit(unit: BattleUnit) -> bool:
	if _battle == null or unit == null or unit.side < 0 or unit.side >= _battle.sides.size():
		return false
	return is_player_camp(_battle.sides[unit.side])


## RC-227（用户 2026-11-05 定）：视窗外仍在战场上的敌舰所在格，只供屏幕边缘的方位箭头；不进绘制，不改可见范围。
## RC-270：友军不算敌舰。
func list_offscreen_enemy_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if _battle == null:
		return cells
	for side: BattleSide in _battle.sides:
		if is_player_camp(side):
			continue
		for unit: BattleUnit in side.units:
			if (
				unit.durability > 0
				and (unit.orders & 0x40) == 0
				and not _battle.viewport.has_point(unit.position)
			):
				cells.append(unit.position)
	return cells


## #133批准6225286566：按输入spec的身份读取统计，不扩展舰船绘制范围。
func get_battle_unit(unit_id: int) -> BattleUnit:
	if _battle == null:
		return null
	for side: BattleSide in _battle.sides:
		for unit: BattleUnit in side.units:
			if unit.id() == unit_id:
				return unit
	return null


## #146 中文10057/100BC：非己方且舰队槽非空；不查视窗。
## RC-270（现代化改动）：原版把友军援军也当“非己方”列进敌舰队情报；改为只列敌方阵营，友军另由
## list_ally_fleets 列出。
func list_information_fleets() -> Array[BattleSide]:
	var result: Array[BattleSide] = []
	if _battle != null:
		for side: BattleSide in _battle.sides:
			if not is_player_camp(side) and side.fleet_uid >= 0:
				result.append(side)
	return result


## RC-270：友军援军（与玩家同阵营、不是玩家自己）且舰队槽非空。
func list_ally_fleets() -> Array[BattleSide]:
	var result: Array[BattleSide] = []
	if _battle != null:
		for side: BattleSide in _battle.sides:
			if not side.is_player and is_player_camp(side) and side.fleet_uid >= 0:
				result.append(side)
	return result


## #146 中文F85E/10E37：选格需视窗、他队、非离脱、耐久；不加crew门。
func list_information_targets() -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	if _battle == null:
		return result
	for side: BattleSide in list_information_fleets():
		for unit: BattleUnit in side.units:
			if (
				unit.durability != 0
				and (unit.orders & 0x40) == 0
				and _battle.viewport.has_point(unit.position)
			):
				result.append(unit)
	return result


## #146 中文1039C..10457，bit40从当前节点后继开始，非全队count。
func is_information_enabled(index: int, current_unit_id: int = -1) -> bool:
	if _battle == null:
		return false
	if index == 5:
		for unit: BattleUnit in list_information_targets():
			if unit.can_act():
				return true
		return false
	if index == 6:
		for side: BattleSide in _battle.sides:
			if not side.is_player:
				continue
			var after: bool = false
			for unit: BattleUnit in side.units:
				if after and unit.can_act():
					return true
				if unit.id() == current_unit_id:
					after = true
		return false
	return index >= 0 and index < 7


## #146 中文102BC：玩家链表顺序与合格/离脱门，保持目标UID供纯规则输出状态列。
func list_operation_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if _battle == null:
		return rows
	for side: BattleSide in _battle.sides:
		if not side.is_player:
			continue
		for index: int in side.units.size():
			var unit: BattleUnit = side.units[index]
			if unit.can_act():
				rows.append(
					{
						"unit": unit,
						"serial": unit.ordinal + 1,
						"flagship": index == 0,
						"orders": unit.orders,
						"target": get_battle_unit(unit.target_uid)
					}
				)
	return rows


## 中文13E77..13FDC地形4..12；15DDF弃船只改高位，不能暴露为海岸。
## 空会话/越界回水；只返回地形，不返回占船、弃船等状态。
func get_terrain_class(cell: Vector2i) -> TerrainClass:
	if _battle == null or _battle.map == null or not CombatGeometry.inside(cell):
		return TerrainClass.WATER
	var terrain: int = _battle.map.tiles[cell.y * BattleMap.WIDTH + cell.x] & 0x1f
	if terrain == 4:
		return TerrainClass.LAND
	return TerrainClass.COAST if terrain >= 5 and terrain <= 12 else TerrainClass.WATER


## 从来袭、开战的第一句话到战后结算结束都为真（表现层据此锁“返回标题画面”，RC-385）。
func is_battle_running() -> bool:
	return _running or about_to_fight


## RC-393：交涉敌意句、主动开战的人物确认与同胞确认期间，界面按遭遇中处理（与被袭三处一致，
## 只影响齿轮“返回标题画面”能不能点）；不进存档、规则不读。
static func mark_encounter(ctx: FlowContext, on: bool) -> void:
	var combat: CombatService = (
		ctx.services.combat as CombatService if ctx.services != null else null
	)
	if combat != null:
		combat.about_to_fight = on


func run_battle(ctx: FlowContext, setup: BattleSetup) -> BattleOutcome:
	if _running or setup == null or ctx.services.combat != self:
		Diagnostics.warn(&"combat.invalid_entry")
		return BattleOutcome.make(8, FlowResult.make(FlowResult.Kind.CANCELLED))
	var attacker: Fleet = ctx.state.fleet(setup.attacker_fleet_uid)
	var defender: Fleet = ctx.state.fleet(setup.defender_fleet_uid)
	var player: Fleet = ctx.state.player_fleet()
	if (
		attacker == null
		or defender == null
		or attacker == defender
		or player not in [attacker, defender]
	):
		Diagnostics.warn(&"combat.invalid_sides")
		return BattleOutcome.make(8, FlowResult.make(FlowResult.Kind.CANCELLED))
	# 不修改调用方输入；缺省采样只保存在本次会话。
	var resolved: BattleSetup = BattleSetup.new()
	resolved.attacker_fleet_uid = setup.attacker_fleet_uid
	resolved.defender_fleet_uid = setup.defender_fleet_uid
	resolved.terrain_samples = setup.terrain_samples.duplicate()
	if resolved.terrain_samples.is_empty():
		resolved.terrain_samples = BattleTerrainSampler.sample(
			ctx.data.world_map(), NpcRules.position(player), NpcRules.position(defender)
		)
	var notices: Array[Vector2i] = []
	var support: Array[int] = SupportRules.choose(ctx.state, attacker, defender, notices)
	_running = true
	var announced: FlowResult = await BattleSupportFlow.announce(ctx, notices)
	if announced.kind != FlowResult.Kind.OK:
		_running = false
		return BattleOutcome.make(8, announced)
	_battle = BattleInitializer.build(ctx.state, ctx.data, resolved, ctx.rng.main, support)
	if _battle == null:
		_running = false
		return BattleOutcome.make(8, FlowResult.make(FlowResult.Kind.CANCELLED))
	_running = true
	_duel_owner = ctx.state
	_duel_services = weakref(ctx.services)
	_duel_clock = ctx.state.calendar
	_duel_balance = 100
	var session: BattleSession = BattleSession.new(ctx, _battle)
	# 被袭三选在海上视图里选（A2 海上 12，现代化改动）：这里只通知“将要开战”让海上停航；
	# 切海战画面的 combat.started 由 PreBattleFlow 在战前对话选定交战之后再发。
	ctx.events.emit(&"combat.preparing", {"attacker": attacker.uid, "defender": defender.uid})
	if not session.owns():
		_running = false
		_battle = null
		return BattleOutcome.make(8, session.result)
	# 中文147C0→1D499/1D4CC确实写世界fleet+28，再累加双方缓存；非纯局部值。
	# 原每侧先写缓存再造单位，单位公式不读此字段；此处统一在A1前提交。
	for side: BattleSide in _battle.sides:
		var fleet: Fleet = ctx.state.fleet(side.fleet_uid)
		if fleet != null:
			var strength: int = PreBattleRules.strength(fleet)
			session.strengths[side.index % 2] += strength
			if ctx.services.world is WorldService:
				(ctx.services.world as WorldService).commit_battle_fleet(
					fleet.uid, {"strength": strength}
				)
	var basis: int = PreBattleRules.experience_basis(_battle)
	var code: int = await PreBattleFlow.run(session, setup)
	if code != 0:
		basis = -1
	else:
		code = -1
		while session.owns() and code < 0:
			code = await BattleRoundFlow.run(session)
	var outcome: BattleOutcome = BattleOutcome.make(code if code >= 0 else 8)
	outcome.pre_result = basis
	if session.owns():
		outcome = await OutcomeFlow.run(session, outcome)
	else:
		outcome.flow_result = session.result
	# TM4接收终止结果仍追已耗时隙；读档替换绝不追旧状态。
	if (
		ctx.state == session.state
		and ctx.services == session.services
		and ctx.state.calendar == session.clock
	):
		if ctx.services.calendar != null:
			outcome.flow_result = await ctx.services.calendar.finish_battle(
				ctx, outcome.flow_result
			)
	_running = false
	_duel_balance = _battle.duel_balance
	_battle = null
	if ctx.state == session.state and ctx.services == session.services:
		# 通知卡片（11-03）：带结果种类、击沉数、俘获数，界面不必解析对话文字。
		var kind_name: String = BattleOutcome.Kind.keys()[outcome.kind]
		(
			ctx
			. events
			. emit(
				&"combat.ended",
				{
					"result_code": outcome.result_code,
					"outcome": kind_name.to_lower(),
					"sunk": session.enemy_sunk,
					"captured": session.captured,
				}
			)
		)
		if ctx.state != session.state or ctx.services != session.services:
			outcome.flow_result = FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	return outcome
