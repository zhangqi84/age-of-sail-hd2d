# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT
# 出处：RC-077（RCW-0028，P0）：RC1 发布版海战中下命令后进程崩溃。#719 已覆盖崩溃路径（海战面板清掉后齿轮仍按海战排版）；
# RC5 复测只验了若昂零炮门待机与移动，两种原操作没走到。这里用 HD 皮肤和真实内容按 Codex 原步骤补两条无头走查：
# 1. 卡特琳娜 1 对 7：本船按“待机”，确认框答“是”，连续几个回合，再让海战正常收场；
# 2. 能炮击时：敌船挪到本船左下相邻格，按“攻击”，用鼠标点这艘相邻敌船开炮，直到海战收场。
#    （夹具挪船在指令面板生成之后，所以先按一次“情报”让面板按新位置重新生成。）
# 两条都要求：流程正常结束、走查无问题、没有脚本错误诊断，海战结束切阶段后偏好齿轮退出海战态。
extends UiWalkTest

## 卡特琳娜（data.selectable_heroes 的 id）。
const CATALINA: int = 1
## 原报告的敌舰队船数。
const ENEMY_SHIPS: int = 7
## 先待机几个回合再收场。
const WAIT_TURNS: int = 3
const LIMIT: int = 60
## CombatGeometry.NEIGHBORS 里左下方向的序号。
const LOWER_LEFT: int = 4


func test_catalina_one_against_seven_waits_with_yes() -> void:
	if not ready_to_walk():
		return
	var target: Fleet = _setup_battle(CATALINA)
	if target == null:
		return
	var log: Dictionary = {"waits": 0, "inputs": 0, "confirms": 0, "finish": false}
	var policy: Callable = func(w: UiWalker) -> Dictionary:
		match w.kind():
			&"combat":
				log["inputs"] += 1
				if log["inputs"] > LIMIT:
					w.stopped = true
					return {"op": UiWalker.CANCEL}
				if _spec_id() != &"combat.command":
					return {"op": UiWalker.CANCEL}
				var values: Array[int] = w.combat_values()
				var wait: int = CommandRules.ACTIONS.find(&"wait")
				if log["waits"] < WAIT_TURNS and wait in values:
					log["waits"] += 1
					w.where = "海战/待机 %d" % log["waits"]
					return {"op": UiWalker.PICK, "value": wait}
				return _finish(w, log, values)
			&"map_pick":
				return {"op": UiWalker.PICK, "value": 0}
			&"confirm":
				log["confirms"] += 1
				# 待机询问答“是”（原步骤）；战后分配战利品放弃余货也答是。
				return {"op": UiWalker.YES}
			&"number":
				return {"op": UiWalker.NUMBER, "value": 1}
		return {"op": UiWalker.CANCEL}
	await _run(target, &"mouse", policy, log)
	var waits: int = log["waits"]
	var confirms: int = log["confirms"]
	assert_eq(waits, WAIT_TURNS, "待机按了 %d 次：%s" % [WAIT_TURNS, log])
	assert_true(confirms >= WAIT_TURNS, "每次待机都出确认框并答是：%s" % [log])


func test_fire_at_adjacent_lower_left_enemy() -> void:
	if not ready_to_walk():
		return
	var target: Fleet = _setup_battle(-1)
	if target == null:
		return
	var log: Dictionary = {"inputs": 0, "fired": 0, "adjacent": -1, "finish": false}
	var policy: Callable = func(w: UiWalker) -> Dictionary:
		match w.kind():
			&"combat":
				log["inputs"] += 1
				if log["inputs"] > LIMIT:
					w.stopped = true
					return {"op": UiWalker.CANCEL}
				if _spec_id() != &"combat.command":
					return {"op": UiWalker.CANCEL}
				if log["adjacent"] < 0:
					log["adjacent"] = _rig_adjacent()
					# 指令面板在挪船前就生成了：先按“情报”看一眼再回来，面板按新位置重新生成。
					w.where = "海战/情报"
					return {"op": UiWalker.PICK, "value": CommandRules.ACTIONS.find(&"information")}
				var attack: int = CommandRules.ACTIONS.find(&"attack")
				if attack in w.combat_values():
					w.where = "海战/攻击"
					return {"op": UiWalker.PICK, "value": attack}
				return _finish(w, log, w.combat_values())
			&"map_pick":
				var spec: MapPickSpec = w.battle_pick()
				var index: int = 0
				var offered: Array = log.get("offered", [])
				for option: MenuOption in spec.options:
					offered.append(option.value)
				log["offered"] = offered
				for at: int in spec.options.size():
					if spec.options[at].value == log["adjacent"]:
						index = at
						log["fired"] += 1
				w.where = "海战/点相邻敌船"
				return {"op": UiWalker.PICK, "value": index}
			&"confirm":
				return {"op": UiWalker.YES}
			&"number":
				return {"op": UiWalker.NUMBER, "value": 1}
		return {"op": UiWalker.CANCEL}
	await _run(target, &"mouse", policy, log)
	var fired: int = log["fired"]
	assert_gt(fired, 0, "左下相邻敌船在攻击目标里并点中开炮：%s" % [log])


