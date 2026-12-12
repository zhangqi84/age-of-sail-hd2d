# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# #204 剧情演出层：真实 EventRunner 执行合成事件 → core 事件 → 导演组件 → 叠加演出层的状态。
# 核对窗口、立绘、插图的出现与关闭顺序；A 级描述逐拍与文本节点同步、跳过与不跳过最终状态一致、
# 演出不额外消耗随机；键盘、手柄、触屏都能推进对话。期望值按 #203 事件载荷与 #204 版式手写。
extends GutTest

const SAMPLE_ENTRY: String = "dos-zh:SNR1.DAT:event:00000032"
const T_BUTLER: String = "dos-zh:SNR1.MES:byte:00001260"
const T_JOAO: String = "dos-zh:SNR1.MES:byte:0000162A"
const T_MISSION: String = "dos-zh:SNR1.MES:byte:00001962"
const T_ROCK: String = "dos-zh:SNR1.MES:byte:00001A4E"
const T_MENTOR: String = "dos-zh:SNR1.MES:byte:00001A68"
const T_LAST: String = "dos-zh:SNR1.MES:byte:00001AB8"

var host: GameUi
var box: GameTextBox
var overlay: StoryOverlay
var director: StoryDirector
var input: GameInteraction
var previous_window_size: Vector2i
var done: bool = false
var result: FlowResult
## 每次等待确认时演出层的快照，按发生顺序。
var waits: Array[Dictionary] = []


func before_each() -> void:
	previous_window_size = get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	host = GameUi.new()
	host.text_service = TextService.load_from("res://content/text")
	box = GameTextBox.new()
	box.speed = 0
	add_child_autofree(host)
	add_child_autofree(box)
	director = StoryDirector.new()
	add_child_autofree(director)
	overlay = StoryOverlay.new()
	overlay.time_scale = 0.0
	director.setup(
		overlay, box, ArtResolver.new("user://nk2_story_missing_data", "user://nk2_none")
	)
	input = GameInteraction.new(host, box)
	input.story = director
	done = false
	result = null
	waits.clear()


func after_each() -> void:
	get_tree().root.size = previous_window_size
	await get_tree().process_frame


func _game_event(type: StringName, data: Dictionary) -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = type
	event.data = data
	return event


func _context(interaction: Interaction) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state, data, interaction, events, Services.for_state(state, data, events)
	)


func _native(command: String, args: Dictionary, next: String) -> Dictionary:
	return {
		"op": "native",
		"command": command,
		"args": args,
		"successors": [] if next.is_empty() else [next]
	}


func _chain(steps: Array) -> Dictionary:
	var nodes: Dictionary = {}
	for index: int in steps.size():
		var step: Array = steps[index]
		var next: String = "n%d" % (index + 1) if index + 1 < steps.size() else ""
		var command: String = step[0]
		var args: Dictionary = step[1]
		nodes["n%d" % index] = _native(command, args, next)
	return nodes


func _run(ctx: FlowContext, nodes: Dictionary, entry: String) -> void:
	result = await EventRunner.new().run(
		ctx, {"nodes": nodes}, {"id": entry, "scope": "personal", "start": "n0"}
	)
	done = true


## 驱动事件直到结束：每次等待确认时记快照，再用 press 推进。
func _drive(ctx: FlowContext, nodes: Dictionary, entry: String, press: Callable) -> void:
	ctx.events.emitted.connect(director.on_event)
	_run(ctx, nodes, entry)
	var guard: int = 0
	while not done and guard < 400:
		guard += 1
		await get_tree().process_frame
		if overlay._waiting and box.active:
			# process_frame 先于文字框 _process 发出；先把本页打完，一次按键即确认。
			box.tick(0.0)
			waits.append(overlay.snapshot())
			await press.call()
	assert_true(done, "事件应在有限帧内结束")


func _advance_by_api() -> void:
	box.advance()
	await get_tree().process_frame


func _b_level_steps() -> Array:
	return [
		["c0", {"presentation": 1}],
		["cc", {"value": 6}],
		["c8", {"text_id": "test:story:a"}],
		["c7", {}],
		["c0", {"presentation": 2}],
		["cc", {"value": 0}],
		["c8", {"text_id": "test:story:b"}],
		["c7", {}],
		["c3", {}],
		["c0", {"presentation": 3}],
		["cb", {"first_value": 112, "second_value": 24, "argument": 0}],
		["c8", {"text_id": "test:story:c"}],
		["c7", {}],
		["c4", {}],
	]


