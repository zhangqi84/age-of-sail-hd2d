# 验收：无（hd2d.md §11.4 V5 截图夹具的 A2 海战子层部分；非 GUT，由 capture_hd2d_battle.gd --a2 调用）。
# 每帧照定稿帧（local/ui-spec/a2-battle/final/）摆出状态：经真实视图与 GameInteraction 走一遍作答，拍整屏。
class_name CaptureHd2dBattleA2
extends RefCounted

const Shooter = preload("res://tests/visual/capture_hd2d_battle.gd")

var main: GameMain
var battle: BattleState
var _shooter: Shooter


func _init(shooter: Shooter, game: GameMain, state: BattleState) -> void:
	_shooter = shooter
	main = game
	battle = state


func shoot(frame: String) -> void:
	match frame:
		"signal":
			await _signal()
		"orders":
			await _orders()
		"items":
			await _items()
		"skip":
			await _skip()
		"detail":
			await _detail()
		"fleets":
			await _fleets()
		"retreat":
			await _retreat()


func _view() -> Hd2dBattleView:
	return main.combat_host.battle as Hd2dBattleView


func _command(view: Hd2dBattleView, unit: BattleUnit, action: StringName) -> void:
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.command"
	spec.unit_uid = unit.id()
	for index: int in CommandRules.ACTIONS.size():
		spec.options.append(MenuOption.make(index, TextRef.ui("common.yes"), index != 1))
	var order: Callable = func() -> void: await view.request_input(spec)
	order.call()
	await _shooter._wait(0.3)
	view.hud.command.emit(action, CommandRules.ACTIONS.find(action))
	await _shooter.process_frame


## A2 第 08 帧：旗舰点“命令”，选 2 号舰，原位“命令·2号舰”面板，战术行停在选中态。
func _orders() -> void:
	var view: Hd2dBattleView = _view()
	var head: BattleUnit = battle.sides[0].units[0]
	var ship: BattleUnit = battle.sides[0].units[1]
	ship.orders = (ship.orders & ~0x92) | 2
	await _command(view, head, &"orders")
	var pick: MapPickSpec = MapPickSpec.new()
	pick.id = &"combat.orders.ship"
	view._orders.note_pick(pick, Choice.answer(ship.id()))
	var menu: MenuSpec = MenuSpec.make(
		&"combat.orders", PlayerOrderFlow.order_entries(battle, ship)
	)
	var ask: Callable = func() -> void: await main.interaction.choose(menu)
	ask.call()
	await _shooter._wait(0.3)
	view.hud.orders.rows[1].grab_focus()
	await _shooter._shot("battle_orders")


## A2 第 09 帧：旗舰点“道具”，原位道具面板：强血剂 ×2、圣香油、望远镜，银烛台（海战用不上）灰显。
func _items() -> void:
	var view: Hd2dBattleView = _view()
	var ctx: FlowContext = main.combat_host.session.ctx
	ctx.state.party.item_ids = [43, 43, 42, 24, 62] as Array[int]
	for id: int in ctx.state.party.item_ids:
		if ItemUseRules.item_state(ctx.state, id) == null:
			var item: ItemState = ItemState.new()
			item.id = id
			ctx.state.items.append(item)
	await _command(view, battle.sides[0].units[0], &"item")
	var menu: ItemMenuSpec = ItemUseFlow.picker(ctx)
	var ask: Callable = func() -> void: await main.interaction.choose(menu)
	ask.call()
	await _shooter._wait(0.3)
	await _shooter._shot("battle_items")


## A2 第 05 帧：旗舰移动后选敌时取消，船旁气泡问“不攻击，结束行动？”，指令菜单停在“移动”行。
func _skip() -> void:
	var view: Hd2dBattleView = _view()
	await _command(view, battle.sides[0].units[0], &"move")
	var spec: MapPickSpec = MapPickSpec.new()
	spec.id = &"combat.attack"
	var pick: Callable = func() -> void: await main.interaction.pick_on_map(spec)
	pick.call()
	await _shooter._wait(0.3)
	view.picked.emit(Choice.cancel())
	await _shooter._wait(0.3)
	await _shooter._shot("battle_skip_attack")


## A2 第 16 帧：旗舰点“情报”选敌船，详情卡（全屏压暗、该船聚光），指令菜单停在“情报”行。
func _detail() -> void:
	var view: Hd2dBattleView = _view()
	_admirals()
	await _command(view, battle.sides[0].units[0], &"information")
	var ctx: FlowContext = main.combat_host.session.ctx
	var enemy: BattleUnit = battle.sides[1].units[0]
	# 底图的敌船没有舵、帆，水手照我方给：按船型给到四分之三（只为拍图，不出“0/60”“60/15”）。
	var ship: Ship = ctx.state.ship(enemy.ship_uid)
	var kind: ShipTypeDef = ctx.data.ship_type(ship.type_id)
	enemy.rudder = kind.base_rudder * 3 / 4
	enemy.sails = kind.base_sails * 3 / 4
	enemy.crew = maxi(1, ship.crew_capacity * 3 / 4)
	# 底图敌船没有船名（面板退回“船型＋号”）：起个正经船名。
	ship.custom_name = "圣卡塔琳娜号"
	var pick: MapPickSpec = MapPickSpec.new()
	pick.id = &"combat.information.enemy_ship"
	view._detail.note_pick(pick, Choice.answer(enemy.id()))
	var info: Dictionary = InformationPanelRules.enemy_ship(
		ctx.state, ctx.data, enemy, battle.sides[1].admiral_id
	)
	var spec: InfoPanelSpec = ctx.services.fleet.build_information_panel(
		&"combat.information.enemy_ship_panel", info
	)
	var ask: Callable = func() -> void: await main.interaction.choose(spec)
	ask.call()
	await _shooter._wait(0.3)
	await _shooter._shot("battle_enemy_detail")


