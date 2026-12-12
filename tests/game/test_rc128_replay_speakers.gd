# 验收：无（RC-128：回想重看没有立绘也没有名牌；按 RC-044 方案 B 统一为左侧单人立绘配名牌）
# 真实内容、HD 皮肤：
# - 说话人名字表（#800）：现场剧情的主角条目显示当前主角名，名字键经语言包显示；回想重看的主角条目按头像认主角。
# - 回想重看若昂开场（SNR1:00000032）：每句台词按描述里生成的说话人站左侧单人立绘、名牌与名字表一致；
#   旁白不站人、不显示名牌。
extends UiWalkTest

const EVENT: String = "SNR1:00000032"
const ENTRY: String = "dos-zh:SNR1.DAT:event:00000032"
const MOTHER: int = 19
const HERO_FACE: int = 0


func test_speaker_table_names_live_and_replay() -> void:
	if not ready_to_walk():
		return
	var mother: String = _live(MOTHER, 1)
	assert_eq(mother, main.ui.label(TextRef.of(&"story:speaker.duchess_ferreira")), "母亲按名字表显示")
	assert_false(mother.is_empty())
	assert_false(mother.begins_with("story:"), "名字键经语言包显示，不露键名")
	var hero_name: String = main._dialog_speaker_name(DialogPortrait.Kind.HERO, 0)
	assert_eq(_live(HERO_FACE, 2), hero_name, "现场主角条目显示当前主角名")
	assert_eq(main._cue_label(main._replay_cue(EVENT, 1, MOTHER, "t:x")), mother, "重看与现场同一张表")
	var stray: StageCue = _stage().story_line(session.ctx.state, data, "", 1, MOTHER, "t:x")
	assert_eq(main._cue_label(stray), "", "不在表里、也不是主角头像：不显示")


func test_replay_shows_solo_speaker_and_nameplate() -> void:
	if not ready_to_walk():
		return
	assert_false(_stage().tables.events.is_empty(), "说话人表已装")
	var description: StoryPresentation = StoryPresentation.load_for(EVENT)
	assert_not_null(description)
	if description == null:
		return
	var expected: Array[String] = []
	var faces: Array[int] = []
	for beat: StoryBeat in description.beats:
		if beat.cue != StoryBeat.CUE_TEXT:
			continue
		faces.append(beat.speaker_face)
		var shown: String = ""
		if beat.speaker_face >= 0:
			shown = main._cue_label(
				main._replay_cue(EVENT, beat.speaker_window, beat.speaker_face, beat.text_id)
			)
		expected.append(shown)
	assert_true(faces.any(func(face: int) -> bool: return face >= 0), "描述里有说话人")
	assert_true(expected.any(func(shown: String) -> bool: return not shown.is_empty()), "有名牌")
	var overlay: StoryOverlay = main.replay.presenter as StoryOverlay
	assert_gt(overlay._layer.layer, HdTitleScreen.LAYER, "立绘要盖过标题画面，否则只露名牌")
	assert_lt(overlay._layer.layer, main.text_box.layer, "对白框在立绘之上")
	overlay.time_scale = 0.0
	main.text_box.speed = 0
	var done: Array[bool] = [false]
	var task: Callable = func() -> void:
		await main.replay.play(description)
		done[0] = true
	task.call()
	var plates: Array[String] = []
	var solos: Array[int] = []
	for frame: int in 3000:
		await get_tree().process_frame
		if done[0]:
			break
		if overlay.snapshot().get("waiting", false) == true:
			plates.append(main.text_box.speaker_name)
			var line: String = main.text_box._text.text
			var signed: bool = line.begins_with("〔") and not main.text_box.speaker_name.is_empty()
			assert_false(signed, "有名牌时不重复署名")
			solos.append(overlay._solo_member if overlay._solo.visible else -1)
			main.replay._advance()
			for settle: int in 60:
				if done[0] or overlay.snapshot().get("waiting", false) != true:
					break
				await get_tree().process_frame
	assert_true(done[0], "重看播完")
	assert_eq(overlay._backdrop, StoryPresentation.BACKDROP_BLACK, "全黑底幕，不透标题图")
	assert_eq(plates, expected, "每句名牌与名字表一致")
	assert_eq(solos, faces, "每句只站当前说话人（旁白不站人）")
	assert_false(overlay._solo.visible, "重看结束收起立绘")


## 走查会话注入数据、不装剧情目录：按数据目录装一份说话人表，回想（main._replay_cue）也用它。
func _stage() -> StageResolver:
	var story: StoryService = session.ctx.services.story
	if story.stage.tables.events.is_empty():
		var loaded: StoryService = StoryCatalog.load_from(main.content_directory, data)
		story.stage = loaded.stage
	return story.stage


## C4：现场名牌由核心 StageResolver 解析、main._cue_label 显示。
func _live(face: int, window: int) -> String:
	return main._cue_label(_stage().story_line(session.ctx.state, data, EVENT, window, face, "t:x"))
