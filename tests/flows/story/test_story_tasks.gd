# 需求：REQ-M09-TASKS   验收：ACC-M09-TASKS、ACC-M09-VM、ACC-X-STORY-STATIC
extends GutTest


func _context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events, StoryService.new())
	)


func _oracle() -> Dictionary:
	return JSON.parse_string(PackFiles.read_text("res://tests/oracles/story/tasks.json"))


func _response(code: int, confirm: bool = false, value: int = 0) -> Dictionary:
	return {
		"expect": ("confirm:" if confirm else "show_text:") + String(TaskUi.text(code).id),
		"choose": value
	}


func _set_ui(ctx: FlowContext, answers: Array[Dictionary]) -> ScriptedInteraction:
	var ui: ScriptedInteraction = ScriptedInteraction.new(answers, fail_test)
	ctx.ui = UiPort.new(ui, ctx.rng)
	return ui


func _descriptor(
	scope: String,
	chapter: int,
	section: int,
	selector: int,
	nodes: Dictionary,
	start: String = "start"
) -> Dictionary:
	return {
		"pack": "original",
		"hero_id": -1 if scope == "public" else 0,
		"script":
		{
			"entries":
			[
				{
					"id": scope + str(selector),
					"scope": scope,
					"chapter": chapter,
					"section": section,
					"trigger":
					{"kind": "town_context", "params": {"activity": "town_activity_%d" % selector}},
					"start": start
				}
			],
			"nodes": nodes
		}
	}


func _assign(slot: int, value: int, next: String = "end") -> Dictionary:
	return {
		"op": "assign",
		"target": {"kind": "variable", "name": "v%d" % slot},
		"value": {"kind": "literal", "value": value},
		"width_bits": 16,
		"successors": [next]
	}


## ACC-M09-TASKS-C03、ACC-M06-SERVICE-C33
func test_guild_row_snapshot_seed_restore_accept_and_cancel_without_rebuilding_candidates() -> void:
	var ctx: FlowContext = _context()
	var values: Array[int] = ctx.state.story.public_values
	values[0] = 2
	values[1] = 2
	values[2] = 4
	values[5] = 345
	ctx.services.story.scripts = [
		_descriptor(
			"public", 0, 5, 6, {"start": _assign(6, 5), "end": {"op": "end", "successors": []}}
		)
	]
	var ui: ScriptedInteraction = _set_ui(ctx, [{"expect": "story.tasks", "choose": 2}])
	var result: FlowResult = await ctx.services.story.run_task_accept(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(values[8], 345)
	assert_eq(ctx.state.story.public_phase, 5)
	assert_eq(ui.menus[0].options.size(), 3)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))
	ctx.state.story.public_phase = 0
	values[8] = 789
	_set_ui(ctx, [{"expect": "story.tasks", "cancelled": true}])
	await ctx.services.story.run_task_accept(ctx, 0)
	assert_eq(values[8], 789)
	assert_eq(ctx.state.story.public_phase, 0)


## ACC-M09-TASKS-C04
func test_guild_rejected_f8_uses_v6_and_does_not_regenerate_local_types() -> void:
	var ctx: FlowContext = _context()
	ctx.state.story.public_values[0] = 2
	ctx.services.story.scripts = [
		_descriptor(
			"public",
			0,
			3,
			6,
			{
				"start": _assign(0, 4, "reject"),
				"reject": {"op": "native", "command": "f8", "args": {}, "successors": []}
			}
		)
	]
	var ui: ScriptedInteraction = _set_ui(
		ctx,
		[
			{"expect": "story.tasks", "choose": 0},
			{"expect": "story.tasks", "choose": 0},
			{"expect": "story.tasks", "cancelled": true}
		]
	)
	await ctx.services.story.run_task_accept(ctx, 0)
	assert_eq(ui.menus.size(), 3)
	assert_eq(ctx.state.story.public_phase, 0)
	var count: int = 0
	for event: GameEvent in ctx.events.history():
		if event.type == &"story.event_started":
			count += 1
	assert_eq(count, 2, "second selection still section3 despite V0 overwritten to4")


