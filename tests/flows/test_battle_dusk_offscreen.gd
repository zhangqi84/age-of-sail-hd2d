# 需求：RC-225   验收：无（RC-225 实证：新开进度傍晚隔 2 格开战，敌舰在视窗外开不过来就天黑，属原版规则）
# 新开若昂进度（真实内容），把一支 NPC 舰队摆到旁边开战，玩家每回合待机。
# 傍晚（tick 58）隔 2 格：开局敌舰全在 13×12 逻辑视窗外，只能靠 RC-227 方位箭头找；到 tick 63 以天黑（结局 1）收场。
# 对照：下午（tick 36）隔 1 格：开局敌舰就在视窗内，天黑前分出结果。
extends GutTest

const DUSK: int = 1
const WAIT: StringName = &"wait"


class WaitingUi:
	extends ScriptedInteraction
	var turns: int = 0
	var duels: int = 0
	var on_turn: Callable

	func _init() -> void:
		super([], func(_message: String) -> void: pass)

	func choose(_menu: MenuSpec) -> Choice:
		return Choice.answer(1)

	func confirm(_question: TextRef) -> Choice:
		return Choice.answer(1)

	func show_text(_ref: TextRef) -> Choice:
		return Choice.answer(1)

	func append_text(_ref: TextRef) -> void:
		pass

	func wait_continue(_page: Array[TextRef]) -> Choice:
		return Choice.answer(1)

	func battle_input(_spec: BattleInputSpec) -> BattleCommand:
		turns += 1
		on_turn.call(turns)
		var command: BattleCommand = BattleCommand.new()
		command.action = WAIT
		return command

	## 海战里敌舰接舷会进单挑。单挑默认是甲板读招（#1815）：PASS 不是甲板指令，流程会同步重问到死，
	## 所以甲板按测试出牌策略出（终局随便答一个不取消的继续）；只有切回暗牌时才答 PASS。
	func duel_input(spec: DuelInputSpec) -> DuelCommand:
		duels += 1
		var command: DuelCommand = DuelCommand.new()
		var deck: DeckDuelSpec = spec as DeckDuelSpec
		if deck == null:
			command.action = DuelClashSpec.PASS
			return command
		command.action = DeckDuelSpec.PLAY
		command.value = 0 if deck.actions.is_empty() else DeckDuelPolicy._choose(deck)
		return command


var _data: GameData
var _template: Dictionary = {}


func before_all() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		directory = "res://data"
	_data = GameData.load_from(directory)
	if _data == null:
		return
	var answers: Array[Dictionary] = [
		{"expect": "app.heroes", "choose": 0},
		{"expect": "confirm:ui:new_game.hero_confirm", "choose": 1},
		{"expect": "input_name:ui:new_game.name.0", "cancelled": true},
		{"expect": "input_name:ui:new_game.name.1", "cancelled": true},
		{"expect": "confirm:ui:new_game.name_confirm", "choose": 1}
	]
	var input: ScriptedInteraction = ScriptedInteraction.new(
		answers, func(_m: String) -> void: pass
	)
	var session: GameSession = GameSession.new(_data, input, EventBus.new(), directory)
	session.session_rng.main.seed_state = 12345
	if not session.reset_title():
		return
	var started: FlowResult = await NewGameFlow.run(session)
	if started.kind == FlowResult.Kind.OK:
		_template = session.ctx.state.to_dict()


func test_dusk_two_cells_apart_never_brings_enemies_into_view() -> void:
	var report: Dictionary = await _battle(58, 2)
	if report.is_empty():
		return
	var visible: int = report["visible_at_start"]
	var arrows: int = report["arrows_at_start"]
	var enemies: int = report["enemies"]
	var code: int = report["code"]
	assert_eq(visible, 0, "傍晚隔 2 格：开局敌舰全在视窗外")
	assert_eq(arrows, enemies, "视窗外每艘敌舰都给方位箭头")
	assert_gt(enemies, 0)
	assert_eq(code, DUSK, "敌舰还没开到就到 tick 63 天黑收场")
	gut.p("RC-225 傍晚隔 2 格：%s" % report)


func test_afternoon_one_cell_apart_shows_enemies_and_resolves() -> void:
	var report: Dictionary = await _battle(36, 1)
	if report.is_empty():
		return
	var visible: int = report["visible_at_start"]
	var code: int = report["code"]
	assert_gt(visible, 0, "下午隔 1 格：开局就能看见敌舰")
	assert_ne(code, DUSK, "天黑前分出结果")
	gut.p("RC-225 下午隔 1 格：%s" % report)


