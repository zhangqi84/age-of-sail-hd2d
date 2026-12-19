# 需求：REQ-M06-SHIPYARD   验收：ACC-M06-SHIPYARD、ACC-X-STAGED-CANCEL
extends GutTest

var scripted: ScriptedInteraction


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	scripted = ScriptedInteraction.new(answers, fail_test)
	data._facilities = {"build": [{"id": 0, "values": [1, 255, 255, 255, 255, 255, 255, 255]}]}
	for identifier: int in [0, 1]:
		var row: Dictionary = data.rows_for_test(&"ship_types")[identifier]
		row.merge(
			{
				"base_price_units": 100,
				"base_durability": 30,
				"capacity": 100,
				"min_crew": 1,
				"max_crew_tens": 8,
				"template_crew_capacity": 20,
				"cannon_slots": 10,
				"description_text_id": "ui:test.ship_description"
			},
			true
		)
	state.port(0).order_days = 255
	state.port(0).industry = 500
	state.port(0).ship_stock_selector = 0
	state.person(0).post = Person.Post.ADMIRAL
	return FlowContext.new(state, data, scripted, events, Services.for_state(state, data, events))


## ACC-M07-SHIPS-C07、ACC-M07-SHIPS-C10、ACC-M06-SHIPYARD-C07、ACC-X-STAGED-CANCEL-C18
func test_order_name_back_keeps_type_name_and_capacity_cancel_keeps_paid_pending() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.YES},
			{"expect": "shipyard.material", "cancelled": true},
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.YES},
			{"expect": "shipyard.material", "choose": 2},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			# 用户 11-13 定（RC-305 跟进）：命名页“返回”沿用预填的船型名进入下一步，不再问一次。
			{"expect": "input_name:ui:fleet.ship_name", "cancelled": true},
			{"expect": "input_number:ui:shipyard.crew_capacity", "cancelled": true},
			{"expect": "show_text:ui:shipyard.message"}
		]
	)
	ctx.state.party.person_ids[0] = 1
	ctx.state.person(1).post = Person.Post.FIRST_MATE
	var result: FlowResult = await ShipyardNewFlow.run(ctx, 0)
	# RC-107：中文 31D00 下单后发 MESSAGE262“造船完毕还需%d天。”，参数是写入港口记录的订单天数。
	var told: TextRef = scripted.texts[scripted.texts.size() - 1]
	assert_eq(told.args, [262, ctx.state.port(0).order_days])
	# RC-156：单件画面一屏给出原版面板数据、船型介绍与 MESSAGE 253“造这条船吗？”，新造报材料 0 价。
	var detail: ShipDetailSpec = scripted.menus[0] as ShipDetailSpec
	assert_eq(detail.id, ShipDetailSpec.MENU)
	assert_eq(detail.stock_no, 0)
	assert_eq([detail.page, detail.pages], [1, 1])
	assert_eq(detail.intro.id, &"ui:test.ship_description")
	assert_eq(detail.question.args, [253])
	# RC-219：耐久与报价同按材料 0，不写比实得高的基础耐久。
	assert_eq([detail.durability, detail.durability_max], [24, 24])
	assert_eq(detail.build_days, -1, "新造页不写等待天数")
	assert_eq([detail.crew_min, detail.crew_max, detail.cargo, detail.cannons], [1, 80, 100, 10])
	assert_eq(
		detail.price,
		ShipyardRules.quote(100, 0, ShipyardRules.market_mean(ctx.state.port(0)), true)
	)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var ship: Ship = ctx.state.ship(result.value)
	assert_eq(ship.custom_name, "", "没写船名，显示回退船型名")
	# DEC-SHIP-NAME-DEFAULT：输入框预填船型名；返回即沿用，只问一次。
	var template: String = ctx.data.ship_type(ship.type_id).template_name_text_id
	assert_false(template.is_empty())
	assert_eq(scripted.name_initials.size(), 1)
	for initial: TextRef in scripted.name_initials:
		assert_eq(initial.id, StringName(template))
	assert_eq(ship.material, 2)
	assert_eq(ship.crew_capacity, 20)
	assert_eq(ctx.state.player.money, 9000)
	assert_eq(ctx.state.port(0).order_days, 27)
	assert_eq(ctx.services.fleet.descriptor(result.value).activity, 2)
	assert_eq(ShipRules.inventory(ctx.state, result.value).delivery_port_id, 0)
	assert_eq(ctx.state.person(1).post, Person.Post.FIRST_MATE)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))
	assert_eq(scripted.remaining(), 0)


