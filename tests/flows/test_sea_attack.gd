# 需求：#326 C（海上主动开战）   验收：ACC-M05-NAV、ACC-X-NATURAL-ROUTES
# 中文MENU28“战斗”16221→15FF0→181EA/1819C→1617E，见docs/research/sea-player-attack.md。
extends GutTest

var data: GameData


class RecordingCombat:
	extends CombatService
	var setups: Array[BattleSetup] = []

	func run_battle(_ctx: FlowContext, setup: BattleSetup) -> BattleOutcome:
		setups.append(setup)
		return BattleOutcome.make(0, FlowResult.make())


class QuietWorld:
	extends RefCounted
	var ticks: Array[int] = []

	func run_weather(_ctx: FlowContext) -> FlowResult:
		return FlowResult.make()

	func run_sea_step(ctx: FlowContext) -> FlowResult:
		ticks.append(ctx.state.calendar.tick)
		return FlowResult.make(
			FlowResult.Kind.GAME_OVER if ticks.size() > 1 else FlowResult.Kind.OK
		)


func before_each() -> void:
	data = GameData.load_from(SyntheticData.write_package())
	var raw: PackedByteArray = []
	raw.resize(100 * 100)
	data._world_map = WorldMapDef.new(100, 100, raw)


## 主角舰队在(40,40)；另加敌舰队（槽15，船长人物1）于 offset 处，活动位置位。
func sea_state(offset: Vector2i = Vector2i(2, 2), tick: int = 20) -> GameState:
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = -1
	state.calendar.tick = tick
	var player: Fleet = state.player_fleet()
	player.world_x = 40
	player.world_y = 40
	var enemy: Fleet = Fleet.from_dict(player.to_dict())
	enemy.uid = state.alloc_uid()
	enemy.slot = 15
	enemy.admiral_id = 1
	enemy.world_x = 40 + offset.x
	enemy.world_y = 40 + offset.y
	enemy.status_condition_0 = true
	enemy.status_condition_4 = false
	enemy.ships = []
	state.fleets.append(enemy)
	var captain: Person = state.person(1)
	captain.fleet_link = Person.FleetLink.FLEET
	captain.fleet_uid = enemy.uid
	captain.raw_fleet_index = enemy.slot
	state.person(state.player.hero_id).nation_id = 0
	return state


func context(state: GameState, answers: Array[Dictionary]) -> FlowContext:
	var events: EventBus = EventBus.new()
	var services: Services = Services.for_state(state, data, events)
	services.combat = RecordingCombat.new()
	return FlowContext.new(
		state, data, ScriptedInteraction.new(answers, fail_test), events, services
	)


func enemy(state: GameState) -> Fleet:
	for fleet: Fleet in state.fleets:
		if fleet.slot == 15:
			return fleet
	return null


func text(id: int) -> String:
	var identifier: String = SeaAttackFlow.MESSAGES[id]
	return identifier


func name_key(state: GameState, person_id: int) -> String:
	return "confirm:" + String(InformationText.person_name(state.person(person_id)).id)


## 26051：海上开放侦察/交涉/战斗，港内禁用0..2（CAE非FF）。
func test_menu28_mask_opens_first_three_only_at_sea() -> void:
	var state: GameState = sea_state()
	var ctx: FlowContext = context(state, [])
	assert_eq(CommandMenuFlow.enabled(ctx).slice(0, 3), [true, true, true])
	state.world.current_port_id = 0
	assert_eq(CommandMenuFlow.enabled(ctx).slice(0, 3), [false, false, false])


## 16228..16234：时刻15..59开放，14与60印781，不扫描、不开战。
func test_night_gate_prints_781_outside_ticks_15_to_59() -> void:
	for tick: int in [14, 60]:
		var state: GameState = sea_state(Vector2i(1, 0), tick)
		var ctx: FlowContext = context(state, [{"expect": "show_text:" + text(781)}])
		var result: FlowResult = await SeaAttackFlow.run(ctx)
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_eq((ctx.services.combat as RecordingCombat).setups.size(), 0)
		assert_eq(state.calendar.tick, tick)
	for tick: int in [15, 59]:
		assert_true(SeaAttackRules.daytime(sea_state(Vector2i(1, 0), tick).calendar))


## 1819C：横距与纵距都<=2（5×5方格，非曼哈顿）；不按东西接缝绕回。
func test_range_is_square_of_two_without_seam_wrap() -> void:
	assert_eq(SeaAttackRules.candidates(sea_state(Vector2i(2, 2))).size(), 1)
	assert_eq(SeaAttackRules.candidates(sea_state(Vector2i(-2, 2))).size(), 1)
	assert_eq(SeaAttackRules.candidates(sea_state(Vector2i(3, 0))).size(), 0)
	assert_eq(SeaAttackRules.candidates(sea_state(Vector2i(0, -3))).size(), 0)
	var seam: GameState = sea_state()
	seam.player_fleet().world_x = 0
	enemy(seam).world_x = data.world_map().width - 1
	enemy(seam).world_y = 40
	assert_eq(SeaAttackRules.candidates(seam).size(), 0)