func _sample_steps() -> Array:
	return [
		["c0", {"presentation": 2}],
		["cc", {"value": 0}],
		["c8", {"text_id": T_JOAO}],
		["c7", {}],
		["c0", {"presentation": 1}],
		["cc", {"value": 18}],
		["c8", {"text_id": T_MISSION}],
		["c7", {}],
		["c0", {"presentation": 2}],
		["cc", {"value": 31}],
		["c8", {"text_id": T_ROCK}],
		["c7", {}],
		["c0", {"presentation": 1}],
		["cc", {"value": 18}],
		["c8", {"text_id": T_MENTOR}],
		["c7", {}],
		["c8", {"text_id": T_LAST}],
		["c7", {}],
	]


func _portraits(snapshot: Dictionary) -> Dictionary:
	return snapshot["portraits"]


func _s(row: Dictionary, key: String) -> String:
	return row[key]


func _i(row: Dictionary, key: String) -> int:
	return row[key]


func _f(row: Dictionary, key: String) -> float:
	return row[key]


func _b(row: Dictionary, key: String) -> bool:
	return row[key]


func _a(row: Dictionary, key: String) -> Array:
	return row[key]


func _d(row: Dictionary, key: String) -> Dictionary:
	return row[key]


## ACC-M13-PRESENT
func test_b_level_event_sequence_drives_windows_portraits_and_illustration() -> void:
	var ctx: FlowContext = _context(input)
	var hero: int = ctx.state.player.hero_id
	await _drive(ctx, _chain(_b_level_steps()), "test:b_event", _advance_by_api)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(waits.size(), 3)
	# 第 1 拍：窗口 1（对方，右）打开。
	# C1 第二步：HD 下只站当前说话人，夹具缺图时不站人；立绘按说话人换人见 test_rc044_story_solo。
	assert_eq(_s(waits[0], "tier"), "B")
	assert_eq(_a(waits[0], "windows"), [1])
	assert_eq(_i(waits[0], "current"), 1)
	assert_eq(_f(waits[0], "dim"), 0.25, "B 级叠在当前舞台上压暗约 25%")
	assert_eq(_s(waits[0], "text_layout"), "story_right")
	assert_eq(_s(waits[0], "illustration"), "")
	# 第 2 拍：窗口 2（主角一方，左）压栈。
	assert_eq(_a(waits[1], "windows"), [1, 2])
	assert_eq(_s(waits[1], "text_layout"), "story_left")
	# 第 3 拍：C3 弹出窗口 2；C0 3 打开插图窗口，CB 插图大图转场（缺图占位）。
	assert_eq(_a(waits[2], "windows"), [1, 3])
	assert_eq(_s(waits[2], "illustration"), "story:ev%d_0" % (hero + 1))
	assert_true(_b(waits[2], "illustration_placeholder"))
	assert_true(_b(waits[2], "illustration_visible"))
	# C4 与事件结束：全部收起。
	var final: Dictionary = overlay.snapshot()
	assert_false(_b(final, "active"))
	assert_eq(_portraits(final), {})
	assert_eq(_s(final, "illustration"), "")
	assert_false(_b(final, "illustration_visible"))
	assert_eq(_f(final, "dim"), 0.0)
	assert_eq(box.layout, &"classic", "事件结束后文字框版式还原")


## ACC-M13-PRESENT
func test_window_change_seals_unconfirmed_page_and_pop_closes_it() -> void:
	var steps: Array = [
		["c0", {"presentation": 1}],
		["c8", {"text_id": "test:story:a"}],
		["c0", {"presentation": 2}],
		["c8", {"text_id": "test:story:b"}],
		["c7", {}],
		["c8", {"text_id": "test:story:c"}],
		["c3", {}],
		["c4", {}],
	]
	var ctx: FlowContext = _context(input)
	var snapshots: Array[Dictionary] = []
	var texts: Array[String] = []
	var record: Callable = func() -> void:
		snapshots.append(overlay.snapshot())
		texts.append(box.rendered)
		box.advance()
		await get_tree().process_frame
	await _drive(ctx, _chain(steps), "test:seal", record)
	assert_eq(snapshots.size(), 1)
	# 窗口 1 的未确认文字封存在右侧站位旁，窗口 2 另起一页。
	var captions: Dictionary = _d(snapshots[0], "captions")
	assert_eq(captions.keys(), ["right"])
	var sealed: String = captions["right"]
	assert_string_contains(sealed, "test:story:a")
	assert_eq(texts[0], "test:story:b")
	# C8 后直接 C3 弹出当前窗口：追加页收起，不留待确认文字。
	assert_false(box.active)
	assert_false(box.is_panel_visible())


