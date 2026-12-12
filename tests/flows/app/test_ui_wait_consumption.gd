# 需求：REQ-M03-RNG、REQ-M13-INPUT   验收：ACC-X-RNG-BOUND、ACC-M03-RNG
# M3-A：已核的取键轮询（菜单、是/否、姓名、海上选格）按等待单位消费R100；已核无随机的等待静默；其余保守不消费并留诊断。
extends GutTest


func _rng(seed: int) -> RngSet:
	var rng: RngSet = RngSet.new()
	rng.main = GameRng.create_main(seed)
	rng.story = GameRng.create_story(1)
	rng.ext = GameRng.create_ext(5)
	rng.main.set_trace(true)
	return rng


func _warnings(kind: StringName) -> int:
	var count: int = 0
	for entry: Dictionary in Diagnostics.history():
		if entry["code"] == &"ui.wait_unverified":
			var data: Dictionary = entry["data"]
			if data.get("kind") == kind:
				count += 1
	return count


## ACC-X-RNG-BOUND-C13
## 已核不取随机的等待零消费、不发诊断：数字输入、消息等待、海上等待、剧情 C7（3e09:510E→47AB）、
## 城市等待（1fea:BAC6 只在空闲帧的 B469 取随机）（docs/research/input-wait-rng.md）。
func test_verified_free_waits_stay_silent() -> void:
	Diagnostics.clear()
	var script: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "input_number:amount", "choose": 3, "wait_units": 4},
			{"expect": "show_text:line", "wait_units": 4},
			{"expect": "city_input", "wait_units": 4},
			{"expect": "sea_input", "cancelled": true, "wait_units": 4},
			{"expect": "continue", "wait_units": 4}
		],
		fail_test
	)
	var rng: RngSet = _rng(11)
	var ui: UiPort = UiPort.new(script, rng)
	await ui.input_number(TextRef.of(&"amount"), 0, 9)
	await ui.show_text(TextRef.of(&"line"))
	await ui.city_input()
	await ui.sea_input()
	await ui.wait_continue()
	assert_eq(script.remaining(), 0)
	assert_eq(rng.main.seed_state, 11)
	assert_eq(rng.main.trace().size(), 0)
	assert_eq(rng.story.seed_state, 1)
	assert_eq(rng.ext.seed_state, 5)
	for entry: Dictionary in Diagnostics.history():
		var code: StringName = entry["code"]
		assert_ne(code, &"ui.wait_unverified")


## ACC-X-RNG-BOUND-C13
## 海战命令/移动/转向（1000:B8B1、BA28→B99C→1fea:4684→442D）、单挑攻防（1fea:14F4/153C→4571→442D）
## 与海战选格（B99C、俘获列表 1fea:5BD0）都进菜单/列表轮询：每单位一次主域 R100，同一标签。
func test_battle_duel_and_battle_picks_draw_one_r100_per_wait_unit() -> void:
	Diagnostics.clear()
	var script: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "battle_input:combat.command", "wait_units": 2},
			{"expect": "battle_input:combat.move", "cancelled": true, "wait_units": 3},
			{"expect": "duel_input:duel.attack", "choose": 1, "wait_units": 4},
			{"expect": "pick_on_map:combat.attack", "cancelled": true, "wait_units": 5}
		],
		fail_test
	)
	var rng: RngSet = _rng(11)
	var ui: UiPort = UiPort.new(script, rng)
	var reference: GameRng = GameRng.create_main(11)
	for id: StringName in [&"combat.command", &"combat.move"]:
		var battle: BattleInputSpec = BattleInputSpec.new()
		battle.id = id
		await ui.battle_input(battle)
	var duel: DuelInputSpec = DuelInputSpec.new()
	duel.id = &"duel.attack"
	await ui.duel_input(duel)
	var map: MapPickSpec = MapPickSpec.new()
	map.id = &"combat.attack"
	await ui.pick_on_map(map)
	reference.idle_draws(14)
	assert_eq(script.remaining(), 0)
	assert_eq(rng.main.trace().size(), 14)
	for entry: RngTraceEntry in rng.main.trace():
		assert_eq(entry.bound, 100)
		assert_eq(entry.tag, &"ui.menu.idle")
	assert_eq(rng.main.seed_state, reference.seed_state)
	for entry: Dictionary in Diagnostics.history():
		var code: StringName = entry["code"]
		assert_ne(code, &"ui.wait_unverified")


