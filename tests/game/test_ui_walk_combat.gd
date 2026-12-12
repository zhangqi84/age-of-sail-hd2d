# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# P0 界面可达性走查（主导 2026-10-26 派单）：HD 皮肤下用真实内容开一场海战、一场单挑，
# 各用键盘、鼠标走一遍。海战：指令面板每个可按的指令按一次；进了子面板（移动、转向）就返回；
# 选目标时第一次返回、第二次点目标船（鼠标点格、键盘直接答）；全部试过后改按“待机”推进回合。
# 海战夹具：旗舰装炮配弹；第一次出指令面板时把敌方旗舰挪到我方旗舰正前方两格、敌船耐久设为 1，
# 各指令试过后改按“攻击”，一炮分出胜负、海战正常收场（只改测试状态，不动规则）。
# 单挑（RC-475 起与生产同为甲板读招）：摊牌时洗牌发牌；第一次询问先选中一张再按 Esc／右键收起；之后每问出最靠前的
# 一项（够得着的牌、上前），打到终局点“继续”。检查牌桌文字没有占位、取消能收起选中、流程不卡住。
extends UiWalkTest

## 海战走这么多次指令输入还没分出胜负就收手（保险）。
const BATTLE_INPUTS: int = 40


func test_battle_by_keyboard() -> void:
	await _walk_battle(&"keyboard")


func test_battle_by_mouse() -> void:
	await _walk_battle(&"mouse")


func test_duel_by_keyboard() -> void:
	await _walk_duel(&"keyboard")


func test_duel_by_mouse() -> void:
	await _walk_duel(&"mouse")


func _prepare_sea() -> void:
	var state: GameState = session.ctx.state
	state.world.current_port_id = -1
	session.phase = GameFlow.Phase.SEA
	main.switch_stage(GameFlow.Phase.SEA)
	main.combat_host.configure(
		session, main.interaction, main.ui, ArtResolver.new(main.content_directory)
	)
	main.combat_host.speed = 0.0


func _walk_battle(device: StringName) -> void:
	if not ready_to_walk():
		return
	_prepare_sea()
	var state: GameState = session.ctx.state
	var target: Fleet = null
	for fleet: Fleet in state.fleets:
		if fleet != state.player_fleet() and not fleet.ships.is_empty():
			target = fleet
			break
	assert_not_null(target, "有可交战的舰队")
	if target == null:
		return
	var player: Fleet = state.player_fleet()
	_give_flagship(state)
	player.world_x = target.world_x
	player.world_y = target.world_y
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = state.player_fleet().uid
	setup.defender_fleet_uid = target.uid
	var walker: UiWalker = UiWalker.new(main, get_tree(), device)
	var log: Dictionary = {
		"tried": [],
		"seen": [],
		"inputs": 0,
		"pick_cancelled": false,
		"picked": false,
		"rigged": false
	}
	var task: Callable = func() -> void:
		await (session.ctx.services.combat as CombatService).run_battle(session.ctx, setup)
	Diagnostics.clear()
	var ended: bool = await walker.run(task, _battle_policy.bind(log), 20000)
	if log["inputs"] == 0:
		gut.p("海战没出指令面板；诊断：%s" % [Diagnostics.history()])
		var rows: Array = []
		for ship: FleetShip in player.ships:
			var captain: int = -2
			for row: ShipInventory in state.inventories:
				if row.ship_uid == ship.ship_uid:
					captain = row.captain_id
			rows.append([ship.slot, ship.activity, ship.ship_uid, captain])
		gut.p("主角 %d 旗舰队 %d 船：%s" % [state.player.hero_id, player.uid, rows])
	report(walker, device, ended or walker.stopped, "海战走过：%s" % log)
	var tried: Array = log["tried"]
	var seen: Array = log["seen"]
	assert_gt(tried.size(), 0, "%s 海战指令面板出现过" % device)
	for action: StringName in seen:
		if action != &"retreat":
			assert_true(action in tried, "%s 可用的海战指令“%s”按过" % [device, action])


func _battle_policy(w: UiWalker, log: Dictionary) -> Dictionary:
	match w.kind():
		&"map_pick":
			if not log["pick_cancelled"]:
				log["pick_cancelled"] = true
				return {"op": UiWalker.CANCEL}
			log["picked"] = true
			return {"op": UiWalker.PICK, "value": 0}
		&"combat":
			return _command(w, log)
		&"confirm":
			# 战后分配战利品时取消选船会问放弃余货，答是收场；海战中的询问一律答否。
			return {"op": UiWalker.YES if log.get("loot", false) else UiWalker.NO}
		&"number":
			return {"op": UiWalker.NUMBER, "value": 1}
		&"menu":
			if (
				String(main.ui.menu_id).begins_with("combat.cargo")
				or main.ui.menu_id == &"combat.loot.desk"
			):
				log["loot"] = true
	return {"op": UiWalker.CANCEL}


