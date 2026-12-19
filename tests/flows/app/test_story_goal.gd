# 验收：无（RC-399，主导 11-26 定方案 A，DEC-MODERNIZE：出港后目标条写剧情下一站）
# 剧情下一站按主角与剧情状态只读查表：阶段、旗标、冒险名声下限都满足的第一条生效；条件照 SNR1 剧情事件。
extends GutTest

var saved: Dictionary[int, Array] = {}


func before_each() -> void:
	saved = StoryGoal.goals
	StoryGoal.goals = StoryGoal.GOALS


func after_each() -> void:
	StoryGoal.goals = saved


func state() -> GameState:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var result: GameState = GameState.from_dict(data.initial_state())
	result.player.hero_id = 0
	result.story.personal_phase = 0
	return result


func phase(game: GameState, chapter: int, section: int) -> void:
	game.story.personal_phase = chapter | (section << 8)


func flags(game: GameState, values: Dictionary) -> void:
	var vars: StoryVars = StoryVars.new(game.story, "personal")
	for name: String in values:
		var value: bool = values[name]
		vars.set_flag(name, value)


func adventure(game: GameState, value: int) -> void:
	_fame(game).adventure = value


func _fame(game: GameState) -> HeroFame:
	for entry: HeroFame in game.hero_fame:
		if entry.id == game.player.hero_id:
			return entry
	var added: HeroFame = HeroFame.new()
	added.id = game.player.hero_id
	game.hero_fame.append(added)
	return added


func hero(game: GameState, id: int) -> void:
	game.player.hero_id = id
	game.story.personal_phase = 0


func test_rcw0229_after_trial_points_to_duke_house_not_palace() -> void:
	# RCW-0229：审判会后（0D96 置 flag_2）侍从说莱昂公爵在公爵府等着；公爵府辞行（0D8E 置 flag_3）之前该指公爵府。
	var game: GameState = state()
	phase(game, 1, 2)
	game.world.current_port_id = 0
	var before: Dictionary = game.to_dict()
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.joao.change", "还没换装：先回公爵府")
	assert_eq(StoryGoal.targets(game), [7] as Array[int])
	flags(game, {"flag_5": true})
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.joao.trial", "换装后去王宫审判会")
	assert_eq(StoryGoal.targets(game), [5] as Array[int])
	flags(game, {"flag_2": true})
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.joao.father", "审判会后回公爵府见公爵")
	assert_eq(StoryGoal.targets(game), [7] as Array[int], "高亮府邸，不是王宫")
	flags(game, {"flag_3": true})
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.joao.prince", "辞行后去港务所送皇太子")
	assert_eq(StoryGoal.targets(game), [3] as Array[int])
	flags(game, {"flag_4": true})
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.sail", "送别后出港")
	game.world.current_port_id = 1
	assert_eq(StoryGoal.targets(game), [] as Array[int], "目标在里斯本，别的港不高亮")
	flags(game, {"flag_2": false, "flag_3": false, "flag_4": false, "flag_5": false})
	game.world.current_port_id = 0
	assert_eq(game.to_dict(), before, "查表只读")


func test_fame_gate_comes_before_next_place() -> void:
	var game: GameState = state()
	phase(game, 2, 0)
	adventure(game, 3070)
	var goal: TextRef = StoryGoal.current(game)
	assert_eq(goal.id, &"ui:goal.story.fame", "名声不够时先攒名声")
	assert_eq(goal.args, [8000], "写出要攒到多少")
	adventure(game, 7000)
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.fame", "差得不多：只写攒到多少")
	adventure(game, 8000)
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.any_port", "够了就进任意港")
	phase(game, 5, 0)
	var hint: TextRef = StoryGoal.current(game)
	assert_eq(hint.id, &"ui:goal.story.fame_chart", "差得多又不会地图制作：提示学测绘")
	assert_eq(hint.args, [40000], "第 5 章门槛 40000")
	var hero: Person = game.person(game.player.hero_id)
	hero.skills.append("cartography")
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.fame", "学会地图制作后不再提示")
	hero.skills.erase("cartography")


func test_any_port_targets_respect_excluded_and_ranged_ports() -> void:
	var game: GameState = state()
	phase(game, 1, 1)
	game.world.current_port_id = 0
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.joao.rumor")
	assert_eq(StoryGoal.targets(game), [] as Array[int], "里斯本酒馆不出传闻（09B9），不高亮")
	game.world.current_port_id = 8
	assert_eq(StoryGoal.targets(game), [1] as Array[int], "别的港高亮酒馆")
	game.world.current_port_id = -1
	assert_eq(StoryGoal.targets(game), [] as Array[int], "海上不高亮")
	phase(game, 4, 0)
	adventure(game, 30000)
	game.world.current_port_id = 98
	assert_eq(StoryGoal.targets(game), [] as Array[int], "恩里克只在港号 ≤ 93 的酒馆（2BE5）")
	game.world.current_port_id = 8
	assert_eq(StoryGoal.targets(game), [1] as Array[int])
	phase(game, 2, 8)
	game.world.current_port_id = 8
	assert_eq(StoryGoal.targets(game), [] as Array[int], "巴士拉的酒馆：不在巴士拉不高亮")
	game.world.current_port_id = 76
	assert_eq(StoryGoal.targets(game), [1] as Array[int])