## ACC-M09-TASKS-C18、ACC-M06-SERVICE-C33
func test_palace_home_country_noncapital_then_personal_veto_blocks_public_report() -> void:
	var ctx: FlowContext = _context()
	ctx.state.settings.enabled_option_6 = true
	ctx.state.story.public_values[30] = 11
	StoryVars.new(ctx.state.story, "public").set_flag("flag_17", true)
	NationDomain.location(ctx.state, 12).nation_id = 0
	ctx.state.person(0).nation_id = 0
	ctx.services.story.scripts = [
		_descriptor(
			"public",
			11,
			0,
			5,
			{"start": {"op": "native", "command": "f0", "args": {}, "successors": []}}
		),
		_descriptor(
			"personal",
			0,
			0,
			21,
			{"start": {"op": "native", "command": "f8", "args": {}, "successors": []}}
		)
	]
	var result: FlowResult = await ctx.services.story.run_palace_tasks(ctx, 12)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.story.public_phase, 267)
	var finished: Array[String] = []
	for event: GameEvent in ctx.events.history():
		if event.type == &"story.event_finished":
			finished.append(event.data["entry"])
	assert_eq(finished, ["public5", "personal21"])
	var normal: bool = result.data.get("normal_return", true)
	assert_false(normal)


## ACC-M09-TASKS-C10
## ACC-M09-TASKS-C22
func test_debt_cash_exceeds_e6_cap_luck_equality_and_repeated_action_is_not_collected_twice(
) -> void:
	var ctx: FlowContext = _context()
	ctx.state.story.public_phase = 5
	ctx.state.story.public_values[6] = 5
	ctx.state.story.public_values[17] = 79
	ctx.state.story.public_values[18] = 1
	ctx.state.story.public_values[19] = 2
	ctx.state.person(0).luck = 30
	ctx.state.player.money = 600000000
	var rng: TestSequenceRng = TestSequenceRng.new([30])
	ctx.rng.main = rng
	_set_ui(ctx, [_response(0x260), _response(0x261), _response(0x266)])
	var result: FlowResult = await TaskNativeFlow.action(ctx, 79)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.player.money, 600100000)
	assert_eq(ctx.state.story.public_values[18], 0)
	assert_eq(rng.bounds, [100])
	assert_false(TaskNativeFlow.matches(ctx, 79))
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M09-TASKS-C10
## ACC-M09-TASKS-C23
func test_debt_escape_same_port_keeps_principal_and_ends_menu() -> void:
	var ctx: FlowContext = _context()
	ctx.state.story.public_values[19] = 7
	ctx.state.story.public_values[18] = 1
	ctx.state.person(0).luck = 0
	ctx.state.person(79).port_id = 7
	var rng: TestSequenceRng = TestSequenceRng.new([99, 0, 7])
	ctx.rng.main = rng
	var cash: int = ctx.state.player.money
	_set_ui(ctx, [_response(0x260), _response(0x262), _response(0x265)])
	var result: FlowResult = await TaskNativeFlow.collect_debt(ctx, 79)
	var keep: bool = result.data.get("keep_menu", true)
	assert_false(keep)
	assert_eq(ctx.state.person(79).port_id, 7)
	assert_eq(ctx.state.player.money, cash)
	assert_eq(ctx.state.story.public_values[18], 1)
	assert_eq(rng.bounds, [100, 3, 42])


## ACC-M09-TASKS-C15
## ACC-M09-TASKS-C25
func test_map_refusal_full_bag_then_first_free_slot_and_discovery_write() -> void:
	var ctx: FlowContext = _context()
	ctx.state.story.public_values[18] = 90
	ctx.state.player.money = 2000
	_set_ui(ctx, [_response(0x25c), _response(0x25d, true, 0)])
	await TaskNativeFlow.buy_map(ctx)
	assert_eq(ctx.state.player.money, 2000)
	ctx.state.party.item_ids.fill(1)
	var ui: ScriptedInteraction = _set_ui(
		ctx, [_response(0x25c), _response(0x25d, true, 1), _response(0x25e), _response(0x370)]
	)
	await TaskNativeFlow.buy_map(ctx)
	assert_eq(ui.texts.size(), 3)
	assert_eq(ctx.state.player.money, 2000)
	ctx.state.party.item_ids[3] = -1
	ctx.state.items[80].rating_or_discovery = 7
	ctx.state.discoveries[7].discovered = false
	_set_ui(ctx, [_response(0x25c), _response(0x25d, true, 1), _response(0x25e)])
	await TaskNativeFlow.buy_map(ctx)
	assert_eq(ctx.state.party.item_ids[3], 80)
	assert_eq(ctx.state.player.money, 1000)
	assert_true(ctx.state.discoveries[7].discovered)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M09-TASKS-C05
