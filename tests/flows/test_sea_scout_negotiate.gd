# 需求：TIME-7、FLEET-4（海上侦察与交涉）   验收：ACC-M05-NAV
# 中文MENU28第0项侦察24F9C/250AE、第1项交涉25C6D/25327，见docs/research/sea-scout-negotiate.md。
extends GutTest

var data: GameData


class RecordingCombat:
	extends CombatService
	var setups: Array[BattleSetup] = []

	func run_battle(_ctx: FlowContext, setup: BattleSetup) -> BattleOutcome:
		setups.append(setup)
		return BattleOutcome.make(0, FlowResult.make())


func before_each() -> void:
	data = GameData.load_from(SyntheticData.write_package())
	var raw: PackedByteArray = []
	raw.resize(100 * 100)
	data._world_map = WorldMapDef.new(100, 100, raw)


## 主角舰队在(40,40)；另加舰队（槽15，船长人物1）于 offset 处，活动位置位。
func sea_state(offset: Vector2i = Vector2i(1, 1)) -> GameState:
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = -1
	state.calendar.tick = 20
	var player: Fleet = state.player_fleet()
	player.world_x = 40
	player.world_y = 40
	var other: Fleet = Fleet.from_dict(player.to_dict())
	other.uid = state.alloc_uid()
	other.slot = 15
	other.admiral_id = 1
	other.world_x = 40 + offset.x
	other.world_y = 40 + offset.y
	other.status_condition_0 = true
	other.status_condition_4 = false
	other.heading = 2
	other.objective = 0
	other.objective_argument = 0
	other.ships = []
	state.fleets.append(other)
	var captain: Person = state.person(1)
	captain.fleet_link = Person.FleetLink.FLEET
	captain.fleet_uid = other.uid
	captain.raw_fleet_index = other.slot
	captain.nation_id = 1
	return state


func context(state: GameState, answers: Array[Dictionary]) -> FlowContext:
	var events: EventBus = EventBus.new()
	var services: Services = Services.for_state(state, data, events)
	services.combat = RecordingCombat.new()
	return FlowContext.new(
		state, data, ScriptedInteraction.new(answers, fail_test), events, services
	)


func other(state: GameState) -> Fleet:
	for fleet: Fleet in state.fleets:
		if fleet.slot == 15:
			return fleet
	return null


func cell_value(ctx: FlowContext, point: Vector2i) -> int:
	var origin: Vector2i = SeaScoutFlow._origin(ctx)
	return (point.y - origin.y) * SeaScoutRules.WINDOW + point.x - origin.x


func _scout_text(key: StringName) -> String:
	var identifier: String = SeaScoutFlow.TEXT[key]
	return "show_text:" + identifier


func line(mode: int) -> String:
	return "show_text:" + SeaNegotiateFlow.LINES[mode]


func input(ctx: FlowContext) -> ScriptedInteraction:
	return ctx.ui._interaction as ScriptedInteraction


## 生产入口：MENU28第0项→选格→情报窗→回到选格；取消后留在MENU28；不推进时间、不抽随机。
func test_menu28_scout_shows_panel_then_picks_again() -> void:
	var state: GameState = sea_state()
	var ctx: FlowContext = context(state, [])
	var point: Vector2i = NpcRules.position(other(state))
	(
		input(ctx)
		. _answers
		. assign(
			[
				{"expect": "sea.menu28", "choose": 0},
				{"expect": "pick_on_map:voyage.scout", "choose": cell_value(ctx, point)},
				{"expect": "voyage.scout.panel"},
				{"expect": "pick_on_map:voyage.scout", "cancelled": true},
				{"expect": "sea.menu28", "cancelled": true},
			]
		)
	)
	var tick: int = state.calendar.tick
	var seed: int = ctx.rng.main.seed_state
	await CommandMenuFlow.run(ctx, &"sea.menu28")
	assert_eq(input(ctx).remaining(), 0)
	assert_eq(state.calendar.tick, tick)
	assert_eq(ctx.rng.main.seed_state, seed)
	var panel: InfoPanelSpec = input(ctx).menus[1] as InfoPanelSpec
	assert_eq(String(panel.title.id), "dos-zh:MAIN.EXE:byte:00047C8B")
	var heading: TextRef = panel.fields[2]["value"]
	var direction: TextRef = heading.args[0]
	assert_eq(String(direction.id), "dos-zh:MENU.DAT:byte:000005C9")