## ACC-M07-SHIPS-C06、ACC-M07-SHIPS-C08、ACC-M06-SHIPYARD-C09
func test_used_trade_keeps_old_instance_and_clears_exact_sparse_stock_slot() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:shipyard.message"},
			{"expect": "show_text:ui:shipyard.message"},
			{"expect": "shipyard.exchange", "choose": 2000},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "confirm:ui:shipyard.exchange_flagship", "choose": 1},
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.NEXT},
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.YES},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "input_name:ui:fleet.ship_name", "text": "换船"}
		]
	)
	var stock: UsedShipStock = ctx.state.used_ship_stock[0]
	stock.port_id = 0
	stock.ship_type_ids.assign([-1, 1, -1, 1, -1])
	ctx.services.fleet.descriptor(2000).crew = 50
	var previous: Dictionary = ctx.state.ship(2000).to_dict()
	var result: FlowResult = await ShipyardUsedFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_ne(result.value, 2000)
	# RC-156：换船选船仍问 201；二手按稀疏库存翻页（第 2、4 条两页），翻到第 2 页买下第 4 条。
	assert_eq(scripted.confirm_questions[0].args, [201, 2000])
	var pages: Array = []
	for menu: MenuSpec in scripted.menus:
		var detail: ShipDetailSpec = menu as ShipDetailSpec
		if detail != null:
			pages.append([detail.page, detail.pages, detail.stock_no])
			assert_eq(detail.question.args, [193])
			var used: int = ShipyardRules.used_durability(30)
			assert_eq([detail.durability, detail.durability_max], [used, used])
			assert_eq(detail.build_days, 27, "RC-219：同下单天数 (100−500÷50)×30÷100")
	assert_eq(pages, [[1, 2, 2], [2, 2, 4]])
	assert_eq(ctx.state.ship(2000).to_dict(), previous)
	assert_null(ctx.services.fleet.descriptor(2000))
	assert_eq(ctx.services.fleet.descriptor(result.value).crew, 20)
	assert_eq(ctx.services.fleet.descriptor(result.value).durability, 26)
	assert_eq(stock.ship_type_ids, [-1, 1, -1, -1, -1])
	assert_eq(ctx.state.player.money, 9400)
	assert_eq(ctx.state.person(0).post, Person.Post.ADMIRAL)
	assert_eq(scripted.remaining(), 0)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## RC-305 跟进（用户 11-13）：买旧船后命名页点“返回”，沿用预填的船型名进入下一步，不再问一次。
func test_used_purchase_name_back_keeps_type_name() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:shipyard.message"},
			{"expect": "show_text:ui:shipyard.message"},
			{"expect": "shipyard.exchange", "choose": 2000},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "confirm:ui:shipyard.exchange_flagship", "choose": 1},
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.YES},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "input_name:ui:fleet.ship_name", "cancelled": true}
		]
	)
	var stock: UsedShipStock = ctx.state.used_ship_stock[0]
	stock.port_id = 0
	stock.ship_type_ids.assign([-1, 1, -1, -1, -1])
	var result: FlowResult = await ShipyardUsedFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(scripted.remaining(), 0, "返回一次即放行")
	assert_eq(scripted.name_initials.size(), 1)
	var ship: Ship = ctx.state.ship(result.value)
	assert_not_null(ship)
	if ship == null:
		return
	assert_eq(ship.custom_name, "", "没写船名，显示回退船型名")
	var template: String = ctx.data.ship_type(ship.type_id).template_name_text_id
	assert_eq(scripted.name_initials[0].id, StringName(template), "预填船型名")


