# 需求：REQ-M08-EXPLORE   验收：ACC-M08-EXPLORE
# MOD08:DOS:EXPLORE:RULE:report/collector-contract/rumor/cartographer-*/chart/save-interface
# 补测；期望值取自研究合同与 exports/world-simulation/dos-v1/explore/arithmetic-cases.json 的手抄向量。
extends GutTest


func _context(answers: Array[Dictionary], draws: Array[int] = []) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = -1
	state.party.person_ids.fill(-1)
	state.party.item_ids.fill(-1)
	for site: DiscoveryState in state.discoveries:
		site.excluded = false
		site.discovered = false
		site.rumor = false
		site.reported = false
		site.content = 0
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)
	ctx.rng.main = TestSequenceRng.new(draws)
	return ctx


func _sequence(ctx: FlowContext) -> TestSequenceRng:
	return ctx.rng.main as TestSequenceRng


func _interaction(ctx: FlowContext) -> ScriptedInteraction:
	return ctx.ui._interaction


func _world_of(ctx: FlowContext) -> WorldService:
	return ctx.services.world


func _dialog(ctx: FlowContext) -> WorldDialog:
	return WorldDialog.new(ctx, _world_of(ctx))


func _messages(ctx: FlowContext) -> Array[int]:
	var result: Array[int] = []
	for ref: TextRef in _interaction(ctx).texts:
		if ref.id == &"ui:world.message" and not ref.args.is_empty():
			var message: int = ref.args[0]
			result.append(message)
	return result


func _event_types(ctx: FlowContext) -> Array[StringName]:
	var result: Array[StringName] = []
	for event: GameEvent in ctx.events.history():
		result.append(event.type)
	return result


func _show_answer() -> Dictionary:
	return {"expect": "show_text:ui:world.message"}


func _confirm_answer(yes: bool) -> Dictionary:
	return {"expect": "confirm:ui:world.confirm", "choose": 1 if yes else 0}


# ---------- collector ----------


## ACC-M08-EXPLORE-C28
func test_report_reward_vectors_all_difficulty_bands_and_coefficients() -> void:
	# arithmetic-cases.json collector：难度 × 系数(0..3) → (金, 名声)。
	var difficulties: PackedInt32Array = [0, 24, 25, 49, 50, 74, 75, 99, 100, 101, 255]
	var gold_c0: PackedInt32Array = [
		0, 6000, 6250, 12250, 12500, 18500, 18750, 24750, 100000, 25250, 63750
	]
	var fame: PackedInt32Array = [0, 192, 200, 392, 400, 592, 600, 792, 1500, 808, 2040]
	for index: int in difficulties.size():
		for coefficient: int in 4:
			# q==100时×4；其余金额与(5−系数)成正比。
			var gold: int = gold_c0[index] * (5 - coefficient) / 5
			assert_eq(
				ExploreRules.report_reward(difficulties[index], coefficient),
				Vector2i(gold, fame[index]),
				"q=%d c=%d" % [difficulties[index], coefficient]
			)


## ACC-M08-EXPLORE-C28
func test_report_candidates_filter_empty_484_and_message_band_and_commit_order() -> void:
	# 候选：80清、20置、10清。地点0缺20、1带80、2已报告，均不列出 → 仅484。
	var ctx: FlowContext = _context([_show_answer()])
	ctx.state.discoveries[1].excluded = true
	ctx.state.discoveries[1].discovered = true
	ctx.state.discoveries[2].discovered = true
	ctx.state.discoveries[2].reported = true
	var before: Dictionary = ctx.state.to_dict()
	await CollectorFlow.report(_dialog(ctx), ctx.state.notables[0])
	assert_eq(_messages(ctx), [484] as Array[int])
	assert_eq(ctx.state.to_dict(), before)
	# 难度24 → 486+floor(24/25)=486；现金→名声→报告位的提交顺序。
	ctx = _context(
		[_show_answer(), {"expect": "world.discovery.report", "choose": 3}, _show_answer()]
	)
	ctx.data.rows_for_test(&"discoveries")[3]["difficulty"] = 24
	ctx.state.discoveries[3].discovered = true
	ctx.state.notables[0].contract_condition_0 = true
	ctx.state.player.money = 0
	await CollectorFlow.report(_dialog(ctx), ctx.state.notables[0])
	assert_eq(_messages(ctx), [485, 486] as Array[int])
	# 486 参数：发现物名（合成数据无 COLONY 目录时为带地点号的未绑定名）、报酬。
	var reward_args: Array = _interaction(ctx).texts[1].args
	var site_name: TextRef = reward_args[1]
	assert_eq([reward_args[0], reward_args[2]], [486, 4800])
	assert_eq(site_name.id, &"ui:world.discovery_name_unbound")
	assert_eq(site_name.args, [3])
	assert_eq(ctx.state.player.money, 4800)
	assert_eq(ctx.state.hero_fame[0].adventure, 192)
	assert_true(ctx.state.discoveries[3].reported)
	var types: Array[StringName] = _event_types(ctx)
	assert_lt(types.find(&"economy.money_changed"), types.find(&"world.fame_changed"))
	assert_eq(_sequence(ctx).bounds.size(), 0)