## 25059..25085：格上无舰队印D7h后重新选格；不同格的舰队不算。
func test_empty_cell_prints_d7_and_picks_again() -> void:
	var state: GameState = sea_state()
	var ctx: FlowContext = context(state, [])
	var point: Vector2i = NpcRules.position(other(state)) + Vector2i(1, 0)
	(
		input(ctx)
		. _answers
		. assign(
			[
				{"expect": "pick_on_map:voyage.scout", "choose": cell_value(ctx, point)},
				{"expect": _scout_text(&"none")},
				{"expect": "pick_on_map:voyage.scout", "cancelled": true},
			]
		)
	)
	await SeaScoutFlow.run(ctx)
	assert_eq(input(ctx).remaining(), 0)


## RC-118（用户 2026-11-08 定）：点自己旗舰所在格提示“那是我们自己的船”，再重新选格；不报无船。
func test_own_flagship_cell_says_own_ship() -> void:
	var state: GameState = sea_state()
	var ctx: FlowContext = context(state, [])
	var point: Vector2i = NpcRules.position(state.player_fleet())
	(
		input(ctx)
		. _answers
		. assign(
			[
				{"expect": "pick_on_map:voyage.scout", "choose": cell_value(ctx, point)},
				{"expect": "show_text:ui:voyage.scout.own"},
				{"expect": "pick_on_map:voyage.scout", "cancelled": true},
			]
		)
	)
	await SeaScoutFlow.run(ctx)
	assert_eq(input(ctx).remaining(), 0)


## 24FE6..25025：只认该格上的已知港；未知港不拦截。
func test_known_port_at_requires_known_flag() -> void:
	var state: GameState = sea_state()
	var location: PortLocation = state.port_locations[0]
	var definition: PortDef = data.port(location.id)
	var point: Vector2i = Vector2i(definition.world_x, definition.world_y)
	location.known = false
	assert_null(SeaScoutRules.known_port_at(state, data, point))
	location.known = true
	assert_eq(SeaScoutRules.known_port_at(state, data, point), location)


## 25114..25133、250FF..25111：类别%10/5+1；海盗按原人物序号%6伪装国籍。
func test_fleet_kind_and_pirate_disguise() -> void:
	var person: Person = sea_state().person(1)
	for pair: Vector2i in [Vector2i(10, 0), Vector2i(11, 1), Vector2i(14, 1), Vector2i(15, 2)]:
		person.raw_fleet_index = pair.x
		assert_eq(SeaScoutRules.fleet_kind(person), pair.y)
	person.nation_id = 3
	assert_eq(SeaScoutRules.shown_nation(data, person), 3)
	person.nation_id = 6
	assert_eq(
		SeaScoutRules.shown_nation(data, person), SeaScoutRules.original_person(data, person.id) % 6
	)
	person.raw_fleet_index = 61
	assert_true(SeaScoutRules.pirate_band(person))
	person.raw_fleet_index = 60
	assert_false(SeaScoutRules.pirate_band(person))
	person.raw_fleet_index = 15
	assert_false(SeaScoutRules.pirate_band(person))


## 2527B..25309：海盗序号段才抽主随机roll(90)；低于名册最高知识时印2FEh。
func test_pirate_band_rolls_main_rng_against_best_knowledge() -> void:
	for knowledge: int in [100, 0]:
		var state: GameState = sea_state()
		state.person(1).raw_fleet_index = 61
		state.party.person_ids[0] = state.player.hero_id
		for identity: int in state.party.person_ids:
			if state.person(identity) != null:
				state.person(identity).knowledge = 0
		state.person(state.player.hero_id).knowledge = knowledge
		var ctx: FlowContext = context(state, [])
		var answers: Array[Dictionary] = [
			{"expect": "pick_on_map:voyage.scout", "choose": cell_value(ctx, Vector2i(41, 41))},
			{"expect": "voyage.scout.panel"},
		]
		if knowledge > 0:
			answers.append({"expect": _scout_text(&"pirate")})
		answers.append({"expect": "pick_on_map:voyage.scout", "cancelled": true})
		input(ctx)._answers.assign(answers)
		var copy: GameRng = GameRng.create_main(ctx.rng.main.seed_state)
		copy.roll(90, &"test")
		await SeaScoutFlow.run(ctx)
		assert_eq(input(ctx).remaining(), 0)
		assert_eq(ctx.rng.main.seed_state, copy.seed_state)


