# 需求：REQ-M09-VM   验收：ACC-M09-VM、ACC-X-STORY-STATIC
extends GutTest


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)


func run_native(ctx: FlowContext, command: String, args: Dictionary) -> FlowResult:
	var nodes: Dictionary = {
		"start": {"op": "native", "command": command, "args": args, "successors": ["end"]},
		"end": {"op": "end", "successors": []}
	}
	return await EventRunner.new().run(
		ctx, {"nodes": nodes}, {"id": "test", "scope": "personal", "start": "start"}
	)


func variable(index: int) -> Dictionary:
	return {"kind": "variable", "name": "v%d" % index}


## ACC-M09-VM-C47
func test_ca_uses_request_and_preserves_all_random_sources() -> void:
	var ctx: FlowContext = context()
	var before: Array[int] = [
		ctx.rng.main.seed_state, ctx.rng.story.seed_state, ctx.rng.ext.seed_state
	]
	await run_native(ctx, "ca", {"track": 21})
	assert_eq([ctx.rng.main.seed_state, ctx.rng.story.seed_state, ctx.rng.ext.seed_state], before)
	var event: GameEvent
	for item: GameEvent in ctx.events.history():
		if item.type == &"audio.music":
			event = item
	assert_not_null(event)
	if event == null:
		return
	assert_eq(event.type, &"audio.music")
	var track: int = event.data["track"]
	var restart_off: bool = event.data["restart_off"]
	assert_eq(track, 21)
	assert_true(restart_off)


## ACC-M09-VM-C35、ACC-X-WIDTH-C09
func test_task_money_signed_word_cap_and_e7_floor() -> void:
	var ctx: FlowContext = context()
	ctx.state.player.money = 0
	ctx.state.story.personal_values[0] = 65535
	await run_native(ctx, "e6", {"value": variable(0)})
	assert_eq(ctx.state.player.money, 600000000)
	ctx.state.player.money = 100
	ctx.state.story.personal_values[0] = 101
	await run_native(ctx, "e7", {"value": variable(0)})
	assert_eq(ctx.state.player.money, 0)
	ctx.state.player.money = 100
	ctx.state.story.personal_values[0] = 100
	await run_native(ctx, "e7", {"value": variable(0)})
	assert_eq(ctx.state.player.money, 0)
	ctx.state.player.money = 101
	await run_native(ctx, "e7", {"value": variable(0)})
	assert_eq(ctx.state.player.money, 1)


## ACC-M09-VM-C15
func test_f4_0f_returns_career_terminal_and_preserves_bit40() -> void:
	var ctx: FlowContext = context()
	ctx.state.settings.enabled_option_1 = true
	ctx.state.settings.enabled_option_6 = true
	var result: FlowResult = await run_native(ctx, "f4", {"hero": {"_id": 15}})
	assert_eq(result.kind, FlowResult.Kind.GAME_OVER)
	assert_false(ctx.state.settings.enabled_option_1)
	assert_true(ctx.state.settings.enabled_option_6)
	assert_eq(result.value, 15)


## ACC-M09-VM-C37
func test_ee_is_free_cargo_not_crew() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = ctx.state.player_fleet()
	var desc: FleetShip = fleet.ships[0]
	var ship: Ship = ctx.state.ship(desc.ship_uid)
	var inventory: ShipInventory = ShipRules.inventory(ctx.state, ship.uid)
	ship.cargo_capacity = 100
	desc.crew = 999
	inventory.water = 27
	inventory.food = 31
	inventory.materials = 4
	inventory.ammunition = 5
	inventory.cargo_goods_ids = [1, -1, -1, -1, -1]
	inventory.cargo_amounts = [6, 777, 0, 0, 0]
	await run_native(ctx, "ee", {"destination": variable(9)})
	assert_eq(ctx.state.story.personal_values[9], 80)
	desc.activity = 2
	await run_native(ctx, "ee", {"destination": variable(9)})
	assert_eq(ctx.state.story.personal_values[9], 0)


