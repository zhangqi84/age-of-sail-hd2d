# 需求：REQ-M09-VM   验收：ACC-M09-VM、ACC-X-STORY-STATIC
# RC-054 / DEC-MODERNIZE：现代插句表。插句只开窗、站头像、出字、等键，不取随机、不改状态。
extends GutTest

const SHIPPED: String = "res://content/story/modern_inserts.json"
const CATALINA_EVENT: String = "dos-zh:SNR2.DAT:event:000007BE"
const CATALINA_AFTER: String = "dos-zh:SNR2.DAT:instruction:0000085F"
const CATALINA_LAST_LINE: String = "dos-zh:SNR2.MES:byte:000024BE"
const CATALINA_HINT: StringName = &"story:hint.catalina_escape"

var _saved: Array[Dictionary] = []


func before_each() -> void:
	_saved = StoryModernInserts.rows.duplicate()


func after_each() -> void:
	StoryModernInserts.rows = _saved


func context(state: GameState = null, data: GameData = null) -> FlowContext:
	var game_data: GameData = (
		data if data != null else GameData.load_from(SyntheticData.write_package())
	)
	var game_state: GameState = (
		state if state != null else GameState.from_dict(game_data.initial_state())
	)
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		game_state,
		game_data,
		FacilityInteraction.new(),
		events,
		Services.for_state(game_state, game_data, events)
	)


## 两句台词：窗口 2 说 A，窗口 1 说 B；插句挂在 A 的等键之后。
## both_open 时事件开头先开窗口 1 并画头像 7，两个窗口都已在栈里（与 7BE 相同）。
func script(both_open: bool = true) -> Dictionary:
	var nodes: Dictionary = {
		"prefix": _native("c0", {"presentation": 1}, "prefix_face"),
		"prefix_face": _native("cc", {"value": 7}, "open2"),
		"open2": _native("c0", {"presentation": 2}, "face2"),
		"face2": _native("cc", {"value": 1}, "say_a"),
		"say_a": _native("c8", {"text_id": "test:line.a"}, "wait_a"),
		"wait_a": _native("c7", {}, "open1"),
		"open1": _native("c0", {"presentation": 1}, "say_b"),
		"say_b": _native("c8", {"text_id": "test:line.b"}, "wait_b"),
		"wait_b": _native("c7", {}, "end"),
		"end": {"op": "end", "successors": []},
	}
	if not both_open:
		nodes.erase("prefix")
		nodes.erase("prefix_face")
	return {"nodes": nodes}


func _native(command: String, args: Dictionary, next: String) -> Dictionary:
	return {"op": "native", "command": command, "args": args, "successors": [next]}


func entry(identifier: String = "test:event", both_open: bool = true) -> Dictionary:
	return {"id": identifier, "scope": "personal", "start": "prefix" if both_open else "open2"}


func row(window: int = 1, face: int = 34, after: String = "wait_a") -> Dictionary:
	return (
		StoryModernInserts
		. parse_row(
			{
				"event": "test:event",
				"after": after,
				"after_text": "test:line.a",
				"text": "story:hint.test",
				"window": window,
				"face": face,
			}
		)
	)


func test_parse_rejects_bad_rows_and_ships_catalina_hint() -> void:
	assert_true(StoryModernInserts.parse_row({"event": "e", "after": "n"}).is_empty())
	assert_true(
		StoryModernInserts.parse_row({"event": "e", "after": "n", "text": "story:x"}).is_empty(),
		"after_text 必填"
	)
	assert_true(
		(
			StoryModernInserts
			. parse_row({"event": "e", "after": "n", "after_text": "t", "text": "ui:not.story"})
			. is_empty()
		),
		"只收 story: 前缀的现代文案键"
	)
	assert_true(
		(
			StoryModernInserts
			. parse_row(
				{"event": "e", "after": "n", "after_text": "t", "text": "story:x", "window": 4}
			)
			. is_empty()
		)
	)
	var shipped: Array[Dictionary] = StoryModernInserts.load_from(SHIPPED)
	assert_eq(shipped.size(), 2)
	var first: Dictionary = shipped[0]
	var event_id: String = first["event"]
	var after: String = first["after"]
	var after_text: String = first["after_text"]
	var text_key: StringName = first["text"]
	var window: int = first["window"]
	var face: int = first["face"]
	assert_eq(event_id, CATALINA_EVENT)
	assert_eq(after, CATALINA_AFTER)
	assert_eq(after_text, CATALINA_LAST_LINE)
	assert_eq(text_key, CATALINA_HINT)
	assert_eq([window, face], [1, 34])
	var text: TextService = TextService.load_from("res://content/text")
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		text.set_locale(locale)
		assert_ne(text.plain(TextRef.of(CATALINA_HINT)), String(CATALINA_HINT), "简繁都有文案")


