# 验收：无（RC-180 海上航行船一卡一卡；非 GUT，带窗口运行）。
# 按新游戏流程选主角（默认 2 号奥托），旗舰放在 --from 港旁的海面格，用自动航行（同鼠标点海面设航点）开往视窗内
# 离“出发格 + --toward”最近的海面格，跑真实的 VoyageFlow 与海上视图（帧率限 --fps，模拟玩家的垂直同步）。
# 逐帧记帧间隔、主线程处理与 GPU 耗时、旗舰画面位置、是否在补间、是否在等航行输入，录 --seconds 秒；
# 录完把每步要跑的几段（NPC、自动航行、每步结算、瞭望、HUD 刷新等）各单独跑几次计时。
# 同一夹具在改前、改后代码上各跑一次，比 tick 边界的长帧与各段耗时。
# 夹具构造（非自然开局）：开局的船由剧情给，这里直接买一艘 --ship 型船、主角当船长、补满船员与补给，
# 已探明航路节点全部置位（否则自动航行报“找不到航路”）。
# 长途：离航点 RELAY_CELLS 格时按 --toward 续设下一个航点。
# 用法：godot --path . -s res://tests/visual/record_sea_voyage.gd --
#   --data <内容目录> --outpath <目录> [--from 13] [--hero 2] [--ship 4] [--toward 3,11] [--seconds 30]
#   [--size 1920x1080] [--tier high] [--fps 60] [--sea-delay 0] [--anim 1.0] [--hold 方向]
# 日志行：NK2_SEA_TICK（每个 voyage.moved，含视图处理毫秒）、NK2_SEA_SUMMARY、NK2_SEA_EVENTS（各类事件次数）、
#   NK2_SEA_PHASE（各段 4 次耗时，毫秒）；逐帧数据写 <outpath>/frames.csv。
extends SceneTree

## 离航点几格时续设下一个航点
const RELAY_CELLS: int = 3
const FLEET_PROFILE = preload("res://tests/visual/fleet_profile.gd")
## 旁记长帧的门槛（毫秒）
const LONG_FRAME_MS: float = 40.0
const SPLIT_EVENTS: Array[StringName] = [
	&"voyage.moved", &"time.tick", &"time.strategic_slot", &"world.sea_view"
]
## 各段计时的超时（秒）
const PHASE_TIMEOUT: float = 40.0

