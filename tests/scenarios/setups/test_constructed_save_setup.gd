# 需求：REQ-M10-COMMAND、REQ-M13-INPUT   验收：无（T8构造器白名单与原值防护自检）
extends GutTest


func test_only_one_npc_encounter_fields_are_allowed() -> void:
	assert_true(ConstructedSaveSetup._allowed("/fleets/2/world_x"))
	assert_true(ConstructedSaveSetup._allowed("/fleets/2/status_condition_6"))
	for path: String in [
		"/fleets/0/world_x",
		"/fleets/1/world_x",
		"/persons/0/swordplay",
		"/fleets/1/ships/0/crew",
		"/rng/main/seed_state",
		"/player/money",
		"/calendar/tick",
		"/fleets/2/objective_argument",
		"/fleets/2/status_condition_0",
		"/fleets/2/status_condition_4"
	]:
		assert_false(ConstructedSaveSetup._allowed(path), path)


func test_wrong_old_value_rejects_without_mutation() -> void:
	var document: Dictionary = {"fleets": [{}, {"world_x": 10}]}
	var before: Dictionary = document.duplicate(true)
	assert_false(ConstructedSaveSetup._apply(document, "/fleets/1/world_x", 9, 20))
	assert_eq(document, before)
	assert_true(ConstructedSaveSetup._apply(document, "/fleets/1/world_x", 10, 20))
	var fleets: Array = document["fleets"]
	var npc: Dictionary = fleets[1]
	var position: int = npc["world_x"]
	assert_eq(position, 20)


func test_real_builder_rejects_forbidden_setup_before_writing_save() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("真实构造器需要本机内容包，不以合成新游戏冒充")
		return
	var data: GameData = GameData.load_from(directory)
	assert_not_null(data)
	if data == null:
		return
	var invalid: Array[Dictionary] = [
		{"path": "/fleets/2/world_x", "old": -1, "new": 118, "reason": "原值不符负例"},
		{"path": "/rng/main/seed_state", "old": 0, "new": 1, "reason": "随机流禁止负例"},
		{"path": "/persons/0/swordplay", "old": 82, "new": 100, "reason": "玩家能力禁止负例"}
	]
	for change: Dictionary in invalid:
		var isolated: String = "user://m5a_constructed_negative_%d" % Time.get_ticks_usec()
		var setup: Array[Dictionary] = [change]
		var result: Dictionary = await ConstructedSaveSetup.build(data, setup, isolated, 12345)
		var error: int = result.get("error", OK)
		assert_eq(error, ERR_INVALID_DATA)
		assert_false(PackFiles.exists(isolated.path_join("slot_01.json")))