func test_insert_follows_wait_and_restores_window_without_random() -> void:
	StoryModernInserts.rows = [row()]
	var ctx: FlowContext = context()
	for source: GameRng in [ctx.rng.main, ctx.rng.story, ctx.rng.ext]:
		source.set_trace(true)
	var before: Dictionary = ctx.state.to_dict()
	var runner: EventRunner = EventRunner.new()
	var result: FlowResult = await runner.run(ctx, script(), entry())
	assert_eq(result.kind, FlowResult.Kind.OK)
	var ui: FacilityInteraction = ctx.ui._interaction as FacilityInteraction
	var pages: Array = []
	for page: Array in ui.pages:
		var ids: Array[String] = []
		for ref: TextRef in page:
			ids.append(String(ref.id))
		pages.append(ids)
	assert_eq(pages, [["test:line.a"], ["story:hint.test"], ["test:line.b"]], "插句紧跟在 A 的等键之后")
	var windows: Array = []
	var portraits: Array = []
	for event: GameEvent in ctx.events.history():
		if event.type == &"story.window":
			windows.append([event.data["op"], event.data["slot"]])
		elif event.type == &"story.portrait":
			portraits.append([event.data["slot"], event.data["member"]])
	assert_eq(
		windows,
		[["open", 1], ["open", 2], ["open", 1], ["select", 2], ["open", 1]],
		"窗口 1 已在栈里：插句后切回窗口 2"
	)
	assert_eq(portraits, [[1, 7], [2, 1], [1, 34], [1, 7]], "插完把窗口 1 的原头像 7 画回去")
	assert_eq(runner.windows.faces, {1: 7, 2: 1} as Dictionary[int, int])
	assert_eq(runner.windows.stack, [1, 2] as Array[int])
	for source: GameRng in [ctx.rng.main, ctx.rng.story, ctx.rng.ext]:
		assert_eq(source.trace().size(), 0, "插句不取随机")
	assert_eq(ctx.state.to_dict(), before, "插句不改状态")


func test_temporary_window_is_popped_and_other_events_untouched() -> void:
	StoryModernInserts.rows = [row(3, -1)]
	var ctx: FlowContext = context()
	var runner: EventRunner = EventRunner.new()
	await runner.run(ctx, script(false), entry("test:event", false))
	var windows: Array = []
	for event: GameEvent in ctx.events.history():
		if event.type == &"story.window":
			windows.append([event.data["op"], event.data["slot"]])
	assert_eq(windows, [["open", 2], ["open", 3], ["pop", 3], ["open", 1]], "临时压栈的窗口弹回")
	assert_eq(runner.windows.stack, [2, 1] as Array[int], "窗口栈与不插时相同")
	var other: FlowContext = context()
	await EventRunner.new().run(other, script(), entry("test:other"))
	var ui: FacilityInteraction = other.ui._interaction as FacilityInteraction
	assert_eq(ui.pages.size(), 2, "别的事件不插")


## 还原不了的组合跳过并申报，事件照常走完：插在非等键之后、旁白插句遇上已有头像的窗口、
## 要站头像但窗口还没有原头像可画回。
func test_unrestorable_rows_are_skipped() -> void:
	var cases: Array[Dictionary] = [
		row(1, 34, "say_a"),
		row(1, -1),
	]
	for case: Dictionary in cases:
		StoryModernInserts.rows = [case]
		var ctx: FlowContext = context()
		var result: FlowResult = await EventRunner.new().run(ctx, script(), entry())
		assert_eq(result.kind, FlowResult.Kind.OK)
		var ui: FacilityInteraction = ctx.ui._interaction as FacilityInteraction
		assert_eq(ui.pages.size(), 2, "跳过，不插")
	var no_face: Dictionary = script()
	var nodes: Dictionary = no_face["nodes"]
	nodes["prefix"] = _native("c0", {"presentation": 1}, "open2")
	StoryModernInserts.rows = [row()]
	var bare: FlowContext = context()
	await EventRunner.new().run(bare, no_face, entry())
	var bare_ui: FacilityInteraction = bare.ui._interaction as FacilityInteraction
	assert_eq(bare_ui.pages.size(), 2, "窗口 1 还没有头像，插完无从画回，跳过")