func _command(w: UiWalker, log: Dictionary) -> Dictionary:
	var view: Hd2dBattleView = main.combat_host.battle as Hd2dBattleView
	var spec_id: StringName = view._spec.id if view != null and view._spec != null else &""
	log["inputs"] += 1
	if log["inputs"] > BATTLE_INPUTS:
		w.stopped = true
		return {"op": UiWalker.CANCEL}
	if spec_id != &"combat.command":
		w.where = "海战/%s" % spec_id
		return {"op": UiWalker.CANCEL}
	if not log["rigged"]:
		log["rigged"] = _rig_battle()
	var tried: Array = log["tried"]
	var seen: Array = log["seen"]
	var values: Array[int] = w.combat_values()
	for value: int in values:
		if CommandRules.ACTIONS[value] not in seen:
			seen.append(CommandRules.ACTIONS[value])
	for value: int in values:
		var action: StringName = CommandRules.ACTIONS[value]
		if action != &"retreat" and action not in tried:
			tried.append(action)
			w.where = "海战/%s" % action
			return {"op": UiWalker.PICK, "value": value}
	var attack: int = CommandRules.ACTIONS.find(&"attack")
	if attack in values:
		w.where = "海战/attack"
		return {"op": UiWalker.PICK, "value": attack}
	var wait: int = CommandRules.ACTIONS.find(&"wait")
	w.where = "海战/wait"
	return {"op": UiWalker.PICK, "value": wait if wait in values else values[0]}


## 敌船耐久设为 1，敌方旗舰挪进我方旗舰正前方的射界（同一行、隔两格）。
func _rig_battle() -> bool:
	var battle: BattleState = (session.ctx.services.combat as CombatService).get_battle_state()
	if battle == null:
		return false
	var own: BattleUnit = null
	for side: BattleSide in battle.sides:
		if side.is_player and not side.units.is_empty():
			own = side.units[0]
	if own == null:
		return false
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
	return true


func _walk_duel(device: StringName) -> void:
	if not ready_to_walk():
		return
	_prepare_sea()
	var state: GameState = session.ctx.state
	var opponent: int = -1
	for person: Person in state.persons:
		if person.id != state.player.hero_id and not state.party.person_ids.has(person.id):
			opponent = person.id
			break
	var setup: DuelSetup = DuelSetup.new()
	setup.mode = 1
	setup.naval = false
	setup.opponent_id = opponent
	var walker: UiWalker = UiWalker.new(main, get_tree(), device)
	var turns: Array[int] = [0]
	var deck: Dictionary = UiDeckWalk.new_log()
	var policy: Callable = func(w: UiWalker) -> Dictionary:
		match w.kind():
			&"deck":
				return UiDeckWalk.step(w, deck)
			&"combat":
				turns[0] += 1
				var values: Array[int] = w.combat_values()
				w.where = "单挑/第 %d 手" % turns[0]
				if values.is_empty():
					return {"op": UiWalker.CANCEL}
				return {"op": UiWalker.PICK, "value": values[turns[0] % values.size()]}
			&"confirm":
				return {"op": UiWalker.YES}
		return {"op": UiWalker.CANCEL}
	var task: Callable = func() -> void:
		await (session.ctx.services.combat as CombatService).run_duel(session.ctx, setup)
	Diagnostics.clear()
	# 单挑牌桌的动画按真实时间播，总上限按游戏秒计（原 20000 帧，60 fps 下约 333 秒）。
	var ended: bool = await walker.run(task, policy, 0, 333.0)
	if turns[0] == 0:
		var host: CombatViewHost = main.combat_host
		gut.p("单挑没出指令面板；面板 %s 视图 %s；诊断：%s" % [host.duel_hud, host.duel, Diagnostics.history()])
	report(walker, device, ended, "单挑走了 %d 手；牌桌 %s" % [turns[0], deck])
	# RC-475：生产单挑是甲板读招，暗牌交锋的指令面板不该出现。
	assert_eq(turns[0], 0, "%s 没进已退役的暗牌指令面板" % device)
	var dealt: bool = deck["dealt"]
	var asks: int = deck["asks"]
	var cancel_tried: bool = deck["cancel_tried"]
	var result: bool = deck["result"]
	assert_true(dealt, "%s 牌桌摊牌后洗牌发牌" % device)
	assert_gt(asks, 0, "%s 牌桌出过牌" % device)
	assert_true(cancel_tried, "%s 牌桌上试过选中后取消" % device)
	assert_true(result, "%s 打到终局结果卷轴" % device)
	assert_true(ended, "%s 单挑正常结束" % device)


## 开局主角没有船（要先去造船厂买）：按造船厂获得路径给一艘最便宜的船，主角任船长，配满船员。
func _give_flagship(state: GameState) -> void:
	var fleet: FleetService = session.ctx.services.fleet
	var type_id: int = data.table(&"ship_types")[0]["id"]
	var uid: int = fleet.acquire_ship_at(type_id, 0)
	var inventory: ShipInventory = ShipRules.inventory(state, uid)
	inventory.captain_id = state.player.hero_id
	var ship: Ship = state.ship(uid)
	fleet.descriptor(uid).crew = ship.crew_capacity
	# 海战夹具要能开炮：装上射程 3 的炮、配弹药。
	fleet.descriptor(uid).cannon_type = 1
	fleet.descriptor(uid).cannons = maxi(ship.cannon_capacity, 1)
	inventory.ammunition = maxi(inventory.ammunition, 10)