## ACC-M13-PRESENT
func test_a_level_beats_follow_text_nodes_in_order() -> void:
	var ctx: FlowContext = _context(input)
	var music: Array[StringName] = []
	director.music_cue.connect(func(cue: StringName) -> void: music.append(cue))
	var ended: Array[int] = [0]
	director.music_cue_ended.connect(func() -> void: ended[0] += 1)
	var rendered: Array[String] = []
	var record: Callable = func() -> void:
		rendered.append(box.rendered)
		box.advance()
		await get_tree().process_frame
	await _drive(ctx, _chain(_sample_steps()), SAMPLE_ENTRY, record)
	assert_eq(result.kind, FlowResult.Kind.OK)
	# 描述 beats 序号：0 开场、1 母亲(本例分支未经过)、2 若昂、3 使命、4 洛克、5 任命、6 插图、7 结束。
	var expected: Array[String] = [
		"event:" + SAMPLE_ENTRY,
		"beat:0",
		"beat:2",
		"text:" + T_JOAO,
		"wait",
		"beat:3",
		"text:" + T_MISSION,
		"wait",
		"beat:4",
		"text:" + T_ROCK,
		"wait",
		"beat:5",
		"text:" + T_MENTOR,
		"wait",
		"beat:6",
		"text:" + T_LAST,
		"wait",
		"beat:7",
		"end",
	]
	assert_eq(director.timeline, expected)
	assert_eq(music, [&"story.joao_opening"] as Array[StringName])
	assert_eq(ended[0], 1, "RC-313：发过配乐提示的事件结束时通知接回原曲")
	assert_eq(_s(waits[0], "tier"), "A")
	assert_eq(_s(waits[0], "text_layout"), "story_caption")
	assert_eq(_s(waits[0], "backdrop"), "stage", "若昂开场垫公爵府门厅，沿用舞台压暗（RC-049）")
	assert_eq(_f(waits[0], "dim"), StoryOverlay.A_DIM)
	assert_true(_b(waits[0], "skippable"))
	# 插图在最后一句前以大图转场出现（xa1_1 未交付，显示占位），事件结束时淡出。
	assert_eq(_s(waits[4], "illustration"), "story:xa1_1")
	assert_true(_b(waits[4], "illustration_placeholder"))
	assert_false(_b(overlay.snapshot(), "illustration_visible"))
	# 改写台词走新文本键，原版文本键与内容不动。
	var mission: String = host.text_service.plain(TextRef.of(&"story:modern.snr1_00000032.mission"))
	assert_eq(rendered[1], mission)
	assert_true(rendered[1].begins_with("去寻找祭司王约翰"), "#258：沿用用户审定专名")
	assert_eq(rendered[0], T_JOAO, "合成数据无原文时显示 ID；未改写的节点照原样")


func _final_state(press_skip: bool) -> Dictionary:
	var ctx: FlowContext = _context(input)
	var skip_once: Array[bool] = [press_skip]
	var press: Callable = func() -> void:
		if skip_once[0]:
			skip_once[0] = false
			director.request_skip()
		else:
			box.advance()
		await get_tree().process_frame
	await _drive(ctx, _chain(_sample_steps()), SAMPLE_ENTRY, press)
	return {
		"state": ctx.state.to_dict(),
		"beats": director.applied_beats.duplicate(),
		"overlay": overlay.snapshot(),
		"waits": waits.size(),
		"result": result.kind,
	}


## ACC-M13-PRESENT
func test_skip_reaches_same_final_state_as_playing_through() -> void:
	var played: Dictionary = await _final_state(false)
	waits.clear()
	done = false
	var skipped: Dictionary = await _final_state(true)
	assert_eq(_i(played, "waits"), 5)
	assert_eq(_i(skipped, "waits"), 1, "跳过后其余 C7 不再等待")
	assert_true(director.timeline.has("skip"))
	assert_eq(_d(skipped, "state"), _d(played, "state"))
	assert_eq(_a(skipped, "beats"), _a(played, "beats"), "跳过时每一拍仍按顺序应用")
	assert_eq(_d(skipped, "overlay"), _d(played, "overlay"))
	assert_eq(_i(skipped, "result"), _i(played, "result"))


