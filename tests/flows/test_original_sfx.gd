# 需求：DEC-SFX / REQ-M13-AUDIO   验收：ACC-M13-AUDIO
# DEC-SFX：按真实流程断言音效门控和原版特性；合成夹具不运行原版。
extends GutTest


func _context(answers: Array[Dictionary] = []) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = -1
	state.settings.enabled_option_3 = true
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


func _audio(events: EventBus) -> Array:
	var found: Array = []
	for event: GameEvent in events.history():
		if event.type == &"audio.sfx":
			found.append(event.data.id)
		elif event.type == &"audio.sfx_clear":
			found.append("clear")
	return found


func test_options_storm_resume_and_stop_are_independent_of_music_sfx_gate() -> void:
	for enabled: bool in [false, true]:
		var ctx: FlowContext = _context()
		ctx.music_can_toggle = func() -> bool: return true
		ctx.state.settings.enabled_option_2 = false
		ctx.state.settings.enabled_option_3 = enabled
		ctx.state.voyage.anomaly = 1
		# RC-260：设置面板经 OptionsFlow.apply 开、关背景音乐。
		OptionsFlow.apply(ctx, "enabled_option_2", true)
		OptionsFlow.apply(ctx, "enabled_option_2", false)
		assert_eq(_audio(ctx.events), [4, "clear"] if enabled else ["clear"])


func test_rebuilding_sea_view_only_restarts_actual_storm() -> void:
	for anomaly: int in [0, 1, 2, 3]:
		var ctx: FlowContext = _context()
		ctx.state.voyage.anomaly = anomaly
		(ctx.services.world as WorldService).initialize_sea_view()
		assert_eq(_audio(ctx.events), [4] if anomaly == 1 else [])


func test_cannon_has_distinct_visible_launch_and_hit_cues() -> void:
	for visible: bool in [false, true]:
		var session: BattleSession = CombatFixture.session([], fail_test)
		session.state.settings.enabled_option_3 = true
		if not visible:
			session.battle.viewport = Rect2i(0, 0, 1, 1)
		assert_true(
			await AttackFlow.run(
				session, session.battle.sides[0].units[0], session.battle.sides[1].units[0]
			)
		)
		assert_eq(_audio(session.ctx.events), [0, 0] if visible else [])


func test_storm_admission_starts_sound_and_expiry_clears_it() -> void:
	var ctx: FlowContext = _context([{"expect": "show_text:ui:world.weather_end"}])
	var world: WorldService = ctx.services.world
	world.weather_sample = Vector2i(128, 64)
	ctx.rng.main.seed_state = 25
	await WorldWeatherFlow.admit(ctx, world)
	assert_eq(ctx.state.voyage.anomaly, 1)
	assert_eq(_audio(ctx.events), [4])
	ctx.events.clear_history()
	ctx.state.voyage.announcement_pending = false
	ctx.state.voyage.landing_kind = 1
	world.weather_sample = Vector2i(0, 0)
	await WorldWeatherFlow.apply_active(ctx, world)
	assert_eq(_audio(ctx.events), ["clear"])


func test_omen_success_plays_once_then_clears_without_restoring_storm() -> void:
	var ctx: FlowContext = _context(
		[{"expect": "show_text:ui:world.sea_event"}, {"expect": "show_text:ui:world.sea_event"}]
	)
	ctx.data._sea_event_queue = [Vector3i(100, 200, 3)]
	ctx.state.player_fleet().world_x = 0
	ctx.state.player_fleet().world_y = 0
	ctx.state.world.event_x.fill(10)
	ctx.state.world.event_y.fill(10)
	ctx.state.world.event_x[0] = 0
	ctx.state.world.event_y[0] = 0
	ctx.state.world.event_types[0] = 3
	ctx.state.voyage.anomaly = 1
	await SeaEventFlow.run(ctx, ctx.services.world as WorldService)
	assert_eq(_audio(ctx.events), [6, "clear"])
	assert_eq(ctx.state.voyage.anomaly, 1)


func test_gate_suppresses_every_sfx_id_but_not_clear() -> void:
	var ctx: FlowContext = _context()
	ctx.state.settings.enabled_option_3 = false
	for id: int in 8:
		AudioCues.sfx(ctx, id)
	AudioCues.sfx_clear(ctx)
	assert_eq(_audio(ctx.events), ["clear"])


