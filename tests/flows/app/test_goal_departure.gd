# 验收：无（RC-399 复测 11-28，RC19 实机：若昂第一次出港当晚“当前目标”仍写“去港务所出航”，回港才变）
# 出港当帧剧情还停在出航那一段（出港第 1 天事件才推进）；目标条与情报“当前目标”要在出港当帧就换成下一步。
extends GutTest

var saved_opening: Dictionary[int, Array] = {}
var saved_story: Dictionary[int, Array] = {}


func before_each() -> void:
	saved_opening = OpeningGoal.goals
	saved_story = StoryGoal.goals
	OpeningGoal.goals = OpeningGoal.GOALS
	StoryGoal.goals = StoryGoal.GOALS


func after_each() -> void:
	OpeningGoal.goals = saved_opening
	StoryGoal.goals = saved_story


## 若昂开局：港内写出航，出港当帧（海上第 0 天，剧情仍是 0.0）写“航行第 3 天有剧情”；第 1 天前又进港仍写出航。
func test_joao_first_departure_updates_goal_on_same_frame() -> void:
	var game: GameState = _state(0, 0, "0.0")
	_set_flags(game, ["flag_0", "flag_1", "flag_2", "flag_3", "flag_5", "flag_10"])
	assert_eq(_shown(game), &"ui:goal.sail", "港内：去港务所出航")
	var before: Dictionary = game.to_dict()
	game.world.current_port_id = -1
	game.party.days_at_sea = 0
	assert_eq(_shown(game), &"ui:goal.story.joao.sail3", "出港当帧：航行第 3 天有剧情")
	assert_eq(OpeningGoal.targets(game), [] as Array[int], "海上不高亮港内设施")
	game.world.current_port_id = 18
	assert_eq(_shown(game), &"ui:goal.sail", "第 1 天前又进港：剧情没推进，仍要出航")
	game.world.current_port_id = 0
	assert_eq(game.to_dict(), before, "查表只读")


## 六位主角每一处“去港务所出航”：港内写出航，出港当帧写出港第 1 天事件推进后的那一步（照 SNR 第 1 天事件）；
## 第 1 天过了还没推进（条件没满足）也不再写出航。恩斯特、皮耶特的出航条目只限开局港，出港后由剧情表接手。
func test_every_sail_step_switches_on_departure() -> void:
	# [主角, 港, 阶段, 港内置位的旗标, 港内应显示, 出港当帧可接受的显示]
	var cases: Array[Array] = [
		[
			0,
			0,
			"0.0",
			["flag_0", "flag_1", "flag_2", "flag_3", "flag_5", "flag_10"],
			"sail",
			["story.joao.sail3"]
		],
		[
			0,
			0,
			"1.2",
			["flag_2", "flag_3", "flag_4", "flag_5"],
			"story.sail",
			["story.fame", "story.fame_chart"]
		],
		[0, 5, "2.1", ["flag_0", "flag_1", "flag_2"], "story.sail", ["story.joao.pirate"]],
		[0, 5, "2.2", ["flag_0", "flag_1", "flag_2"], "story.sail", ["story.joao.chase"]],
		[1, 1, "0.2", [], "sail", ["story.catalina.first_fight"]],
		[1, 5, "3.1", ["flag_0"], "story.sail", ["story.catalina.search"]],
		[1, 5, "3.2", ["flag_0"], "story.sail", ["story.catalina.day_search"]],
		[2, 29, "0.1", [], "sail", ["story.otto.seville_pub"]],
		[2, 5, "0.3", [], "story.sail", ["story.any_port"]],
		[3, 33, "1.0", [], "sail", ["story.ernst.fame"]],
		[
			4,
			0,
			"1.0",
			[],
			"pieter.alexandria",
			["story.pieter.save_money", "story.pieter.medal_map"]
		],
		[5, 2, "0.2", ["flag_3"], "sail", ["story.alan.repay_pub"]],
		[
			5,
			2,
			"1.0",
			["flag_0", "flag_1", "flag_2", "flag_3", "flag_4"],
			"story.sail",
			["story.alan.sultan"]
		],
		[5, 5, "2.0", ["flag_0"], "story.sail", ["story.alan.joao"]],
	]
	for row: Array in cases:
		var id: int = row[0]
		var port: int = row[1]
		var label_phase: String = row[2]
		var raised: Array = row[3]
		var in_port: String = row[4]
		var accepted_keys: Array = row[5]
		var game: GameState = _state(id, port, label_phase)
		_set_flags(game, raised)
		var label: String = "主角 %d 阶段 %s" % [id, label_phase]
		assert_eq(_shown(game), StringName("ui:goal.%s" % in_port), label + " 港内")
		var before: Dictionary = game.to_dict()
		game.world.current_port_id = -1
		game.party.days_at_sea = 0
		var accepted: Array[StringName] = []
		for key: String in accepted_keys:
			accepted.append(StringName("ui:goal.%s" % key))
		var got: StringName = _shown(game)
		assert_true(got in accepted, "%s 出港当帧应为 %s，实为 %s" % [label, accepted, got])
		game.party.days_at_sea = 2
		var later: StringName = _shown(game)
		assert_false(later in [&"ui:goal.sail", &"ui:goal.story.sail"], label + " 海上不再写出航")
		game.world.current_port_id = port
		game.party.days_at_sea = 0
		assert_eq(game.to_dict(), before, label + " 查表只读")


## 目标条与情报“当前目标”的取法：开局表优先，没有再取剧情下一站（InfoMenuFlow._current_goal、TaskGoal）。
func _shown(game: GameState) -> StringName:
	var goal: TextRef = OpeningGoal.current(game)
	if goal == null:
		goal = StoryGoal.current(game)
	return goal.id if goal != null else &""


func _state(id: int, port: int, label: String) -> GameState:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var game: GameState = GameState.from_dict(data.initial_state())
	game.player.hero_id = id
	var parts: PackedStringArray = label.split(".")
	game.story.personal_phase = parts[0].to_int() | (parts[1].to_int() << 8)
	game.world.current_port_id = port
	game.party.days_at_sea = 0
	return game


func _set_flags(game: GameState, names: Array) -> void:
	var vars: StoryVars = StoryVars.new(game.story, "personal")
	for name: String in names:
		vars.set_flag(name, true)


func test_otto_scout_stop_count_is_pinned_and_read_only() -> void:
	var game: GameState = _state(2, 29, "0.1")
	game.world.current_port_id = -1
	assert_true(StoryGoal.is_pinned(game))
	game.story.personal_phase = 2 << 8
	game.world.current_port_id = 1
	for used: bool in [false, true]:
		StoryVars.new(game.story, "personal").set_flag("flag_10", used)
		var before: Dictionary = game.to_dict()
		assert_true(StoryGoal.is_pinned(game))
		assert_eq(StoryGoal.current(game).args, [0 if used else 1])
		assert_eq(game.to_dict(), before)
	game.story.personal_phase = 3 << 8
	assert_false(StoryGoal.is_pinned(game))
