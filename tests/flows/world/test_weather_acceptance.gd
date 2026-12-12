# 需求：REQ-M08-WEATHER   验收：ACC-M08-WEATHER
# M3-E：补齐风流/天气/疾病/海上事件验收缺口；期望值按MOD08有效合同手算，不取自实现。
extends GutTest


class TextRecorder:
	extends ScriptedInteraction
	var shown: Array[TextRef] = []

	func show_text(ref: TextRef) -> Choice:
		shown.append(ref)
		return Choice.new()


class LoadingInteraction:
	extends ScriptedInteraction
	var ctx: FlowContext

	func show_text(_ref: TextRef) -> Choice:
		ctx.state = GameState.from_dict(SyntheticData.state_dict())
		return Choice.new()


class WeatherCounter:
	extends RefCounted
	var count: int = 0

	func run_weather(_ctx: FlowContext) -> FlowResult:
		count += 1
		return FlowResult.make()


func world_data(summer: int, winter: int, current: int) -> GameData:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var rows: Array[Dictionary] = []
	for index: int in 450:
		rows.append({"id": index, "summer": summer, "winter": winter, "current": current})
	assert_true(data._load_world({"schema": "world", "schema_version": 1, "regions": rows}))
	return data


func context_for(state: GameState, data: GameData, answers: Array[Dictionary]) -> FlowContext:
	var events: EventBus = EventBus.new()
	var services: Services = Services.for_state(state, data, events)
	services.world = WorldService.new(state, data, events)
	return FlowContext.new(
		state, data, ScriptedInteraction.new(answers, fail_test), events, services
	)


func context(answers: Array[Dictionary] = [], current: int = 64) -> FlowContext:
	var data: GameData = world_data(130, 130, current)
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = -1
	state.player_fleet().world_x = 0
	state.player_fleet().world_y = 0
	state.calendar.month = 0
	state.person(0).seamanship = 100
	state.person(0).luck = 100
	state.voyage.landing_kind = 0
	state.voyage.anchored = false
	state.player_fleet().ships[0].durability = 80
	state.player_fleet().ships[0].max_durability = 80
	state.rng.main.seed_state = 0
	state.rng.main.set_trace(true)
	return context_for(state, data, answers)


## ACC-M08-WEATHER-C03、ACC-M08-WEATHER-C04
func test_wind_update_varies_only_without_anomaly_and_copies_region_bits_when_active() -> void:
	# 区域原始风130=0x82：低3速度2、方向0、高位80；洋流0x4b=速度3、方向1、高位40。
	var ctx: FlowContext = context([], 0x4b)
	var world: WorldService = ctx.services.world
	var control: VoyageControl = ctx.state.voyage
	control.anomaly = 0
	control.wind_region = 3
	var rng: TestSequenceRng = TestSequenceRng.new([1, 2, 4])
	world.weather_day(rng)
	# wind-season：speed=min(7,2+R2=1)=3；方向=(0+(R3=2)-1)*floor(R5=4/4)=1；保存风高位C0清除。
	assert_eq(rng.bounds, [2, 3, 5])
	assert_eq([control.wind_speed, control.wind_direction, control.wind_region], [3, 1, 0])
	assert_eq(
		[control.current_speed, control.current_direction, control.current_weather_region],
		[3, 1, 1]
	)
	control.anomaly = 2
	control.wind_speed = 5
	control.wind_direction = 6
	rng = TestSequenceRng.new([])
	world.weather_day(rng)
	# 异常期间：不抽变化随机；保存风低3F保持，高位取区域原始字节C0=80。
	assert_eq(rng.bounds, [])
	assert_eq([control.wind_speed, control.wind_direction, control.wind_region], [5, 6, 2])
	assert_eq(control.current_speed, 3, "洋流始终取当前区域原始字节")