## ACC-M09-VM-C14
func test_six_f4_clear_only_two_settings_and_terminate_before_pending_exits() -> void:
	for kind: int in 6:
		var ctx: FlowContext = context()
		ctx.state.settings.enabled_option_1 = true
		ctx.state.settings.enabled_option_6 = true
		ctx.state.settings.enabled_option_2 = true
		ctx.state.settings.text_delay = 7
		var nodes: Dictionary = {
			"f0": {"op": "native", "command": "f0", "args": {}, "successors": ["f1"]},
			"f1": {"op": "native", "command": "f1", "args": {}, "successors": ["f4"]},
			"f4":
			{
				"op": "native",
				"command": "f4",
				"args": {"hero": {"_id": kind}},
				"successors": ["unexpected"]
			},
			"unexpected":
			{
				"op": "native",
				"command": "eb",
				"args": {"upper_bound": 100, "destination": variable(9)},
				"successors": []
			}
		}
		var result: FlowResult = await EventRunner.new().run(
			ctx, {"nodes": nodes}, {"id": "ending", "scope": "personal", "start": "f0"}
		)
		assert_eq(result.kind, FlowResult.Kind.GAME_OVER)
		var actual_kind: Variant = result.data["kind"]
		var actual_path: Array = result.data["path"]
		var kind_matches: bool = actual_kind == kind
		assert_true(kind_matches)
		assert_eq(actual_path, ["f0", "f1", "f4"])
		assert_eq(ctx.state.story.personal_phase, 0)
		assert_false(ctx.state.settings.enabled_option_1)
		assert_false(ctx.state.settings.enabled_option_6)
		assert_true(ctx.state.settings.enabled_option_2)
		assert_eq(ctx.state.settings.text_delay, 7)
		var ending: Array[GameEvent] = ctx.events.history().filter(
			func(e: GameEvent) -> bool: return e.type == &"story.ending"
		)
		assert_eq(ending.size(), 1)
		var event_kind: Variant = ending[0].data["kind"]
		var event_matches: bool = event_kind == kind
		assert_true(event_matches)


## ACC-M09-VM-C36
func test_load_preserves_request_and_prefers_same_goods_over_empty() -> void:
	var ctx: FlowContext = context()
	var cargo: ShipInventory = ctx.state.inventories[0]
	cargo.cargo_goods_ids = [-1, 1, -1, -1, -1]
	cargo.cargo_amounts = [9, 10, 0, 0, 0]
	ctx.state.story.personal_values[0] = 257
	ctx.state.story.personal_values[1] = 3
	var result: FlowResult = await run_native(
		ctx, "e2", {"goods": variable(0), "amount": variable(1)}
	)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(cargo.cargo_amounts, [0, 13, 0, 0, 0])
	assert_eq(cargo.cargo_goods_ids[0], -1)
	assert_eq(ctx.state.story.personal_values[1], 3)


## ACC-M09-VM-C36
func test_unload_returns_remaining_and_zero_request_queries() -> void:
	for request: int in [0, 3, 20]:
		var ctx: FlowContext = context()
		var cargo: ShipInventory = ctx.state.inventories[0]
		cargo.cargo_goods_ids = [1, -1, -1, -1, -1]
		cargo.cargo_amounts = [10, 0, 0, 0, 0]
		ctx.state.story.personal_values[0] = 1
		ctx.state.story.personal_values[1] = request
		await run_native(ctx, "e3", {"goods": variable(0), "amount": variable(1)})
		assert_eq(ctx.state.story.personal_values[1], maxi(0, 10 - request))
		assert_eq(cargo.cargo_amounts[0], maxi(0, 10 - request))
		assert_eq(cargo.cargo_goods_ids[0], -1 if request >= 10 else 1)


## ACC-M09-VM-C36
func test_same_slot_unload_captures_both_inputs_before_clear() -> void:
	var ctx: FlowContext = context()
	ctx.state.inventories[0].cargo_goods_ids[0] = 3
	ctx.state.inventories[0].cargo_amounts[0] = 10
	ctx.state.story.personal_values[0] = 3
	await run_native(ctx, "e3", {"goods": variable(0), "amount": variable(0)})
	assert_eq(ctx.state.story.personal_values[0], 7)


## ACC-M09-VM-C40
func test_join_uses_immediate_person_and_preserves_full_roster_partial_effect() -> void:
	var ctx: FlowContext = context()
	ctx.state.party.person_ids.fill(1)
	ctx.state.party.wages_tens.fill(7)
	ctx.state.person(0).port_id = 9
	ctx.state.person(2).loyalty = 31
	ctx.state.story.personal_values[2] = 33
	await run_native(ctx, "fb", {"person": {"kind": "person", "_id": 2}})
	assert_false(ctx.state.party.person_ids.has(2))
	assert_eq(ctx.state.person(2).post, Person.Post.UNASSIGNED)
	assert_eq(ctx.state.person(2).port_id, 9)
	assert_eq(ctx.state.person(2).loyalty, 31)
	assert_eq(ctx.state.party.wages_tens[0], 7)
	assert_eq(ctx.state.person(33).post, Person.Post.UNEMPLOYED)