func test_section_ten_and_later_phases_match() -> void:
	var game: GameState = state()
	phase(game, 3, 10)
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.joao.aden", "第 3 章第 10 节写成 3.10")
	phase(game, 3, 14)
	game.world.current_port_id = 74
	assert_eq(StoryGoal.targets(game), [3] as Array[int])
	phase(game, 5, 7)
	game.world.current_port_id = 0
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.joao.ending")
	assert_eq(StoryGoal.targets(game), [7] as Array[int])


func test_opening_phase_and_other_heroes_show_nothing() -> void:
	var game: GameState = state()
	assert_null(StoryGoal.current(game), "0.0 归开局目标")
	game.player.hero_id = 9
	phase(game, 1, 0)
	assert_null(StoryGoal.current(game), "没有表的人物不显示")


func test_every_joao_phase_from_departure_to_ending_has_a_goal() -> void:
	var game: GameState = state()
	adventure(game, 50000)
	var sections: Dictionary = {
		0: [1], 1: [0, 1, 2], 2: range(10), 3: range(15), 4: [0, 1], 5: range(8)
	}
	for chapter: int in sections:
		for section: int in sections[chapter]:
			phase(game, chapter, section)
			assert_not_null(StoryGoal.current(game), "%d.%d 有剧情下一站" % [chapter, section])


## 主导 11-26 定 1：卡特琳娜、奥托比海盗名声，阿兰 5.0 比贸易名声；测绘提示只对冒险名声。
func test_piracy_and_trade_fame_floors_read_their_own_fame() -> void:
	var game: GameState = state()
	hero(game, 1)
	phase(game, 1, 0)
	adventure(game, 50000)
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.catalina.first_fight", "冒险名声高也不算")
	_fame(game).piracy = 1
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.catalina.not_seville")
	phase(game, 6, 0)
	adventure(game, 0)
	var goal: TextRef = StoryGoal.current(game)
	assert_eq(goal.id, &"ui:goal.story.fame_piracy", "差得多也不改成测绘提示")
	assert_eq(goal.args, [15000])
	hero(game, 5)
	phase(game, 5, 0)
	_fame(game).trade = 39999
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.fame_trade")
	_fame(game).trade = 40000
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.alan.harbor")


## 主导 11-26 定 2：剧情变量记下的港（卡特琳娜 4.3 的 v16、7.4 的 v0）只在那个港高亮。
func test_port_from_story_variable_highlights_only_that_port() -> void:
	var game: GameState = state()
	hero(game, 1)
	phase(game, 4, 3)
	var vars: StoryVars = StoryVars.new(game.story, "personal")
	vars.write("v16", 12)
	game.world.current_port_id = 12
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.catalina.pero_port")
	assert_eq(StoryGoal.targets(game), [1] as Array[int])
	game.world.current_port_id = 13
	assert_eq(StoryGoal.targets(game), [] as Array[int], "别的港不高亮")
	phase(game, 5, 0)
	assert_eq(StoryGoal.targets(game), [1] as Array[int], "5.0 换一个欧洲港的酒馆")
	game.world.current_port_id = 12
	assert_eq(StoryGoal.targets(game), [] as Array[int], "排除 v16 港")
	game.world.current_port_id = 26
	assert_eq(StoryGoal.targets(game), [] as Array[int], "排除休达")
	phase(game, 7, 4)
	vars.write("v0", 50)
	game.world.current_port_id = 50
	assert_eq(StoryGoal.targets(game), [1] as Array[int])
	game.world.current_port_id = 51
	assert_eq(StoryGoal.targets(game), [] as Array[int])