## 181EA：活动位、未置10h、船长不是主角三条都要满足。
func test_candidates_require_active_no_bit10_and_non_hero_captain() -> void:
	var state: GameState = sea_state()
	assert_eq(SeaAttackRules.candidates(state), [enemy(state)] as Array[Fleet])
	enemy(state).status_condition_0 = false
	assert_eq(SeaAttackRules.candidates(state).size(), 0)
	enemy(state).status_condition_0 = true
	enemy(state).status_condition_4 = true
	assert_eq(SeaAttackRules.candidates(state).size(), 0)
	enemy(state).status_condition_4 = false
	enemy(state).admiral_id = state.player.hero_id
	assert_eq(SeaAttackRules.candidates(state).size(), 0)


## 16031..1605E：无候选印778返回，不开战。
func test_no_candidate_prints_778() -> void:
	var state: GameState = sea_state(Vector2i(5, 0))
	var ctx: FlowContext = context(state, [{"expect": "show_text:" + text(778)}])
	await SeaAttackFlow.run(ctx)
	assert_eq((ctx.services.combat as RecordingCombat).setups.size(), 0)


## 生产入口：MENU28第2项→选目标→人物窗→确认→开战，玩家为攻方；返回后MENU28关闭。
func test_menu28_battle_starts_combat_with_player_as_attacker() -> void:
	var state: GameState = sea_state()
	var ctx: FlowContext = context(
		state,
		[
			{"expect": "sea.menu28", "choose": 2},
			{"expect": "sea.attack.target", "choose": 0},
			{"expect": "sea.attack.person"},
			{"expect": name_key(state, 1), "choose": 1}
		]
	)
	var result: FlowResult = await CommandMenuFlow.run(ctx, &"sea.menu28")
	var code: int = result.data.get("battle_result", -1)
	assert_eq(code, 0)
	var setups: Array[BattleSetup] = (ctx.services.combat as RecordingCombat).setups
	assert_eq(setups.size(), 1)
	assert_eq(setups[0].attacker_fleet_uid, state.player_fleet().uid)
	assert_eq(setups[0].defender_fleet_uid, enemy(state).uid)
	assert_eq((ctx.ui._interaction as ScriptedInteraction).remaining(), 0)


## 16016..1602D：人物窗后答“否”重新扫描再选；取消列表则不开战。
func test_person_confirm_no_rescans_and_cancel_exits() -> void:
	var state: GameState = sea_state()
	var ctx: FlowContext = context(
		state,
		[
			{"expect": "sea.attack.target", "choose": 0},
			{"expect": "sea.attack.person"},
			{"expect": name_key(state, 1), "choose": 0},
			{"expect": "sea.attack.target", "cancelled": true}
		]
	)
	await SeaAttackFlow.run(ctx)
	assert_eq((ctx.services.combat as RecordingCombat).setups.size(), 0)


## 16244..16298：目标舰队序号/10等于主角国籍时问782，“否”回到选目标；主角为海盗不问。
func test_compatriot_asks_782_and_pirate_hero_skips_it() -> void:
	var state: GameState = sea_state()
	state.person(state.player.hero_id).nation_id = 1
	var ctx: FlowContext = context(
		state,
		[
			{"expect": "sea.attack.target", "choose": 0},
			{"expect": "sea.attack.person"},
			{"expect": name_key(state, 1), "choose": 1},
			{"expect": "confirm:" + text(782), "choose": 0},
			{"expect": "sea.attack.target", "choose": 0},
			{"expect": "sea.attack.person"},
			{"expect": name_key(state, 1), "choose": 1},
			{"expect": "confirm:" + text(782), "choose": 1}
		]
	)
	await SeaAttackFlow.run(ctx)
	assert_eq((ctx.services.combat as RecordingCombat).setups.size(), 1)
	assert_true(SeaAttackRules.compatriot(state, state.person(1)))
	# A2 海上 13：两问都带纯问句卡；开战卡写完整问句，同胞卡默认选“否”。
	var cards: Array[ConfirmCardSpec] = (ctx.ui._interaction as ScriptedInteraction).confirm_cards
	assert_eq(cards[0].layout, ConfirmCardSpec.LAYOUT_QUESTION)
	assert_eq(cards[0].ask.id, &"ui:sea.attack.confirm")
	assert_false(cards[0].default_no)
	assert_eq(String(cards[1].ask.id), text(782))
	assert_true(cards[1].default_no)
	state.person(state.player.hero_id).nation_id = 6
	state.person(1).raw_fleet_index = 65
	assert_false(SeaAttackRules.compatriot(state, state.person(1)))
	state.person(state.player.hero_id).nation_id = 0
	assert_false(SeaAttackRules.compatriot(state, state.person(1)))


