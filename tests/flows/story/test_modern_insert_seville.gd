# 需求：REQ-M09-VM   验收：ACC-M09-VM、ACC-X-STORY-STATIC
# RC-166 / DEC-MODERNIZE（用户 11-02 选 B）：奥托第 0 章第 2 节在塞维利亚以外进港务所，
# 马修第一次提醒后补一句写明“再从别处出航就放弃塞维利亚侦察”；原版放弃分支照旧。
extends GutTest

const SHIPPED: String = "res://content/story/modern_inserts.json"
const EVENT: String = "dos-zh:SNR3.DAT:event:00000446"
const LINE: String = "dos-zh:SNR3.MES:byte:00001D01"
const HINT: StringName = &"story:hint.otto_seville_abandon"

var _saved: Array[Dictionary] = []


func before_each() -> void:
	_saved = StoryModernInserts.rows.duplicate()


func after_each() -> void:
	StoryModernInserts.rows = _saved


func test_first_harbor_visit_adds_abandon_hint_and_second_visit_still_abandons() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机原版生成数据未配置；不计为通过")
		return
	var data: GameData = GameData.load_from(directory)
	assert_not_null(data)
	if data == null:
		return
	var script: Dictionary = JSON.parse_string(
		PackFiles.read_text(directory.path_join("events/snr3.json"))
	)
	var entry: Dictionary = {}
	for candidate: Dictionary in script["entries"]:
		if candidate["id"] == EVENT:
			entry = candidate
	assert_false(entry.is_empty())
	var shipped: Array[Dictionary] = StoryModernInserts.load_from(SHIPPED)
	var nodes: Dictionary = script["nodes"]
	var wait: Dictionary = nodes["dos-zh:SNR3.DAT:instruction:00000857"]
	var line: Dictionary = nodes["dos-zh:SNR3.DAT:instruction:00000854"]
	var line_args: Dictionary = line["args"]
	var command: String = wait["command"]
	var text_id: String = line_args["text_id"]
	assert_eq(command, "c7", "插在等键之后")
	assert_eq(text_id, LINE, "等键前那句就是马修的提醒")
	var plain: Dictionary = await _run(data, script, entry, [], false)
	var hinted: Dictionary = await _run(data, script, entry, shipped, false)
	var plain_pages: Array = plain["pages"]
	var hinted_pages: Array = hinted["pages"]
	assert_eq(plain_pages, [[LINE]], "原版第一次只有马修这一句")
	assert_eq(hinted_pages, [[LINE], [String(HINT)]], "提醒紧跟在马修那句之后")
	var plain_state: Dictionary = plain["state"]
	var hinted_state: Dictionary = hinted["state"]
	assert_eq(hinted_state, plain_state, "插句不改状态（flag_10 照原版置上）")
	var plain_windows: Array = plain["windows"]
	var hinted_windows: Array = hinted["windows"]
	assert_eq(hinted_windows, plain_windows)
	var second: Dictionary = await _run(data, script, entry, shipped, true)
	var second_pages: Array = second["pages"]
	assert_eq(second_pages, [], "第二次不再提醒，照原版直接放弃")
	var second_state: Dictionary = second["state"]
	var story: Dictionary = second_state["story"]
	var values: Array = story["personal_values"]
	var phase: int = story["personal_phase"]
	var abandoned: int = values[9]
	assert_eq(abandoned, 1, "原版放弃分支：v9 置 1")
	assert_eq(phase >> 8, 3, "推进到第 3 节")
	var text: TextService = TextService.load_from("res://content/text")
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		text.set_locale(locale)
		assert_ne(text.plain(TextRef.of(HINT)), String(HINT), "简繁都有文案")


func _run(
	data: GameData, script: Dictionary, entry: Dictionary, rows: Array[Dictionary], warned: bool
) -> Dictionary:
	StoryModernInserts.rows = rows
	var state: GameState = GameState.from_dict(data.initial_state())
	state.story.personal_phase = 2 << 8
	StoryVars.new(state.story, "personal").set_flag("flag_10", warned)
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, FacilityInteraction.new(), events, Services.for_state(state, data, events)
	)
	var runner: EventRunner = EventRunner.new()
	runner.current_port = 0
	var result: FlowResult = await runner.run(ctx, script, entry)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var ui: FacilityInteraction = ctx.ui._interaction as FacilityInteraction
	var pages: Array = []
	for page: Array in ui.pages:
		var ids: Array[String] = []
		for ref: TextRef in page:
			ids.append(String(ref.id))
		pages.append(ids)
	return {
		"pages": pages,
		"state": ctx.state.to_dict(),
		"windows": [runner.windows.stack.duplicate(), runner.windows.faces.duplicate()],
	}
