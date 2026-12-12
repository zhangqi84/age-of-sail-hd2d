# 需求：REQ-M06-SHIPYARD   验收：ACC-M06-SHIPYARD、ACC-X-STAGED-CANCEL
extends GutTest

var scripted: ScriptedInteraction


func context(answers: Array[Dictionary] = []) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.player_fleet().ships[0].crew = 9
	state.party.person_ids[0] = 1
	state.person(1).post = Person.Post.UNASSIGNED
	state.person(0).post = Person.Post.ADMIRAL
	state.nations[0].capital_port_id = 0
	var events: EventBus = EventBus.new()
	scripted = ScriptedInteraction.new(answers, fail_test)
	return FlowContext.new(state, data, scripted, events, Services.for_state(state, data, events))


func ship(ctx: FlowContext, uid: int, slot: int, captain_id: int, activity: int = 1) -> void:
	var body: Ship = Ship.new()
	body.uid = uid
	body.crew_capacity = 5
	ctx.state.ships.append(body)
	var desc: FleetShip = FleetShip.new()
	desc.uid = uid + 1000
	desc.ship_uid = uid
	desc.ship_link = "ship"
	desc.activity = activity
	desc.slot = slot if slot < 10 else slot - 10
	if slot < 10:
		ctx.state.player_fleet().ships.append(desc)
	else:
		ctx.state.reserve_ships.append(desc)
	var inventory: ShipInventory = ShipInventory.new()
	inventory.uid = uid + 2000
	inventory.slot = slot
	inventory.ship_uid = uid
	inventory.captain_id = captain_id
	inventory.delivery_port_id = 0 if slot >= 10 else -1
	inventory.food = uid
	ctx.state.inventories.append(inventory)


## ACC-M07-SHIPS-C17、ACC-M06-SHIPYARD-C23
func test_store_clears_crew_both_sides_and_keeps_body_and_cargo() -> void:
	var ctx: FlowContext = context()
	ship(ctx, 2001, 1, 1)
	ship(ctx, 2002, 10, -1, 2)
	ctx.state.person(1).post = Person.Post.CAPTAIN
	ctx.services.fleet.descriptor(2001).crew = 12
	var before_bodies: Array[Ship] = ctx.state.ships.duplicate()
	assert_true(ctx.services.fleet.moor_store(2001, 0))
	var inv: ShipInventory = ShipRules.inventory(ctx.state, 2001)
	assert_eq(inv.slot, 11, "建造中储备槽不作空泊位")
	assert_eq(inv.food, 2001)
	assert_eq(inv.crew_health, 0)
	assert_eq(inv.delivery_port_id, 0)
	assert_eq(inv.captain_id, -1)
	assert_eq(ctx.services.fleet.descriptor(2001).crew, 0)
	assert_eq(ctx.state.person(1).post, Person.Post.UNASSIGNED)
	assert_eq(ctx.state.ships, before_bodies)
	assert_eq(ctx.state.player.money, 10000)
	assert_false(ctx.services.fleet.moor_store(2000, 0), "主角船长不能寄泊")


## ACC-M07-SHIPS-C17、ACC-M07-SHIPS-C20、ACC-M06-SHIPYARD-C23
func test_restore_can_swap_pending_current_ship_and_uses_first_captain() -> void:
	var ctx: FlowContext = context()
	ship(ctx, 2001, 10, -1)
	ship(ctx, 2002, 1, -1, 2)
	assert_true(ctx.services.fleet.moor_restore(2001, 0))
	var restored: ShipInventory = ShipRules.inventory(ctx.state, 2001)
	assert_eq(restored.slot, 1)
	assert_eq(restored.captain_id, 1)
	assert_eq(ctx.state.person(1).post, Person.Post.CAPTAIN)
	assert_eq(ShipRules.inventory(ctx.state, 2002).slot, 10)
	assert_eq(ctx.services.fleet.descriptor(2002).activity, 2)
	assert_eq(restored.food, 2001)


## ACC-M07-SHIPS-C17、ACC-M06-SHIPYARD-C23
func test_exchange_retains_active_captain_health_but_each_ships_own_goods() -> void:
	var ctx: FlowContext = context()
	ship(ctx, 2001, 10, -1)
	var old: ShipInventory = ShipRules.inventory(ctx.state, 2000)
	old.crew_health = 88
	old.food = 77
	ctx.services.fleet.descriptor(2000).crew = 9
	assert_true(ctx.services.fleet.moor_exchange(2000, 2001, 0))
	var incoming: ShipInventory = ShipRules.inventory(ctx.state, 2001)
	assert_eq(incoming.captain_id, 0)
	assert_eq(incoming.crew_health, 88)
	assert_eq(incoming.food, 2001)
	assert_eq(ctx.services.fleet.descriptor(2001).crew, 5)
	assert_eq(old.food, 77)
	assert_eq(old.captain_id, -1)
	assert_eq(old.delivery_port_id, 0)
	assert_eq(old.crew_health, 0)
	assert_eq(ctx.state.person(0).post, Person.Post.ADMIRAL)