## 主导 11-26 定 3、7：皮耶特 1.0 先攒 1 万金币，再去港号 ≥ 42 的酒馆；1.1 有没有黄金藏宝图（97）分两步。
func test_money_and_carried_item_split_pieter_steps() -> void:
	var game: GameState = state()
	hero(game, 4)
	phase(game, 1, 0)
	game.player.money = 9999
	var saving: TextRef = StoryGoal.current(game)
	assert_eq(saving.id, &"ui:goal.story.pieter.save_money")
	assert_eq(saving.args, [10000])
	game.player.money = 10000
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.pieter.medal_map")
	game.world.current_port_id = 41
	assert_eq(StoryGoal.targets(game), [] as Array[int], "港号 41 不推进")
	game.world.current_port_id = 120
	assert_eq(StoryGoal.targets(game), [1] as Array[int], "港号下限不设上限")
	phase(game, 1, 1)
	game.party.item_ids.erase(97)
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.pieter.medal_dig")
	game.party.item_ids.append(97)
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.pieter.medal_harbor")
	game.party.item_ids.erase(97)


## 主导 11-26 定 4：阿兰 5.0 只高亮奥斯曼同盟港的酒馆；一个同盟港都没有时先提示结盟。
func test_alan_ally_pub_needs_an_ottoman_port() -> void:
	var game: GameState = state()
	hero(game, 5)
	phase(game, 5, 0)
	_fame(game).trade = 40000
	flags(game, {"flag_0": true})
	var saved: Array[int] = []
	for location: PortLocation in game.port_locations:
		saved.append(location.nation_id)
		location.nation_id = 0
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.alan.ally_first")
	var ally: PortLocation = game.port_locations[1]
	ally.nation_id = 2
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.alan.ally_pub")
	game.world.current_port_id = ally.id
	assert_eq(StoryGoal.targets(game), [1] as Array[int])
	game.world.current_port_id = game.port_locations[0].id
	assert_eq(StoryGoal.targets(game), [] as Array[int], "非同盟港不高亮")
	for index: int in saved.size():
		game.port_locations[index].nation_id = saved[index]


func test_every_hero_phase_from_departure_to_ending_has_a_goal() -> void:
	var game: GameState = state()
	for id: int in [1, 2, 3, 4, 5]:
		hero(game, id)
		var phases: Array[String] = []
		for entry: Dictionary in StoryGoal.GOALS[id]:
			var name: String = entry["phase"]
			if not phases.has(name):
				phases.append(name)
		for name: String in phases:
			var parts: PackedStringArray = name.split(".")
			phase(game, parts[0].to_int(), parts[1].to_int())
			assert_not_null(StoryGoal.current(game), "人物 %d 的 %s 有剧情下一站" % [id, name])


func test_real_table_has_text_in_both_locales() -> void:
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		var text: TextService = TextService.load_from("res://content/text")
		text.set_locale(locale)
		for hero: int in StoryGoal.GOALS:
			for entry: Dictionary in StoryGoal.GOALS[hero]:
				var args: Array = []
				if entry.has("name_port"):
					args.append(TextRef.ui("name.value", ["某港"]))  # RC-428：港名取参数
				args.append_array(_args(entry))
				var ref: TextRef = TextRef.ui("goal.story.%s" % entry["text"], args)
				var shown: String = text.plain(ref)
				assert_false(shown.begins_with("ui:"), "%s 有文案：%s" % [locale, entry["text"]])
				assert_false(shown.contains("{"), "%s 参数都填上：%s" % [locale, shown])
				for value: int in _args(entry):
					# 金额按显示规则带千分位（10,000）；不带时照原数。
					var plain: bool = shown.contains(str(value))
					var grouped: bool = shown.replace(",", "").contains(str(value))
					assert_true(plain or grouped, "%s 门槛照原数写（不按 16 位带符号截成负数）：%s" % [locale, shown])
					assert_false(shown.contains("-"), "%s 没有负数：%s" % [locale, shown])


func _args(entry: Dictionary) -> Array:
	var args: Array = entry.get("args", [])
	return args


## UX-010 & UX-011：去“剧情就会继续”的出戏元措辞；靠普通港后从“进任意港口”切为“进城内设施打探”。
func test_ux010_ux011_any_port_goal_is_narrative_and_switches_to_facility_in_port() -> void:
	var game: GameState = state()
	phase(game, 2, 0)
	adventure(game, 8000)
	game.world.current_port_id = -1
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.any_port", "海上仍提示靠港打探")
	game.world.current_port_id = 0
	assert_eq(StoryGoal.current(game).id, &"ui:goal.story.any_facility", "进了普通港切为进设施打探")
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		var text: TextService = TextService.load_from("res://content/text")
		text.set_locale(locale)
		for key: String in ["goal.story.any_port", "goal.story.any_facility", "goal.story.sail"]:
			var shown: String = text.plain(TextRef.ui(key))
			assert_false(shown.begins_with("ui:"), "%s 有文案：%s" % [locale, key])
			assert_false(shown.contains("剧情就会继续"), "%s 不写系统元措辞：%s" % [locale, shown])
			assert_false(shown.contains("劇情就會繼續"), "%s 不写系统元措辞：%s" % [locale, shown])