## ACC-M08-EXPLORE-C29
func test_collector_greeting_masks_and_contract_decline_or_accept() -> void:
	# 未签约：477、Contract可用、Discovery/Rumor禁用；480后拒绝481→482且无写入。
	var ctx: FlowContext = _context(
		[
			_show_answer(),
			{"expect": "world.collector", "choose": 0},
			_show_answer(),
			_confirm_answer(false),
			_show_answer(),
			{"expect": "world.collector", "choose": 0},
			_show_answer(),
			_confirm_answer(true),
			_show_answer(),
			{"expect": "world.collector", "cancelled": true}
		]
	)
	for notable: Notable in ctx.state.notables:
		notable.category = 0
		notable.contract_condition_4 = false
	ctx.state.notables[1].contract_condition_4 = true
	var resident: Notable = ctx.state.notables[0]
	var money: int = ctx.state.player.money
	var result: FlowResult = await CollectorFlow.run(ctx, _world_of(ctx), resident)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(_messages(ctx), [477, 480, 482, 480, 483] as Array[int])
	var first: MenuSpec = _interaction(ctx).menus[0]
	assert_eq(
		[first.options[0].enabled, first.options[1].enabled, first.options[2].enabled],
		[true, false, false]
	)
	var last: MenuSpec = _interaction(ctx).menus[2]
	assert_eq(
		[last.options[0].enabled, last.options[1].enabled, last.options[2].enabled],
		[false, true, true]
	)
	assert_true(resident.contract_condition_4)
	assert_false(ctx.state.notables[1].contract_condition_4, "换收藏家清旧契约位")
	assert_eq(ctx.state.player.money, money, "无费用")
	assert_eq(_sequence(ctx).bounds.size(), 0)


## ACC-M08-EXPLORE-C29
func test_collector_active_greeting_478() -> void:
	var ctx: FlowContext = _context(
		[_show_answer(), {"expect": "world.collector", "cancelled": true}]
	)
	ctx.state.notables[0].contract_condition_4 = true
	await CollectorFlow.run(ctx, _world_of(ctx), ctx.state.notables[0])
	assert_eq(_messages(ctx), [478] as Array[int])


## ACC-M08-EXPLORE-C30
func test_rumor_first_eligible_true_branch_exact_coordinates_and_none_491() -> void:
	var ctx: FlowContext = _context([_show_answer()], [5])
	ctx.state.person(0).luck = 5
	ctx.state.discoveries[0].excluded = true
	ctx.state.discoveries[1].rumor = true
	ctx.data.rows_for_test(&"discoveries")[2]["world_x"] = 1000
	ctx.data.rows_for_test(&"discoveries")[2]["world_y"] = 1080
	var before: Dictionary = ctx.state.to_dict()
	await CollectorFlow.rumor(_dialog(ctx))
	assert_eq(_sequence(ctx).bounds, [80] as Array[int], "R80<=运气 → 不再取R72/R27")
	assert_eq(_messages(ctx), [492] as Array[int])
	# 492 参数：经度方位串、经度、纬度方位串、纬度。
	var args: Array = _interaction(ctx).texts[0].args
	var east: TextRef = args[1]
	var south: TextRef = args[3]
	assert_eq([east.args, args[2], south.args, args[4]], [["east"], 135, ["south"], 60])
	assert_eq(ctx.state.to_dict(), before, "传闻不改发现位")
	# 0..49全部带80/40 → 491，无随机。
	ctx = _context([_show_answer()])
	for index: int in 50:
		ctx.state.discoveries[index].rumor = true
	await CollectorFlow.rumor(_dialog(ctx))
	assert_eq(_messages(ctx), [491] as Array[int])
	assert_eq(_sequence(ctx).bounds.size(), 0)