## ACC-M13-PRESENT
func test_presentation_consumes_no_extra_random() -> void:
	var answers: Array[Dictionary] = []
	for text_id: String in [T_JOAO, T_MISSION, T_ROCK, T_MENTOR, T_LAST]:
		answers.append({"expect": "show_text:" + text_id})
	var scripted: ScriptedInteraction = ScriptedInteraction.new(answers, fail_test)
	var baseline: FlowContext = _context(scripted)
	var before: Dictionary = baseline.state.to_dict()["rng"]
	await EventRunner.new().run(
		baseline,
		{"nodes": _chain(_sample_steps())},
		{"id": SAMPLE_ENTRY, "scope": "personal", "start": "n0"}
	)
	assert_eq(scripted.remaining(), 0)
	var presented: FlowContext = _context(input)
	await _drive(presented, _chain(_sample_steps()), SAMPLE_ENTRY, _advance_by_api)
	var presented_rng: Dictionary = presented.state.to_dict()["rng"]
	var baseline_rng: Dictionary = baseline.state.to_dict()["rng"]
	assert_eq(presented_rng, baseline_rng)
	assert_eq(baseline_rng, before, "C7/C8 与演出都不抽随机")
	assert_eq(presented.state.to_dict(), baseline.state.to_dict())


## ACC-M13-PRESENT
## RC-049（2026-10-28 用户定）：A 级默认沿用当前舞台再压暗约 55%，不再整屏盖黑；
## 描述写 backdrop: black 的仍为全黑底幕（若昂开场在公爵府图交付后改回沿用舞台）。
func test_a_level_keeps_current_stage_dimmed_unless_backdrop_black() -> void:
	var entry: String = "dos-zh:SNR1.DAT:event:000009CD"
	var description: StoryPresentation = StoryPresentation.load_for("SNR1:000009CD")
	assert_not_null(description)
	assert_eq(description.backdrop, StoryPresentation.BACKDROP_STAGE)
	director.on_event(_game_event(&"story.event_started", {"entry": entry}))
	var shown: Dictionary = overlay.snapshot()
	assert_eq(_s(shown, "tier"), "A")
	assert_eq(_s(shown, "backdrop"), "stage")
	assert_almost_eq(_f(shown, "dim"), StoryOverlay.A_DIM, 0.01, "沿用当前舞台压暗约 55%")
	director.on_event(_game_event(&"story.event_finished", {"entry": entry}))
	overlay.set_backdrop(StoryPresentation.BACKDROP_BLACK)
	overlay.begin_event(entry, StoryOverlay.TIER_A, false)
	assert_eq(_f(overlay.snapshot(), "dim"), 1.0, "描述写 black 时全黑")
	overlay.end_event()
	var errors: Array[String] = []
	var parsed: StoryPresentation = StoryPresentation.parse(
		{
			"format": 1,
			"event": "SNR1:000009CD",
			"tier": "A",
			"backdrop": "white",
			"beats": [{"cue": "start"}]
		},
		errors
	)
	assert_null(parsed, "backdrop 只接受 stage 与 black")


func test_missing_or_invalid_description_falls_back_to_b_level() -> void:
	var directory: String = "user://nk2_story_presentation_test"
	DirAccess.make_dir_recursive_absolute(directory)
	var broken: FileAccess = FileAccess.open(
		directory.path_join("snr2_00000040.json"), FileAccess.WRITE
	)
	broken.store_string(
		'{"format": 1, "event": "SNR2:00000040", "tier": "A", "beats": [{"cue": "x"}]}'
	)
	broken.close()
	director.directory = directory
	Diagnostics.clear()
	director.on_event(_game_event(&"story.event_started", {"entry": SAMPLE_ENTRY}))
	assert_eq(director.tier, StoryPresenterBase.TIER_B, "该目录没有样例描述")
	director.on_event(_game_event(&"story.event_finished", {"entry": SAMPLE_ENTRY}))
	var invalid: String = "dos-zh:SNR2.DAT:event:00000040"
	director.on_event(_game_event(&"story.event_started", {"entry": invalid}))
	# 描述无效时不按 A 级播；SNR2:00000040 在 C 级清单里（STORY-22），按清单退回 C 级。
	assert_eq(director.tier, StoryPresenterBase.TIER_C)
	director.on_event(_game_event(&"story.event_finished", {"entry": invalid}))
	var codes: Array[StringName] = []
	for row: Dictionary in Diagnostics.history():
		var code: StringName = row["code"]
		codes.append(code)
	assert_true(codes.has(&"story.presentation_invalid"))
	DirAccess.remove_absolute(directory.path_join("snr2_00000040.json"))
	assert_eq(StoryPresentation.event_key_of("ext:pack:event:1"), "", "扩展事件没有原版事件键")