# 评审6250035924：发炮/接舷可见门为任一端，命中独立只看目标。
func _set_attack_view(
	session: BattleSession, unit: BattleUnit, target: BattleUnit, mask: int
) -> void:
	if mask == 0:
		session.battle.viewport = Rect2i(0, 0, 1, 1)
	elif mask in [1, 2]:
		session.battle.viewport = Rect2i(
			unit.position if mask == 1 else target.position, Vector2i.ONE
		)


func test_cannon_visibility_guards_launch_and_hit_separately_and_waits_between() -> void:
	for mask: int in [0, 1, 2, 3]:
		var session: BattleSession = CombatFixture.session([], fail_test)
		session.state.settings.enabled_option_3 = true
		var unit: BattleUnit = session.battle.sides[0].units[0]
		var target: BattleUnit = session.battle.sides[1].units[0]
		_set_attack_view(session, unit, target, mask)
		var phases: Array = []
		session.ctx.combat_presentation = func(cue: StringName, _data: Dictionary) -> void:
			phases.append(cue)
			assert_eq(_audio(session.ctx.events), [0])
		assert_true(await AttackFlow.run(session, unit, target))
		var expected: Array = [] if mask == 0 else ([0] if mask == 1 else [0, 0])
		assert_eq(_audio(session.ctx.events), expected, "发炮任一端可见，命中只看目标：%d" % mask)
		assert_eq(phases, [&"cannon_flight"] if mask != 0 else [])
		session.ctx.combat_presentation = Callable()


func test_boarding_waits_then_clears_before_boarded_and_load_does_not_clear_new_session() -> void:
	for mask: int in [0, 1, 2, 3]:
		for replace_state: bool in [false, true]:
			var session: BattleSession = CombatFixture.session([], fail_test)
			session.state.settings.enabled_option_3 = true
			var unit: BattleUnit = session.battle.sides[0].units[0]
			var target: BattleUnit = session.battle.sides[1].units[0]
			target.position = CombatGeometry.neighbor(unit.position, 0)
			# 非旗舰跳过单挑门，只检查接舷表现。
			target.role = 1
			_set_attack_view(session, unit, target, mask)
			var waits: Array = []
			session.ctx.sfx_wait = func(irq: int) -> void:
				waits.append(irq)
				assert_eq(_audio(session.ctx.events), [1])
				if replace_state:
					session.ctx.state = session.state.duplicate_state()
			var completed: bool = await AttackFlow.run(session, unit, target)
			var interrupted: bool = replace_state and mask != 0
			assert_eq(waits, [240] if mask != 0 else [], "接舷任一端可见：%d" % mask)
			assert_eq(completed, not interrupted)
			var expected: Array = [] if mask == 0 else ([1] if interrupted else [1, "clear"])
			assert_eq(_audio(session.ctx.events), expected)
			var boarded: Array = session.ctx.events.history().filter(
				func(e: GameEvent) -> bool: return e.type == &"combat.boarded"
			)
			assert_eq(boarded.size(), 0 if interrupted else 1)
			session.ctx.sfx_wait = Callable()


func test_duel_round_four_chooses_parry_or_hit_from_actual_damage() -> void:
	var answers: Array[Dictionary] = []
	for turn: int in 20:
		answers.append(
			{
				"expect": "duel_input:duel.attack" if turn % 2 == 0 else "duel_input:duel.defend",
				"choose": 0
			}
		)
	var session: BattleSession = CombatFixture.classic(answers, fail_test)
	session.state.settings.enabled_option_3 = true
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = 1
	var phases: Array[Array] = []
	session.ctx.combat_presentation = func(cue: StringName, data: Dictionary) -> void:
		phases.append([cue, data.frame_count])
	await (session.services.combat as CombatService).run_duel(session.ctx, setup)
	var last_sfx: int = -1
	var round_index: int = 0
	for event: GameEvent in session.ctx.events.history():
		if event.type == &"audio.sfx":
			last_sfx = event.data.id
		if event.type == &"combat.duel_round":
			assert_eq(last_sfx, 2 if event.data.damage == 0 else 3)
			assert_eq(phases[round_index * 2], [&"duel_lead_in", 3])
			assert_eq(
				phases[round_index * 2 + 1],
				[&"duel_follow_through", 3 if event.data.damage == 0 else 1]
			)
			round_index += 1
	assert_gt(round_index, 0)
	session.ctx.combat_presentation = Callable()