## ACC-M07-SHIPS-C11、ACC-M07-SHIPS-C20、ACC-M06-SHIPYARD-C11
func test_delivery_decline_retains_timer_and_accept_uses_idle_first_mate() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "confirm:ui:shipyard.finished", "choose": 0},
			{"expect": "show_text:ui:shipyard.message"},
			{"expect": "confirm:ui:shipyard.finished", "choose": 1}
		]
	)
	ctx.state.party.person_ids[0] = 1
	ctx.state.person(1).post = Person.Post.FIRST_MATE
	var uid: int = ctx.services.fleet.acquire_ship_at(1, 12)
	ctx.services.fleet.prepare_ship(uid, 2, 30, 0)
	ctx.state.port(0).order_days = 0
	var before: Dictionary = ctx.state.to_dict()
	await ShipyardDeliveryFlow.run(ctx, 0)
	assert_eq(ctx.state.to_dict(), before)
	await ShipyardDeliveryFlow.run(ctx, 0)
	assert_eq(ctx.state.port(0).order_days, 255)
	assert_eq(ctx.services.fleet.descriptor(uid).activity, 1)
	assert_eq(ctx.services.fleet.descriptor(uid).slot, 1)
	assert_eq(ShipRules.inventory(ctx.state, uid).captain_id, 1)
	assert_eq(ctx.state.person(1).post, Person.Post.CAPTAIN)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))
	assert_eq(scripted.remaining(), 0)


func fill_active(ctx: FlowContext) -> void:
	for slot: int in range(1, ShipRules.ACTIVE_CAPACITY):
		assert_gt(ctx.services.fleet.acquire_ship_at(0, slot), 0)
	ctx.state.party.person_ids[0] = 1
	ctx.state.person(1).post = Person.Post.FIRST_MATE


## ACC-M07-SHIPS-C09、ACC-M06-SHIPYARD-C08
func test_new_first_ff_and_industry_gate_return_251_without_reservation_or_mutation() -> void:
	for empty: bool in [true, false]:
		var ctx: FlowContext = context([{"expect": "show_text:ui:shipyard.message"}])
		if empty:
			ctx.data._facilities["build"][0]["values"][0] = 255
		else:
			ctx.data.rows_for_test(&"ship_types")[1]["industry_requirement_factor"] = 10
			ctx.state.port(0).industry = 99
		for slot: int in range(10, 40):
			ctx.services.fleet.acquire_ship_at(0, slot)
		var before: Dictionary = ctx.state.to_dict()
		await ShipyardNewFlow.run(ctx, 0)
		var message: int = scripted.texts[0].args[0]
		assert_eq(message, 251, "无候选/工业门先于377，FF为安全适配不是原码显式分支")
		assert_eq(scripted.menus.size(), 0)
		assert_eq(ctx.state.to_dict(), before)


## ACC-M07-SHIPS-C09、ACC-M06-SHIPYARD-C08
func test_new_reserve_full_reports_377_but_all_logical_slots_full_enters_exchange() -> void:
	for all_full: bool in [false, true]:
		var answers: Array[Dictionary] = [{"expect": "show_text:ui:shipyard.message"}]
		if all_full:
			answers.append({"expect": "shipyard.exchange", "cancelled": true})
		var ctx: FlowContext = context(answers)
		if all_full:
			fill_active(ctx)
		for slot: int in range(10, 40):
			assert_gt(ctx.services.fleet.acquire_ship_at(0, slot), 0)
		var before: Dictionary = ctx.state.to_dict()
		var result: FlowResult = await ShipyardNewFlow.run(ctx, 0)
		assert_eq(result.kind, FlowResult.Kind.CANCELLED)
		var message: int = scripted.texts[0].args[0]
		assert_eq(message, 167 if all_full else 377)
		assert_eq(ctx.state.to_dict(), before)
		assert_eq(scripted.remaining(), 0)


## ACC-M07-SHIPS-C06、ACC-M06-SHIPYARD-C10
## RC-219：二手页的新造天数只在本港能造时给：不在可造表或工业不足都是 -1。
func test_used_page_build_days_follow_new_order_gates() -> void:
	var ctx: FlowContext = context([])
	var definition: ShipTypeDef = ctx.data.ship_type(1)
	var port: PortState = ctx.state.port(0)
	assert_eq(ShipyardUi._build_days(ctx, definition, port), 27)
	assert_eq(ShipyardUi._build_days(ctx, ctx.data.ship_type(0), port), -1, "不在可造表")
	ctx.data.rows_for_test(&"ship_types")[1]["industry_requirement_factor"] = 51
	assert_eq(ShipyardUi._build_days(ctx, ctx.data.ship_type(1), port), -1, "工业不足")