## VoyageFlow：海上指令command打开MENU28，关闭后回到同一航海步输入，不追加SEA_STEP。
func test_sea_command_opens_menu28_without_extra_step() -> void:
	var state: GameState = sea_state()
	var ctx: FlowContext = context(
		state,
		[
			{"expect": "sea_input", "action": "command"},
			{"expect": "sea.menu28", "cancelled": true},
			{"expect": "sea_input", "action": "stop"},
			{"expect": "sea_input", "action": "stop"}
		]
	)
	var world: QuietWorld = QuietWorld.new()
	ctx.services.world = world
	var start: int = state.calendar.tick
	await ctx.services.voyage.run_voyage(ctx, -1)
	assert_eq(world.ticks, [start, start + 1])
	assert_eq((ctx.ui._interaction as ScriptedInteraction).remaining(), 0)


## #326 + DEC-FLEET-MENU-SPLIT：海上 organization 打开精简 MENU27（船长/人事两项），关闭后不追加 SEA_STEP。
func test_sea_organization_opens_menu27_without_extra_step() -> void:
	var state: GameState = sea_state()
	var ctx: FlowContext = context(
		state,
		[
			{"expect": "sea_input", "action": "organization"},
			{"expect": "sea.menu27", "cancelled": true},
			{"expect": "sea_input", "action": "stop"},
			{"expect": "sea_input", "action": "stop"}
		]
	)
	var world: QuietWorld = QuietWorld.new()
	ctx.services.world = world
	var start: int = state.calendar.tick
	await ctx.services.voyage.run_voyage(ctx, -1)
	assert_eq(world.ticks, [start, start + 1])
	var input: ScriptedInteraction = ctx.ui._interaction
	assert_eq(input.remaining(), 0)
	assert_eq(input.menus[0].options.size(), 2)


## DEC-FLEET-MENU-SPLIT：海上 fleet 打开独立舰队五项子菜单，关闭后不追加 SEA_STEP。
func test_sea_fleet_opens_fleet_menu_without_extra_step() -> void:
	var state: GameState = sea_state()
	var ctx: FlowContext = context(
		state,
		[
			{"expect": "sea_input", "action": "fleet"},
			{"expect": "sea.fleet", "cancelled": true},
			{"expect": "sea_input", "action": "stop"},
			{"expect": "sea_input", "action": "stop"}
		]
	)
	var world: QuietWorld = QuietWorld.new()
	ctx.services.world = world
	var start: int = state.calendar.tick
	await ctx.services.voyage.run_voyage(ctx, -1)
	assert_eq(world.ticks, [start, start + 1])
	var input: ScriptedInteraction = ctx.ui._interaction
	assert_eq(input.remaining(), 0)
	assert_eq(input.menus[0].options.size(), 5)


func test_scout_reports_square_range_and_night_independently_at_boundaries() -> void:
	for tick: int in [14, 15, 59, 60]:
		for offset: Vector2i in [Vector2i(-2, 2), Vector2i(3, 0), Vector2i(0, -3)]:
			var state: GameState = sea_state(offset, tick)
			var ctx: FlowContext = context(state, [])
			var target: Fleet = enemy(state)
			var seed: int = ctx.rng.main.seed_state
			var panel: InfoPanelSpec = SeaScoutFlow.panel(ctx, target)
			var near: bool = offset == Vector2i(-2, 2)
			var night: bool = tick in [14, 60]
			var seen: Dictionary[StringName, TextRef] = {}
			for field: Dictionary in panel.fields:
				seen[field["key"]] = field["value"]
			var radius: TextRef = seen[&"range"]
			assert_eq(
				radius.id, &"ui:sea.attack.in_range" if near else &"ui:sea.attack.out_of_range"
			)
			assert_eq(radius.args, [2])
			assert_eq(seen.has(&"night"), night)
			if night:
				assert_eq(seen[&"night"].id, &"ui:sea.attack.night")
			assert_eq(SeaAttackRules.candidates(state).has(target), near)
			var blocked: StringName = SeaQuickFlow.blocked(
				state, target.uid, SeaQuickFlow.Kind.ATTACK
			)
			assert_eq(blocked, &"night" if night else (&"" if near else &"far"))
			assert_eq(state.calendar.tick, tick)
			assert_eq(ctx.rng.main.seed_state, seed)


func test_scout_keeps_docked_restriction_even_inside_range() -> void:
	var state: GameState = sea_state(Vector2i(1, 1), 15)
	var target: Fleet = enemy(state)
	target.status_condition_4 = true
	var panel: InfoPanelSpec = SeaScoutFlow.panel(context(state, []), target)
	var labels: Array[StringName] = []
	for field: Dictionary in panel.fields:
		var value: TextRef = field["value"]
		labels.append(value.id)
	assert_has(labels, &"ui:sea.attack.in_range")
	assert_has(labels, &"ui:sea.quick.docked")
	assert_false(SeaAttackRules.candidates(state).has(target))
