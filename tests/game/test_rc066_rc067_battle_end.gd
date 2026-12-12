# 验收：无（RC-066、RC-067，主导 11-12 定在 game 层补用例；自动化覆盖即关）
# RC-066：沉船后船身下的冒烟、着火特效随之释放，BattleFxPlayer 再访问已释放节点会报错卡死（#694 修）。
# RC-067：战后分配战利品遇到无标题菜单，GameUi.choose 里 label(null) 报错死循环（#694 修）。
# HD 皮肤、真实内容、真实 main 与海战视图：敌舰队只留两艘，一艘一炮可沉、一艘水手 1 人可俘获；
# 我方旗舰装炮，键盘按“攻击”打到收场，再走完战利品分配回到海上。另直接把无标题菜单交给 GameUi.choose，
# RC-262 起分配菜单都有标题，这一条单独守住 #694 的根因。
extends UiWalkTest

const BATTLE_INPUTS: int = 60
const PRIZE_NAME: String = "测试号"


func test_rc066_sink_with_damage_effects_does_not_hang() -> void:
	if not ready_to_walk():
		return
	var log: Dictionary = await _fight()
	if log.is_empty():
		return
	var ended: Dictionary = log["ended"]
	assert_false(ended.is_empty(), "海战收场（combat.ended），没有卡死")
	var sunk: int = ended.get("sunk", 0)
	var fx_seen: int = log["fx_seen"]
	assert_gte(sunk, 1, "打出击沉")
	assert_gt(fx_seen, 0, "击沉前受损船挂过冒烟或着火特效（走到 #694 的路径）")


func test_rc067_loot_after_capture_and_sink_returns_to_sea() -> void:
	if not ready_to_walk():
		return
	var log: Dictionary = await _fight()
	if log.is_empty():
		return
	var ended: Dictionary = log["ended"]
	var sunk: int = ended.get("sunk", 0)
	var captured: int = ended.get("captured", 0)
	var loot: bool = log["loot"]
	assert_eq(sunk, 1, "击沉一次")
	assert_eq(captured, 1, "俘获一次")
	assert_true(loot, "进了战利品分配菜单")
	assert_false(main.ui.active, "分配走完，菜单都收起")


func test_rc067_untitled_menu_does_not_loop() -> void:
	if not ready_to_walk():
		return
	var menu: MenuSpec = MenuSpec.new()
	menu.id = &"combat.cargo.ship"
	menu.title = null
	menu.options.append(MenuOption.make(0, TextRef.ui("common.confirm")))
	var answer: Array[Choice] = []
	var ask: Callable = func() -> void: answer.append(await main.ui.choose(menu))
	ask.call()
	for frame: int in 4:
		await get_tree().process_frame
	assert_true(main.ui.active, "无标题菜单照常打开")
	main.ui.cancel()
	for frame: int in 4:
		await get_tree().process_frame
	assert_eq(answer.size(), 1, "取消后 choose 返回，不死循环")


## 开一场海战并用键盘打到收场；返回空字典表示环境不全（已记待定）。
func _fight() -> Dictionary:
	var state: GameState = session.ctx.state
	state.world.current_port_id = -1
	session.phase = GameFlow.Phase.SEA
	main.switch_stage(GameFlow.Phase.SEA)
	main.combat_host.configure(
		session, main.interaction, main.ui, ArtResolver.new(main.content_directory)
	)
	main.combat_host.speed = 0.0
	var target: Fleet = null
	for fleet: Fleet in state.fleets:
		if fleet != state.player_fleet() and fleet.ships.size() >= 2:
			target = fleet
			break
	assert_not_null(target, "有两艘以上船的舰队")
	if target == null:
		return {}
	# 只改测试状态：敌舰队留两艘。
	target.ships.resize(2)
	_give_flagship(state)
	_give_mate(state)
	var player: Fleet = state.player_fleet()
	player.world_x = target.world_x
	player.world_y = target.world_y
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = player.uid
	setup.defender_fleet_uid = target.uid
	var log: Dictionary = {
		"inputs": 0,
		"rigged": false,
		"loot": false,
		"capture_tried": false,
		"ended": {},
		"fx_seen": 0,
		"picks": 0
	}
	var listen: Callable = func(event: GameEvent) -> void:
		if event.type == &"combat.ended":
			log["ended"] = event.data.duplicate()
	session.events.emitted.connect(listen)
	var walker: UiWalker = UiWalker.new(main, get_tree(), &"keyboard")
	var task: Callable = func() -> void:
		await (session.ctx.services.combat as CombatService).run_battle(session.ctx, setup)
	Diagnostics.clear()
	var finished: bool = await walker.run(task, _policy.bind(log), 6000)
	session.events.emitted.disconnect(listen)
	report(walker, &"keyboard", finished, "海战：%s" % log)
	return log


