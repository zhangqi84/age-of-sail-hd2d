# 需求：REQ-M05-NAV、REQ-M08-EXPLORE   验收：ACC-M05-NAV、ACC-M08-EXPLORE、ACC-X-SAVE-RECOVER
extends GutTest


class ReplacingRewardUi:
	extends ScriptedInteraction
	var context: FlowContext

	func show_text(_ref: TextRef) -> Choice:
		context.state = GameState.from_dict(SyntheticData.state_dict())
		context.services = Services.for_state(context.state, context.data, context.events)
		return Choice.answer(0)


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var raw: PackedByteArray = []
	raw.resize(10000)
	raw[40 * 100 + 42] = 0x74
	data._world_map = WorldMapDef.new(100, 100, raw)
	data.rows_for_test(&"ports")[1]["world_x"] = 42
	data.rows_for_test(&"ports")[1]["world_y"] = 40
	state.port_locations[1].known = true
	state.player_fleet().world_x = 40
	state.player_fleet().world_y = 40
	state.world.current_port_id = -1
	state.party.person_ids.fill(-1)
	state.rng.main.set_trace(true)
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


## R7:M05-NAV-C40：合成level0且负经验前态，零奖励不越现有增长门槛。
func test_zero_reward_preserves_synthetic_negative_experience_and_level() -> void:
	var ctx: FlowContext = context([{"expect": "confirm:ui:voyage.enter_port", "choose": 1}])
	ctx.state.person(0).nav_level = 0
	ctx.state.person(0).nav_exp = -32768
	ctx.state.party.days_at_sea = 0
	assert_eq(await ctx.services.voyage.port_call(ctx), 1)
	assert_eq(ctx.state.person(0).nav_level, 0)
	assert_eq(ctx.state.person(0).nav_exp, -32768)
	assert_eq(ctx.rng.main.trace().size(), 0)


## R7:M05-NAV-C41：升级显示中LOAD不得继续奖励旧名册或刷新库存/发arrived。
func test_load_in_hero_level_message_stops_roster_stock_and_arrived_event() -> void:
	var ctx: FlowContext = context([])
	var ui: ReplacingRewardUi = ReplacingRewardUi.new(
		[{"expect": "confirm:ui:voyage.enter_port", "choose": 1}], fail_test
	)
	ui.context = ctx
	ctx.ui = UiPort.new(ui, ctx.rng)
	ctx.state.party.days_at_sea = 10
	ctx.state.party.person_ids[0] = 7
	for identifier: int in [0, 7]:
		ctx.state.person(identifier).nav_level = 1
		ctx.state.person(identifier).nav_exp = 0
	var old_state: GameState = ctx.state
	var old_voyage: VoyageService = ctx.services.voyage
	var old_clock: CalendarService = ctx.services.calendar
	assert_eq(await old_voyage.port_call(ctx), -1)
	assert_eq(old_state.person(0).nav_level, 3)
	assert_eq(old_state.person(7).nav_exp, 0)
	assert_eq(old_state.rng.main.trace().size(), 7)
	assert_false(old_clock.can_continue())
	assert_false(
		ctx.events.history().any(
			func(event: GameEvent) -> bool: return event.type == &"voyage.arrived"
		)
	)
	ui.context = null


## M7-18：入港结算每升级一人响一次5号音效，97 IRQ后清除；没升级的人不响。
func test_arrival_level_up_plays_sfx_once_per_leveled_person() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "confirm:ui:voyage.enter_port", "choose": 1},
			{"expect": "show_text:ui:fleet.nav_level_up"},
			{"expect": "show_text:ui:fleet.nav_level_up"},
		]
	)
	var waits: Array[int] = []
	ctx.sfx_wait = func(irq: int) -> void: waits.append(irq)
	ctx.state.settings.enabled_option_3 = true
	ctx.state.party.days_at_sea = 10
	ctx.state.party.person_ids[0] = 7
	ctx.state.person(0).nav_level = 1
	ctx.state.person(0).nav_exp = 0
	ctx.state.person(7).nav_level = 1
	ctx.state.person(7).nav_exp = 0
	assert_eq(await ctx.services.voyage.port_call(ctx), 1)
	var audio: Array = []
	for event: GameEvent in ctx.events.history():
		if event.type == &"audio.sfx":
			audio.append(event.data["id"])
		elif event.type == &"audio.sfx_clear":
			audio.append("clear")
	# 中文20F16：接受入港先清一次（清除暴风雨），之后才是入港结算里的逐人升级音效。
	assert_eq(audio, ["clear", 5, "clear", 5, "clear"])
	assert_eq(waits, [97, 97])


