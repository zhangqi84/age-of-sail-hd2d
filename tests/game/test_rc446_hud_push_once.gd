# 需求：REQ-M13-PRESENT   验收：无（RC-446：RC21 海战待机结算一帧连推 3～4 次 HUD，单帧推送合计 23～47 ms）
# 修复：每次推送当场算好内容，帧末只把最后一份交给面板（BattleHudPush）；面板处理输入前先交付。
# 这里核：“我 1 敌 7”（敌方照常开炮）连续待命 3 回合，面板每帧最多更新 1 次；逐帧面板内容序列与回合末内容和改前逐次推送完全一致
# （战报、选中船与菜单切换的先后不变）；推送后同一帧送确认键，执行的是新菜单（选格）而不是旧菜单。
extends "res://tests/game/test_c1hd_battle_flow.gd"

const ROUNDS: int = 3
const SPOTS: Array[Vector2i] = [
	Vector2i(23, 22),
	Vector2i(24, 24),
	Vector2i(23, 26),
	Vector2i(25, 22),
	Vector2i(25, 26),
	Vector2i(26, 24)
]
const FIELDS: Array[String] = [
	"side",
	"captain_id",
	"crew",
	"durability",
	"max_durability",
	"sails",
	"rudder",
	"cannons",
	"cannon_range",
	"ammunition",
	"combat_share",
	"firepower",
	"boarding_factor",
	"orders"
]


## 海战问到的其他选择一律答第一项（敌舰接舷等），不让夹具因缺应答中断。
class AnyAnswer:
	extends ViewInteraction

	func _next(_expected: String) -> Dictionary:
		return {"choose": 0}


func test_rounds_against_seven_update_hud_once_per_frame_and_match_old_path() -> void:
	var old: Dictionary = await _round(false)
	var now: Dictionary = await _round(true)
	var old_frames: Array = old["frames"]
	var new_frames: Array = now["frames"]
	var old_most: int = old["most"]
	var new_most: int = now["most"]
	var old_final: String = old["final"]
	var new_final: String = now["final"]
	for row: String in old_frames:
		print("RC446 old " + row)
	for row: String in new_frames:
		print("RC446 new " + row)
	assert_gt(old_most, 1, "前提：改前同一帧会连推多次")
	assert_lte(new_most, 1, "改后面板每帧最多更新 1 次")
	assert_eq(new_frames, old_frames, "逐帧面板内容序列与改前相同（战报、焦点切换顺序不变）")
	assert_eq(new_final, old_final, "跑完时面板内容与改前逐次推送相同")


## 战报夹着移动补间：逐帧面板上战报出现的先后与改前逐次推送相同（每条在它后面的补间开播前就已显示）。
func test_battle_log_order_around_tweens_matches_old_path() -> void:
	var old: Array[String] = await _log_frames(false)
	var now: Array[String] = await _log_frames(true)
	for row: String in old:
		print("RC446 log old " + row)
	for row: String in now:
		print("RC446 log new " + row)
	assert_eq(now, old, "逐帧战报序列与改前相同")
	var texts: Array[String] = []
	for row: String in now:
		var line: String = row.get_slice(" | ", 4)
		if not line.is_empty() and (texts.is_empty() or texts.back() != line):
			texts.append(line)
	assert_eq(texts.size(), 3, "三条战报依次出现：%s" % [texts])


func _log_frames(coalesce: bool) -> Array[String]:
	var battle: BattleSession = CombatFixture.session([], fail_test)
	var host: CombatViewHost = _host_for(battle)
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	view._hud_push.coalesce = coalesce
	await view.drain_events()
	var unit: BattleUnit = battle.battle.sides[0].units[0]
	view._selected_uid = unit.id()
	var frames: Array[String] = []
	var sample: Callable = func() -> void:
		var text: String = _text(host)
		if frames.is_empty() or frames.back() != text:
			frames.append(text)
	get_tree().process_frame.connect(sample)
	for index: int in 3:
		host.on_event(event(&"combat.log", {"type": 2, "text": CombatText.message(563 + index)}))
		if index < 2:
			unit.direction = (unit.direction + 1) % 6
			host.on_event(
				event(
					&"combat.moved",
					{"id": unit.id(), "positions": [unit.position], "direction": unit.direction}
				)
			)
	await view.drain_events()
	for frame: int in 3:
		await get_tree().process_frame
	get_tree().process_frame.disconnect(sample)
	battle.ctx.events.emitted.disconnect(host.on_event)
	host.clear()
	await get_tree().process_frame
	return frames


## 推送后同一帧直接按确认键：面板先交付新菜单（选格），执行的是“选定光标处的敌船”，不是旧指令菜单的按钮。
func test_confirm_in_same_frame_as_push_acts_on_new_menu() -> void:
	var battle: BattleSession = CombatFixture.session([], fail_test)
	var host: CombatViewHost = _host_for(battle)
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	var own: BattleUnit = battle.battle.sides[0].units[0]
	var enemy: BattleUnit = battle.battle.sides[1].units[0]
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.command"
	spec.unit_uid = own.id()
	spec.options = CommandRules.options(battle.battle, own, battle.battle.viewport, false)
	var commands: Array[BattleCommand] = []
	var ask: Callable = func() -> void: commands.append(await view.request_input(spec))
	ask.call()
	for frame: int in 3:
		await get_tree().process_frame
	assert_true(host.battle_hud.is_waiting(), "前提：指令菜单在等输入")
	var pick: MapPickSpec = MapPickSpec.new()
	pick.id = &"combat.attack"
	pick.options = [MenuOption.make(enemy.id(), TextRef.ui("common.yes"))]
	var choices: Array[Choice] = []
	var pick_on: Callable = func() -> void: choices.append(await view.pick_on_map(pick))
	# 同一帧：答掉指令、进选格（光标落在敌船上），紧接着按确认键。
	assert_true(view.submit_command(&"attack", 0))
	view._selected_uid = enemy.id()
	pick_on.call()
	assert_true(view._hud_push.has_pending(), "前提：新菜单还没交给面板")
	var enter: InputEventKey = InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.physical_keycode = KEY_ENTER
	enter.pressed = true
	get_viewport().push_input(enter)
	for frame: int in 5:
		await get_tree().process_frame
	assert_eq(choices.size(), 1, "确认键执行了选格")
	if choices.size() == 1:
		assert_eq(choices[0].value, enemy.id(), "选的是光标处的敌船")
	host.clear()
	await get_tree().process_frame


