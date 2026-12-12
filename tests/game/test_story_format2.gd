# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 剧情 HD 演出 S0（docs/story/presentation-format.md §3.2）：描述格式第 2 版加 HD-2D 舞台与人物走位；
# 第 1 版文件照常有效且不得出现新字段；拍按顺序把舞台、人物请求交给演出层（2D 实现只记录，画面照旧）。
extends GutTest

const SAMPLE: String = "res://content/story/presentation/snr1_00000032.json"


func _sample(version: int) -> Dictionary:
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(SAMPLE))
	var row: Dictionary = parsed
	row["format"] = version
	return row


func _with_stage(row: Dictionary) -> Dictionary:
	var beats: Array = row["beats"]
	var first: Dictionary = beats[0]
	first["stage"] = {"kind": "port", "key": "port:0", "time": "evening", "focus": [48, 70]}
	first["actors"] = [
		{"id": "hero", "at": [46, 70], "facing": "right", "walk_to": [48, 70]},
		{"id": "person:18", "at": [50, 70], "facing": "left", "action": "idle"}
	]
	var last: Dictionary = beats[beats.size() - 1]
	last["hide_stage"] = true
	return row


func _erase_stage_key(beat: Dictionary) -> void:
	var stage: Dictionary = beat["stage"]
	stage.erase("key")


func test_format_1_sample_still_parses() -> void:
	var errors: Array[String] = []
	var presentation: StoryPresentation = StoryPresentation.parse(_sample(1), errors)
	assert_not_null(presentation, str(errors))
	assert_eq(presentation.format, 1)
	for beat: StoryBeat in presentation.beats:
		assert_false(beat.uses_format_2())


func test_format_2_reads_stage_and_actors() -> void:
	var errors: Array[String] = []
	var presentation: StoryPresentation = StoryPresentation.parse(_with_stage(_sample(2)), errors)
	assert_not_null(presentation, str(errors))
	assert_eq(presentation.format, 2)
	var first: StoryBeat = presentation.beats[0]
	var key: String = first.stage["key"]
	assert_eq(key, "port:0")
	assert_eq(first.actors.size(), 2)
	var second: Dictionary = first.actors[1]
	var actor_id: String = second["id"]
	assert_eq(actor_id, "person:18")
	assert_true(presentation.beats[presentation.beats.size() - 1].hide_stage)


func test_new_fields_rejected_in_format_1_and_invalid_values() -> void:
	var errors: Array[String] = []
	assert_null(StoryPresentation.parse(_with_stage(_sample(1)), errors), "第 1 版不得用新字段")
	assert_false(errors.is_empty())
	var cases: Array[Callable] = [
		func(beat: Dictionary) -> void: beat["stage"]["kind"] = "castle",
		_erase_stage_key,
		func(beat: Dictionary) -> void: beat["stage"]["focus"] = [1.5, 2],
		func(beat: Dictionary) -> void: beat["actors"][0]["id"] = "joao",
		func(beat: Dictionary) -> void: beat["actors"][1]["action"] = "dance",
		func(beat: Dictionary) -> void: beat["actors"] = "hero",
	]
	for index: int in cases.size():
		var row: Dictionary = _with_stage(_sample(2))
		var beats: Array = row["beats"]
		cases[index].call(beats[0])
		var rejected: Array[String] = []
		assert_null(StoryPresentation.parse(row, rejected), "第 %d 种无效写法" % index)


## 重看按拍把舞台、人物交给演出层；收起舞台时清掉人物。2D 实现只记录请求，画面照旧是底幕。
func test_beats_forward_stage_and_actors_to_presenter() -> void:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	var replay: StoryReplay = StoryReplay.new()
	add_child_autofree(replay)
	var overlay: StoryOverlay = StoryOverlay.new()
	overlay.time_scale = 0.0
	replay.setup(overlay, box, ArtResolver.new("user://nk2_story_format2", "user://nk2_none"))
	var errors: Array[String] = []
	var presentation: StoryPresentation = StoryPresentation.parse(_with_stage(_sample(2)), errors)
	overlay.begin_event("test", StoryPresenterBase.TIER_A, true)
	replay._apply(presentation.beats[0])
	var shot: Dictionary = overlay.snapshot()
	var stage: String = shot["stage"]
	var actors: int = shot["actors"]
	assert_eq(stage, "port:0")
	assert_eq(actors, 2)
	replay._apply(presentation.beats[presentation.beats.size() - 1])
	shot = overlay.snapshot()
	stage = shot["stage"]
	actors = shot["actors"]
	assert_eq(stage, "", "收起舞台")
	assert_eq(actors, 0)
	overlay.end_event()