func test_load_adoption_clears_before_resuming_and_uses_new_saved_gate() -> void:
	for anomaly: int in [0, 1]:
		for enabled: bool in [false, true]:
			var session: GameSession = GameSession.new(
				GameData.load_from(SyntheticData.write_package()),
				ScriptedInteraction.new([], fail_test),
				EventBus.new()
			)
			assert_true(session.reset_title())
			session.events.clear_history()
			var state: GameState = session.ctx.state.duplicate_state()
			state.world.current_port_id = -1
			state.voyage.anomaly = anomaly
			state.settings.enabled_option_3 = enabled
			var loaded: SaveLoadResult = SaveLoadResult.new()
			loaded.error = OK
			loaded.state = state
			loaded.data = SaveData.capture(state, 1, &"manual", &"sea")
			assert_true(SaveEntryFlow.adopt_loaded(session, loaded))
			assert_eq(
				_audio(session.events), ["clear", 4] if anomaly == 1 and enabled else ["clear"]
			)


func test_daily_storm_damage_keeps_sound_but_fatal_settlement_clears() -> void:
	for fatal: bool in [false, true]:
		var ctx: FlowContext = _context()
		ctx.state.settings.enabled_option_3 = false
		ctx.state.voyage.anomaly = 1
		ctx.state.voyage.announced = true
		ctx.state.voyage.landing_kind = 0
		ctx.state.player_fleet().ships[0].durability = 1 if fatal else 100
		var result: FlowResult = await WorldWeatherFlow.apply_active(
			ctx, ctx.services.world as WorldService
		)
		assert_eq(_audio(ctx.events), ["clear"] if fatal else [])
		assert_eq(result.kind, FlowResult.Kind.GAME_OVER if fatal else FlowResult.Kind.OK)
		if not fatal:
			assert_eq(ctx.state.voyage.anomaly, 1)


func test_port_level_up_boundary_is_per_person_and_other_growth_is_silent() -> void:
	var ctx: FlowContext = _context()
	var waits: Array = []
	ctx.sfx_wait = func(irq: int) -> void: waits.append(irq)
	# 只核音效边界；真实入港奖励接线见test_r7_voyage_boundaries的M7-18用例。
	for person_id: int in [0, 1]:
		ctx.services.fleet.add_experience(person_id, &"battle", 1)
	assert_eq(_audio(ctx.events), [])
	await AudioCues.port_level_up(ctx)
	await AudioCues.port_level_up(ctx)
	assert_eq(_audio(ctx.events), [5, "clear", 5, "clear"])
	assert_eq(waits, [97, 97])


func test_enter_port_clears_storm_before_arrival_without_inventing_rewards() -> void:
	var ctx: FlowContext = _context([{"expect": "confirm:ui:voyage.enter_port", "choose": 1}])
	var tiles: PackedByteArray = []
	tiles.resize(10000)
	tiles[40 * 100 + 42] = 0x74
	ctx.data._world_map = WorldMapDef.new(100, 100, tiles)
	ctx.data.rows_for_test(&"ports")[0]["world_x"] = 42
	ctx.data.rows_for_test(&"ports")[0]["world_y"] = 40
	ctx.state.port_locations[0].known = true
	ctx.state.player_fleet().world_x = 40
	ctx.state.player_fleet().world_y = 40
	ctx.state.voyage.anomaly = 1
	assert_eq(await ctx.services.voyage.port_call(ctx), 0)
	assert_eq(_audio(ctx.events), ["clear"])
	assert_eq(ctx.state.voyage.anomaly, 0)


class ObservingInteraction:
	extends ScriptedInteraction
	var bus: EventBus

	func show_text(ref: TextRef) -> Choice:
		bus.emit(&"test.text", {"id": ref.id})
		return await super.show_text(ref)