## ACC-X-RNG-BOUND-C13
## 原版取键例程 1fea:336c 的轮询每轮先取一次 R100：是/否框 1989C、姓名输入 35935、任意点目的地 1B014、
## 登陆选格 3A0C7 都按等待单位消费主域 R100，与菜单同一标签；确认框的 Esc 归否也照样消费。
func test_confirm_name_and_sea_map_selects_draw_one_r100_per_wait_unit() -> void:
	Diagnostics.clear()
	var script: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "confirm:ask", "choose": 1, "wait_units": 2},
			{"expect": "confirm:ask", "cancelled": true, "wait_units": 1},
			{"expect": "input_name:name", "wait_units": 3},
			{"expect": "pick_on_map:voyage.destination", "cancelled": true, "wait_units": 4},
			{"expect": "pick_on_map:voyage.landing", "cancelled": true, "wait_units": 5}
		],
		fail_test
	)
	var rng: RngSet = _rng(11)
	var ui: UiPort = UiPort.new(script, rng)
	assert_eq((await ui.confirm(TextRef.of(&"ask"))).value, 1)
	assert_eq(rng.main.trace().size(), 2)
	var refused: Choice = await ui.confirm(TextRef.of(&"ask"))
	assert_eq(refused.value, 0)
	assert_false(refused.cancelled)
	assert_eq(rng.main.trace().size(), 3)
	await ui.input_name(TextRef.of(&"name"), 6)
	assert_eq(rng.main.trace().size(), 6)
	for id: StringName in [&"voyage.destination", &"voyage.landing"]:
		var map: MapPickSpec = MapPickSpec.new()
		map.id = id
		await ui.pick_on_map(map)
	assert_eq(rng.main.trace().size(), 15)
	var reference: GameRng = GameRng.create_main(11)
	reference.idle_draws(15)
	assert_eq(rng.main.seed_state, reference.seed_state)
	for entry: RngTraceEntry in rng.main.trace():
		assert_eq(entry.bound, 100)
		assert_eq(entry.tag, &"ui.menu.idle")
	assert_eq(rng.story.seed_state, 1)
	assert_eq(rng.ext.seed_state, 5)
	assert_eq(script.remaining(), 0)
	for kind: StringName in [&"confirm", &"input_name", &"map_select", &"pick_on_map"]:
		assert_eq(_warnings(kind), 0, String(kind))


## ACC-X-RNG-BOUND-C14
func test_negative_wait_is_rejected_without_draws_and_zero_wait_draws_nothing() -> void:
	Diagnostics.clear()
	var script: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "menu", "choose": 1, "wait_units": -2},
			{"expect": "menu", "choose": 1, "wait_units": 0},
			{"expect": "menu", "cancelled": true, "wait_units": 1}
		],
		fail_test
	)
	var rng: RngSet = _rng(0)
	var ui: UiPort = UiPort.new(script, rng)
	assert_eq((await ui.choose(MenuSpec.make(&"menu"))).value, 1)
	assert_eq(rng.main.trace().size(), 0)
	var errors: int = 0
	for entry: Dictionary in Diagnostics.history():
		if entry["code"] == &"ui.invalid_wait":
			errors += 1
	assert_eq(errors, 1)
	assert_eq((await ui.choose(MenuSpec.make(&"menu"))).value, 1)
	assert_eq(rng.main.trace().size(), 0)
	assert_true((await ui.choose(MenuSpec.make(&"menu"))).cancelled)
	# 取消前的一次轮询仍消费一次主域R100：seed0->12345。
	assert_eq(rng.main.trace().size(), 1)
	assert_eq(rng.main.seed_state, 12345)
	assert_eq(rng.main.trace()[0].tag, &"ui.menu.idle")


## ACC-X-RNG-BOUND-C01、ACC-X-RNG-BOUND-C02
func test_wait_draws_change_following_rule_draw_even_when_choice_is_cancelled() -> void:
	var outcomes: Array[int] = []
	for units: int in [0, 1, 2]:
		var script: ScriptedInteraction = ScriptedInteraction.new(
			[{"expect": "menu", "cancelled": true, "wait_units": units}], fail_test
		)
		var rng: RngSet = _rng(0)
		var ui: UiPort = UiPort.new(script, rng)
		assert_true((await ui.choose(MenuSpec.make(&"menu"))).cancelled)
		assert_eq(rng.main.trace().size(), units)
		for entry: RngTraceEntry in rng.main.trace():
			assert_eq(entry.bound, 100)
			assert_eq(entry.source, &"main")
		outcomes.append(rng.main.roll(100, &"test.after_wait"))
	# 研究sequence状态12345、3554416254、2802067423：bits16..30分别为0、21468、9988。
	assert_eq(outcomes, [0, 68, 88])


## ACC-X-RNG-BOUND-C22
func test_battle_information_menu51_waits_draw_main_r100_and_panel_does_not() -> void:
	var answers: Array[Dictionary] = [
		{"expect": "combat.information", "choose": 0, "wait_units": 2},
		{"expect": "combat.information.fleet", "choose": 0, "wait_units": 5},
		{"expect": "combat.information", "cancelled": true, "wait_units": 1},
	]
	var session: BattleSession = CombatFixture.session(answers, fail_test)
	var combat: CombatService = session.services.combat
	combat._battle = session.battle
	var rng: RngSet = session.ctx.rng
	rng.main.seed_state = 0
	rng.main.set_trace(true)
	var story_before: int = rng.story.seed_state
	var ext_before: int = rng.ext.seed_state
	await InformationFlow.run(session, session.battle.sides[0].units[0])
	var ui: ScriptedInteraction = session.ctx.ui._interaction
	assert_eq(ui.remaining(), 0)
	# MENU51根选择2单位+取消前1单位=3次主域R100；舰队面板5单位按panel策略不消费。
	assert_eq(rng.main.trace().size(), 3)
	for entry: RngTraceEntry in rng.main.trace():
		assert_eq(entry.bound, 100)
		assert_eq(entry.tag, &"ui.menu.idle")
	# 研究sequence：seed0后继12345、3554416254、2802067423。
	assert_eq(rng.main.seed_state, 2802067423)
	assert_eq(rng.story.seed_state, story_before)
	assert_eq(rng.ext.seed_state, ext_before)