## ACC-M08-WEATHER-C15
func test_expiry_matrix_guards_region_bit_and_calm_raw_speed_for_all_three_kinds() -> void:
	var control: VoyageControl = VoyageControl.new()
	# 暴风：未公告抽R8；非0且保存风80仍在→继续，风速OR到7。
	control.anomaly = 1
	control.wind_region = 2
	control.wind_speed = 1
	var rng: TestSequenceRng = TestSequenceRng.new([3])
	assert_eq(WeatherRules.expire(control, 0, rng), 0)
	assert_eq([control.anomaly, control.wind_speed], [1, 7])
	assert_eq(rng.bounds, [8])
	rng = TestSequenceRng.new([0])
	assert_eq(WeatherRules.expire(control, 0, rng), 360)
	assert_eq(control.anomaly, 0)
	# 无风：R20==0但原始风低3为0不结束；无论结束与否都清速度。
	control.anomaly = 2
	control.wind_speed = 4
	rng = TestSequenceRng.new([0])
	assert_eq(WeatherRules.expire(control, 0x80, rng), 0)
	assert_eq([control.anomaly, control.wind_speed], [2, 0])
	control.wind_speed = 4
	rng = TestSequenceRng.new([1])
	assert_eq(WeatherRules.expire(control, 0x85, rng), 0)
	assert_eq([control.anomaly, control.wind_speed], [2, 0])
	assert_eq(rng.bounds, [20])
	control.announced = true
	control.wind_speed = 4
	rng = TestSequenceRng.new([])
	assert_eq(WeatherRules.expire(control, 0x85, rng), 0)
	assert_eq([control.anomaly, control.wind_speed, rng.bounds.size()], [2, 0, 0])
	# 雾：已公告不抽；未公告R30，非0且80仍在→继续，80已清→结束364。
	control.anomaly = 3
	control.wind_speed = 4
	rng = TestSequenceRng.new([])
	assert_eq(WeatherRules.expire(control, 0, rng), 0)
	assert_eq(rng.bounds, [])
	control.announced = false
	control.wind_region = 2
	rng = TestSequenceRng.new([29])
	assert_eq(WeatherRules.expire(control, 0, rng), 0)
	assert_eq([control.anomaly, control.wind_speed], [3, 4], "雾不改速度")
	control.wind_region = 1
	rng = TestSequenceRng.new([29])
	assert_eq(WeatherRules.expire(control, 0, rng), 364)
	assert_eq(rng.bounds, [30])
	assert_eq(control.anomaly, 0)
	# 低F为0没有处理器，不抽。
	rng = TestSequenceRng.new([])
	assert_eq(WeatherRules.expire(control, 0, rng), 0)
	assert_eq(rng.bounds, [])


## ACC-M08-WEATHER-C18
func test_storm_protection_reads_ship_instance_flag_and_draws_once_per_ship() -> void:
	# storm-effects：船长航海100、等级0 → n=0/3+1=1，min(10,1)+R2(0)=1；未保护×5=5。
	for protected: bool in [false, true]:
		var ctx: FlowContext = context()
		ctx.state.voyage.anomaly = 1
		ctx.state.voyage.announced = true
		ctx.state.ships[0].navigation_condition_64 = protected
		var rng: TestSequenceRng = TestSequenceRng.new([0])
		ctx.rng.main = rng
		var result: FlowResult = await WorldWeatherFlow.storm(
			ctx, ctx.services.world as WorldService
		)
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_eq(rng.bounds, [2])
		var ship: FleetShip = ctx.state.player_fleet().ships[0]
		assert_eq(ship.durability, 79 if protected else 75)


## ACC-M08-WEATHER-C27
func test_port_call_clears_anomaly_and_both_diseases_but_keeps_announcement_bits() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var raw: PackedByteArray = []
	raw.resize(10000)
	raw[40 * 100 + 42] = 0x74
	raw[40 * 100 + 43] = 0x75
	raw[41 * 100 + 42] = 0x76
	raw[41 * 100 + 43] = 0x77
	data._world_map = WorldMapDef.new(100, 100, raw)
	data.rows_for_test(&"ports")[1]["world_x"] = 42
	data.rows_for_test(&"ports")[1]["world_y"] = 40
	var state: GameState = GameState.from_dict(data.initial_state())
	state.port_locations[1].known = true
	state.player_fleet().world_x = 40
	state.player_fleet().world_y = 40
	state.world.current_port_id = -1
	var ctx: FlowContext = context_for(
		state, data, [{"expect": "confirm:ui:voyage.enter_port", "choose": 1}]
	)
	state.voyage.anomaly = 2
	state.voyage.rats = true
	state.voyage.scurvy = true
	state.voyage.announcement_pending = true
	state.voyage.announced = true
	state.voyage.balm_days = 3
	state.rng.main.set_trace(true)
	# PortCall flags &= C0：只清10/20与低F，40/80保留；无随机。
	assert_eq(await ctx.services.voyage.port_call(ctx), 1)
	assert_eq(state.voyage.anomaly, 0)
	assert_false(state.voyage.rats)
	assert_false(state.voyage.scurvy)
	assert_true(state.voyage.announcement_pending)
	assert_true(state.voyage.announced)
	assert_eq(state.voyage.balm_days, 3)
	assert_eq(state.rng.main.trace().size(), 0)