## ACC-M09-TASKS-C15
## ACC-M09-TASKS-C24
func test_clue_main_one_roll_kept_and_rejected_person_sample_repeats_without_half_redraw() -> void:
	var ctx: FlowContext = _context()
	ctx.state.story.public_values[6] = 11
	ctx.state.story.public_values[16] = 0
	ctx.state.story.public_values[17] = 255
	ctx.state.story.public_values[18] = 90
	ctx.state.story.public_values[23] = 0
	ctx.state.person(79).port_id = -1
	ctx.state.person(80).port_id = 4
	var rng: TestSequenceRng = TestSequenceRng.new([0, 0, 1])
	ctx.rng.main = rng
	_set_ui(ctx, [_response(0x254), _response(0x255)])
	await TaskNativeFlow.guild_help(ctx, 0)
	assert_eq(ctx.state.story.public_values[17], 80)
	assert_eq(rng.bounds, [1, 41, 41])


func test_route_phase_does_not_claim_reached_ending_and_owner_rebind_clears_observation() -> void:
	var ctx: FlowContext = _context()
	for row: Dictionary in _oracle()["endings"]:
		var kind: int = row["parameter"]
		ctx.state.player.hero_id = kind
		var stage: String = row["stage_id"]
		ctx.state.story.personal_phase = (
			stage.get_slice(":", 3).to_int() | (stage.get_slice(":", 5).to_int() << 8)
		)
		var progress: RouteProgress = ctx.services.story.get_route_progress()
		assert_eq(progress.ending_kind, kind)
		assert_false(progress.at_ending_node)
		var identifier: String = row["node_id"]
		assert_eq(progress.ending_node, identifier)
		ctx.services.story.runner.last_ending_state = ctx.state
		ctx.services.story.runner.last_ending_node = identifier
		assert_true(ctx.services.story.get_route_progress().at_ending_node)
		ctx.services.story.bind_state(GameState.from_dict(ctx.state.to_dict()))
		assert_false(ctx.services.story.get_route_progress().at_ending_node)
		ctx.services.story.bind_state(ctx.state)


## ACC-M09-TASKS-C17
## ACC-M09-VM-C14
func test_all_twelve_modes_forty_seven_branch_ids_and_six_real_f4_nodes_exist() -> void:
	var root: String = OS.get_environment("NEWKOUKAI2_DATA")
	if root.is_empty():
		pending("本机原版转换数据未配置")
		return
	var service: StoryService = StoryCatalog.load_from(root, GameData.load_from(root))
	assert_not_null(service)
	if service == null:
		return
	var public_script: Dictionary = service.scripts[0]["script"]
	var public_nodes: Dictionary = public_script["nodes"]
	var modes: Array = _oracle()["modes"]
	assert_eq(modes.size(), 12)
	var branch_ids: Dictionary = {}
	for mode: Dictionary in modes:
		for branch: Dictionary in mode["branches"]:
			branch_ids[branch["id"]] = true
			for identifier: String in branch["nodes"]:
				assert_true(public_nodes.has(identifier), identifier)
	assert_eq(branch_ids.size(), 47)
	for row: Dictionary in _oracle()["endings"]:
		var hero: int = row["parameter"]
		var nodes: Dictionary = service.scripts[hero + 1]["script"]["nodes"]
		var node: Dictionary = nodes[row["node_id"]]
		var command: String = node["command"]
		var parameter: int = node["args"]["hero"]["_id"]
		assert_eq(command, "f4")
		assert_eq(parameter, hero)
		# Execute actual converted node; synthetic successor proves the VM terminates.
		var ctx: FlowContext = _context()
		ctx.state.player.hero_id = hero
		var copy: Dictionary = node.duplicate(true)
		copy["successors"] = ["unexpected"]
		var script: Dictionary = {
			"nodes": {row["node_id"]: copy, "unexpected": {"op": "end", "successors": []}}
		}
		var result: FlowResult = await service.runner.run(
			ctx, script, {"id": "F4", "scope": "personal", "start": row["node_id"]}
		)
		var path: Array = result.data["path"]
		assert_eq(path.size(), 1)
		assert_eq(result.kind, FlowResult.Kind.GAME_OVER)
		assert_eq(result.value, hero)