var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _output: String = "user://record_sea"
var _from: int = 13
var _hero: int = 2
var _ship_type: int = 4
var _toward: Vector2i = Vector2i(3, 11)
var _seconds: float = 30.0
var _size: Vector2i = Vector2i(1920, 1080)
var _tier: String = "high"
var _baseline: String = ""
var _fps: int = 60
var _sea_delay: int = 0
var _anim: float = 1.0
## 按住的方向（0 北，顺时针 8 方位）；-1 为用自动航行
var _hold: int = -1
## 这一帧发过的事件（长帧旁记，看长帧在干什么）
var _frame_events: PackedStringArray = PackedStringArray()
## 长帧所在 tick 轮到日程的 NPC 舰队（录完逐段计时）
var _slot_uid: int = -1
var _slow_uids: Array[int] = []
var _ticks: int = 0
var _relays: int = 0
var _chunks: int = 0
## 一 tick 内各事件离上一段补间走完的毫秒数（NK2_SEA_SPLIT），看规则各段的实际耗时
var _split: PackedStringArray = PackedStringArray()
var _split_from: int = 0
var _dialogs: int = 0
var _target: Vector2i = Vector2i(-1, -1)
var _start_usec: int = 0
var _event_usec: int = 0
var _event_counts: Dictionary = {}
var _main: GameMain
var _session: GameSession
var _view: Hd2dSeaView


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var value: String = args[index + 1] if index + 1 < args.size() else ""
		match args[index]:
			"--data":
				_data = value
			"--outpath":
				_output = value
			"--from":
				_from = value.to_int()
			"--hero":
				_hero = value.to_int()
			"--ship":
				_ship_type = value.to_int()
			"--toward":
				_toward = Vector2i(
					value.get_slice(",", 0).to_int(), value.get_slice(",", 1).to_int()
				)
			"--seconds":
				_seconds = value.to_float()
			"--size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
			"--tier":
				_tier = value
			"--fleet-profile":
				_baseline = value
			"--fps":
				_fps = value.to_int()
			"--sea-delay":
				_sea_delay = value.to_int()
			"--anim":
				_anim = value.to_float()
			"--hold":
				_hold = value.to_int()
		index += 2
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_output)
	Engine.max_fps = _fps
	_main = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	_main.views = ViewSet.new()
	_main.content_directory = _data
	var data: GameData = GameData.load_installed(_data)
	_main.injected_data = data
	_main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		func(_message: String) -> void: pass
	)
	root.add_child(_main)
	for frame: int in 6:
		await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_size)
	Hd2dStage.preferred_tier = Hd2dStage.tier_from(_tier, Hd2dStage.TIER_HIGH)
	var events: EventBus = EventBus.new()
	events.emitted.connect(_before_event)
	events.emitted.connect(_main._event)
	events.emitted.connect(_on_event)
	_session = GameSession.new(data, _main.interaction, events)
	_session.adopt(GameState.new_game(data, _hero))
	var hero_id: int = data.selectable_heroes()[_hero]["id"]
	_session.ctx.state.player.hero_id = hero_id
	_session.ctx.state.meta.hero = hero_id
	NewGameFlow.commit(_session)
	_session.supports_quit = true
	_session.save_store = SaveStore.new(MemorySaveBackend.new(), data, EventBus.new())
	_main.session = _session
	_main.presentation.attach_session(_session)
	_main.combat_host.configure(_session, _main.interaction, _main.ui, ArtResolver.new(_data))
	var start: Vector2i = _prepare_fleet(data, hero_id)
	if start.x < 0:
		push_error("找不到可用的海面")
		ToolQuit.quit(self, 1)
		return
	var world: WorldService = _session.ctx.services.world
	world.refresh_charted_nodes()
	world.refresh_lookout()
	world.initialize_sea_view()
	_main.switch_stage(GameFlow.Phase.SEA)
	_view = _main.interaction.sea_view as Hd2dSeaView
	_view.animation_speed = _anim
	if not _baseline.is_empty():
		var code: int = await FLEET_PROFILE.run(_view, _output, _baseline)
		ToolQuit.quit(self, code)
		return
	var target: Vector2i = _nearest_sea(data.world_map(), world.sea_origin, start + _toward)
	_target = target
	var fleet: Fleet = _session.ctx.state.player_fleet()
	if _hold < 0:
		AutoPilotRules.select_target(fleet, _session.ctx.state.voyage, target, true)
	print(
		(
			"NK2_SEA_START hero=%d from=%d start=%s target=%s step=%.2fs speed=%d"
			% [
				hero_id,
				_from,
				start,
				target,
				_view.step_duration(),
				_session.ctx.services.voyage.get_actual_speed()
			]
		)
	)
	_view.animation_finished.connect(_tick_started)
	if _view.ground.terrain != null:
		_view.ground.terrain.chunk_ready.connect(func(_chunk: Vector2i) -> void: _chunks += 1)
	_voyage()
	for frame: int in 600:
		if _view.presented:
			break
		await process_frame
	if _hold >= 0:
		# 同玩家按住方向键：不设航点，不寻路
		_view.controls.hold_direction(_hold, true)
	await _record()
	print("NK2_SEA_EVENTS %s" % JSON.stringify(_event_counts))
	# 计时段可能撞上到达对话一直等着：超时就退出，已写的数据不受影响。
	create_timer(PHASE_TIMEOUT).timeout.connect(quit.bind(0))
	# 到了航点会进到达流程（等对话）：计时前按当前位置再设一个航点，自动航行一步照常走。
	var here: Vector2i = Vector2i(fleet.world_x, fleet.world_y)
	target = _nearest_sea(data.world_map(), world.sea_origin, here + _toward)
	AutoPilotRules.select_target(fleet, _session.ctx.state.voyage, target, true)
	await _time_phases()
	ToolQuit.quit(self, 0)