## ACC-M08-WEATHER-C31
func test_applied_event_shows_type_pair_texts_and_quiet_event_shows_none() -> void:
	for kind: int in [0, 9, 2]:
		var data: GameData = GameData.load_from(SyntheticData.write_package())
		data._sea_event_queue = [Vector3i(100, 200, 4)]
		var state: GameState = GameState.from_dict(data.initial_state())
		state.world.current_port_id = -1
		state.world.event_x.fill(10)
		state.world.event_y.fill(10)
		state.world.event_x[0] = 0
		state.world.event_y[0] = 0
		state.world.event_types[0] = kind
		state.player_fleet().world_x = 0
		state.player_fleet().world_y = 0
		state.inventories[0].captain_id = 0
		var ctx: FlowContext = context_for(state, data, [])
		var recorder: TextRecorder = TextRecorder.new([], fail_test)
		ctx.ui = UiPort.new(recorder, ctx.rng)
		var result: FlowResult = await SeaEventFlow.run(ctx, ctx.services.world as WorldService)
		var consumed: bool = result.data.get("event_consumed", false)
		assert_true(consumed)
		if kind == 2:
			# 唯一船长为主角：TYPE2无合格目标返回0，静默但仍补队列。
			assert_eq(recorder.shown.size(), 0)
		else:
			# 成功：messages 510+2type 与 511+2type 依次两段。
			assert_eq(recorder.shown.size(), 2)
			assert_eq(recorder.shown[0].args, [510 + 2 * kind])
			assert_eq(recorder.shown[1].args, [511 + 2 * kind])
		assert_eq(state.world.event_x[0], 100)
		assert_eq(state.world.event_cursor, 1)


## ACC-M08-WEATHER-C33
func test_load_during_weather_announcement_stops_before_old_state_damage() -> void:
	var ctx: FlowContext = context()
	ctx.state.voyage.anomaly = 1
	ctx.state.voyage.announcement_pending = true
	var interaction: LoadingInteraction = LoadingInteraction.new([], fail_test)
	interaction.ctx = ctx
	ctx.ui = UiPort.new(interaction, ctx.rng)
	var old: GameState = ctx.state
	var result: FlowResult = await (ctx.services.world as WorldService).run_weather(ctx)
	interaction.ctx = null
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	# 公告提示后所有权失效：旧状态不得补写80、伤害或结束抽取。
	assert_true(old.voyage.announcement_pending)
	assert_false(old.voyage.announced)
	assert_eq(old.player_fleet().ships[0].durability, 80)
	assert_eq(old.rng.main.trace().size(), 0)


## ACC-M08-WEATHER-C34
func test_environment_cadence_every_twelve_ticks_or_every_tick_after_restore() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var services: Services = Services.new()
	services.calendar = CalendarService.new(state)
	var counter: WeatherCounter = WeatherCounter.new()
	services.world = counter
	var ctx: FlowContext = FlowContext.new(
		state, null, ScriptedInteraction.new([], fail_test), EventBus.new(), services
	)
	var schedule: DaySchedule = DaySchedule.new()
	# calendar：E31=0时仅t%12==0调用风更新；0..71共6次。
	for tick: int in 72:
		state.calendar.tick = tick
		await schedule.environment(ctx)
	assert_eq(counter.count, 6)
	# 读档恢复的E31非0：直到下次午夜每tick都调用。
	counter.count = 0
	schedule.restore(25)
	for tick: int in range(25, 72):
		state.calendar.tick = tick
		await schedule.environment(ctx)
	assert_eq(counter.count, 47)