## 新开进度的副本：主角舰队出海，挑一支至少三艘船的原版 NPC 舰队摆在正下方 gap 格，tick 设为开战时刻。
func _battle(tick: int, gap: int) -> Dictionary:
	if _template.is_empty():
		pending("需要真实内容（NEWKOUKAI2_DATA）才能新开进度")
		return {}
	var state: GameState = GameState.from_dict(_template.duplicate(true))
	state.world.current_port_id = -1
	state.calendar.tick = tick
	var player: Fleet = state.player_fleet()
	var enemy: Fleet = _enemy_fleet(state)
	assert_not_null(enemy, "有可开战的 NPC 舰队")
	if enemy == null or not _give_player_ship(state, enemy):
		fail_test("没能给主角配船")
		return {}
	enemy.status_condition_0 = true
	player.world_x = enemy.world_x
	player.world_y = enemy.world_y - gap
	var events: EventBus = EventBus.new()
	var services: Services = Services.for_state(state, _data, events)
	var ui: WaitingUi = WaitingUi.new()
	var ctx: FlowContext = FlowContext.new(state, _data, ui, events, services)
	var combat: CombatService = services.combat
	var report: Dictionary = {"enemies": 0, "visible_at_start": -1, "arrows_at_start": -1}
	report["first_seen_turn"] = -1
	ui.on_turn = func(turn: int) -> void: _observe(combat, turn, report)
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = player.uid
	setup.defender_fleet_uid = enemy.uid
	var outcome: BattleOutcome = await combat.run_battle(ctx, setup)
	report["code"] = outcome.result_code
	report["turns"] = ui.turns
	report["duel_asks"] = ui.duels
	report["end_tick"] = state.calendar.tick
	return report


func _observe(combat: CombatService, turn: int, report: Dictionary) -> void:
	var battle: BattleState = combat.get_battle_state()
	var alive: int = 0
	for side: BattleSide in battle.sides:
		if side.is_player:
			continue
		for unit: BattleUnit in side.units:
			if unit.durability > 0 and (unit.orders & 0x40) == 0:
				alive += 1
	var inside: int = 0
	for unit: BattleUnit in combat.list_visible_units():
		inside += 0 if _is_player(battle, unit) else 1
	if turn == 1:
		report["enemies"] = alive
		report["visible_at_start"] = inside
		report["arrows_at_start"] = combat.list_offscreen_enemy_cells().size()
	if inside > 0 and report["first_seen_turn"] < 0:
		report["first_seen_turn"] = turn


static func _is_player(battle: BattleState, unit: BattleUnit) -> bool:
	for side: BattleSide in battle.sides:
		if side.is_player and side.units.has(unit):
			return true
	return false


## 刚新开的进度主角还没有船（开场剧情才给）：从另一支 NPC 舰队挪一艘过来当旗舰，主角任船长，水粮弹药给满一档。
## 只是夹具，不影响本用例要验的部署、视窗与天黑规则。
static func _give_player_ship(state: GameState, enemy: Fleet) -> bool:
	var player: Fleet = state.player_fleet()
	for fleet: Fleet in state.fleets:
		if fleet == player or fleet == enemy or fleet.ships.is_empty():
			continue
		var row: FleetShip = fleet.ships.pop_back()
		row.slot = 0
		row.activity = 1
		player.ships.append(row)
		var cargo: ShipInventory = ShipInventory.new()
		cargo.uid = state.alloc_uid()
		cargo.ship_uid = row.ship_uid
		cargo.water = 100
		cargo.food = 100
		cargo.ammunition = 100
		state.inventories.append(cargo)
		return ShipSlotRules.assign_captain(state, state.player.hero_id, row.ship_uid)
	return false


static func _enemy_fleet(state: GameState) -> Fleet:
	var player: Fleet = state.player_fleet()
	var best: Fleet = null
	for fleet: Fleet in state.fleets:
		if (
			fleet == player
			or fleet.ships.size() < 3
			or fleet.slot < 16
			or fleet.slot > 40
			or not BattleFleetRoles.original(fleet.slot)
		):
			continue
		if best == null or fleet.ships.size() > best.ships.size():
			best = fleet
	return best