## 真实数据：卡塔丽娜第 1 章 SNR2 事件 7BE。插句出现在最后一句台词之后、舰队追击之前；
## 走过的节点、随机序列与结束状态和不插时完全一致，追击照常发生。
func test_catalina_escape_hint_in_real_event() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机原版生成数据未配置；不计为通过")
		return
	var data: GameData = GameData.load_from(directory)
	assert_not_null(data)
	if data == null:
		return
	var events_script: Dictionary = JSON.parse_string(
		PackFiles.read_text(directory.path_join("events/snr2.json"))
	)
	var event_entry: Dictionary = {}
	for candidate: Dictionary in events_script["entries"]:
		if candidate["id"] == CATALINA_EVENT:
			event_entry = candidate
	assert_false(event_entry.is_empty())
	# 每份脚本只核自己的行（RC-166 起表里也有 SNR3 的行）。
	var snr2_rows: Array[Dictionary] = StoryModernInserts.load_from(SHIPPED).filter(
		func(item: Dictionary) -> bool:
			var event_id: String = item["event"]
			return event_id.begins_with("dos-zh:SNR2.")
	)
	_assert_rows_anchor_on_waits(events_script, snr2_rows)
	var plain: Dictionary = await _run_catalina(data, events_script, event_entry, [])
	var hinted: Dictionary = await _run_catalina(
		data, events_script, event_entry, StoryModernInserts.load_from(SHIPPED)
	)
	var plain_path: Array = plain["path"]
	var hinted_path: Array = hinted["path"]
	var plain_random: Array = plain["random"]
	var hinted_random: Array = hinted["random"]
	var plain_state: Dictionary = plain["state"]
	var hinted_state: Dictionary = hinted["state"]
	var plain_kind: int = plain["kind"]
	var hinted_kind: int = hinted["kind"]
	assert_eq(plain_kind, FlowResult.Kind.OK)
	assert_eq(hinted_kind, plain_kind)
	assert_eq(hinted_path, plain_path, "走过的节点一致")
	assert_eq(hinted_random, plain_random, "随机序列一致")
	assert_eq(hinted_state, plain_state, "结束状态一致（含追击舰队的位置与目标）")
	var plain_windows: Array = plain["windows"]
	var hinted_windows: Array = hinted["windows"]
	assert_eq(hinted_windows, plain_windows, "窗口栈与各窗口头像一致")
	assert_true(plain_path.has("dos-zh:SNR2.DAT:instruction:00000887"), "走到移动舰队的节点")
	var plain_pages: Array = plain["pages"]
	var hinted_pages: Array = hinted["pages"]
	assert_eq(hinted_pages.size(), plain_pages.size() + 1)
	var last: int = plain_pages.find([CATALINA_LAST_LINE])
	assert_true(last >= 0, "原版最后一句是卡塔丽娜那句")
	var after_last: Array = hinted_pages[last + 1] if last + 1 < hinted_pages.size() else []
	assert_eq(after_last, [String(CATALINA_HINT)], "提示紧跟在最后一句之后")
	assert_eq(hinted_pages.slice(0, last + 1), plain_pages.slice(0, last + 1))


## 每行的 after 必须是等键（C7），紧挨着它的前一句（C8）就是 after_text，且这句在脚本里只出现一次。
func _assert_rows_anchor_on_waits(events_script: Dictionary, rows: Array[Dictionary]) -> void:
	var nodes: Dictionary = events_script["nodes"]
	for item: Dictionary in rows:
		var after: String = item["after"]
		var after_text: String = item["after_text"]
		var wait: Dictionary = nodes.get(after, {})
		var command: String = wait.get("command", "")
		assert_eq(command, "c7", "%s 是等键" % after)
		var before: Array[String] = []
		var uses: int = 0
		for key: String in nodes:
			var node: Dictionary = nodes[key]
			var args: Dictionary = node.get("args", {})
			if args.get("text_id", "") == after_text:
				uses += 1
			var successors: Array = node.get("successors", [])
			if successors.has(after) and node.get("command", "") == "c8":
				var text_id: String = args.get("text_id", "")
				before.append(text_id)
		assert_eq(before, [after_text] as Array[String], "等键前那句就是 after_text")
		assert_eq(uses, 1, "after_text 在脚本里只出现一次")


func _run_catalina(
	data: GameData, events_script: Dictionary, event_entry: Dictionary, rows: Array[Dictionary]
) -> Dictionary:
	StoryModernInserts.rows = rows
	var state: GameState = GameState.from_dict(data.initial_state())
	state.player.hero_id = 1
	state.person(1).nation_id = 6
	for fame: HeroFame in state.hero_fame:
		fame.piracy = 1
	var ctx: FlowContext = context(state, data)
	for source: GameRng in [ctx.rng.main, ctx.rng.story, ctx.rng.ext]:
		source.set_trace(true)
	var runner: EventRunner = EventRunner.new()
	runner.current_port = 0
	var result: FlowResult = await runner.run(ctx, events_script, event_entry)
	var ui: FacilityInteraction = ctx.ui._interaction as FacilityInteraction
	var pages: Array = []
	for page: Array in ui.pages:
		var ids: Array[String] = []
		for ref: TextRef in page:
			ids.append(String(ref.id))
		pages.append(ids)
	var random: Array = []
	for source: GameRng in [ctx.rng.main, ctx.rng.story, ctx.rng.ext]:
		var draws: Array = []
		for item: RngTraceEntry in source.trace():
			draws.append([item.tag, item.bound, item.value])
		random.append(draws)
	return {
		"kind": result.kind,
		"path": result.data.get("path", []),
		"pages": pages,
		"random": random,
		"state": ctx.state.to_dict(),
		"windows": [runner.windows.stack.duplicate(), runner.windows.faces.duplicate()],
	}