func test_used_cash_insufficient_239_keeps_stock_people_and_cash() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.YES},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "show_text:ui:shipyard.message"}
		]
	)
	ctx.state.party.person_ids[0] = 1
	ctx.state.person(1).post = Person.Post.FIRST_MATE
	ctx.state.used_ship_stock[0].port_id = 0
	ctx.state.used_ship_stock[0].ship_type_ids.assign([1, -1, -1, -1, -1])
	ctx.state.player.money = 999
	var before: Dictionary = ctx.state.to_dict()
	var result: FlowResult = await ShipyardUsedFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	var message: int = scripted.texts[-1].args[0]
	assert_eq(message, 239)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(scripted.remaining(), 0)


## ACC-M06-SHIPYARD-C06、ACC-X-STAGED-CANCEL-C16
func test_used_price_input_cancel_returns_without_paying() -> void:
	# RC-157 现代化改动（DEC-MODERNIZE，期望已改）：原版数字取消恢复原报价照常付款；现在取消直接退回，
	# 不付款、不动库存、不取随机。
	var ctx: FlowContext = context(
		[
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.YES},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 0},
			{"expect": "input_number:ui:shipyard.message", "choose": 1, "cancelled": true},
		]
	)
	ctx.state.party.person_ids[0] = 1
	ctx.state.person(1).post = Person.Post.FIRST_MATE
	ctx.state.used_ship_stock[0].port_id = 0
	ctx.state.used_ship_stock[0].ship_type_ids.assign([1, -1, -1, -1, -1])
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	var before: Dictionary = ctx.state.to_dict()
	var result: FlowResult = await ShipyardUsedFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(scripted.remaining(), 0)
	assert_eq(rng.bounds, [])
	assert_eq(ctx.state.to_dict(), before, "不付款、不动库存与船位")


## ACC-M06-SHIPYARD-C13、ACC-X-STAGED-CANCEL-C26
func test_pending_order_survives_save_then_delivers_from_loaded_state() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.YES},
			{"expect": "shipyard.material", "choose": 2},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "input_name:ui:fleet.ship_name", "text": "存档船"},
			{"expect": "input_number:ui:shipyard.crew_capacity", "cancelled": true},
			{"expect": "show_text:ui:shipyard.message"}
		]
	)
	ctx.state.party.person_ids[0] = 1
	ctx.state.person(1).post = Person.Post.FIRST_MATE
	var ordered: FlowResult = await ShipyardNewFlow.run(ctx, 0)
	var uid: int = ordered.value
	var loaded: GameState = GameState.from_dict(ctx.state.to_dict())
	assert_eq(loaded.to_dict(), ctx.state.to_dict())
	loaded.port(0).order_days = 0
	scripted = ScriptedInteraction.new(
		[{"expect": "confirm:ui:shipyard.finished", "choose": 1}], fail_test
	)
	var resumed: FlowContext = FlowContext.new(
		loaded, ctx.data, scripted, ctx.events, Services.for_state(loaded, ctx.data, ctx.events)
	)
	await ShipyardDeliveryFlow.run(resumed, 0)
	assert_eq(loaded.port(0).order_days, 255)
	assert_eq(resumed.services.fleet.descriptor(uid).activity, 1)
	assert_eq(loaded.ship(uid).custom_name, "存档船")
	assert_eq(loaded.player.money, 9000, "交船不再二次收费")
	assert_eq(scripted.remaining(), 0)