## ACC-M09-VM-C39
func test_gift_reservation_survives_activation_failure_then_uses_automatic_candidate() -> void:
	var ctx: FlowContext = context()
	await run_native(
		ctx, "f9", {"ship_type": {"kind": "ship_type", "_id": 0}, "unused_argument": 255}
	)
	var desc: FleetShip = ctx.state.player_fleet().ships[1]
	assert_eq(desc.activity, 2)
	assert_eq(desc.crew, 0)
	assert_false(ctx.services.fleet.activate_gift(""))
	assert_eq(desc.activity, 2)
	ctx.state.party.person_ids[0] = 2
	ctx.state.person(2).post = Person.Post.UNASSIGNED
	# 原船已由主角任船长；自动名单从名册选2。
	assert_true(ctx.services.fleet.activate_gift("试验船"))
	assert_eq(desc.activity, 1)
	assert_eq(ShipRules.inventory(ctx.state, desc.ship_uid).captain_id, 2)
	assert_eq(ctx.state.person(2).post, Person.Post.CAPTAIN)


## #332：剧情赠船的船名只记文本 ID，不把显示文本存进状态。
func test_gift_ship_name_keeps_text_id_instead_of_display_text() -> void:
	var ctx: FlowContext = context()
	await run_native(
		ctx, "f9", {"ship_type": {"kind": "ship_type", "_id": 0}, "unused_argument": 255}
	)
	var desc: FleetShip = ctx.state.player_fleet().ships[1]
	ctx.state.party.person_ids[0] = 2
	ctx.state.person(2).post = Person.Post.UNASSIGNED
	assert_true(ctx.services.fleet.activate_gift("海卢梅思二世", "dos-zh:SNR1.MES:byte:000025AF"))
	var ship: Ship = ctx.state.ship(desc.ship_uid)
	assert_eq(ship.name_text_id, "dos-zh:SNR1.MES:byte:000025AF")
	assert_eq(ship.custom_name, "")
	assert_false(ctx.services.fleet.activate_gift("", "dos-zh:SNR1.MES:byte:000025AF"))


## ACC-M09-VM-C41
func test_dollar_bindings_use_runtime_names_unsigned_slot_and_explicit_string() -> void:
	var ctx: FlowContext = context()
	var bank: StoryVars = StoryVars.new(ctx.state.story, "personal")
	var fields: StoryProjection = StoryProjection.new(ctx, bank)
	var native: StoryNativeFlow = StoryNativeFlow.new(ctx, bank, fields, ExitRequests.new(), {})
	bank.write("v1", 65535)
	ctx.state.person(0).custom_name = "$d01"
	ctx.state.person(0).last_name_text_id = "test:last"
	bank.write(
		"v2",
		fields.bind(
			{"kind": "person", "_id": 0},
			{"parts": [{"field": "Person.last_name_text_id", "value_kind": "text"}]}
		)
	)
	native.text_entries = {
		"test:template":
		{
			"text": "{0:u}/{1:s}/{2:s}/{3:s}",
			"controls": [],
			"bindings":
			[
				{"source": "$d01", "index": 0},
				{"source": "$n", "index": 1},
				{"source": "$s", "index": 2},
				{"source": "$r02", "index": 3}
			]
		},
		"test:last": {"text": "姓", "controls": []}
	}
	native.text_service = TextService.new()
	native.text_service._packages = {"zh_Hans": native.text_entries}
	assert_eq(native.text_service.plain(native.text_ref("test:template")), "65535/$d01/姓/姓")
	assert_true(fields.valid)
	bank.write("v2", 99)
	native.text_ref("test:template")
	assert_false(fields.valid)


## ACC-M09-VM-C38
func test_e8_runs_direct_duel_and_selector_six_keeps_balance() -> void:
	var ctx: FlowContext = context()
	var answers: Array[Dictionary] = []
	for turn: int in 20:
		answers.append(
			{
				"expect": "duel_input:duel.attack" if turn % 2 == 0 else "duel_input:duel.defend",
				"choose": 0
			}
		)
	ctx.ui = UiPort.new(ScriptedInteraction.new(answers, fail_test), ctx.rng)
	(ctx.services.combat as CombatService).duel_rules = CombatService.DUEL_CLASSIC
	ctx.state.person(ctx.state.player.hero_id).swordplay = 0
	ctx.state.person(ctx.state.player.hero_id).battle_level = 0
	ctx.state.person(ctx.state.player.hero_id).battle_exp = 0
	ctx.state.person(60).swordplay = 0
	ctx.state.person(60).battle_level = 0
	var result: FlowResult = await run_native(ctx, "e8", {"scenario": 60})
	assert_eq(result.kind, FlowResult.Kind.OK)
	var vars: StoryVars = StoryVars.new(ctx.state.story, "personal")
	var fields: StoryProjection = StoryProjection.new(ctx, vars)
	var balance: int = fields.evaluate({"kind": "state", "name": "duel_balance"})
	assert_eq(balance, 100)
	assert_eq(ctx.state.person(ctx.state.player.hero_id).battle_exp, 0)
	ctx.services.combat = null
	ctx.rng.main.set_trace(true)
	result = await run_native(ctx, "e8", {"scenario": 60})
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.rng.main.trace().size(), 0)
