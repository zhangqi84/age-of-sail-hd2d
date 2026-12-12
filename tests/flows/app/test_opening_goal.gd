# 验收：无（开局引导乙，用户 10-26 选定）
# 目标条按主角与剧情状态只读查表：阶段、旗标、变量下限都满足的第一条生效；都不满足时不显示。
extends GutTest

var saved: Dictionary[int, Array] = {}


func before_each() -> void:
	saved = OpeningGoal.goals
	OpeningGoal.goals = {
		0:
		[
			{"phase": "0.0", "flags": {"flag_0": true}, "text": "test.second"},
			{"phase": "0.0", "text": "test.first"},
			{"phase": "0.1", "at_least": {"v1": 3}, "text": "test.third"},
		]
	}


func after_each() -> void:
	OpeningGoal.goals = saved


func state() -> GameState:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var result: GameState = GameState.from_dict(data.initial_state())
	result.player.hero_id = 0
	result.story.personal_phase = 0
	return result


func test_first_matching_entry_wins_and_reads_without_writing() -> void:
	var game: GameState = state()
	var before: Dictionary = game.to_dict()
	assert_eq(OpeningGoal.current(game).id, &"ui:goal.test.first")
	StoryVars.new(game.story, "personal").set_flag("flag_0", true)
	assert_eq(OpeningGoal.current(game).id, &"ui:goal.test.second", "旗标满足时前一条生效")
	StoryVars.new(game.story, "personal").set_flag("flag_0", false)
	assert_eq(game.to_dict(), before, "查表只读")


func test_variable_floor_and_later_phase_hide_strip() -> void:
	var game: GameState = state()
	game.story.personal_phase = 0 | (1 << 8)
	assert_null(OpeningGoal.current(game), "变量不够时不显示")
	StoryVars.new(game.story, "personal").write("v1", 3)
	assert_eq(OpeningGoal.current(game).id, &"ui:goal.test.third")
	game.story.personal_phase = 1
	assert_null(OpeningGoal.current(game), "出港后的阶段没有表项，目标条收起")


func test_other_hero_without_entries_shows_nothing() -> void:
	var game: GameState = state()
	game.player.hero_id = 3
	assert_null(OpeningGoal.current(game))


func test_real_table_has_text_in_both_locales() -> void:
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		var text: TextService = TextService.load_from("res://content/text")
		text.set_locale(locale)
		for hero: int in OpeningGoal.GOALS:
			for entry: Dictionary in OpeningGoal.GOALS[hero]:
				var shown: String = text.plain(TextRef.ui("goal.%s" % entry["text"]))
				assert_false(shown.begins_with("ui:"), "%s 有文案：%s" % [locale, entry["text"]])


func test_joao_opening_follows_flags_until_sail() -> void:
	OpeningGoal.goals = OpeningGoal.GOALS
	var game: GameState = state()
	game.world.current_port_id = 0  # 开局在里斯本；“出航”一条只在港内显示（RC-399 复测）
	var vars: StoryVars = StoryVars.new(game.story, "personal")
	assert_eq(OpeningGoal.current(game).id, &"ui:goal.joao.duke")
	vars.set_flag("flag_0", true)
	assert_eq(OpeningGoal.current(game).id, &"ui:goal.joao.ship")
	for flag: String in ["flag_3", "flag_2", "flag_5", "flag_1", "flag_10"]:
		vars.set_flag(flag, true)
	assert_eq(OpeningGoal.current(game).id, &"ui:goal.sail")
	game.story.personal_phase = 1
	assert_null(OpeningGoal.current(game), "第 1 章起不再显示")


## RC-136：皮耶特里斯本港务所剧情进 1.0 后、离开里斯本前仍有目标；离港后收起。
func test_pieter_chapter_one_goal_until_leaving_lisbon() -> void:
	OpeningGoal.goals = OpeningGoal.GOALS
	var game: GameState = state()
	game.player.hero_id = 4
	game.story.personal_phase = 0 | (1 << 8)
	StoryVars.new(game.story, "personal").set_flag("flag_0", true)
	game.world.current_port_id = 0
	assert_eq(OpeningGoal.current(game).id, &"ui:goal.pieter.lisbon_harbor")
	game.story.personal_phase = 1
	assert_eq(OpeningGoal.current(game).id, &"ui:goal.pieter.alexandria")
	game.world.current_port_id = -1
	assert_null(OpeningGoal.current(game), "离开里斯本后收起")
	game.world.current_port_id = 18
	assert_null(OpeningGoal.current(game))


## RC-136：恩斯特进港务所即进 1.0、还没出港，目标改为出航；离港后收起。
func test_ernst_chapter_one_goal_until_leaving_home_port() -> void:
	OpeningGoal.goals = OpeningGoal.GOALS
	var game: GameState = state()
	game.player.hero_id = 3
	game.story.personal_phase = 0 | (1 << 8)
	game.world.current_port_id = 33
	assert_eq(OpeningGoal.current(game).id, &"ui:goal.ernst.harbor")
	game.story.personal_phase = 1
	assert_eq(OpeningGoal.current(game).id, &"ui:goal.sail")
	game.world.current_port_id = -1
	assert_null(OpeningGoal.current(game))