## 夹具：补船、船长、船员、补给与航路；旗舰放到出发港旁最近的海面格（港口格本身不是海面，局部寻路会失败）。
func _prepare_fleet(data: GameData, hero_id: int) -> Vector2i:
	var state: GameState = _session.ctx.state
	if state.player_fleet().ships.is_empty():
		var uid: int = _session.ctx.services.fleet.acquire_ship(_ship_type, &"record")
		ShipRules.inventory(state, uid).captain_id = hero_id
	for member: FleetShip in state.player_fleet().ships:
		member.activity = 1
		var hull: Ship = state.ship(member.ship_uid)
		if hull != null:
			member.crew = maxi(member.crew, hull.crew_capacity)
	for inventory: ShipInventory in state.inventories:
		inventory.food = 200
		inventory.water = 200
		inventory.sailing_crew_percent = 100
	for node: int in state.world.charted_nodes.size():
		state.world.charted_nodes[node] = true
	state.settings.sea_delay = _sea_delay
	state.world.current_port_id = -1
	state.world.loaded_port_id = -1
	var port: Vector2i = Vector2i(data.port(_from).world_x, data.port(_from).world_y)
	var start: Vector2i = _nearest_sea(
		data.world_map(), port - Vector2i(5, 0), port + Vector2i(0, 1), 11
	)
	if not _baseline.is_empty():
		start = FLEET_PROFILE.open_water(data.world_map(), port)
		if start.x < 0:
			return start
	var fleet: Fleet = state.player_fleet()
	fleet.world_x = start.x
	fleet.world_y = start.y
	return start


## 从 origin 起 span×span 格内，离 goal 最近、能走的海面格（原版鼠标航点只能点在 23×23 视窗内）。
func _nearest_sea(map: WorldMapDef, origin: Vector2i, goal: Vector2i, span: int = 23) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	for y: int in span:
		for x: int in span:
			var cell: Vector2i = origin + Vector2i(x, y)
			if not MoveRules.passable(map, cell):
				continue
			if best.x < 0 or cell.distance_squared_to(goal) < best.distance_squared_to(goal):
				best = cell
	return best


func _voyage() -> void:
	var ending: VoyageEnd = await _session.ctx.services.voyage.run_voyage(_session.ctx, -1)
	print("NK2_SEA_END kind=%d" % ending.kind)


func _record() -> void:
	var rows: PackedStringArray = PackedStringArray(
		["t_ms,dt_ms,x,z,tween,waiting,ticks,process_ms,gpu_ms,relays,notes"]
	)
	var viewport: RID = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var long_frames: int = 0
	var frames: int = 0
	_start_usec = Time.get_ticks_usec()
	var previous: int = _start_usec
	while Time.get_ticks_usec() - _start_usec < int(_seconds * 1e6):
		await process_frame
		if _main.text_box.active:
			# 发现港口等提示：玩家点一下过去，不让航行停在对话上
			_main.text_box.advance()
			_main.text_box.advance()
			_dialogs += 1
		var now: int = Time.get_ticks_usec()
		var dt: float = (now - previous) / 1000.0
		previous = now
		frames += 1
		if dt > 20.0:
			long_frames += 1
		var position: Vector3 = _view.player.position
		var tweening: bool = _view._tween != null and _view._tween.is_running()
		var cells: Array = [
			(now - _start_usec) / 1000.0,
			dt,
			position.x,
			position.z,
			int(tweening),
			int(_main.interaction.is_waiting_step_input()),
			_ticks,
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			RenderingServer.viewport_get_measured_render_time_gpu(viewport),
			_relays,
			_notes(dt)
		]
		rows.append("%.1f,%.2f,%.4f,%.4f,%d,%d,%d,%.2f,%.2f,%d,%s" % cells)
	var file: FileAccess = FileAccess.open(_output.path_join("frames.csv"), FileAccess.WRITE)
	file.store_string("\n".join(rows) + "\n")
	file.close()
	var fleet: Fleet = _session.ctx.state.player_fleet()
	print(
		(
			"NK2_SEA_SUMMARY frames=%d ticks=%d long_20ms=%d fleet=(%d,%d) relays=%d dialogs=%d chunks=%d"
			% [
				frames,
				_ticks,
				long_frames,
				fleet.world_x,
				fleet.world_y,
				_relays,
				_dialogs,
				_chunks
			]
		)
	)