func _press(device: StringName) -> void:
	if device == &"touch":
		var hotspot: Control = overlay._hotspot
		assert_gte(hotspot.size.x, UiScale.target())
		assert_gte(hotspot.size.y, UiScale.target())
		for pressed: bool in [true, false]:
			var event: InputEventMouseButton = InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
			event.position = hotspot.get_global_rect().get_center()
			event.global_position = event.position
			event.pressed = pressed
			get_viewport().push_input(event, true)
			await get_tree().process_frame
	elif device == &"controller":
		for pressed: bool in [true, false]:
			var event: InputEventJoypadButton = InputEventJoypadButton.new()
			event.button_index = JOY_BUTTON_A
			event.pressed = pressed
			Input.parse_input_event(event)
			await get_tree().process_frame
	else:
		for pressed: bool in [true, false]:
			var event: InputEventKey = InputEventKey.new()
			event.keycode = KEY_ENTER
			event.physical_keycode = KEY_ENTER
			event.pressed = pressed
			Input.parse_input_event(event)
			await get_tree().process_frame


## ACC-M13-PRESENT
func test_keyboard_controller_and_touch_each_advance_dialog() -> void:
	for device: StringName in [&"keyboard", &"controller", &"touch"]:
		done = false
		waits.clear()
		var ctx: FlowContext = _context(input)
		var press: Callable = func() -> void: await _press(device)
		await _drive(ctx, _chain(_b_level_steps()), "test:device", press)
		assert_eq(waits.size(), 3, "%s 推进三次确认" % device)
		assert_eq(result.kind, FlowResult.Kind.OK, String(device))


## ACC-M13-PRESENT
func test_cancel_action_skips_only_a_level() -> void:
	director.on_event(_game_event(&"story.event_started", {"entry": "test:b_only"}))
	var cancel: InputEventAction = InputEventAction.new()
	cancel.action = &"app_cancel"
	cancel.pressed = true
	Input.parse_input_event(cancel)
	await get_tree().process_frame
	assert_false(director.skipping, "B 级不显示跳过")
	director.on_event(_game_event(&"story.event_finished", {"entry": "test:b_only"}))
	director.on_event(_game_event(&"story.event_started", {"entry": SAMPLE_ENTRY}))
	assert_true(overlay._skip.visible)
	assert_gte(overlay._skip.size.y, UiScale.target())
	Input.parse_input_event(cancel)
	await get_tree().process_frame
	assert_true(director.skipping)
	director.on_event(_game_event(&"story.event_finished", {"entry": SAMPLE_ENTRY}))
	assert_false(director.skipping)


## RC-289：夜间设施剧情（塞维利亚港务所马修）开演前，设施底图先发调色信号；
## 演出层不在事件中时不能改正文框版式，否则导演记下的“原版式”就是剧情版式，
## 事件结束后版式停在 story_*，HUD 一直让出画布、换港也不恢复。
func test_light_tint_outside_event_keeps_text_box_layout() -> void:
	box.set_layout(&"classic")
	overlay.set_light_tint(Color(1.0, 0.85, 0.7))
	assert_eq(box.layout, &"classic", "事件外调色不改版式")
	director.on_event(
		_game_event(&"story.event_started", {"entry": "dos-zh:SNR3.DAT:event:00000000"})
	)
	assert_true(String(box.layout).begins_with("story_"), "事件中走剧情版式")
	director.on_event(_game_event(&"story.event_finished", {}))
	overlay.set_light_tint(Color.WHITE)
	assert_eq(box.layout, &"classic", "事件结束后回到原版式")