## ACC-M08-WEATHER-C36
func test_weather_and_event_state_roundtrip_then_next_check_matches_unsaved_run() -> void:
	var ctx: FlowContext = context()
	var state: GameState = ctx.state
	state.voyage.anomaly = 3
	state.voyage.announced = false
	state.voyage.announcement_pending = false
	state.voyage.wind_region = 2
	state.voyage.balm_days = 4
	state.voyage.rats = true
	state.voyage.scurvy = true
	state.world.event_cursor = 255
	state.world.event_types[3] = 7
	state.party.days_at_sea = 200
	state.rng.main.seed_state = 12345
	var saved: Dictionary = JSON.parse_string(JSON.stringify(state.to_dict()))
	var restored: GameState = GameState.from_dict(saved)
	assert_eq(restored.voyage.to_dict(), state.voyage.to_dict())
	assert_eq(restored.world.event_cursor, 255)
	assert_eq(restored.world.event_types[3], 7)
	assert_eq(restored.party.days_at_sea, 200)
	var resumed: FlowContext = context_for(restored, ctx.data, [])
	restored.rng.main.set_trace(true)
	await (ctx.services.world as WorldService).run_weather(ctx)
	await (resumed.services.world as WorldService).run_weather(resumed)
	# 读档后继续的下一次检查与未存档运行逐字段、逐随机一致。
	assert_eq(restored.to_dict(), state.to_dict())
	var expected: Array[Vector2i] = []
	for entry: RngTraceEntry in state.rng.main.trace():
		expected.append(Vector2i(entry.bound, entry.value))
	var actual: Array[Vector2i] = []
	for entry: RngTraceEntry in restored.rng.main.trace():
		actual.append(Vector2i(entry.bound, entry.value))
	assert_eq(actual, expected)
	assert_eq(actual[0].x, 30, "雾未公告先抽结束R30")


func add_captained_ship(ctx: FlowContext, slot: int, captain_id: int, durability: int) -> int:
	var ship: Ship = Ship.from_dict(ctx.state.ships[0].to_dict())
	ship.uid = 9000 + slot
	ctx.state.ships.append(ship)
	var inventory: ShipInventory = ShipInventory.from_dict(ctx.state.inventories[0].to_dict())
	inventory.ship_uid = ship.uid
	inventory.captain_id = captain_id
	ctx.state.inventories.append(inventory)
	var desc: FleetShip = FleetShip.from_dict(ctx.state.player_fleet().ships[0].to_dict())
	desc.slot = slot
	desc.ship_uid = ship.uid
	desc.durability = durability
	ctx.state.player_fleet().ships.append(desc)
	var captain: Person = ctx.state.person(captain_id)
	captain.portrait_selector = 0xc000
	captain.seamanship = 100
	captain.post = Person.Post.CAPTAIN
	ctx.state.party.person_ids[slot] = captain_id
	return ship.uid


## ACC-M08-WEATHER-C38
func test_storm_commits_per_ship_and_load_at_loss_prompt_skips_later_ships_and_strength() -> void:
	var ctx: FlowContext = context()
	ctx.state.party.person_ids.fill(-1)
	var lost_uid: int = add_captained_ship(ctx, 1, 1, 1)
	var later_uid: int = add_captained_ship(ctx, 2, 2, 80)
	var strength: int = ctx.state.player_fleet().strength
	var rng: TestSequenceRng = TestSequenceRng.new([0, 0, 0])
	ctx.rng.main = rng
	var interaction: LoadingInteraction = LoadingInteraction.new([], fail_test)
	interaction.ctx = ctx
	ctx.ui = UiPort.new(interaction, ctx.rng)
	var old: GameState = ctx.state
	var result: FlowResult = await WorldWeatherFlow.storm(ctx, ctx.services.world as WorldService)
	interaction.ctx = null
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	# 槽0主角船、槽1 generic 各一次R2并逐船提交；槽1沉没先释放再提示。
	assert_eq(rng.bounds, [2, 2])
	assert_eq(old.player_fleet().ships[0].durability, 75)
	assert_null(old.ship(lost_uid))
	assert_eq(old.party.person_ids[1], -1)
	# 提示后状态被替换：后续槽2不受损，强度刷新不执行。
	var later: FleetShip
	for desc: FleetShip in old.player_fleet().ships:
		if desc.ship_uid == later_uid:
			later = desc
	assert_eq(later.durability, 80)
	assert_eq(old.player_fleet().strength, strength)