## 每步要跑的几段各单独跑 4 次计时（毫秒），找 tick 边界的长帧花在哪。
func _time_phases() -> void:
	for phase: String in [
		"npc_near",
		"auto_step",
		"finish_step",
		"after_step",
		"prepare",
		"lookout",
		"run_advance",
		"emit_tick",
		"emit_slot",
		"npc_slot",
		"hud",
		"view_refresh"
	]:
		var samples: PackedStringArray = PackedStringArray()
		for round: int in 4:
			var started: int = Time.get_ticks_usec()
			await _phase(phase)
			samples.append("%.1f" % ((Time.get_ticks_usec() - started) / 1000.0))
		print("NK2_SEA_PHASE %s %s" % [phase, " ".join(samples)])
	for uid: int in _slow_uids.slice(0, 6):
		_time_npc(uid)


## 长帧 tick 的 NPC 舰队：NpcFlow.daily 的几段各计一次（毫秒），找慢在哪一段。
func _time_npc(uid: int) -> void:
	var ctx: FlowContext = _session.ctx
	var fleet: Fleet = ctx.state.fleet(uid)
	if fleet == null:
		return
	var world: WorldService = ctx.services.world
	var area: Rect2i = NpcRules.window(NpcRules.position(ctx.state.player_fleet()))
	var rng: GameRng = NpcFlow.stream(ctx, fleet)
	var parts: PackedStringArray = PackedStringArray()
	var started: int = Time.get_ticks_usec()
	NpcReactionRules.pursuit(ctx.state, ctx.data, fleet, area, rng)
	parts.append("pursuit=%.1f" % ((Time.get_ticks_usec() - started) / 1000.0))
	started = Time.get_ticks_usec()
	NpcReactionRules.reaction(ctx.state, ctx.data, fleet, area, rng)
	parts.append("reaction=%.1f" % ((Time.get_ticks_usec() - started) / 1000.0))
	started = Time.get_ticks_usec()
	NpcRules.encounter_target(ctx.state, fleet, true, ctx.data)
	parts.append("encounter=%.1f" % ((Time.get_ticks_usec() - started) / 1000.0))
	started = Time.get_ticks_usec()
	fleet.rebuild_route = true
	NpcFlow.route(world, fleet, area)
	parts.append("route=%.1f" % ((Time.get_ticks_usec() - started) / 1000.0))
	print(
		(
			"NK2_SEA_NPC uid=%d slot=%d pos=%s target=(%d,%d) %s"
			% [
				uid,
				fleet.slot,
				NpcRules.position(fleet),
				fleet.target_x,
				fleet.target_y,
				" ".join(parts)
			]
		)
	)


