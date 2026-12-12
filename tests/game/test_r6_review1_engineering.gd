# 验收：ACC-X-DEVICE、ACC-X-SAVE-RECOVER
# PR306-R1：存档摘要按三条语义行排版，日期时间不靠自动折行截断。
extends GutTest

var _original_size: Vector2i
var _text: TextService


func before_each() -> void:
	_original_size = get_window().size
	_text = TextService.load_from("res://content/text")
	for language: String in ["zh_Hans", "zh_Hant"]:
		_text._packages[language]["ui:save.summary_rows"] = {
			"text": "{0:s} {1:s} {6:s}\n{2:d}/{3:d}/{4:d} · {5:s}", "controls": []
		}
	get_window().size = Vector2i(2532, 1170)
	UiScale.configure(3.0, 100, Vector2(2532, 1170))
	await wait_process_frames(2)


func after_each() -> void:
	get_window().size = _original_size
	UiScale.configure(1.0, 100)
	await wait_process_frames(2)


func _menu(ending: bool = false) -> SaveMenuSpec:
	var info: SaveSlotInfo = SaveSlotInfo.new()
	info.hero_name = "约翰·费雷罗"
	# 使用已存在文本作具名展示夹具，不伪称这是游戏中的真实爵位。
	info.rank_label = TextRef.ui("common.confirm")
	info.date = GameDate.new()
	info.date.year = 1522
	info.date.month = 11
	info.date.day = 26
	info.game_time_seconds = 360000
	info.saved_at_unix = 1700000000
	var status: SaveSlotStatus = SaveSlotStatus.new()
	status.valid = true
	status.info = info
	var caption: TextRef = TextRef.ui(
		"save.summary", ["手动槽 10", info.hero_name, 1522, 11, 26, "圣多明各"]
	)
	if ending:
		caption = TextRef.ui("save.ending_slot", [caption])
	var spec: SaveMenuSpec = SaveMenuSpec.new()
	spec.options.append(MenuOption.make(907, caption))
	spec.slots.append(status)
	return spec


func test_mobile_save_summary_has_three_complete_semantic_lines() -> void:
	for ending: bool in [false, true]:
		var list: SaveSlotList = SaveSlotList.new()
		add_child_autofree(list)
		var spec: SaveMenuSpec = _menu(ending)
		list.build(spec, _text.plain)
		var lines: PackedStringArray = list.row_text(spec.options[0], spec.slots[0]).split("\n")
		assert_eq(lines.size(), 3, "槽名人物 / 游戏日期港口 / 时长保存时间三行")
		if lines.size() != 3:
			continue
		assert_string_contains(lines[0], "手动槽 10")
		assert_string_contains(lines[0], "约翰·费雷罗")
		assert_string_contains(lines[0], _text.plain(spec.slots[0].info.rank_label))
		assert_string_contains(lines[1], "1522/11/26")
		assert_string_contains(lines[1], "圣多明各")
		assert_string_contains(lines[2], "100:00")
		assert_string_contains(lines[2], "2023/")
		assert_true(
			RegEx.create_from_string("2023/\\d{2}/\\d{2} \\d{2}:\\d{2}").search(lines[2]) != null
		)
		for line: String in lines:
			assert_false(line.strip_edges().ends_with("·"), "分隔符不得悬挂行尾")


func test_loaded_slot_projects_persisted_rank_with_data_bound_special_identity() -> void:
	# 特殊人物重映射到42，普通人物故意为5，防止把运行ID当原人物身份。
	for identity: Dictionary in [
		{"id": 5, "key": "pack:person:5", "table": 0x3db7a},
		{"id": 42, "key": "original:person:5", "table": 0x3dbd4}
	]:
		var data: GameData = GameData.new()
		var people: Array[Dictionary] = [{"id": identity.id, "key": identity.key}]
		data._tables["persons"] = people
		var state: GameState = GameState.new()
		state.player = PlayerState.new()
		state.player.hero_id = identity.id
		state.calendar = Calendar.new()
		var hero: Person = Person.new()
		hero.id = identity.id
		state.persons.append(hero)
		var fame: HeroFame = HeroFame.new()
		fame.id = identity.id
		fame.rank = 3
		state.hero_fame.append(fame)
		var loaded: SaveLoadResult = SaveLoadResult.new()
		loaded.state = state
		loaded.data = SaveData.new()
		loaded.data.resume_point = &"sea"
		var projected: SaveSlotInfo = SaveSlotInfo.from_loaded("slot_10", loaded, data)
		assert_not_null(projected.rank_label)
		if projected.rank_label != null:
			var table_offset: int = identity.table
			var expected: TextRef = InformationText.main(table_offset + 3 * 9)
			assert_eq(projected.rank_label.id, expected.id)
		assert_eq(fame.rank, 3, "摘要投影不修改已加载状态")
		assert_eq(projected.slot, "slot_10")
		fame.rank = 0
		projected = SaveSlotInfo.from_loaded("slot_10", loaded, data)
		assert_eq(projected.rank_label.id, InformationText.message(0x384).id)
