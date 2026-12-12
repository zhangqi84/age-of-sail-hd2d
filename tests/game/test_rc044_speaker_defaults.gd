# 验收：无（RC-044 / RCW-0068：B、C 级剧情里固定同伴有立绘却没有名牌）
# 说话人名字表原来只覆盖开局与 A 级事件；其余事件里马修、洛克、桑多等的台词查不到名字，名牌空着，
# 只有原文开头带“〔署名〕”的那一页有名字。现在事件表里没有的头像查同剧本的默认表
# （content/story/speaker_defaults.json），事件表写了的（含明写 null 的）照旧以事件表为准。
extends UiWalkTest

## RCW-0068 现场样本：奥托酒馆马修（SNR3 003A）、若昂红鲸亭洛克（SNR1 0036）、
## 卡特琳娜酒馆桑多（SNR2，事件表外的任一事件）。
const MATTHEW_ENTRY: String = "dos-zh:SNR3.DAT:event:0000003A"
const ROCK_ENTRY: String = "dos-zh:SNR1.DAT:event:00000036"
const DEFAULTS: String = "res://content/story/speaker_defaults.json"


func test_companions_outside_tier_a_get_nameplates() -> void:
	if not ready_to_walk():
		return
	var matthew: String = _shown(36, MATTHEW_ENTRY)
	assert_eq(matthew, main.ui.label(TextRef.of(&"story:speaker.matthew_louis")), "奥托酒馆马修有名牌")
	var rock: String = _shown(31, ROCK_ENTRY)
	assert_eq(rock, main.ui.label(TextRef.of(&"story:speaker.rocco")), "若昂红鲸亭洛克有名牌")
	assert_false(rock.begins_with("story:"), "名字键经语言包显示")


func test_event_table_still_wins_over_defaults() -> void:
	if not ready_to_walk():
		return
	var speakers: StageTables = _tables()
	# SNR1 头像 33：0x09CD 是多明戈、0x0D8E 是阿尔伯特皇太子；身份会变，不进默认表。
	assert_eq(_name(speakers, "SNR1:000009CD", 33, 2), "story:speaker.domingo")
	assert_eq(_name(speakers, "SNR1:00000D8E", 33, 1), "story:speaker.prince_albert")
	# C4（线 3 11-11 核定）：搭船者那段是多明戈；起名前两句由逐句换人表挂“搭船者”（StageResolver 用例）。
	assert_eq(_name(speakers, "SNR1:0000086E", 33, 2), "story:speaker.domingo")
	# C4：155F 的头像 96 核定为普雷多·佩罗，原来明写 null。
	assert_eq(_name(speakers, "SNR2:0000155F", 96, 1), "story:speaker.pedro_pero")
	# 事件表明写 null（判断不了）的照旧不显示，不被默认表顶掉。
	var blank: Dictionary = speakers.lookup("SNR2:00000048", 45, 1)
	var named: bool = blank.has("name") and blank["name"] == null
	assert_true(named, "明写 null 的不出名牌")


func test_defaults_only_name_people_already_fixed_in_event_tables() -> void:
	if not ready_to_walk():
		return
	var speakers: StageTables = _tables()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DEFAULTS))
	assert_true(parsed is Dictionary, "默认表能读")
	if not parsed is Dictionary:
		return
	var document: Dictionary = parsed
	var scripts: Dictionary = document["scripts"]
	assert_gt(scripts.size(), 0)
	for script: String in scripts:
		var rows: Array = scripts[script]
		for raw: Variant in rows:
			var row: Dictionary = raw
			var hero: bool = row.get("hero", false) == true
			assert_false(hero, "主角头像另有退路，不进默认表")
			var has_window: bool = row.has("window")
			assert_false(has_window, "默认表不分窗口")
			var name: String = row["name"]
			assert_true(name.begins_with("story:speaker."), "%s %s" % [script, name])
			var face: int = StageTables._number(row["face"])
			# 任取不在事件表里的入口，应查到默认名字。
			assert_eq(_name(speakers, script + ":FFFFFFFF", face, 1), name)


## C4：说话人表经构建进数据目录，由核心 StageTables 查（原 game 侧 StorySpeakers 已删）。
## 走查会话注入数据、不装剧情目录，这里按数据目录自己装一份。
func _stage() -> StageResolver:
	var story: StoryService = StoryCatalog.load_from(main.content_directory, data)
	return story.stage


func _tables() -> StageTables:
	return _stage().tables


func _shown(face: int, entry: String) -> String:
	var cue: StageCue = _stage().story_line(
		session.ctx.state, data, StageResolver.event_key(entry), 1, face, "t:x"
	)
	return main._cue_label(cue)


static func _name(speakers: StageTables, event: String, face: int, window: int) -> String:
	var row: Dictionary = speakers.lookup(event, face, window)
	var value: Variant = row.get("name")
	return value if value is String else ""