## RC-241：从限定的港出过航后，回港不再显示；别的港出航不算。
func test_port_goal_stays_hidden_after_sailing_from_that_port() -> void:
	OpeningGoal.goals = OpeningGoal.GOALS
	var game: GameState = state()
	game.player.hero_id = 4
	game.story.personal_phase = 1
	game.world.current_port_id = 0
	_log_departure(game, 8)
	assert_eq(OpeningGoal.current(game).id, &"ui:goal.pieter.alexandria", "别的港出航不算")
	_log_departure(game, 0)
	assert_null(OpeningGoal.current(game), "皮耶特回里斯本不再显示")
	game.player.hero_id = 3
	game.world.current_port_id = 33
	assert_eq(OpeningGoal.current(game).id, &"ui:goal.sail")
	_log_departure(game, 33)
	assert_null(OpeningGoal.current(game), "恩斯特回阿姆斯特丹不再显示")


## 日志满 48 条时早先的出航记录可能已被挤掉，不再显示。
func test_port_goal_hidden_when_log_is_full() -> void:
	OpeningGoal.goals = OpeningGoal.GOALS
	var game: GameState = state()
	game.player.hero_id = 3
	game.story.personal_phase = 1
	game.world.current_port_id = 33
	for index: int in VoyageLogRules.CAPACITY:
		game.voyage_log.append(VoyageLogEntry.new())
	assert_null(OpeningGoal.current(game))


func _log_departure(game: GameState, port: int) -> void:
	var record: VoyageLogEntry = VoyageLogEntry.new()
	record.kind = VoyageLogRules.KIND_DEPARTURE
	record.detail = port
	game.voyage_log.append(record)


## RC-136：六位主角从开局到第一次真正出港，每一段剧情阶段都有目标（离港前不出空档）。
## 阶段序列取自 docs/research/opening-departure-gates.md 第 2 节；港口为各主角的出发港。
func test_every_hero_has_goal_until_first_real_departure() -> void:
	OpeningGoal.goals = OpeningGoal.GOALS
	var routes: Dictionary[int, Array] = {
		0: [[0, "0.0"]],
		1: [[1, "0.0"], [1, "0.1"], [1, "0.2"]],
		2: [[29, "0.0"], [29, "0.1"]],
		3: [[33, "0.0"], [33, "0.1"], [33, "1.0"]],
		4: [[8, "0.0"], [8, "0.1"], [0, "0.1"], [0, "1.0"]],
		5: [[2, "0.0"], [2, "0.1"], [2, "0.2"]],
	}
	for hero: int in routes:
		var game: GameState = state()
		game.player.hero_id = hero
		for stop: Array in routes[hero]:
			var port: int = stop[0]
			var label: String = stop[1]
			game.world.current_port_id = port
			var parts: PackedStringArray = label.split(".")
			game.story.personal_phase = parts[0].to_int() | (parts[1].to_int() << 8)
			assert_not_null(OpeningGoal.current(game), "主角 %d 在 %s 有目标" % [hero, label])


## RC-229：30 条目标都写明了去向；府邸是 7 号门，王宫是 5 号门，别混。
func test_every_real_entry_names_its_facilities() -> void:
	var count: int = 0
	for hero: int in OpeningGoal.GOALS:
		assert_true(OpeningGoal.HOME_PORTS.has(hero), "主角 %d 有开局港" % hero)
		for entry: Dictionary in OpeningGoal.GOALS[hero]:
			count += 1
			var buildings: Array = entry["to"]
			assert_false(buildings.is_empty(), "%s 有目标设施" % entry["text"])
			for building: int in buildings:
				assert_between(building, 0, FacilityMenuFlow.BUILDINGS.size() - 1)
	assert_eq(count, 30)
	assert_eq(_to("joao.duke"), [7], "公爵府是 7 号门")
	assert_eq(_to("otto.king"), [5], "王宫是 5 号门")


func test_targets_follow_goal_and_stay_in_their_port() -> void:
	OpeningGoal.goals = OpeningGoal.GOALS
	var game: GameState = state()
	game.world.current_port_id = 0
	var before: Dictionary = game.to_dict()
	assert_eq(OpeningGoal.targets(game), [7] as Array[int], "若昂开局去府邸")
	assert_eq(game.to_dict(), before, "查表只读")
	game.world.current_port_id = 8
	assert_true(OpeningGoal.targets(game).is_empty(), "不在开局港不高亮")
	game.story.personal_phase = 1
	game.world.current_port_id = 0
	assert_true(OpeningGoal.targets(game).is_empty(), "没有目标时为空")


## 皮耶特第一次出港去里斯本：开局港不高亮，到里斯本才高亮府邸。
func test_pieter_lisbon_goal_highlights_only_in_lisbon() -> void:
	OpeningGoal.goals = OpeningGoal.GOALS
	var game: GameState = state()
	game.player.hero_id = 4
	game.story.personal_phase = 0 | (1 << 8)
	game.world.current_port_id = 8
	assert_eq(OpeningGoal.current(game).id, &"ui:goal.pieter.lisbon")
	assert_true(OpeningGoal.targets(game).is_empty())
	game.world.current_port_id = 0
	assert_eq(OpeningGoal.targets(game), [7] as Array[int])


## 阿兰三处顺序不限：走过的不再高亮。
func test_alan_rounds_drop_visited_facilities() -> void:
	OpeningGoal.goals = OpeningGoal.GOALS
	var game: GameState = state()
	game.player.hero_id = 5
	game.story.personal_phase = 0 | (1 << 8)
	game.world.current_port_id = 2
	assert_eq(OpeningGoal.targets(game), [1, 3, 8] as Array[int])
	StoryVars.new(game.story, "personal").set_flag("flag_1", true)
	assert_eq(OpeningGoal.targets(game), [1, 8] as Array[int])


func _to(text: String) -> Array:
	for hero: int in OpeningGoal.GOALS:
		for entry: Dictionary in OpeningGoal.GOALS[hero]:
			if entry["text"] == text:
				return entry["to"]
	return []