# ---------- cartographer / chart ----------


## ACC-M08-EXPLORE-C33
func test_chart_report_gold_fame_low16_vectors_and_pending_zero() -> void:
	# arithmetic-cases.json cartographer：gold=20×(5−系数)×pending；fame取低16位再受50000上限。
	var pendings: PackedInt32Array = [1, 130, 3299, 13108, 65535]
	var fame_low16: PackedInt32Array = [5, 650, 16495, 4, 65531]
	for index: int in pendings.size():
		for coefficient: int in 4:
			var ctx: FlowContext = _context([_show_answer(), _show_answer()])
			var resident: Notable = ctx.state.notables[0]
			resident.contract_condition_0 = coefficient & 1 != 0
			resident.contract_condition_1 = coefficient & 2 != 0
			ctx.state.world.total_charted = 0
			ctx.state.world.unreported_charted = pendings[index]
			ctx.state.player.money = 0
			await CartographerFlow.report(_dialog(ctx), resident)
			var gold: int = 20 * (5 - coefficient) * pendings[index]
			assert_eq(ctx.state.player.money, gold)
			assert_eq(ctx.state.hero_fame[0].adventure, mini(50000, fame_low16[index]))
			assert_eq(_messages(ctx), [508, 509] as Array[int])
			assert_eq(ctx.state.world.unreported_charted, 0)
	var empty: FlowContext = _context([_show_answer()])
	empty.state.world.unreported_charted = 0
	var before: Dictionary = empty.state.to_dict()
	await CartographerFlow.report(_dialog(empty), empty.state.notables[0])
	assert_eq(_messages(empty), [506] as Array[int])
	assert_eq(empty.state.to_dict(), before)


## ACC-M08-EXPLORE-C34
func test_new_game_chart_routine_adds_130_each_call_and_bottom_row_clamps() -> void:
	var ctx: FlowContext = _context([])
	ctx.state.world.total_charted = 0
	ctx.state.world.unreported_charted = 9
	var world: WorldService = _world_of(ctx)
	world.initialize_new_game_chart()
	assert_eq(ctx.state.world.total_charted, 130)
	world.initialize_new_game_chart()
	assert_eq(ctx.state.world.total_charted, 260, "例程不重置计数，重复调用再加130")
	assert_eq(ctx.state.world.unreported_charted, 9)
	assert_eq(ctx.state.world.charted_cells.count(true), 130)
	assert_true(ctx.state.world.charted_cells[8 * 96 + 4])
	assert_true(ctx.state.world.charted_cells[17 * 96 + 16])
	assert_false(ctx.state.world.charted_cells[18 * 96 + 16])
	# 底行44：只揭43..44两行，列0回绕到89。
	ChartRules.reveal(ctx.state.world, Vector2i(0, 44 * 24))
	assert_eq(ctx.state.world.total_charted, 266)
	assert_eq(ctx.state.world.unreported_charted, 15)
	assert_true(ctx.state.world.charted_cells[44 * 96 + 89])


# ---------- save ----------


## ACC-M08-EXPLORE-C36
func test_discovery_flags_chart_and_landing_kind_roundtrip_through_save_store() -> void:
	var ctx: FlowContext = _context([])
	var site: DiscoveryState = ctx.state.discoveries[7]
	site.excluded = true
	site.discovered = true
	site.rumor = true
	site.reported = false
	site.content = 93
	ctx.state.items[83].rating_or_discovery = 7
	ctx.state.world.charted_cells[3 * 96 + 5] = true
	ctx.state.world.total_charted = 4321
	ctx.state.world.unreported_charted = 65535
	ctx.state.voyage.landing_kind = 1
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), ctx.data)
	assert_eq(store.save("slot_01", SaveData.capture(ctx.state, 0, &"manual", &"sea")), OK)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	if loaded.error != OK:
		return
	assert_eq(loaded.state.discoveries[7].to_dict(), site.to_dict())
	assert_eq(loaded.state.items[83].rating_or_discovery, 7)
	assert_eq(loaded.state.world.charted_cells, ctx.state.world.charted_cells)
	assert_eq(loaded.state.world.total_charted, 4321)
	assert_eq(loaded.state.world.unreported_charted, 65535)
	assert_eq(loaded.state.voyage.landing_kind, 1)