## A2 第 17 帧：情报“敌舰队”多支时的底部舰队卡，首张选中、地图上标出该舰队（敌舰队在前、友军在后）。
func _fleets() -> void:
	var view: Hd2dBattleView = _view()
	_split_enemy()
	if battle.sides[2].units.is_empty():
		_shooter._add_allies(main.combat_host.session.ctx.state, battle)
	_admirals()
	await _command(view, battle.sides[0].units[0], &"information")
	var combat: CombatService = main.combat_host.session.ctx.services.combat
	var entries: Array[MenuOption] = []
	for side: BattleSide in combat.list_information_fleets() + combat.list_ally_fleets():
		entries.append(MenuOption.make(side.index, TextRef.ui("common.yes")))
	var menu: MenuSpec = MenuSpec.make(&"combat.information.fleets", entries)
	var ask: Callable = func() -> void: await main.interaction.choose(menu)
	ask.call()
	await _shooter._wait(0.3)
	await _shooter._shot("battle_fleets")


## 帧 17 要两支敌舰队：把第 1 支敌舰队的末船拨给同阵营的第 4 边（只为拍图）。
func _split_enemy() -> void:
	var source: BattleSide = battle.sides[1]
	var target: BattleSide = battle.sides[3]
	if not target.units.is_empty() or source.units.size() < 2:
		return
	var unit: BattleUnit = source.units.pop_back()
	unit.side = target.index
	unit.ordinal = 0
	target.units.append(unit)
	target.world_position = source.world_position


## 拍图底图的非玩家舰队没有提督与舰队槽：补上（只为拍图；提督取 20 号起的人物，舰队槽给假值）。
## 没有船的边不补（否则名单里出“0 艘”的空舰队）。
func _admirals() -> void:
	for side: BattleSide in battle.sides:
		if side.is_player or side.units.is_empty():
			continue
		if side.admiral_id < 0:
			side.admiral_id = 20 + side.index
		if side.fleet_uid < 0:
			side.fleet_uid = 9000 + side.index
	_view().refresh()


## A2 第 06 帧：旗舰点“信号”，信号面板把队形从分散切到集结（短讯“已下达信号：集结”）。
func _signal() -> void:
	var view: Hd2dBattleView = _view()
	var head: BattleUnit = battle.sides[0].units[0]
	head.orders &= ~0x0d
	head.orders |= 1
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.command"
	spec.unit_uid = head.id()
	for index: int in CommandRules.ACTIONS.size():
		spec.options.append(MenuOption.make(index, TextRef.ui("common.yes"), true))
	var order: Callable = func() -> void: await view.request_input(spec)
	order.call()
	await _shooter._wait(0.3)
	view.hud.command.emit(&"signal", CommandRules.ACTIONS.find(&"signal"))
	await _shooter.process_frame
	var entries: Array[MenuOption] = []
	for index: int in 3:
		entries.append(MenuOption.make(index, TextRef.ui("common.yes")))
	var menu: MenuSpec = MenuSpec.make(&"combat.signal", entries)
	var ask: Callable = func() -> void:
		var answer: Choice = await main.interaction.choose(menu)
		if not answer.cancelled:
			CommandRules.signal_toggle(head, answer.value)
	ask.call()
	await _shooter._wait(0.3)
	view.hud.signals.buttons[2].pressed.emit()
	await _shooter.process_frame
	ask.call()
	await _shooter._shot("battle_signal")


## A2 第 11、12 帧：视窗与各船整体左移到战场左缘，2 号舰停在左缘；点撤退、问句气泡、答“是”后离场。
func _retreat() -> void:
	var view: Hd2dBattleView = _view()
	var shift: int = battle.viewport.position.x
	battle.viewport.position.x = 0
	for side: BattleSide in battle.sides:
		for unit: BattleUnit in side.units:
			unit.position.x = maxi(1, unit.position.x - shift)
	var leaving: BattleUnit = battle.sides[0].units[1]
	leaving.position = Vector2i(0, battle.viewport.position.y + 3)
	view.refresh()
	await _shooter._wait(0.5)
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.command"
	spec.unit_uid = leaving.id()
	for index: int in CommandRules.ACTIONS.size():
		spec.options.append(MenuOption.make(index, TextRef.ui("common.yes"), index != 1))
	var order: Callable = func() -> void: await view.request_input(spec)
	order.call()
	await _shooter._wait(0.3)
	view.hud.command.emit(&"retreat", CommandRules.ACTIONS.find(&"retreat"))
	await _shooter.process_frame
	var confirm: Callable = func() -> void: await main.interaction.confirm(CombatText.message(776))
	confirm.call()
	await _shooter._shot("battle_retreat_ask")
	view.hud.retreat.yes_button.pressed.emit()
	await _shooter.process_frame
	CommandRules.leave(battle, leaving)
	view.refresh()
	# 拍在离场淡出中段（1.6 秒的一半，不透明度约 0.45，航迹还在）。
	await _shooter._wait(Hd2dBattleRetreat.LEAVE_SECONDS * 0.5)
	await _shooter._capture("battle_retreat_leave")
	await view.drain_events()