## ACC-M09-TASKS-C21
## ACC-M09-VM-C21
func test_shared_percent_chains_execute_vm_integer_operations() -> void:
	for row: Dictionary in _oracle()["independent_formula_vectors"]["percentages"]:
		var ctx: FlowContext = _context()
		ctx.state.story.public_values[20] = row["old"]
		var nodes: Dictionary = {}
		var operators: Array[String] = ["divide", "multiply", "divide", "multiply"]
		var values: Array[int] = [10, row["factor"], 10, 10]
		for i: int in 4:
			nodes[str(i)] = {
				"op": "arithmetic",
				"target": {"kind": "variable", "name": "v20"},
				"operator": operators[i],
				"value": {"kind": "literal", "value": values[i]},
				"width_bits": 16,
				"successors": [str(i + 1)]
			}
		nodes["4"] = {"op": "end", "successors": []}
		var result: FlowResult = await EventRunner.new().run(
			ctx, {"nodes": nodes}, {"id": "percent", "scope": "public", "start": "0"}
		)
		var expected: int = row["expected"]
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_eq(ctx.state.story.public_values[20], expected)


func _pub_target(ctx: FlowContext) -> void:
	for person: Person in ctx.state.persons:
		person.pub_visible = false
	var target: Person = ctx.state.person(79)
	target.pub_visible = true
	target.fleet_interaction_eligible = true
	target.fleet_link = Person.FleetLink.NONE
	target.port_id = 0
	target.loyalty = 40
	ctx.data._facilities = {"drinks": [{"id": 0, "price": 3, "name_text_id": "ui:drink"}]}
	ctx.state.port(0).drink_selector = 0
	ctx.state.story.public_phase = 11
	ctx.state.story.public_values[6] = 11
	ctx.state.story.public_values[17] = 79
	ctx.state.story.public_values[18] = 90


## ACC-M09-TASKS-C26、ACC-M06-SERVICE-C08
func test_pub_task_cancel_absent_candidate_and_failed_gate_uses_ordinary_gossip() -> void:
	var ctx: FlowContext = _context()
	_pub_target(ctx)
	ctx.rng.main.set_trace(true)
	_set_ui(ctx, [{"expect": "pub.person", "cancelled": true}])
	var before: Dictionary = ctx.state.to_dict()
	assert_eq((await PubMeetFlow.run(ctx, 0)).kind, FlowResult.Kind.CANCELLED)
	assert_eq(ctx.state.to_dict(), before)
	ctx.state.person(79).pub_visible = false
	# 2BA90 没人可见：右下随机脸（R(3FFFh) 再 7CB9 的 R(7)）再画参谋，印 27h（契约 29）。
	_set_ui(ctx, [{"expect": "show_text:ui:pub.message"}])
	assert_eq((await PubMeetFlow.run(ctx, 0)).kind, FlowResult.Kind.OK)
	assert_eq(ctx.rng.main.trace().size(), 2)
	ctx.state.person(79).pub_visible = true
	ctx.state.story.public_phase = 0
	# R7：任务门不命中后走已核普通Gossip，R8/R4取本港饮品消息，不提交任务。
	var gossip_rng: TestSequenceRng = TestSequenceRng.new([0, 0])
	ctx.rng.main = gossip_rng
	var ui: ScriptedInteraction = _set_ui(
		ctx,
		[
			{"expect": "pub.person", "choose": 79},
			{"expect": "pub.person.action", "choose": 1},
			{"expect": "show_text:" + String(PubText.message(47).id)},
			{"expect": "pub.person.action", "cancelled": true},
			{"expect": "pub.person", "cancelled": true},
		]
	)
	await PubMeetFlow.run(ctx, 0)
	assert_eq(ui.texts.size(), 1)
	assert_eq(ui.texts[0].id, PubText.message(47).id)
	assert_eq(gossip_rng.bounds, [8, 4] as Array[int])
	assert_eq(ui.remaining(), 0)
	assert_eq(ctx.state.story.public_values[18], 90)