## 25C6D：无候选印E1h，留在MENU28。
func test_negotiate_without_candidates_prints_e1() -> void:
	var state: GameState = sea_state(Vector2i(5, 0))
	var ctx: FlowContext = context(
		state,
		[
			{"expect": "sea.menu28", "choose": 1},
			{"expect": "show_text:" + SeaNegotiateFlow.NONE},
			{"expect": "sea.menu28", "cancelled": true},
		]
	)
	await CommandMenuFlow.run(ctx, &"sea.menu28")
	assert_eq(input(ctx).remaining(), 0)


## 2537B..2545B：无目的印D8h；目的0..10各印一句后回到名单；不开战、不推进时间。
func test_negotiate_lines_follow_objective() -> void:
	for objective: int in [0xff, 0, 2, 5, 10]:
		var state: GameState = sea_state()
		other(state).objective = objective
		other(state).objective_argument = 0 if objective != 5 else 2
		var expected: String = (
			"show_text:" + SeaNegotiateFlow.IDLE if objective == 0xff else line(objective)
		)
		var ctx: FlowContext = context(
			state,
			[
				{"expect": "voyage.negotiate.target", "choose": 0},
				{"expect": expected},
				{"expect": "voyage.negotiate.target", "cancelled": true},
			]
		)
		var tick: int = state.calendar.tick
		await SeaNegotiateFlow.run(ctx)
		assert_eq(input(ctx).remaining(), 0)
		assert_eq((ctx.services.combat as RecordingCombat).setups.size(), 0)
		assert_eq(state.calendar.tick, tick)
		# 契约 29（25384/253C7）：对方提督画在右下，说完关窗。
		assert_eq(
			input(ctx).portraits,
			[
				[
					DialogPortrait.Kind.PERSON,
					other(state).admiral_id,
					DialogPortrait.Slot.LOWER_RIGHT,
					0
				],
				[DialogPortrait.Kind.NONE, -1, DialogPortrait.Slot.LOWER_RIGHT, 1]
			]
		)


## 253A9..25492：目的5..7追的是主角时按11说A1h，对方为攻方开战，关闭MENU28。
func test_hunting_hero_turns_hostile_and_closes_menu() -> void:
	var state: GameState = sea_state()
	other(state).objective = 6
	other(state).objective_argument = state.player.hero_id
	var ctx: FlowContext = context(
		state,
		[
			{"expect": "sea.menu28", "choose": 1},
			{"expect": "voyage.negotiate.target", "choose": 0},
			{"expect": line(11)},
		]
	)
	var result: FlowResult = await CommandMenuFlow.run(ctx, &"sea.menu28")
	assert_eq(input(ctx).remaining(), 0)
	var setups: Array[BattleSetup] = (ctx.services.combat as RecordingCombat).setups
	assert_eq(setups.size(), 1)
	assert_eq(setups[0].attacker_fleet_uid, other(state).uid)
	assert_eq(setups[0].defender_fleet_uid, state.player_fleet().uid)
	var code: int = result.data.get("battle_result", -1)
	assert_eq(code, 0)


## 2534D：无公共剧情时不进买图门。
func test_story_gate_needs_public_phase() -> void:
	var state: GameState = sea_state()
	state.story.public_phase = 0
	assert_false(SeaNegotiateFlow.story_gate(context(state, []), 1))