## R7:X-SAVE-RECOVER-C22：真实菜单Wait后的地点持久；重入泉水仍各抽一次。
func test_real_landing_wait_save_load_and_reentry_preserve_site_but_redraw_spring() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "world.village", "choose": 4},
			{"expect": "world.village", "choose": 4},
		]
	)
	ctx.state.discoveries[42].excluded = false
	ctx.state.person(0).luck = 100
	var world: WorldService = ctx.services.world
	var first: LandingFlow = LandingFlow.new(ctx, world, 42, 1)
	assert_eq((await first.run(false)).kind, FlowResult.Kind.OK)
	assert_true(first.spring)
	assert_eq(ctx.rng.main.trace().size(), 1)
	var again: LandingFlow = LandingFlow.new(ctx, world, 42, 1)
	assert_eq((await again.run(false)).kind, FlowResult.Kind.OK)
	assert_eq(ctx.rng.main.trace().size(), 2)
	assert_eq(ctx.rng.main.trace()[0].tag, &"world.landing.spring")
	assert_eq(ctx.rng.main.trace()[1].tag, &"world.landing.spring")
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: SaveStore = SaveStore.new(backend, ctx.data)
	assert_eq(store.save("slot_01", SaveData.capture(ctx.state, 123, &"manual", &"sea")), OK)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	if loaded.error != OK:
		return
	assert_eq(loaded.state.voyage.current_landing_site_id, 42)
	assert_eq(loaded.state.voyage.landing_kind, 3)
	var restored: Services = Services.for_state(loaded.state, ctx.data, ctx.events)
	assert_eq(restored.voyage.landing_site, 42)
	assert_eq(restored.voyage.landing_water, 1)
	var voyage_fields: Dictionary = loaded.state.voyage.to_dict()
	assert_false(voyage_fields.has("spring"))
	var saved_water: int = voyage_fields.get("current_landing_water", -1)
	assert_eq(saved_water, 1)


## ACC-M08-EXPLORE-C35
## ACC-M05-SEAMS-C19
## NAV-20：沙漠登陆Wait后存读档，海上菜单“登陆”重开登陆菜单（不再早退），按存档水域0重抽泉水。
func test_desert_landing_wait_reload_reopens_landing_menu() -> void:
	var ctx: FlowContext = context([{"expect": "world.land", "choose": 3}])
	ctx.state.person(0).luck = 100
	var world: WorldService = ctx.services.world as WorldService
	var first: LandingFlow = LandingFlow.new(ctx, world, -1, 0)
	assert_eq((await first.run(false)).kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.voyage.landing_kind, 2)
	assert_eq(ctx.state.voyage.current_landing_water, 0)
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), ctx.data)
	assert_eq(store.save("slot_01", SaveData.capture(ctx.state, 123, &"manual", &"sea")), OK)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	if loaded.error != OK:
		return
	loaded.state.rng.main.set_trace(true)
	var events: EventBus = EventBus.new()
	var again: FlowContext = FlowContext.new(
		loaded.state,
		ctx.data,
		ScriptedInteraction.new([{"expect": "world.land", "choose": 3}], fail_test),
		events,
		Services.for_state(loaded.state, ctx.data, events)
	)
	assert_eq(again.services.voyage.landing_water, 0)
	Diagnostics.clear()
	assert_eq((await SeaLandingFlow.run(again, again.services.voyage)).kind, FlowResult.Kind.OK)
	var pending: bool = false
	for row: Dictionary in Diagnostics.history():
		if row["code"] == &"voyage.saved_landing_water_pending":
			pending = true
	assert_false(pending)
	assert_eq(again.rng.main.trace().size(), 1)
	assert_eq(again.rng.main.trace()[0].tag, &"world.landing.spring")
	assert_eq(again.state.voyage.landing_kind, 2)


