# 需求：REQ-M11-APP、REQ-M10-RESULT   验收：ACC-M11-APP、ACC-M10-RESULT
# PR280：真实遭遇、海战/单挑、航行父层与GameFlow终局；不注入伪FlowResult。
extends GutTest


class LossInteraction:
	extends ScriptedInteraction
	var ordinary: bool = false
	var in_battle: bool = false

	func start_battle() -> void:
		if not ordinary:
			return
		in_battle = true
		_answers.assign(
			[
				{"expect": "app.title", "choose": 3},
				{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
			]
		)

	func choose(menu: MenuSpec) -> Choice:
		if menu.id == &"app.title":
			in_battle = false
		if in_battle:
			return Choice.answer(0)
		return await super.choose(menu)

	func confirm(question: TextRef) -> Choice:
		if in_battle:
			return Choice.answer(1)
		return await super.confirm(question)

	func show_text(ref: TextRef) -> Choice:
		if in_battle:
			texts.append(ref)
			return Choice.answer(0)
		return await super.show_text(ref)

	func battle_input(spec: BattleInputSpec) -> BattleCommand:
		if in_battle:
			var command: BattleCommand = BattleCommand.new()
			command.action = &"wait"
			return command
		return await super.battle_input(spec)


func test_normal_naval_defeat_reaches_gameflow_ending_and_failure_text() -> void:
	await _defeat(true)


func test_naval_duel_defeat_reaches_gameflow_ending_and_failure_text() -> void:
	await _defeat(false)


func _defeat(ordinary: bool) -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		directory = "res://data"
	var data: GameData = GameData.load_from(directory)
	assert_not_null(data)
	if data == null:
		return
	var definition: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/scenarios/joao_constructed_duel.json")
	)
	var setup: Array[Dictionary] = []
	var setup_rows: Array = definition["setup"]
	setup.assign(setup_rows)
	var save_directory: String = (
		"user://m5a_constructed_loss_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	)
	var construction_seed: int = definition["construction_seed"]
	var built: Dictionary = await ConstructedSaveSetup.build(
		data, setup, save_directory, construction_seed
	)
	var build_error: int = built.get("error", FAILED)
	assert_eq(build_error, OK)
	if build_error != OK:
		return
	var answers: Array[Dictionary] = []
	var recorded_answers: Array = definition["answers"]
	answers.assign(recorded_answers)
	answers.append_array(
		[
			{"expect": "show_text:" + String(EndingFlow.TERMINAL_MESSAGES[0x1a])},
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		]
	)
	var input: LossInteraction = LossInteraction.new(answers, fail_test)
	input.ordinary = ordinary
	var events: EventBus = EventBus.new()
	var session: GameSession = GameSession.new(data, input, events, directory)
	session.suspend_checked = true
	# 应答按原版三按钮单挑录制（duel.attack/duel.defend）。
	session.duel_rules = CombatService.DUEL_CLASSIC
	session.save_store = SaveStore.new(UserDirSaveBackend.new(save_directory), data, events)
	var phases: Array[int] = []
	var combat_codes: Array[int] = []
	var attacks: Array[StringName] = []
	var duels: Array[Dictionary] = []
	var watch: Callable = func(event: GameEvent) -> void:
		if event.type == &"app.phase_changed":
			phases.append(event.data["phase"])
			if ordinary and event.data["phase"] == GameFlow.Phase.SEA:
				# 人工弱船夹具，只在开战前装配；不改战斗内位置、结果或FlowResult。
				var state: GameState = session.ctx.state
				for ship: FleetShip in state.player_fleet().ships:
					ship.durability = 1
					ship.crew = 1
				state.person(state.player.hero_id).swordplay = 100
				state.person(state.fleets[2].admiral_id).swordplay = 0
		elif event.type == &"combat.preparing":
			input.start_battle()
		elif event.type == &"combat.ended":
			combat_codes.append(event.data["result_code"])
		elif event.type in [&"combat.shot", &"combat.boarded"]:
			attacks.append(event.type)
		elif event.type == &"combat.duel_ended":
			duels.append(event.data)
	events.emitted.connect(watch)
	Diagnostics.clear()
	var result: FlowResult = await GameFlow.run(session)
	events.emitted.disconnect(watch)
	assert_eq(result.value, 0x80)
	assert_eq(combat_codes, [5 if ordinary else 7])
	assert_has(phases, GameFlow.Phase.ENDING)
	assert_eq(phases.slice(-3), [GameFlow.Phase.ENDING, GameFlow.Phase.TITLE, GameFlow.Phase.QUIT])
	assert_true(
		input.texts.any(
			func(ref: TextRef) -> bool: return ref.id == EndingFlow.TERMINAL_MESSAGES[0x1a]
		)
	)
	if ordinary:
		assert_gt(attacks.size(), 0, "必须由真实攻击造成失能")
		assert_true(duels.is_empty(), "普通败战与单挑败战分别验收")
	else:
		assert_eq(duels.size(), 1)
		var duel_result: int = duels[0].get("result_code", -1)
		assert_eq(duel_result, 7)
	assert_eq(input.remaining(), 0)
	var unhandled: bool = false
	for issue: Dictionary in Diagnostics.history():
		var code: StringName = issue["code"]
		unhandled = unhandled or code == &"app.phase_unhandled_result"
	assert_false(unhandled, "败战不得降级为未处理结果回标题")
	# 只清理本用例创建的两份确定文件；不递归、不遍历其他存档目录。
	for name: String in ["slot_01.json", "slot_01.bak.json"]:
		DirAccess.remove_absolute(save_directory.path_join(name))
	DirAccess.remove_absolute(save_directory)
