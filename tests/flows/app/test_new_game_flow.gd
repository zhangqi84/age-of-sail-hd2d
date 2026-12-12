# 需求：REQ-M11-APP   验收：ACC-M11-APP
extends GutTest


class NameObserver:
	extends ScriptedInteraction
	var hero: Person
	var names: Array[String] = []

	func confirm(question: TextRef) -> Choice:
		if question.id == &"ui:new_game.name_confirm":
			names.assign([hero.custom_first_name, hero.custom_last_name])
		return await super.confirm(question)


func test_content_pack_can_declare_a_selectable_hero() -> void:
	var directory: String = PackFixture.write_package()
	var relative: String = "packs/ext_demo/tables/persons.json"
	var document: Dictionary = GameData._read_object(directory.path_join(relative))
	document["entries"][0]["hero_choice_text_id"] = "ext_demo:greeting"
	PackFixture._write(directory.path_join(relative), document)
	var header_path: String = "packs/ext_demo/pack.json"
	var header: Dictionary = GameData._read_object(directory.path_join(header_path))
	for entry: Dictionary in header["files"]:
		if entry["path"] == "tables/persons.json":
			entry["sha256"] = PackFiles.sha256(directory.path_join(relative))
	PackFixture._write(directory.path_join(header_path), header)
	var manifest: Dictionary = GameData._read_object(directory.path_join("manifest.json"))
	for entry: Dictionary in manifest["files"]:
		if entry["path"] in [relative, header_path]:
			var path: String = entry["path"]
			entry["sha256"] = PackFiles.sha256(directory.path_join(path))
	PackFixture._write(directory.path_join("manifest.json"), manifest)
	var data: GameData = GameData.load_from(directory, ["ext_demo"])
	assert_not_null(data)
	if data == null:
		return
	var heroes: Array[Dictionary] = data.selectable_heroes()
	assert_true(heroes.has({"id": 1000, "text_id": "ext_demo:greeting"}))
	heroes.clear()
	assert_eq(data.selectable_heroes().size(), 2)


func test_menu_maps_ordinal_to_declared_person_id() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var people: Array = data.rows_for_test(&"persons")
	var original: Dictionary = people[0]
	original.erase("hero_choice_text_id")
	people[7]["hero_choice_text_id"] = "ui:synthetic.hero"
	assert_eq(data.selectable_heroes(), [{"id": 7, "text_id": "ui:synthetic.hero"}])
	var input: ScriptedInteraction = (
		ScriptedInteraction
		. new(
			[
				{"expect": "app.heroes", "choose": 0},
				{"expect": "confirm:ui:new_game.hero_confirm", "choose": 0},
				{"expect": "app.heroes", "cancelled": true},
			],
			fail_test
		)
	)
	var session: GameSession = GameSession.new(data, input, EventBus.new())
	assert_true(session.reset_title())
	var hero: Person = session.ctx.state.person(7)
	hero.fleet_link = Person.FleetLink.FLEET
	hero.fleet_uid = 1000
	await NewGameFlow.run(session)
	assert_eq(session.ctx.state.player.hero_id, 7)
	assert_eq(session.ctx.state.meta.hero, 7)
	assert_eq(input.remaining(), 0)
	assert_true(
		RecordValidation.check(
			session.ctx.state.to_dict(), ContentSpecs.INITIAL, ContentSpecs.DEFINITIONS
		)
	)


func test_name_schema_accepts_six_unicode_characters_and_rejects_seven() -> void:
	var fields: Dictionary = ContentSpecs.DEFINITIONS["Person"]["properties"]
	for key: String in ["custom_first_name", "custom_last_name"]:
		var spec: Dictionary = fields[key]
		assert_true(RecordValidation.check("甲乙丙丁戊己", spec, {}))
		assert_true(RecordValidation.check("abcdef", spec, {}))
		assert_false(RecordValidation.check("甲乙丙丁戊己庚", spec, {}))