## NAV-20：v5旧档登陆中缺水域，按kind补（沙漠2→0，普通1、村落3→1）；kind 0不补。
func test_version_five_landing_water_migrates_from_kind() -> void:
	var ctx: FlowContext = context([])
	for row: Array in [[2, 0], [1, 1], [3, 1], [0, -1]]:
		var kind: int = row[0]
		var want: int = row[1]
		ctx.state.voyage.landing_kind = kind
		var document: Dictionary = SaveData.capture(ctx.state, 123, &"manual", &"sea").to_dict()
		document["save_version"] = 5
		var saved_state: Dictionary = document["state"]
		var saved_voyage: Dictionary = saved_state["voyage"]
		saved_voyage.erase("current_landing_water")
		var backend: MemorySaveBackend = MemorySaveBackend.new()
		backend.files["slot_01"] = JSON.stringify(document).to_utf8_buffer()
		var loaded: SaveLoadResult = SaveStore.new(backend, ctx.data).load("slot_01")
		assert_eq(loaded.error, OK)
		if loaded.error != OK:
			return
		assert_eq(loaded.state.voyage.current_landing_water, want)
		var restored: Services = Services.for_state(loaded.state, ctx.data, ctx.events)
		assert_eq(restored.voyage.landing_water, want)


## R7:M05-NAV-C42：原人物升级仍main7次，扩展人物ext7次，不污染原序列。
func test_arrival_original_and_extension_rewards_keep_rng_domains() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "confirm:ui:voyage.enter_port", "choose": 1},
			{"expect": "show_text:ui:fleet.nav_level_up"},
			{"expect": "show_text:ui:fleet.nav_level_up"},
		]
	)
	ctx.state.person(0).nav_level = 1
	ctx.state.person(0).nav_exp = 0
	ctx.state.party.days_at_sea = 10
	var extra: Person = Person.new()
	extra.id = 1000
	extra.nav_level = 1
	ctx.state.persons.append(extra)
	ctx.state.party.person_ids[0] = 1000
	ctx.rng.ext.set_trace(true)
	assert_eq(await ctx.services.voyage.port_call(ctx), 1)
	assert_eq(ctx.rng.main.trace().size(), 7)
	assert_eq(ctx.rng.ext.trace().size(), 7)
	assert_true(ctx.rng.persist_ext)


## R7:M05-NAV-C43：正常非负经验边界，70日双倍封顶、100日普通封顶。
func test_normal_experience_caps_use_existing_growth_threshold_loop() -> void:
	for days: int in [0, 70, 100, 255]:
		var answers: Array[Dictionary] = [{"expect": "confirm:ui:voyage.enter_port", "choose": 1}]
		if days > 0:
			answers.append({"expect": "show_text:ui:fleet.nav_level_up"})
		if days >= 100:
			answers.append({"expect": "show_text:ui:fleet.nav_level_up"})
		var ctx: FlowContext = context(answers)
		ctx.state.party.days_at_sea = days
		ctx.state.party.person_ids[0] = 7
		ctx.state.person(7).post = Person.Post.ACCOUNTANT
		for identifier: int in [0, 7]:
			ctx.state.person(identifier).nav_level = 99
			ctx.state.person(identifier).nav_exp = 0
		assert_eq(await ctx.services.voyage.port_call(ctx), 1)
		assert_eq(ctx.state.person(0).nav_level, 99 if days == 0 else 100)
		assert_eq(ctx.state.person(0).nav_exp, 0 if days == 0 else 80)
		assert_eq(ctx.state.person(7).nav_level, 100 if days >= 100 else 99)
		var mate_xp: int = 0 if days == 0 else (4900 if days == 70 else 280)
		assert_eq(ctx.state.person(7).nav_exp, mate_xp)
		assert_eq(ctx.rng.main.trace().size(), 0 if days == 0 else (7 if days == 70 else 14))


## R7:X-SAVE-RECOVER-C23：迁移遇畸形旧档应返回失败，不在强类型赋值处抛异常。
func test_version_two_malformed_state_and_voyage_reject_without_engine_error() -> void:
	var ctx: FlowContext = context([])
	for broken_state: bool in [true, false]:
		var document: Dictionary = SaveData.capture(ctx.state, 123).to_dict()
		document["save_version"] = 2
		if broken_state:
			document["state"] = 17
		else:
			var state_fields: Dictionary = document["state"]
			state_fields["voyage"] = 17
		var backend: MemorySaveBackend = MemorySaveBackend.new()
		backend.files["slot_01"] = JSON.stringify(document).to_utf8_buffer()
		var loaded: SaveLoadResult = SaveStore.new(backend, ctx.data).load("slot_01")
		assert_ne(loaded.error, OK)