## A2 海上 11：交涉期间发“显示／收起遭遇舰队”表现事件（界面画遭遇卡），不改对白与结果。
func test_negotiate_cues_encounter_card() -> void:
	var state: GameState = sea_state()
	other(state).objective = 0xff
	var ctx: FlowContext = context(
		state,
		[
			{"expect": "voyage.negotiate.target", "choose": 0},
			{"expect": "show_text:" + SeaNegotiateFlow.IDLE},
			{"expect": "voyage.negotiate.target", "cancelled": true},
		]
	)
	var seen: Array[GameEvent] = []
	ctx.events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type in [SeaEncounterCue.SHOWN, SeaEncounterCue.HIDDEN]:
				seen.append(event)
	)
	await SeaNegotiateFlow.run(ctx)
	assert_eq(seen.size(), 2)
	assert_eq(seen[0].type, SeaEncounterCue.SHOWN)
	var uid: int = seen[0].data["fleet_uid"]
	var layout: StringName = seen[0].data["layout"]
	var hostile: bool = seen[0].data["hostile"]
	assert_eq(uid, other(state).uid)
	assert_eq(layout, &"talk")
	assert_false(hostile)
	assert_eq(seen[1].type, SeaEncounterCue.HIDDEN)


## A2 海上 08：点船快捷环（目标已选）——侦察直接出情报窗，交涉直接说话，都不出名单；够不着或夜间不执行。
func test_quick_flow_skips_target_lists() -> void:
	var state: GameState = sea_state()
	other(state).objective = 0xff
	var uid: int = other(state).uid
	var ctx: FlowContext = context(
		state,
		[
			{"expect": "voyage.scout.panel", "cancelled": true},
			{"expect": "show_text:" + SeaNegotiateFlow.IDLE},
		]
	)
	assert_eq(SeaQuickFlow.blocked(state, uid, SeaQuickFlow.Kind.SCOUT), &"")
	await SeaQuickFlow.run(ctx, SeaQuickFlow.encode(uid, SeaQuickFlow.Kind.SCOUT))
	await SeaQuickFlow.run(ctx, SeaQuickFlow.encode(uid, SeaQuickFlow.Kind.NEGOTIATE))
	assert_eq(input(ctx).remaining(), 0)
	state.calendar.tick = 0
	assert_eq(SeaQuickFlow.blocked(state, uid, SeaQuickFlow.Kind.ATTACK), SeaQuickFlow.NIGHT)
	other(state).world_x = 60
	assert_eq(SeaQuickFlow.blocked(state, uid, SeaQuickFlow.Kind.NEGOTIATE), SeaQuickFlow.FAR)
	assert_eq(SeaQuickFlow.blocked(state, -3, SeaQuickFlow.Kind.SCOUT), SeaQuickFlow.FAR)
	await SeaQuickFlow.run(ctx, SeaQuickFlow.encode(uid, SeaQuickFlow.Kind.NEGOTIATE))
	assert_eq(input(ctx).remaining(), 0, "够不着时什么都不做")


func test_docked_scout_and_action_reasons() -> void:
	var state: GameState = sea_state()
	var target: Fleet = other(state)
	var ctx: FlowContext = context(state, [])
	target.status_condition_4 = true
	assert_eq(
		SeaQuickFlow.blocked(state, target.uid, SeaQuickFlow.Kind.ATTACK), SeaQuickFlow.DOCKED
	)
	assert_eq(SeaQuickFlow.blocked(state, target.uid, SeaQuickFlow.Kind.SCOUT), &"")
	assert_eq(SeaScoutFlow.panel(ctx, target).title.id, &"ui:sea.quick.moored")
	target.status_condition_4 = false
	var tiles := PackedByteArray()
	tiles.resize(10000)
	tiles[4141] = 0x74
	var map := WorldMapDef.new(100, 100, tiles)
	assert_eq(
		SeaQuickFlow.blocked(state, target.uid, SeaQuickFlow.Kind.NEGOTIATE, map),
		SeaQuickFlow.DOCKED
	)
	target.world_x = 50
	assert_eq(
		SeaQuickFlow.blocked(state, target.uid, SeaQuickFlow.Kind.NEGOTIATE, map), SeaQuickFlow.FAR
	)