func test_explore_category_zero_only_plays_before_result_text() -> void:
	for category: int in [0, 2]:
		var ctx: FlowContext = _context()
		ctx.state.inventories[0].food = 100
		ctx.state.player_fleet().ships[0].activity = 1
		var definition: Dictionary = ctx.data.rows_for_test(&"discoveries")[0]
		definition.category = category
		definition.difficulty = 0
		var site: DiscoveryState = ctx.state.discoveries[0]
		site.discovered = false
		site.excluded = false
		ctx.state.person(0).intuition = 100
		ctx.state.person(0).luck = 100
		var observer: ObservingInteraction = ObservingInteraction.new(
			[{"expect": "show_text:ui:world.message"}, {"expect": "world.discovery_card"}],
			fail_test
		)
		observer.bus = ctx.events
		ctx.ui = UiPort.new(observer, ctx.rng)
		var landing: LandingFlow = LandingFlow.new(
			ctx, ctx.services.world as WorldService, site.id, 1
		)
		await landing.search()
		assert_eq(_audio(ctx.events), [7] if category == 0 else [])
		var observed: Array = []
		for event: GameEvent in ctx.events.history():
			if event.type in [&"audio.sfx", &"test.text"]:
				observed.append(event.type)
		assert_eq(observed, [&"audio.sfx", &"test.text"] if category == 0 else [&"test.text"])


func test_omen_asset_finishes_before_text_and_load_during_wait_keeps_new_audio() -> void:
	for replacing: bool in [false, true]:
		var ctx: FlowContext = _context()
		ctx.data._sea_event_queue = [Vector3i(100, 200, 3)]
		ctx.state.player_fleet().world_x = 0
		ctx.state.player_fleet().world_y = 0
		ctx.state.world.event_x.fill(10)
		ctx.state.world.event_y.fill(10)
		ctx.state.world.event_x[0] = 0
		ctx.state.world.event_y[0] = 0
		ctx.state.world.event_types[0] = 3
		var observer: ObservingInteraction = ObservingInteraction.new(
			[
				{"expect": "show_text:ui:world.sea_event"},
				{"expect": "show_text:ui:world.sea_event"}
			],
			fail_test
		)
		observer.bus = ctx.events
		ctx.ui = UiPort.new(observer, ctx.rng)
		var waits: Array = []
		ctx.sfx_wait = func(irq: int) -> void:
			waits.append(irq)
			assert_eq(_audio(ctx.events), [6])
			assert_eq(observer.texts.size(), 0)
			if replacing:
				ctx.state = ctx.state.duplicate_state()
		var result: FlowResult = await SeaEventFlow.run(ctx, ctx.services.world as WorldService)
		assert_eq(waits, [387])
		assert_eq(_audio(ctx.events), [6] if replacing else [6, "clear"])
		assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED if replacing else FlowResult.Kind.OK)
		ctx.sfx_wait = Callable()


# 评审6250035924：未成立/非法事件没有加载0C44，不能停止已经播放的风暴。
func test_failed_and_invalid_omen_preserve_current_storm_sound() -> void:
	for kind: int in [2, 5, 8, 255]:
		var ctx: FlowContext = _context()
		ctx.data._sea_event_queue = [Vector3i(100, 200, 3)]
		ctx.state.player_fleet().world_x = 0
		ctx.state.player_fleet().world_y = 0
		ctx.state.world.event_x.fill(10)
		ctx.state.world.event_y.fill(10)
		ctx.state.world.event_x[0] = 0
		ctx.state.world.event_y[0] = 0
		ctx.state.world.event_types[0] = kind
		ctx.state.inventories[0].captain_id = ctx.state.player.hero_id
		ctx.state.voyage.anomaly = 1
		AudioCues.resume_storm(ctx)
		var before: int = ctx.rng.main.seed_state
		var result: FlowResult = await SeaEventFlow.run(ctx, ctx.services.world as WorldService)
		assert_eq(_audio(ctx.events), [4], "前置不成立或非法类型不得清风暴音：%d" % kind)
		assert_eq(ctx.state.voyage.anomaly, 1)
		assert_eq(ctx.rng.main.seed_state, before)
		var consumed: bool = result.data.event_consumed
		assert_true(consumed)
		assert_eq(ctx.state.world.event_cursor, 1)