## ACC-M07-SHIPS-C15、ACC-M06-SHIPYARD-C24
func test_parent_cancel_still_compacts_without_mooring_or_charging() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:harbor.message_pair"},
			{"expect": "harbor.moor", "cancelled": true},
			{"expect": "show_text:ui:harbor.message"}
		]
	)
	ctx.state.player_fleet().ships[0].slot = 2
	ShipRules.inventory(ctx.state, 2000).slot = 2
	await HarborMoorFlow.run(ctx, 0)
	assert_eq(ShipRules.inventory(ctx.state, 2000).slot, 0)
	assert_eq(ctx.state.player.money, 10000)
	assert_eq(scripted.remaining(), 0)


## ACC-M06-SHIPYARD-C24
func test_exchange_second_list_cancel_returns_without_swap() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "harbor.moor.ship", "choose": 2000},
			{"expect": "harbor.moor.ship", "cancelled": true}
		]
	)
	ship(ctx, 2001, 10, -1)
	var before: Dictionary = ctx.state.to_dict()
	await HarborMoorFlow.command(ctx, HarborDialog.new(ctx), 0, 2)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(scripted.remaining(), 0)


## ACC-M06-SHIPYARD-C24
func test_each_moor_command_first_selection_and_confirmation_cancel_keep_state() -> void:
	for action: int in 3:
		var first: int = 2001 if action != 2 else 2000
		var answers: Array[Dictionary] = [{"expect": "harbor.moor.ship", "choose": first}]
		if action == 2:
			answers.append({"expect": "harbor.moor.ship", "choose": 2001})
		answers.append({"expect": "confirm:ui:harbor.confirm", "cancelled": true})
		answers.append({"expect": "harbor.moor.ship", "cancelled": true})
		var ctx: FlowContext = context(answers)
		ship(ctx, 2001, 1 if action == 0 else 10, 1 if action == 0 else -1)
		var before: Dictionary = ctx.state.to_dict()
		await HarborMoorFlow.command(ctx, HarborDialog.new(ctx), 0, action)
		assert_eq(ctx.state.to_dict(), before)
		assert_eq(scripted.remaining(), 0)


## ACC-M06-SHIPYARD-C25
func test_each_moor_command_commits_through_interaction_without_fee() -> void:
	for action: int in 3:
		var first: int = 2001 if action != 2 else 2000
		var answers: Array[Dictionary] = [{"expect": "harbor.moor.ship", "choose": first}]
		if action == 2:
			answers.append({"expect": "harbor.moor.ship", "choose": 2001})
		answers.append({"expect": "confirm:ui:harbor.confirm", "choose": 1})
		answers.append({"expect": "show_text:ui:harbor.message"})
		var ctx: FlowContext = context(answers)
		ship(ctx, 2001, 1 if action == 0 else 10, 1 if action == 0 else -1)
		await HarborMoorFlow.command(ctx, HarborDialog.new(ctx), 0, action)
		var inv: ShipInventory = ShipRules.inventory(ctx.state, 2001)
		assert_eq(inv.slot, 10 if action == 0 else (1 if action == 1 else 0))
		assert_eq(ctx.state.player.money, 10000)
		assert_eq(scripted.remaining(), 0)
		# A3 码-05：换槽成功后出船坞短讯（action 与动的船名）。
		var moored: Array[GameEvent] = []
		for event: GameEvent in ctx.events.history():
			if event.type == &"fleet.ship_moored":
				moored.append(event)
		assert_eq(moored.size(), 1, "动作 %d 出一张短讯" % action)
		var sent: int = moored[0].data.get("action", -1)
		assert_eq(sent, action)
		var other: Variant = moored[0].data.get("other", "")
		assert_eq(other is TextRef, action == 2, "交换才带取回的船名")


## ACC-M06-SHIPYARD-C24
func test_full_five_berths_refuse_store_before_selection() -> void:
	var ctx: FlowContext = context([{"expect": "show_text:ui:harbor.message"}])
	ship(ctx, 2001, 1, 1)
	for index: int in 5:
		ship(ctx, 2010 + index, 10 + index, -1)
	var before: Dictionary = ctx.state.to_dict()
	await HarborMoorFlow.command(ctx, HarborDialog.new(ctx), 0, 0)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(scripted.remaining(), 0)


## A3 码-05：店员两句（现有几条 276/277、最多保管几条 278）并成一页；选船是名单＋船况卡。
func test_moor_header_is_one_page_and_ship_pick_is_card_list() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:harbor.message_pair"},
			{"expect": "harbor.moor", "choose": 0},
			{"expect": "harbor.moor.ship", "cancelled": true},
			{"expect": "show_text:ui:harbor.message_pair"},
			{"expect": "harbor.moor", "cancelled": true},
			{"expect": "show_text:ui:harbor.message"}
		]
	)
	ship(ctx, 2001, 1, 1)
	await HarborMoorFlow.run(ctx, 0)
	var pair: TextRef = scripted.texts[0]
	var first: TextRef = pair.args[0]
	var second: TextRef = pair.args[1]
	var codes: Array[int] = [first.args[0], second.args[0]]
	assert_true(codes[0] in [0x114, 0x115], "第一句现有几条")
	assert_eq(codes[1], 0x116, "第二句最多保管几条")
	var picked: bool = false
	for menu: MenuSpec in scripted.menus:
		if menu.id == &"harbor.moor.ship":
			picked = menu is PickListSpec
	assert_true(picked, "选船是名单＋船况卡")