## ACC-M09-TASKS-C26、ACC-M06-SERVICE-C08
func test_pub_drink_pays_before_task_map_refusal_without_ordinary_loyalty() -> void:
	var ctx: FlowContext = _context()
	_pub_target(ctx)
	ctx.state.player.money = 2000
	var ui: ScriptedInteraction = _set_ui(
		ctx,
		[
			{"expect": "pub.person", "choose": 79},
			{"expect": "pub.person.action", "choose": 0},
			_response(0x25c),
			_response(0x25d, true, 0),
			{"expect": "pub.person.action", "cancelled": true},
			{"expect": "pub.person", "cancelled": true},
		]
	)
	await PubMeetFlow.run(ctx, 0)
	assert_eq(ctx.state.player.money, 1997)
	assert_eq(ctx.state.person(79).loyalty, 40)
	assert_false(ctx.state.party.item_ids.has(80))
	assert_eq(ui.remaining(), 0)


## ACC-M09-TASKS-C27
func test_task_text_load_rebind_stops_before_random_or_writes() -> void:
	var ctx: FlowContext = _context()
	ctx.state.story.public_values[19] = 2
	ctx.rng.main.set_trace(true)
	var owner: GameState = ctx.state
	var replacement: GameState = GameState.from_dict(owner.to_dict())
	var ui: FacilityInteraction = FacilityInteraction.new()
	ui.on_show = func() -> void: ctx.state = replacement
	ctx.ui = UiPort.new(ui, ctx.rng)
	var result: FlowResult = await TaskNativeFlow.collect_debt(ctx, 79)
	ui.on_show = Callable()  # 测试回调捕获ctx，主动断开UI引用环。
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(ctx.rng.main.trace().size(), 0)
	assert_eq(replacement.player.money, owner.player.money)


## ACC-M09-TASKS-C08
## ACC-M09-TASKS-C20
## ACC-M09-TASKS-C30
func test_real_letter_report_uses_wrap_before_fame_cap_and_f1_clears_only_flags() -> void:
	var root: String = OS.get_environment("NEWKOUKAI2_DATA")
	if root.is_empty():
		pending("本机转换内容未配置")
		return
	var service: StoryService = StoryCatalog.load_from(root, GameData.load_from(root))
	for vector: Dictionary in _oracle()["independent_formula_vectors"]["fame"]:
		var ctx: FlowContext = _context()
		ctx.services.story = service
		service.bind_state(ctx.state)
		ctx.state.settings.enabled_option_6 = true
		ctx.state.story.public_phase = 3
		ctx.state.story.public_values[6] = 3
		ctx.state.story.public_values[16] = 0
		ctx.state.story.public_values[21] = 700
		ctx.state.story.public_values[22] = vector["reward"]
		ctx.state.story.public_values[40] = 123
		ctx.state.hero_fame[0].trade = vector["old"]
		StoryVars.new(ctx.state.story, "public").set_flag("flag_1", true)
		var ui: FacilityInteraction = FacilityInteraction.new()
		ctx.ui = UiPort.new(ui, ctx.rng)
		var cash: int = ctx.state.player.money
		var result: FlowResult = await service.run_task_report(ctx, 0)
		var expected: int = vector["expected"]
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_eq(ctx.state.hero_fame[0].trade, expected)
		assert_eq(ctx.state.player.money, cash + 700)
		assert_eq(ctx.state.story.public_phase, 0)
		assert_eq(ctx.state.story.public_values[40], 123)
		assert_false(StoryVars.new(ctx.state.story, "public").flag("flag_1"))