func _phase(phase: String) -> void:
	var ctx: FlowContext = _session.ctx
	var world: WorldService = ctx.services.world
	var voyage: VoyageService = ctx.services.voyage
	match phase:
		"npc_near":
			await world.run_sea_step(ctx)
		"auto_step":
			await voyage.run_auto_step(ctx)
		"finish_step":
			await VoyageFlow.finish_step(ctx, voyage)
		"after_step":
			await world.run_after_step(ctx)
		"prepare":
			await ctx.services.calendar.prepare_action(ctx)
		"lookout":
			var view: Rect2i = Rect2i(world.sea_origin, Vector2i(24, 24))
			await LookoutFlow.run(ctx, world, view, world.lookout_radius)
		"run_advance":
			var cost: ActionCost = ActionCost.make(ActionCost.Kind.SEA_STEP, 1, &"voyage.step")
			await ctx.services.calendar.run_advance(ctx, cost)
		"emit_tick":
			var date: Dictionary = ctx.state.calendar.to_dict()
			ctx.events.emit(&"time.tick", {"date": date, "source": &"voyage.step"})
		"emit_slot":
			ctx.events.emit(&"time.strategic_slot", {"slot": 0, "fleet_uid": -1, "skipped": false})
		"npc_slot":
			await world.npc_day_slot(ctx)
		"hud":
			_main.presentation._update_hud()
		"view_refresh":
			_view.refresh()


func _before_event(event: GameEvent) -> void:
	if event.type == &"time.strategic_slot":
		var slot: int = event.data.get("slot", -1)
		var uid: int = event.data.get("fleet_uid", -1)
		_slot_uid = uid
		_frame_events.append("%s(槽%d 舰队%d)" % [event.type, slot, uid])
	else:
		_frame_events.append(String(event.type))
	if _split_from != 0 and event.type in SPLIT_EVENTS:
		_split.append("%s=%.1f" % [event.type, (Time.get_ticks_usec() - _split_from) / 1000.0])
	if _start_usec != 0:
		var seen: int = _event_counts.get(event.type, 0)
		_event_counts[event.type] = seen + 1
	if event.type == &"voyage.moved":
		_event_usec = Time.get_ticks_usec()


## 长帧旁记：上一帧发过的事件与地形做的重活（逗号换成分号，免得破坏 CSV）。
func _notes(dt: float) -> String:
	var events: PackedStringArray = _frame_events
	_frame_events = PackedStringArray()
	if dt <= LONG_FRAME_MS:
		return ""
	if _slot_uid >= 0 and _slot_uid not in _slow_uids and events.size() > 0:
		_slow_uids.append(_slot_uid)
	var note: String = " ".join(events)
	if _view.ground.terrain != null:
		note += " 地形：" + _view.ground.terrain.last_event
	return note.replace(",", ";").strip_edges()


func _tick_started() -> void:
	if not _split.is_empty():
		print("NK2_SEA_SPLIT %s" % " ".join(_split))
	_split.clear()
	_split_from = Time.get_ticks_usec()


## 长途：临近航点时按当前位置再设下一个航点，一直开下去（到了航点会进到达流程）。
func _relay() -> void:
	if _hold >= 0:
		return
	var fleet: Fleet = _session.ctx.state.player_fleet()
	var here: Vector2i = Vector2i(fleet.world_x, fleet.world_y)
	if here.distance_squared_to(_target) > RELAY_CELLS * RELAY_CELLS:
		return
	var world: WorldService = _session.ctx.services.world
	var map: WorldMapDef = _session.ctx.data.world_map()
	_target = _nearest_sea(map, world.sea_origin, here + _toward)
	AutoPilotRules.select_target(fleet, _session.ctx.state.voyage, _target, true)
	_relays += 1


func _on_event(event: GameEvent) -> void:
	if event.type != &"voyage.moved":
		return
	_ticks += 1
	_relay()
	var now: int = Time.get_ticks_usec()
	var t: float = 0.0 if _start_usec == 0 else (now - _start_usec) / 1000.0
	print(
		(
			"NK2_SEA_TICK n=%d t=%.1f view_ms=%.1f %s"
			% [_ticks, t, (now - _event_usec) / 1000.0, JSON.stringify(event.data)]
		)
	)
