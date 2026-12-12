# 需求：REQ-M10-INIT   验收：无（A2 海上 12 定稿帧，现代化改动：被袭三选在海上视图里选，只改事件时机）
# combat.preparing 在战前剧情与对话之前发（海上停航），combat.started 在选定交战之后才发（切进海战画面）；
# 逃跑、投降不发 combat.started，只发 combat.ended。随机取用顺序与改动前一致：发事件不取随机。
extends GutTest


class SeaChoice:
	extends ScriptedInteraction
	## 被袭三选的应答：0 交战、1 逃跑、2 投降；-1 取消（默认交战）。
	var pick: int = 0
	var log: Array[String] = []
	var context: Dictionary = {}
	var shown: Array[TextRef] = []

	func _init(value: int, failure: Callable) -> void:
		super([], failure)
		pick = value

	func choose(menu: MenuSpec) -> Choice:
		log.append("choose:" + String(menu.id))
		if menu.id == &"combat.encounter":
			context = menu.context
		if menu.id == &"combat.encounter" and pick < 0:
			return Choice.cancel()
		return Choice.answer(pick if menu.id == &"combat.encounter" else 0)

	func confirm(_question: TextRef) -> Choice:
		log.append("confirm")
		return Choice.answer(1)

	func show_text(ref: TextRef) -> Choice:
		log.append("text")
		shown.append(ref)
		return Choice.answer(0)

	func battle_input(_spec: BattleInputSpec) -> BattleCommand:
		log.append("battle_input")
		var command: BattleCommand = BattleCommand.new()
		command.action = &"wait"
		return command


var _preparing_seed: int = -1
var _started_seed: int = -1
var _outcome: BattleOutcome = null
var _log: Array[String] = []
var _input: SeaChoice = null
var _enemy_admiral: int = -1


## 敌方来袭：敌舰队为攻方、玩家为守方，走被袭三选。
func _ambush(pick: int) -> void:
	var input: SeaChoice = SeaChoice.new(pick, fail_test)
	_input = input
	var session: BattleSession = CombatFixture.session([], fail_test, input)
	var player: Fleet = session.state.player_fleet()
	var enemy: Fleet = session.state.fleet(session.battle.sides[1].fleet_uid)
	_enemy_admiral = enemy.admiral_id
	player.world_x = 100
	player.world_y = 100
	enemy.world_x = 101
	enemy.world_y = 100
	session.state.person(session.state.player.hero_id).luck = 150
	session.services.story = StoryService.new()
	# 一回合后入夜结束，避免长战（同 test_combat_service 的整场夹具）。
	session.state.calendar.tick = 62
	session.services.calendar = CalendarService.new(session.state)
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = enemy.uid
	setup.defender_fleet_uid = player.uid
	setup.terrain_samples.resize(36)
	_preparing_seed = -1
	_started_seed = -1
	session.ctx.events.emitted.connect(
		func(event: GameEvent) -> void:
			var seed: int = session.ctx.rng.main.seed_state
			match event.type:
				&"combat.preparing":
					_preparing_seed = seed
				&"combat.started":
					_started_seed = seed
				&"combat.ended":
					pass
				_:
					return
			input.log.append(String(event.type))
	)
	var service: CombatService = session.services.combat as CombatService
	_outcome = await service.run_battle(session.ctx, setup)
	_log = input.log


func test_fight_switches_to_battle_only_after_choice_without_extra_random() -> void:
	for pick: int in [0, -1]:
		await _ambush(pick)
		var log: Array[String] = _log
		var choice: int = log.find("choose:combat.encounter")
		assert_gt(choice, log.find("combat.preparing"), "先停航，再出三选")
		assert_gt(log.find("combat.started"), choice, "选定交战之后才切进海战画面")
		assert_lt(log.find("combat.started"), log.find("battle_input"), "切画面后才开始下指令")
		assert_ne(_preparing_seed, -1)
		assert_eq(_started_seed, _preparing_seed, "三选（交战、取消）与发事件都不取随机：随机取用顺序与改动前一致")


func test_flee_and_surrender_finish_at_sea_without_battle_view() -> void:
	for pick: int in [1, 2]:
		await _ambush(pick)
		var log: Array[String] = _log
		assert_eq(_outcome.result_code, 3 if pick == 1 else 9)
		assert_has(log, "combat.preparing")
		assert_has(log, "combat.ended")
		assert_does_not_have(log, "combat.started", "逃跑、投降在海上收尾，不切海战画面")
		assert_does_not_have(log, "battle_input")
		if pick == 2:
			# RC-334：向国家舰队投降不再出原版 825“没收三分之二”（与实际保留 2/3 相反），改出修正句。
			var ids: Array[StringName] = []
			for ref: TextRef in _input.shown:
				ids.append(ref.id)
			assert_does_not_have(ids, &"dos-zh:MESSAGE.DAT:byte:00005D0B")
			assert_true(
				(
					ids.has(&"ui:combat.surrender.national_terms")
					or ids.has(&"dos-zh:MESSAGE.DAT:byte:00005D51")
				),
				"投降先说条件（国家舰队修正句或海盗 826）"
			)


## 三选的 MenuSpec 带敌方开场白与敌方提督（界面层在三选期间把对白框与敌方头像画在底部，A2 海上 12）。
func test_encounter_menu_carries_enemy_line_and_admiral() -> void:
	await _ambush(0)
	var context: Dictionary = _input.context
	var speaker: int = context.get("speaker_id", -1)
	assert_eq(speaker, _enemy_admiral, "敌方提督人物 id")
	var line: TextRef = null
	if context.get("line") is TextRef:
		line = context["line"]
	assert_not_null(line, "开场白")
	if line != null and not _input.shown.is_empty():
		assert_eq(line.id, _input.shown[0].id, "就是三选前出过的那句开场白")