## ACC-M06-SHIPYARD-C09、ACC-M07-SHIPS-C06、ACC-M07-SHIPS-C08
func test_used_full_active_fleet_exchanges_with_idle_mate_without_releasing_old_instance() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:shipyard.message"},
			{"expect": "shipyard.exchange", "choose": 2000},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "confirm:ui:shipyard.exchange_flagship", "choose": 1},
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.YES},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "input_name:ui:fleet.ship_name", "text": "满船换购"}
		]
	)
	fill_active(ctx)
	ctx.state.used_ship_stock[0].port_id = 0
	ctx.state.used_ship_stock[0].ship_type_ids.assign([1, -1, -1, -1, -1])
	var old: Dictionary = ctx.state.ship(2000).to_dict()
	var result: FlowResult = await ShipyardUsedFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.ship(2000).to_dict(), old)
	assert_null(ctx.services.fleet.descriptor(2000))
	assert_eq(ctx.services.fleet.descriptor(result.value).slot, 0)
	assert_eq(SupplyRules.active(ctx.state).size(), 10)
	assert_eq(ctx.state.player.money, 9400)
	assert_eq(scripted.remaining(), 0)


## ACC-M07-SHIPS-C11、ACC-M07-SHIPS-C13、ACC-M06-SHIPYARD-C12
func test_delivery_full_fleet_trade_credit_cargo_and_uid_release() -> void:
	# DEC-DEFECTS修复saved-slot缺陷后按UID释放；不冒称原DOS坏槽分支正常释放。
	var ctx: FlowContext = context(
		[
			{"expect": "confirm:ui:shipyard.finished", "choose": 1},
			{"expect": "show_text:ui:shipyard.message"},
			{"expect": "shipyard.exchange", "choose": 2000},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "confirm:ui:shipyard.exchange_flagship", "choose": 1}
		]
	)
	fill_active(ctx)
	var pending: int = ctx.services.fleet.acquire_ship_at(1, 12)
	ctx.services.fleet.prepare_ship(pending, 2, 30, 0)
	ctx.state.port(0).order_days = 0
	var old: ShipInventory = ShipRules.inventory(ctx.state, 2000)
	old.food = 20
	old.water = 30
	old.materials = 5
	ctx.services.fleet.cargo.load(old, 0, 0, 7)
	ctx.services.fleet.descriptor(2000).crew = 15
	ctx.state.ship(2000).material = 2
	ctx.data.rows_for_test(&"ship_types")[0]["base_price_units"] = 1002
	await ShipyardDeliveryFlow.run(ctx, 0)
	assert_eq(ctx.state.port(0).order_days, 255)
	assert_eq(ctx.state.player.money, 15005)
	assert_null(ctx.state.ship(2000))
	assert_null(ShipRules.inventory(ctx.state, 2000))
	var inventory: ShipInventory = ShipRules.inventory(ctx.state, pending)
	assert_eq(inventory.food, 20)
	assert_eq(inventory.water, 30)
	assert_eq(inventory.materials, 5)
	assert_eq(inventory.cargo_amounts[0], 7)
	assert_eq(inventory.cargo_goods_ids[0], 0)
	assert_eq(inventory.captain_id, 0)
	assert_eq(ctx.services.fleet.descriptor(pending).crew, 15)
	assert_eq(ctx.services.fleet.descriptor(pending).activity, 1)
	assert_eq(scripted.remaining(), 0)


## RC-106：造新船材质菜单显示原版材质名（hull_materials 表），不是占位“材料选项N”。
func test_material_menu_uses_original_hull_material_names() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.YES},
			{"expect": "shipyard.material", "choose": 2},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "input_name:ui:fleet.ship_name", "text": "新船"},
			{"expect": "input_number:ui:shipyard.crew_capacity", "cancelled": true},
			{"expect": "show_text:ui:shipyard.message"}
		]
	)
	ctx.state.party.person_ids[0] = 1
	ctx.state.person(1).post = Person.Post.FIRST_MATE
	await ShipyardNewFlow.run(ctx, 0)
	# RC-107：中文 31D00 下单后发 MESSAGE262“造船完毕还需%d天。”，参数是写入港口记录的订单天数。
	var told: TextRef = scripted.texts[scripted.texts.size() - 1]
	assert_eq(told.args, [262, ctx.state.port(0).order_days])
	var menu: MenuSpec = null
	for spec: MenuSpec in scripted.menus:
		if spec.id == &"shipyard.material":
			menu = spec
	assert_not_null(menu)
	if menu == null:
		return
	assert_false(menu.options.is_empty())
	# DEC-SHIPYARD-MATERIAL-BACK：材质菜单可取消，返回单件画面。
	assert_true(menu.cancellable, "材质菜单有返回")
	for option: MenuOption in menu.options:
		var label: TextRef = option.label
		var offset: int = ShipyardNewFlow.HULL_MATERIALS[option.value]
		assert_eq(label.id, StringName("dos-zh:MAIN.EXE:byte:%08X" % offset))
	assert_eq(ShipyardNewFlow.HULL_MATERIALS.size(), 6, "material_count 最多 6")