func test_ending_entry_clears_even_with_gate_disabled() -> void:
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()),
		ScriptedInteraction.new([], fail_test),
		EventBus.new()
	)
	assert_true(session.reset_title())
	session.ctx.state.settings.enabled_option_3 = false
	session.events.clear_history()
	# 无终局路由仍必须清音；不执行其他结局业务。
	await EndingFlow.run(session, FlowResult.make(FlowResult.Kind.GAME_OVER, 0x7f))
	assert_eq(_audio(session.events), ["clear"])


func test_session_adoption_preserves_both_presentation_callbacks() -> void:
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()),
		ScriptedInteraction.new([], fail_test),
		EventBus.new()
	)
	var waits: Array = []
	var phases: Array = []
	session.sfx_wait = func(irq: int) -> void: waits.append(irq)
	session.combat_presentation = func(cue: StringName, _data: Dictionary) -> void:
		phases.append(cue)
	assert_true(session.reset_title())
	assert_true(session.adopt(session.ctx.state.duplicate_state()))
	await AudioCues.wait(session.ctx, 97)
	await AudioCues.combat_phase(session.ctx, &"cannon_flight", {})
	assert_eq(waits, [97])
	assert_eq(phases, [&"cannon_flight"])


func test_load_during_cannon_or_duel_lead_in_never_emits_old_impact() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	session.state.settings.enabled_option_3 = true
	session.ctx.combat_presentation = func(_cue: StringName, _data: Dictionary) -> void:
		session.ctx.state = session.state.duplicate_state()
	assert_false(
		await AttackFlow.run(
			session, session.battle.sides[0].units[0], session.battle.sides[1].units[0]
		)
	)
	assert_eq(_audio(session.ctx.events), [0])
	session.ctx.combat_presentation = Callable()
	session = CombatFixture.classic([{"expect": "duel_input:duel.attack", "choose": 0}], fail_test)
	session.state.settings.enabled_option_3 = true
	# 新闭包只持有weakref，避免测试本身造成会话引用循环。
	var reference: WeakRef = weakref(session)
	session.ctx.combat_presentation = func(_cue: StringName, _data: Dictionary) -> void:
		var owner: BattleSession = reference.get_ref()
		owner.ctx.state = owner.state.duplicate_state()
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = 1
	var outcome: DuelOutcome = await (session.services.combat as CombatService).run_duel(
		session.ctx, setup
	)
	assert_eq(outcome.flow_result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(_audio(session.ctx.events), [])


class SeaReturnVoyage:
	extends VoyageService

	func run_voyage(ctx: FlowContext, _from_port: int) -> VoyageEnd:
		var session: GameSession = ctx.services.application_session.get_ref()
		return VoyageEnd.interrupted(await SeaOptionsFlow.run(session))


func test_real_sea_options_return_resets_title_and_clears_loaded_storm() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var input: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 0},
			{"expect": "app.load", "choose": 0},
			{"expect": "confirm:ui:save.load_confirm", "choose": 1},
			{"expect": "app.sea_options", "choose": 3},
			{"expect": "confirm:ui:title.return_confirm", "choose": 1},
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		fail_test
	)
	var session: GameSession = GameSession.new(data, input, EventBus.new())
	assert_true(session.reset_title())
	var saved: GameState = session.ctx.state.duplicate_state()
	saved.world.current_port_id = -1
	saved.voyage.anomaly = 1
	saved.settings.enabled_option_3 = true
	session.save_store = SaveStore.new(MemorySaveBackend.new())
	assert_eq(session.save_store.save("slot_01", SaveData.capture(saved, 1, &"manual", &"sea")), OK)
	var reference: WeakRef = weakref(session)
	# 航行适配只缩短进入菜单之前的海上步进；实际菜单、读档、GameFlow回标题均走真实实现。
	session.events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type == &"app.loaded":
				var owner: GameSession = reference.get_ref()
				owner.ctx.services.voyage = SeaReturnVoyage.new(owner.ctx.state, data, owner.events)
	)
	session.events.clear_history()
	await GameFlow.run(session)
	assert_eq(_audio(session.events), ["clear", 4, "clear"])
	assert_eq(session.phase, GameFlow.Phase.QUIT)
	assert_eq(input.remaining(), 0)