## ACC-X-RNG-BOUND-C02
func test_name_refusal_restores_only_names_and_keeps_wait_draws() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var input: ScriptedInteraction = (
		ScriptedInteraction
		. new(
			[
				{"expect": "app.heroes", "choose": 0, "wait_units": 2},
				{"expect": "confirm:ui:new_game.hero_confirm", "choose": 1},
				{"expect": "input_name:ui:new_game.name.0", "text": "甲"},
				{"expect": "input_name:ui:new_game.name.1", "cancelled": true},
				{"expect": "confirm:ui:new_game.name_confirm", "choose": 0},
				{"expect": "app.heroes", "cancelled": true},
			],
			fail_test
		)
	)
	var session: GameSession = GameSession.new(data, input, EventBus.new())
	assert_true(session.reset_title())
	session.ctx.services.fleet.set_new_game_names("原", "名")
	var result: FlowResult = await NewGameFlow.run(session)
	assert_eq(result.value, 0)
	assert_eq(session.ctx.state.person(0).custom_first_name, "原")
	assert_eq(session.ctx.state.person(0).custom_last_name, "名")
	assert_eq(input.name_limits, [6, 6])
	# 独立LCG手算：seed0连续两次R100后的32位seed。
	assert_eq(session.ctx.rng.main.seed_state, 3554416254)
	assert_eq(input.remaining(), 0)


## ACC-M03-RNG-C12、ACC-M03-LIFETIME-C11
func test_commit_uses_rejection_draws_and_preserves_template_date() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var input: ScriptedInteraction = ScriptedInteraction.new([], fail_test)
	var session: GameSession = GameSession.new(data, input, EventBus.new())
	assert_true(session.reset_title())
	for site: DiscoveryState in session.ctx.state.discoveries:
		site.content = 0
	var sequence: Array[int] = [73, 0, 0]
	for id: int in range(1, 50):
		sequence.append(id)
	sequence.append(0)
	for id: int in range(50, 60):
		sequence.append(id)
	var rng: TestSequenceRng = TestSequenceRng.new(sequence)
	session.ctx.rng.main = rng
	var before: Dictionary = session.ctx.state.calendar.to_dict()
	var result: FlowResult = NewGameFlow.commit(session)
	assert_eq(result.value, 1)
	assert_eq(session.ctx.state.person(0).luck, 73)
	assert_eq(rng.bounds.size(), 63)
	assert_eq(rng.bounds[0], 101)
	assert_eq(rng.values.size(), 0)
	assert_eq(session.ctx.state.calendar.to_dict(), before)
	assert_eq(session.ctx.state.world.charted_cells.count(true), 130)
	var world: WorldService = session.ctx.services.world
	assert_false(world.discovery(0).excluded)
	assert_true(world.discovery(50).excluded)
	assert_eq(world.discovery(50).content, 90)
	assert_eq(world.discovery(59).content, 99)


## ACC-M03-RNG-C12、ACC-M03-LIFETIME-C11
func test_new_game_matches_independent_numeric_reference() -> void:
	var reference: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/app/new_game.json")
	)
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	for vector: Dictionary in reference.vectors:
		var session: GameSession = GameSession.new(
			data, ScriptedInteraction.new([], fail_test), EventBus.new()
		)
		assert_true(session.reset_title())
		for site: DiscoveryState in session.ctx.state.discoveries:
			site.content = 0
		session.ctx.rng.main.seed_state = vector.seed
		var result: FlowResult = NewGameFlow.commit(session)
		assert_eq(result.value, 1)
		var expected_luck: int = vector.luck
		assert_eq(session.ctx.state.person(0).luck, expected_luck)
		var expected_seed: int = vector.final_seed
		assert_eq(session.ctx.rng.main.seed_state, expected_seed)
		var world: WorldService = session.ctx.services.world
		for index: int in 98:
			var expected_excluded: bool = vector.excluded[index]
			assert_eq(world.discovery(index).excluded, expected_excluded)
			var expected_content: int = vector.content[index]
			assert_eq(world.discovery(index).content, expected_content)


