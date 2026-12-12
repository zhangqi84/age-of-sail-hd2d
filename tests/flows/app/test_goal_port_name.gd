# 验收：无（RC-428，RC19 实机 RCW-0243：若昂 3.14 马萨瓦改名“阿克苏姆”后，目标条仍写“去马萨瓦的港务所”）
# 剧情目标里的港名取存档里这个港此刻的名字（剧情改名 SNR1 2AC0 写 PortLocation.name_text_id；补给港玩家改名写 custom_name）。
extends GutTest

const MASSAWA: int = 74
const AKSUM: StringName = &"dos-zh:SNR1.MES:byte:000084F6"

var saved: Dictionary[int, Array] = {}


func before_each() -> void:
	saved = StoryGoal.goals
	StoryGoal.goals = StoryGoal.GOALS


func after_each() -> void:
	StoryGoal.goals = saved


## 若昂 3.14 献上宝杖、马萨瓦改名之后：目标条的港名跟着改。
func test_joao_goal_uses_renamed_port() -> void:
	var game: GameState = _state(0, "3.14")
	var location: PortLocation = _location(game, MASSAWA)
	location.name_text_id = String(AKSUM)
	var goal: TextRef = StoryGoal.current(game)
	assert_eq(goal.id, &"ui:goal.story.joao.massawa_harbor")
	assert_eq(goal.args.size(), 1, "港名作为参数传入")
	var name: TextRef = goal.args[0]
	assert_eq(name.id, AKSUM, "取改名后的名字")
	assert_eq(StoryGoal.targets(game), [] as Array[int], "不在港内不高亮")


## 补给港由玩家改名时，同样取当前名字。
func test_custom_port_name_wins() -> void:
	var game: GameState = _state(0, "3.14")
	_location(game, MASSAWA).custom_name = "新港"
	var name: TextRef = StoryGoal.current(game).args[0]
	assert_eq(name.id, &"ui:name.value")
	assert_eq(name.args, ["新港"])


## 六位主角所有写到这个港的目标：文案不再写死港名，都带港名参数。
func test_no_goal_text_hardcodes_massawa() -> void:
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		var text: TextService = TextService.load_from("res://content/text")
		text.set_locale(locale)
		for hero: int in StoryGoal.GOALS:
			for entry: Dictionary in StoryGoal.GOALS[hero]:
				var key: String = entry["text"]
				var raw: String = text.plain(TextRef.ui("goal.story.%s" % key, _dummy(entry)))
				for literal: String in ["马萨瓦", "馬沙華", "馬薩瓦", "阿克苏姆"]:
					assert_false(raw.contains(literal), "%s %s 写死了港名：%s" % [locale, key, raw])
				if entry.get("to_port", -1) == MASSAWA:
					assert_true(entry.has("name_port"), "%s 指向马萨瓦，港名应取参数" % key)
					assert_true(raw.contains("某港"), "%s %s 港名参数填进了文案：%s" % [locale, key, raw])


func _dummy(entry: Dictionary) -> Array:
	var args: Array = []
	if entry.has("name_port"):
		args.append(TextRef.ui("name.value", ["某港"]))
	var extra: Array = entry.get("args", [])
	args.append_array(extra)
	return args


func _state(id: int, label: String) -> GameState:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var game: GameState = GameState.from_dict(data.initial_state())
	game.player.hero_id = id
	var parts: PackedStringArray = label.split(".")
	game.story.personal_phase = parts[0].to_int() | (parts[1].to_int() << 8)
	game.world.current_port_id = -1
	if _location(game, MASSAWA) == null:
		var added: PortLocation = PortLocation.new()
		added.id = MASSAWA
		added.name_text_id = "dos-zh:MAIN.EXE:byte:00043904"
		game.port_locations.append(added)
	return game


func _location(game: GameState, id: int) -> PortLocation:
	for location: PortLocation in game.port_locations:
		if location.id == id:
			return location
	return null