## ACC-M09-TASKS-C28
func test_text_id_table_matches_independently_read_original_message_index() -> void:
	for row: Dictionary in _oracle()["texts"]:
		var code: int = row["code"]
		var id: String = row["id"]
		assert_eq(String(TaskUi.text(code).id), id)


## ACC-M09-TASKS-C27
## ACC-M09-VM-C17
func test_vm_ui_load_prevents_pending_exit_and_following_write() -> void:
	var ctx: FlowContext = _context()
	var owner: GameState = ctx.state
	var replacement: GameState = GameState.from_dict(owner.to_dict())
	var ui: FacilityInteraction = FacilityInteraction.new()
	ui.on_show = func() -> void: ctx.state = replacement
	ctx.ui = UiPort.new(ui, ctx.rng)
	var nodes: Dictionary = {
		"start": {"op": "native", "command": "f1", "args": {}, "successors": ["show"]},
		"show": {"op": "say", "text_id": "ui:test", "successors": ["write"]},
		"write": _assign(18, 99),
		"end": {"op": "end", "successors": []}
	}
	var result: FlowResult = await EventRunner.new().run(
		ctx, {"nodes": nodes}, {"id": "load", "scope": "public", "start": "start"}
	)
	ui.on_show = Callable()
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(owner.story.public_values[18], 0)
	assert_eq(replacement.story.public_values[18], 0)
	assert_eq(replacement.story.public_phase, 0)


## ACC-M09-TASKS-C08
## ACC-M09-TASKS-C19
func test_real_letter_deadline_is_inclusive_and_stepwise_word_wrapped() -> void:
	var root: String = OS.get_environment("NEWKOUKAI2_DATA")
	if root.is_empty():
		pending("本机转换内容未配置")
		return
	var service: StoryService = StoryCatalog.load_from(root, GameData.load_from(root))
	for late: bool in [false, true]:
		var ctx: FlowContext = _context()
		ctx.services.story = service
		ctx.state.settings.enabled_option_6 = true
		ctx.state.story.public_phase = 3
		ctx.state.story.public_values[6] = 3
		ctx.state.story.public_values[16] = 0
		ctx.state.story.public_values[17] = 1
		ctx.state.calendar.year_offset = 255
		ctx.state.calendar.month = 12
		ctx.state.calendar.day = 30
		# 独立整数式：((255*12+12)*30+30) mod65536 =26654。
		ctx.state.story.public_values[24] = 26653 if late else 26654
		ctx.ui = UiPort.new(FacilityInteraction.new(), ctx.rng)
		var result: FlowResult = await service.run_task_report(ctx, 1)
		var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_eq(ctx.state.story.public_values[25], 26654)
		assert_eq(bank.flag("flag_1"), not late)
		assert_eq(bank.flag("flag_2"), late)


## ACC-M09-TASKS-C15
func test_real_treasure_turnin_removes_first_item_five_payments_and_byte_rank_wrap() -> void:
	var root: String = OS.get_environment("NEWKOUKAI2_DATA")
	if root.is_empty():
		pending("本机转换内容未配置")
		return
	var service: StoryService = StoryCatalog.load_from(root, GameData.load_from(root))
	var ctx: FlowContext = _context()
	ctx.services.story = service
	ctx.state.settings.enabled_option_6 = true
	ctx.state.story.public_phase = 11 | (2 << 8)
	ctx.state.story.public_values[6] = 11
	ctx.state.story.public_values[18] = 90
	ctx.state.story.public_values[40] = 0
	ctx.state.person(0).nation_id = 0
	ctx.state.player_fleet().home_port_id = 0
	ctx.state.player_fleet().world_x = ctx.data.port(0).world_x
	ctx.state.player_fleet().world_y = ctx.data.port(0).world_y
	ctx.state.party.item_ids[2] = 90
	ctx.state.party.item_ids[5] = 90
	ctx.state.discoveries[0].content = 90
	ctx.state.hero_fame[0].rank = 255
	ctx.state.player.money = 123
	ctx.ui = UiPort.new(FacilityInteraction.new(), ctx.rng)
	var result: FlowResult = await TaskDispatch.run(ctx, service, 0, 21, "public")
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.party.item_ids[2], -1)
	assert_eq(ctx.state.party.item_ids[5], 90)
	assert_eq(ctx.state.player.money, 100123)
	assert_eq(ctx.state.story.public_values[40], 1)
	assert_eq(ctx.state.hero_fame[0].rank, 0)
	assert_true(ctx.state.discoveries[0].reported)
	assert_eq(ctx.state.story.public_phase, 0)