func test_hero_ordinal_255_is_not_cancel_sentinel() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var people: Array = data.rows_for_test(&"persons")
	people.clear()
	for identifier: int in 256:
		var row: Dictionary = SyntheticData.record("PersonDef")
		row["id"] = identifier
		row["hero_choice_text_id"] = "ui:synthetic.hero"
		people.append(row)
	var input: ScriptedInteraction = (
		ScriptedInteraction
		. new(
			[
				{"expect": "app.heroes", "choose": 255},
				{"expect": "confirm:ui:new_game.hero_confirm", "choose": 0},
				{"expect": "app.heroes", "cancelled": true},
			],
			fail_test
		)
	)
	var session: GameSession = GameSession.new(data, input, EventBus.new())
	assert_true(session.reset_title())
	var hero: Person = Person.from_dict(SyntheticData.record("Person"))
	hero.id = 255
	hero.fleet_link = Person.FleetLink.FLEET
	hero.fleet_uid = 1000
	session.ctx.state.persons.append(hero)
	await NewGameFlow.run(session)
	assert_eq(session.ctx.state.player.hero_id, 255)
	assert_eq(input.remaining(), 0)


func test_second_segment_cancel_retains_committed_first_until_outer_refusal() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var input: NameObserver = (
		NameObserver
		. new(
			[
				{"expect": "app.heroes", "choose": 0},
				{"expect": "confirm:ui:new_game.hero_confirm", "choose": 1},
				{"expect": "input_name:ui:new_game.name.0", "text": "甲", "choose": 1},
				{"expect": "input_name:ui:new_game.name.1", "cancelled": true, "choose": 2},
				{"expect": "confirm:ui:new_game.name_confirm", "choose": 0},
				{"expect": "app.heroes", "cancelled": true},
			],
			fail_test
		)
	)
	var session: GameSession = GameSession.new(data, input, EventBus.new())
	assert_true(session.reset_title())
	input.hero = session.ctx.state.person(0)
	session.ctx.services.fleet.set_new_game_names("原", "名")
	await NewGameFlow.run(session)
	assert_eq(input.names, ["甲", "名"])
	assert_eq(input.hero.custom_first_name, "原")
	assert_eq(input.hero.custom_last_name, "名")
	assert_eq(input.remaining(), 0)


## 新游戏引导（docs/architecture/new-game-flow.md，10-24）：预填当前名字；返回（cancelled+BACK）
## 在“姓”回到“名”、在“名”回到选主角，回到选主角时恢复进入起名前的名字。
func test_name_back_steps_and_prefill_current_names() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var back: int = NewGameFlow.BACK
	var input: ScriptedInteraction = (
		ScriptedInteraction
		. new(
			[
				{"expect": "app.heroes", "choose": 0},
				{"expect": "confirm:ui:new_game.hero_confirm", "choose": 1},
				{"expect": "input_name:ui:new_game.name.0", "text": "甲"},
				{"expect": "input_name:ui:new_game.name.1", "cancelled": true, "choose": back},
				{"expect": "input_name:ui:new_game.name.0", "cancelled": true, "choose": back},
				{"expect": "app.heroes", "cancelled": true},
			],
			fail_test
		)
	)
	var session: GameSession = GameSession.new(data, input, EventBus.new())
	assert_true(session.reset_title())
	session.ctx.services.fleet.set_new_game_names("原", "名")
	await NewGameFlow.run(session)
	var prefilled: Array = []
	for initial: TextRef in input.name_initials:
		prefilled.append(initial.args)
	assert_eq(prefilled, [["原"], ["名"], ["甲"]])
	assert_eq(session.ctx.state.person(0).custom_first_name, "原", "回到选主角恢复原名")
	assert_eq(session.ctx.state.person(0).custom_last_name, "名")
	assert_eq(input.remaining(), 0)
