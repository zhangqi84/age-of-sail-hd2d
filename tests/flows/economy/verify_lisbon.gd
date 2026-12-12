# 本地验收入口；仅读取工具生成 JSON，不启动原版。不纳入无原件 CI。
# Godot --headless --path <repo> --script tests/flows/economy/verify_lisbon.gd -- <data目录>
extends SceneTree

var _failed: bool = false


func _initialize() -> void:
	call_deferred("_run")


func _fail(message: String) -> void:
	_failed = true
	printerr(message)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_fail(message)


func _run() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.size() != 1:
		_fail("请传入生成内容包的 data 目录")
		quit(1)
		return
	var data: GameData = GameData.load_from(arguments[0])
	if data == null:
		_fail("内容包校验失败：" + str(Diagnostics.history()))
		quit(1)
		return
	var state: GameState = GameState.new_game(data, 0)
	if state == null:
		_fail("真实内容模板装载失败")
		quit(1)
		return
	# 明确的验收配装：模板空槽不再建实体；保留舰队身份，另建实际测试船与库存。
	# slot只选未占用槽，uid经分配器生成，绝不假定船队/库存index0是玩家。
	var initial: Dictionary = state.to_dict()
	var initial_ships: Array = initial["ships"]
	var initial_inventories: Array = initial["inventories"]
	var ship_record: Dictionary = SyntheticData.record("Ship")
	ship_record.merge(
		{
			"slot": _free_slot(initial_ships, 65),
			"uid": state.alloc_uid(),
			"type_id": 0,
			"cargo_capacity": 100
		},
		true
	)
	var ship: Ship = Ship.from_dict(ship_record)
	state.ships.append(ship)
	var member_record: Dictionary = SyntheticData.record("FleetShip")
	member_record.merge(
		{"slot": 0, "uid": state.alloc_uid(), "ship_uid": ship.uid, "activity": 1}, true
	)
	# 真实模板70舰队槽均已有对象；测试仅配装首舰队，保留其身份而不超容量追加。
	var fleet: Fleet = state.fleets[0]
	fleet.admiral_id = 0
	fleet.ships.clear()
	fleet.ships.append(FleetShip.from_dict(member_record))
	var inventory_record: Dictionary = SyntheticData.record("ShipInventory")
	inventory_record.merge(
		{
			"slot": _free_slot(initial_inventories, 40),
			"uid": state.alloc_uid(),
			"ship_uid": ship.uid,
			"captain_id": 0,
			"delivery_port_id": -1
		},
		true
	)
	var hold: ShipInventory = ShipInventory.from_dict(inventory_record)
	hold.water = 0
	hold.food = 0
	hold.materials = 0
	hold.ammunition = 0
	hold.cargo_goods_ids.fill(-1)
	hold.cargo_amounts.fill(0)
	state.inventories.append(hold)
	state.player.hero_id = 0
	state.person(0).fleet_link = Person.FleetLink.FLEET
	state.person(0).fleet_uid = fleet.uid
	state.player.money = 10000
	state.party.item_ids.fill(-1)
	var configured: GameState = state.duplicate_state()
	if configured == null:
		_fail("显式验收配装未通过模型与引用校验：" + str(Diagnostics.history()))
		quit(1)
		return
	_check(state.to_dict() == configured.to_dict(), "显式验收配装往返失败")
	var script: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "show_text:ui:market.greeting"},
			{"expect": "show_text:ui:market.specialty"},
			{"expect": "market.buy.goods", "choose": 0},
			{"expect": "show_text:ui:market.assessment"},
			{"expect": "confirm:ui:market.price", "choose": 1},
			{"expect": "market.buy.ship", "choose": ship.uid},
			{"expect": "show_text:ui:market.quantity_prelude"},
			{"expect": "input_number:ui:market.quantity", "choose": 10},
			{"expect": "show_text:ui:market.specialty"},
			{"expect": "market.buy.goods", "cancelled": true},
			{"expect": "market.sell.ship", "choose": ship.uid},
			{"expect": "market.sell.goods", "choose": 0},
			{"expect": "input_number:ui:market.sell_quantity", "choose": 10},
			{"expect": "show_text:ui:market.no_goods"},
			{"expect": "show_text:ui:market.greeting"},
			{"expect": "show_text:ui:market.specialty"},
			{"expect": "market.buy.goods", "cancelled": true},
			{"expect": "show_text:ui:market.no_money"},
			{"expect": "show_text:ui:market.no_room"}
		],
		_fail
	)
	var events: EventBus = EventBus.new()
	var services: Services = Services.new()
	services.economy = EconomyService.new(state, data, events)
	var ctx: FlowContext = FlowContext.new(state, data, script, events, services)
	# 中文M015字段ID：port-economy:000:+0x0E[2]=52、+0x21=贸易区0；
	# regions:000:+0x6E[0]=商品11、+0x5C[0]=买基价30、+0x00[11]=卖基价20。
	# 商品11类别2：中文MAIN 0x2962D取DS:0784类别上界表[6,10,17,...]；
	# 10<=11<17，对应第三类。见tools/content/state_tables.py goods_table。
	# 独立手算：floor(30*102/100)*12/10=36；卖20，十份都不改行情。
	_check(state.ports[0].market_rates[2] == 52, "里斯本模板行情不符")
	await BuyFlow.run(ctx, 0)
	_check(state.player.money == 9640 and hold.cargo_amounts[0] == 10, "里斯本购买结果不符")
	await SellFlow.run(ctx, 0)
	_check(state.player.money == 9840 and hold.cargo_goods_ids[0] == -1, "里斯本卖出结果不符")
	await BuyFlow.run(ctx, 0)
	_check(state.player.money == 9840, "取消修改了现金")
	state.player.money = 0
	await BuyFlow.run(ctx, 0)
	state.player.money = 9840
	hold.materials = 100
	await BuyFlow.run(ctx, 0)
	_check(state.player.money == 9840 and script.remaining() == 0, "不足/满舱路径不符")
	var restored: GameState = state.duplicate_state()
	_check(restored != null, "真实内容配装恢复失败")
	if restored != null:
		_check(state.to_dict() == restored.to_dict(), "真实内容配装往返失败")
	print("里斯本验收：", "失败" if _failed else "通过", "；采用显式测试配装，未执行新游戏流程")
	quit(1 if _failed else 0)


func _free_slot(rows: Array, capacity: int) -> int:
	var occupied: Array[int] = []
	for row: Dictionary in rows:
		occupied.append(row["slot"])
	for slot: int in capacity:
		if not occupied.has(slot):
			return slot
	_fail("验收配装没有可用槽位")
	return -1