func _policy(w: UiWalker, log: Dictionary) -> Dictionary:
	var action: Dictionary = {"op": UiWalker.CANCEL}
	match w.kind():
		&"map_pick":
			log["picks"] += 1
			action = {"op": UiWalker.PICK, "value": 0}
		&"combat":
			action = _command(w, log)
		&"confirm":
			action = {"op": UiWalker.YES if log["loot"] else UiWalker.NO}
		&"number":
			action = {"op": UiWalker.NUMBER, "value": 1}
		&"name":
			action = {"op": UiWalker.NAME, "text": PRIZE_NAME}
		&"menu":
			if String(main.ui.menu_id).begins_with("combat.cargo"):
				log["loot"] = true
			elif main.ui.menu_id == &"combat.loot.desk":
				log["loot"] = true
				action = _desk(log)
	return action


## 战利品清单：俘获阶段按清单上的俘获钮俘一艘（同玩家点船卡上的“俘获”），其余阶段取消收场。
func _desk(log: Dictionary) -> Dictionary:
	var view: LootDeskView = main.ui.loot_desk
	var spec: LootDeskSpec = view._spec
	if spec == null or spec.stage != &"capture" or spec.targets.is_empty() or log["capture_tried"]:
		return {"op": UiWalker.CANCEL}
	log["capture_tried"] = true
	var target: int = spec.targets[0].id
	var press: Callable = func() -> void:
		view._capture(target)
		await get_tree().process_frame
	return {"op": UiWalker.CALL, "call": press}


func _command(w: UiWalker, log: Dictionary) -> Dictionary:
	var view: Hd2dBattleView = main.combat_host.battle as Hd2dBattleView
	var spec_id: StringName = view._spec.id if view != null and view._spec != null else &""
	log["inputs"] += 1
	if log["inputs"] > BATTLE_INPUTS:
		w.stopped = true
		return {"op": UiWalker.CANCEL}
	if spec_id != &"combat.command":
		return {"op": UiWalker.CANCEL}
	if not log["rigged"]:
		log["rigged"] = _rig()
	_count_fx(view, log)
	var values: Array[int] = w.combat_values()
	var attack: int = CommandRules.ACTIONS.find(&"attack")
	if attack in values:
		return {"op": UiWalker.PICK, "value": attack}
	var wait: int = CommandRules.ACTIONS.find(&"wait")
	return {"op": UiWalker.PICK, "value": wait if wait in values else values[0]}


## 我方旗舰朝东；敌一号耐久 1（受损，挂冒烟着火）放正前方两格，敌二号水手 1 放正后方两格。
func _rig() -> bool:
	var battle: BattleState = (session.ctx.services.combat as CombatService).get_battle_state()
	if battle == null:
		return false
	var own: BattleUnit = null
	var enemies: Array[BattleUnit] = []
	for side: BattleSide in battle.sides:
		if side.is_player and not side.units.is_empty():
			own = side.units[0]
		elif not side.is_player:
			enemies.append_array(side.units)
	if own == null or enemies.size() < 2:
		return false
	own.direction = 0
	var front: Vector2i = own.position + Vector2i(2, 0)
	var back: Vector2i = own.position - Vector2i(2, 0)
	enemies[0].durability = 1
	enemies[0].position = front if battle.viewport.has_point(front) else back
	enemies[1].crew = 1
	enemies[1].position = back if enemies[0].position == front else own.position + Vector2i(0, 2)
	return true


## 受损特效：视图的特效播放器里挂着的冒烟、着火节点数。
func _count_fx(view: Hd2dBattleView, log: Dictionary) -> void:
	if view == null or view.fx == null:
		return
	var total: int = 0
	for uid: int in view.fx._damage:
		var slots: Dictionary = view.fx._damage[uid]
		total += slots.size()
	var seen: int = log["fx_seen"]
	log["fx_seen"] = maxi(seen, total)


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


## 俘获要有空闲船长（RosterRules.auto_captain_candidates）：开局只有主角且已任旗舰船长，按剧情入队补一名伙伴。
func _give_mate(state: GameState) -> void:
	for person: Person in state.persons:
		if person.id != state.player.hero_id and not state.party.person_ids.has(person.id):
			assert_true(ScriptFleetRules.join(state, person.id), "补一名伙伴入队")
			return