## DEC-SHIPYARD-MATERIAL-BACK（RC-152，用户选 B）：选材页返回回到单件画面，船位、现金、船只、
## 人物、订单都不变；换一种船型能照常买完。
func test_material_back_returns_to_detail_without_side_effects() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.YES},
			{"expect": "shipyard.material", "cancelled": true},
			{"expect": "shipyard.ship_detail", "cancelled": true}
		]
	)
	ctx.state.party.person_ids[0] = 1
	ctx.state.person(1).post = Person.Post.FIRST_MATE
	var before: Dictionary = ctx.state.to_dict()
	var result: FlowResult = await ShipyardNewFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED, "从选材返回到单件画面，再取消就离开")
	assert_eq(ctx.state.to_dict(), before, "船位、现金、船只、人物、订单都不变")
	assert_eq(ctx.state.port(0).order_days, 255, "没有订单")


func test_material_back_then_other_model_buys() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.YES},
			{"expect": "shipyard.material", "cancelled": true},
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.NEXT},
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.YES},
			{"expect": "shipyard.material", "choose": 0},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "input_name:ui:fleet.ship_name", "text": "新船"},
			{"expect": "input_number:ui:shipyard.crew_capacity", "cancelled": true},
			{"expect": "show_text:ui:shipyard.message"}
		]
	)
	# 合成数据只列一种可造船型；这里列两种，返回后翻到另一种。
	ctx.data._facilities = {"build": [{"id": 0, "values": [1, 0, 255, 255, 255, 255, 255, 255]}]}
	ctx.state.party.person_ids[0] = 1
	ctx.state.person(1).post = Person.Post.FIRST_MATE
	var result: FlowResult = await ShipyardNewFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.OK, "换船型后照常买完")
	assert_eq(ctx.state.ship(result.value).type_id, 0, "买的是后选的船型")
	assert_eq(
		scripted.menus.filter(func(m: MenuSpec) -> bool: return m.id == ShipDetailSpec.MENU).size(),
		3
	)


## RC-156：单件画面答“否”与取消一样退出，不扣钱、不动库存；翻页循环（末页的下一页回到首页）。
func test_ship_detail_no_exits_and_pages_wrap() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.PREV},
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.NEXT},
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.NO},
		]
	)
	ctx.state.party.person_ids[0] = 1
	ctx.state.person(1).post = Person.Post.FIRST_MATE
	ctx.state.used_ship_stock[0].port_id = 0
	ctx.state.used_ship_stock[0].ship_type_ids.assign([1, -1, 0, -1, -1])
	var before: Dictionary = ctx.state.to_dict()
	var result: FlowResult = await ShipyardUsedFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	var stock_nos: Array = []
	for menu: MenuSpec in scripted.menus:
		stock_nos.append((menu as ShipDetailSpec).stock_no)
	assert_eq(stock_nos, [1, 3, 1])
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(scripted.remaining(), 0)


func test_declined_quote_keeps_material_and_cancel_keeps_model_page() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.NEXT},
			{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.YES},
			{"expect": "shipyard.material", "choose": 2},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 0},
			{"expect": "shipyard.material", "cancelled": true},
			{"expect": "shipyard.ship_detail", "cancelled": true},
		]
	)
	ctx.data._facilities = {"build": [{"id": 0, "values": [0, 1, 255, 255, 255, 255, 255, 255]}]}
	ctx.state.party.person_ids[0] = 1
	ctx.state.person(1).post = Person.Post.FIRST_MATE
	var before: Dictionary = ctx.state.to_dict()
	var result: FlowResult = await ShipyardNewFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(scripted.menus[3].initial_focus, 2)
	var detail: ShipDetailSpec = scripted.menus[4] as ShipDetailSpec
	assert_eq([detail.page, detail.ship_type], [2, 1])
	assert_eq(ctx.state.to_dict(), before)