## 跑 ROUNDS 回合（我方原地待命），返回逐帧面板内容（去掉相邻重复）、单帧最多更新次数与回合末内容。
func _round(coalesce: bool) -> Dictionary:
	var battle: BattleSession = CombatFixture.session([], fail_test)
	_seven(battle)
	var host: CombatViewHost = _host_for(battle)
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	view._hud_push.coalesce = coalesce
	await view.drain_events()
	var frames: Array[String] = []
	var most: Array[int] = [0]
	var last: Array[int] = [view.hud_applies]
	var sample: Callable = func() -> void:
		most[0] = maxi(most[0], view.hud_applies - last[0])
		last[0] = view.hud_applies
		var text: String = _text(host)
		if frames.is_empty() or frames.back() != text:
			frames.append(text)
	get_tree().process_frame.connect(sample)
	for round: int in ROUNDS:
		var done: Array[bool] = [false]
		var runner: Callable = func() -> void:
			await BattleRoundFlow.run(battle)
			done[0] = true
		runner.call()
		var shown: int = 0
		# 一回合的移动、炮击、接舷动画按游戏时间等（GameTimeBudget：快机器无头每帧只过零点几毫秒，
		# 按处理帧数设上限会先于动画用尽）；一回合动画最长约 10 秒，留 3 倍余量。
		var budget: GameTimeBudget = GameTimeBudget.new(30.0)
		while budget.left():
			if done[0]:
				break
			# 指令菜单在面板上停两帧（焦点落定）再答“待命”，让逐帧序列里有菜单出现与收起。
			if view._spec != null and view._spec.id == &"combat.command":
				shown += 1
				if shown > 2:
					view.submit_command(&"wait", 0)
					shown = 0
			await get_tree().process_frame
			budget.spend(self)
		assert_true(done[0], "第 %d 回合跑完" % (round + 1))
	await view.drain_events()
	for frame: int in 3:
		await get_tree().process_frame
	get_tree().process_frame.disconnect(sample)
	var result: Dictionary = {"frames": frames, "most": most[0], "final": _text(host)}
	battle.ctx.events.emitted.disconnect(host.on_event)
	host.clear()
	await get_tree().process_frame
	return result


func _host_for(battle: BattleSession) -> CombatViewHost:
	var owner: GameSession = GameSession.new(
		battle.ctx.data, ScriptedInteraction.new([], fail_test), battle.ctx.events
	)
	owner.ctx = battle.ctx
	(battle.services.combat as CombatService)._battle = battle.battle
	var host: CombatViewHost = host_for(owner)
	host.speed = 1.0
	var view: Hd2dBattleView = started(host)
	var bridge: AnyAnswer = AnyAnswer.new([], fail_test)
	bridge.battle_view = view
	battle.ctx.ui = UiPort.new(bridge, battle.ctx.rng)
	battle.ctx.events.emitted.connect(host.on_event)
	return host


## 面板上看得见的文字：顶栏、两侧舰栏、战报、菜单各行（含可否点）与选格动作。
func _text(host: CombatViewHost) -> String:
	var hud: HdBattleHud = host.battle_hud
	var state: BattleHudState = hud.state
	if state == null:
		return "-"
	var rows: Array[String] = []
	for button: Button in hud.buttons:
		var mark: String = "×" if button.disabled else ""
		rows.append("%s%s%s" % ["▶" if button.has_focus() else "", button.text, mark])
	return " | ".join(
		[
			hud.top_bar.left_label.text,
			"%d/%d/%d" % [state.own_ships, state.enemy_ships, state.friend_ships],
			state.own.display_name if state.own != null else "",
			state.enemy.display_name if state.enemy != null else "",
			hud.message.text,
			",".join(rows),
			str(state.pick_action)
		]
	)


## 敌方补到 7 艘（各配一条船与编队记录，照常开炮，逐帧序列里有战报），我方耐久顶到上限。
func _seven(battle: BattleSession) -> void:
	var side: BattleSide = battle.battle.sides[1]
	var template: BattleUnit = side.units[0]
	var state: GameState = battle.state
	var fleet: Fleet = state.fleet(side.fleet_uid)
	for spot: Vector2i in SPOTS:
		var unit: BattleUnit = BattleUnit.new()
		for key: String in FIELDS:
			unit.set(key, template.get(key))
		var ship: Ship = Ship.from_dict(state.ship(template.ship_uid).to_dict())
		ship.uid = state.alloc_uid()
		state.ships.append(ship)
		var desc: FleetShip = FleetShip.from_dict(fleet.ships[0].to_dict())
		desc.uid = state.alloc_uid()
		desc.ship_uid = ship.uid
		fleet.ships.append(desc)
		unit.ship_uid = ship.uid
		unit.fleet_ship_uid = desc.uid
		unit.position = spot
		side.units.append(unit)
		battle.battle.map.tiles[AiScores.index(spot)] |= 0x20 << 1
	var me: BattleUnit = battle.battle.sides[0].units[0]
	me.durability = 255
	me.max_durability = 255