## ACC-M09-TASKS-C01
func test_offers_need_public_chapter_zero_single_invitation_and_original_type_domain() -> void:
	var ctx: FlowContext = _context()
	var values: Array[int] = ctx.state.story.public_values
	values[0] = 0
	values[1] = 4
	values[2] = 2
	values[3] = 11
	values[4] = 12
	values[5] = 13
	var offers: Array[TaskOffer] = TaskRules.offers(ctx.state, 7)
	assert_eq(offers.size(), 3)
	var modes: Array[int] = []
	var seeds: Array[int] = []
	for offer: TaskOffer in offers:
		modes.append(offer.mode)
		seeds.append(offer.seed_snapshot)
		assert_eq(offer.port_id, 7)
	assert_eq(modes, [1, 5, 3] as Array[int], "行 type 0..4 映射模式 1..5")
	assert_eq(seeds, [11, 12, 13] as Array[int])
	# 进行中任务（公共章非0）不列候选；节号不影响。
	ctx.state.story.public_phase = 0x0300
	assert_eq(TaskRules.offers(ctx.state, 7).size(), 3)
	ctx.state.story.public_phase = 1
	assert_true(TaskRules.offers(ctx.state, 7).is_empty())
	ctx.state.story.public_phase = 0
	var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
	bank.set_flag("flag_16", true)
	assert_eq(TaskRules.offers(ctx.state, 7).size(), 3, "仅 B16 不拦截")
	bank.set_flag("flag_17", true)
	assert_true(TaskRules.offers(ctx.state, 7).is_empty())
	bank.set_flag("flag_16", false)
	bank.set_flag("flag_17", false)
	values[1] = 5
	Diagnostics.clear()
	assert_true(TaskRules.offers(ctx.state, 7).is_empty(), "type 5 超出原版 0..4 域")
	var code: StringName = Diagnostics.history()[-1].code
	assert_eq(code, &"story.task_candidate_outside_original_domain")


## ACC-M09-TASKS-C05
func test_guild_with_active_task_or_double_invitation_only_shows_original_notices() -> void:
	var ctx: FlowContext = _context()
	ctx.state.story.public_phase = 3
	ctx.state.story.public_values[6] = 3
	ctx.state.story.public_values[16] = 5
	ctx.rng.main.set_trace(true)
	_set_ui(ctx, [_response(0x3a3)])
	assert_eq((await ctx.services.story.run_task_accept(ctx, 5)).kind, FlowResult.Kind.OK)
	var ui: ScriptedInteraction = _set_ui(ctx, [_response(0x152)])
	await ctx.services.story.run_task_accept(ctx, 0)
	assert_eq(ui.texts[0].args.size(), 1, "外港提示带委托港名")
	# 宝物任务已持有藏宝图或宝物：只提示 0x253，不抽线索。
	ctx.state.story.public_phase = 11
	ctx.state.story.public_values[6] = 11
	ctx.state.story.public_values[18] = 90
	ctx.state.party.item_ids[0] = 80
	_set_ui(ctx, [_response(0x253)])
	await ctx.services.story.run_task_accept(ctx, 0)
	assert_eq(ctx.rng.main.trace().size(), 0)
	# 无进行中任务但 B16/B17 均置位：本国文案 0x19A+国别 后接 0x3A4。
	ctx.state.story.public_phase = 0
	ctx.state.person(0).nation_id = 2
	var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
	bank.set_flag("flag_16", true)
	bank.set_flag("flag_17", true)
	ui = _set_ui(ctx, [_response(0x19c), _response(0x3a4)])
	await ctx.services.story.run_task_accept(ctx, 0)
	assert_eq(ui.remaining(), 0)
	assert_eq(ui.menus.size(), 0, "不列候选菜单")