## 主角换成 hero（-1 保持默认），出海，给旗舰装炮配弹；返回船最多的敌舰队（原报告 1 对 7）。
func _setup_battle(hero: int) -> Fleet:
	var state: GameState = session.ctx.state
	if hero >= 0:
		session.adopt(GameState.new_game(data, 0))
		state = session.ctx.state
		state.player.hero_id = hero
		state.meta.hero = hero
		NewGameFlow.commit(session)
		state.player.money = 50000
		main.presentation.attach_session(session)
		main.combat_host.configure(
			session, main.interaction, main.ui, ArtResolver.new(main.content_directory)
		)
	state.world.current_port_id = -1
	session.phase = GameFlow.Phase.SEA
	main.switch_stage(GameFlow.Phase.SEA)
	main.combat_host.speed = 0.0
	var target: Fleet = null
	for fleet: Fleet in state.fleets:
		if fleet == state.player_fleet() or fleet.ships.is_empty():
			continue
		if target == null or fleet.ships.size() > target.ships.size():
			target = fleet
	assert_not_null(target, "有可交战的舰队")
	if target == null:
		return null
	assert_true(
		target.ships.size() >= ENEMY_SHIPS, "敌舰队至少 %d 艘（实际 %d）" % [ENEMY_SHIPS, target.ships.size()]
	)
	_give_flagship(state)
	var player: Fleet = state.player_fleet()
	player.world_x = target.world_x
	player.world_y = target.world_y
	return target


func _run(target: Fleet, device: StringName, policy: Callable, log: Dictionary) -> void:
	var state: GameState = session.ctx.state
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = state.player_fleet().uid
	setup.defender_fleet_uid = target.uid
	var walker: UiWalker = UiWalker.new(main, get_tree(), device)
	var task: Callable = func() -> void:
		await (session.ctx.services.combat as CombatService).run_battle(session.ctx, setup)
	Diagnostics.clear()
	var ended: bool = await walker.run(task, policy, 20000)
	report(walker, device, ended, "走过：%s" % [log])
	var errors: Array = []
	for row: Dictionary in Diagnostics.history():
		if row.get("level", "") == "error":
			errors.append(row)
	assert_eq(errors, [], "海战中没有错误诊断")
	var finished: bool = log["finish"]
	assert_true(finished, "海战按收场步骤结束：%s" % [log])
	# #719 的崩溃点：海战结束切阶段后，齿轮要退出海战态，不再去取已释放的海战面板。
	session.ctx.state.world.current_port_id = -1
	main.switch_stage(GameFlow.Phase.SEA)
	for frame: int in 4:
		await get_tree().process_frame
	var gear: PreferenceGear = main.presentation.preference_gear
	if gear != null:
		assert_false(gear.battle, "海战结束后齿轮退出海战态")


## 收场：敌船耐久设为 1、敌方旗舰挪到本船正前方射界，按“攻击”一炮分出胜负（只改测试状态，不动规则）。
func _finish(w: UiWalker, log: Dictionary, values: Array[int]) -> Dictionary:
	if not log["finish"]:
		var battle: BattleState = _battle()
		var own: BattleUnit = _own(battle)
		if own != null:
			own.direction = 0
			for side: BattleSide in battle.sides:
				if side.is_player or side.units.is_empty():
					continue
				for unit: BattleUnit in side.units:
					unit.durability = 1
				var spot: Vector2i = own.position + Vector2i(2, 0)
				if not battle.viewport.has_point(spot):
					spot = own.position - Vector2i(2, 0)
				side.units[0].position = spot
			log["finish"] = true
	var attack: int = CommandRules.ACTIONS.find(&"attack")
	if attack in values:
		w.where = "海战/收场攻击"
		return {"op": UiWalker.PICK, "value": attack}
	var wait: int = CommandRules.ACTIONS.find(&"wait")
	return {"op": UiWalker.PICK, "value": wait if wait in values else values[0]}


## 敌方旗舰挪到本船左下相邻格，耐久设为 1；返回它的单位 id。
func _rig_adjacent() -> int:
	var battle: BattleState = _battle()
	var own: BattleUnit = _own(battle)
	if own == null:
		return -1
	# 六角格六邻按 CombatGeometry.NEIGHBORS：方向 4 是左下（x-1，奇偶列 y 不同）。
	var spot: Vector2i = CombatGeometry.neighbor(own.position, LOWER_LEFT)
	if not battle.viewport.has_point(spot):
		own.position = battle.viewport.position + Vector2i(2, 2)
		spot = CombatGeometry.neighbor(own.position, LOWER_LEFT)
	for side: BattleSide in battle.sides:
		if side.is_player or side.units.is_empty():
			continue
		for unit: BattleUnit in side.units:
			if unit.position == spot:
				unit.position = own.position + Vector2i(4, 4)
		side.units[0].position = spot
		side.units[0].durability = 1
		assert_eq(CombatGeometry.distance(own.position, spot), 1, "敌船挪到相邻格")
		return side.units[0].id()
	return -1


func _battle() -> BattleState:
	return (session.ctx.services.combat as CombatService).get_battle_state()


func _own(battle: BattleState) -> BattleUnit:
	if battle == null:
		return null
	for side: BattleSide in battle.sides:
		if side.is_player and not side.units.is_empty():
			return side.units[0]
	return null


func _spec_id() -> StringName:
	var view: Hd2dBattleView = main.combat_host.battle as Hd2dBattleView
	return view._spec.id if view != null and view._spec != null else &""


## 同 test_ui_walk_combat：开局主角没有船，按造船厂获得路径给一艘最便宜的船，主角任船长、配满船员、装炮配弹。
func _give_flagship(state: GameState) -> void:
	var fleet: FleetService = session.ctx.services.fleet
	var type_id: int = data.table(&"ship_types")[0]["id"]
	var uid: int = fleet.acquire_ship_at(type_id, 0)
	var inventory: ShipInventory = ShipRules.inventory(state, uid)
	inventory.captain_id = state.player.hero_id
	var ship: Ship = state.ship(uid)
	fleet.descriptor(uid).crew = ship.crew_capacity
	fleet.descriptor(uid).cannon_type = 1
	fleet.descriptor(uid).cannons = maxi(ship.cannon_capacity, 1)
	inventory.ammunition = maxi(inventory.ammunition, 10)
