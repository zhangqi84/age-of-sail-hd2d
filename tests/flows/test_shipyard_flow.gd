# 需求：REQ-M06-SHIPYARD   验收：ACC-M06-SHIPYARD、ACC-X-STAGED-CANCEL
extends GutTest


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


## ACC-M07-CONDITION-C18、ACC-M06-SHIPYARD-C15
func test_repair_commits_then_selection_cancel_keeps_payment_and_restored_ship() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "shipyard.repair.ship", "choose": 2000},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			# 中文原版修理完成不显示提示，直接回选船。
			{"expect": "shipyard.repair.ship", "cancelled": true}
		]
	)
	var desc: FleetShip = ctx.services.fleet.descriptor(2000)
	desc.max_durability = 10
	desc.durability = 7
	desc.rudder = 0
	desc.sails = 0
	await ShipyardRepairFlow.run(ctx, 0)
	assert_eq(ctx.state.player.money, 9940)
	assert_eq(desc.durability, 10)
	assert_eq(desc.max_durability, 10)
	var scripted: ScriptedInteraction = ctx.ui._interaction as ScriptedInteraction
	assert_eq(scripted.remaining(), 0)


## ACC-M07-CONDITION-C18、ACC-M06-SHIPYARD-C15
func test_repair_rejection_and_insufficient_funds_do_not_modify_ship() -> void:
	for accept: int in [0, 1]:
		var ctx: FlowContext = context(
			[
				{"expect": "shipyard.repair.ship", "choose": 2000},
				{"expect": "confirm:ui:shipyard.confirm", "choose": accept},
				{"expect": "show_text:ui:shipyard.message"},
				{"expect": "shipyard.repair.ship", "cancelled": true}
			]
		)
		var desc: FleetShip = ctx.services.fleet.descriptor(2000)
		desc.max_durability = 10
		desc.durability = 7
		ctx.state.player.money = 59
		var before: Dictionary = ctx.state.to_dict()
		await ShipyardRepairFlow.run(ctx, 0)
		assert_eq(ctx.state.to_dict(), before)


## ACC-M06-SHIPYARD-C05、ACC-X-STAGED-CANCEL-C16（RC-157 现代化改动 DEC-MODERNIZE：期望已改）
## 原版取消输数恢复原价照常成交；现在取消直接退回上一层，不说话、不付款、不取随机。
func test_price_number_cancel_returns_silently() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "confirm:ui:shipyard.confirm", "choose": 0},
			{"expect": "input_number:ui:shipyard.message", "choose": 1, "cancelled": true},
		]
	)
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	var result: FlowResult = await ShipyardUi.negotiate(ctx, 9000)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	# RC-157 中文 30B26..30C4F：老板报价 194，问 195“那么，您开价多少？”。
	var scripted: ScriptedInteraction = ctx.ui._interaction as ScriptedInteraction
	assert_eq(scripted.confirm_questions[0].args, [194, 9000])
	assert_eq(scripted.number_prompts[0].args, [195])
	assert_eq(scripted.texts.filter(func(t: TextRef) -> bool: return t.args.has(239)).size(), 0)
	assert_eq(scripted.remaining(), 0)
	assert_eq(rng.bounds, [], "取消不走低价拒绝的 R5 分支")
	assert_eq(ctx.state.player.money, 10000)


## RC-157：同意报价但钱不够时才说 239。
func test_accepted_quote_without_money_says_239() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "show_text:ui:shipyard.message"},
		]
	)
	ctx.state.player.money = 100
	var result: FlowResult = await ShipyardUi.negotiate(ctx, 9000)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	var scripted: ScriptedInteraction = ctx.ui._interaction as ScriptedInteraction
	assert_eq(scripted.texts[-1].args, [239])


## ACC-M07-CONDITION-C19、ACC-M06-SHIPYARD-C16、ACC-X-STAGED-CANCEL-C19
func test_capacity_overload_rejects_without_fee_or_partial_capacity_write() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "input_number:ui:shipyard.crew_capacity", "choose": 0},
			{"expect": "input_number:ui:shipyard.gun_capacity", "choose": 0},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "show_text:ui:shipyard.message"}
		]
	)
	ctx.services.economy.inventory_for(2000).materials = 1
	ctx.data.rows_for_test(&"ship_types")[0]["base_price_units"] = 100
	var before: Dictionary = ctx.state.to_dict()
	assert_false(await ShipyardCapacityFlow.configure(ctx, 2000, true))
	assert_eq(ctx.state.to_dict(), before)


## ACC-M07-CONDITION-C19、ACC-M06-SHIPYARD-C16、ACC-X-STAGED-CANCEL-C19
func test_capacity_gun_cancel_goes_back_to_crew_then_preserves_existing_state() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "input_number:ui:shipyard.crew_capacity", "choose": 0},
			{"expect": "input_number:ui:shipyard.gun_capacity", "cancelled": true},
			{"expect": "input_number:ui:shipyard.crew_capacity", "cancelled": true}
		]
	)
	var before: Dictionary = ctx.state.to_dict()
	assert_false(await ShipyardCapacityFlow.configure(ctx, 2000, false))
	assert_eq(ctx.state.to_dict(), before)
	var scripted: ScriptedInteraction = ctx.ui._interaction as ScriptedInteraction
	assert_eq(scripted.remaining(), 0)


## RC-083（DEC-REMODEL-PREFILL）：两个输入框预填当前舱室；炮舱改小装不下已装火炮时，确认句前写明拆几门，
## 规则照原版截掉多出的炮。
func test_capacity_prefills_current_values_and_warns_removed_guns() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "input_number:ui:shipyard.crew_capacity", "choose": 0},
			{"expect": "input_number:ui:shipyard.gun_capacity", "choose": 0},
			{"expect": "show_text:ui:shipyard.guns_removed"},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1}
		]
	)
	var ship: Ship = ctx.state.ship(2000)
	ctx.data.rows_for_test(&"ship_types")[0]["cannon_slots"] = 10
	# 舱容放大，确保改舱不因货物超载被拒（本例只看预填与拆炮提示）。
	ctx.data.rows_for_test(&"ship_types")[0]["capacity"] = 2000
	var definition: ShipTypeDef = ctx.data.ship_type(ship.type_id)
	assert_eq(definition.cannon_slots, 10, "合成船型改成 10 个炮位")
	ship.crew_capacity = definition.min_crew
	ship.cannon_capacity = 4
	var desc: FleetShip = ctx.services.fleet.descriptor(2000)
	desc.cannons = ship.cannon_capacity
	ctx.services.economy.inventory_for(2000).materials = 0
	var scripted: ScriptedInteraction = ctx.ui._interaction as ScriptedInteraction
	# 答 0 但最小船员可能大于 0：按预填值作答，取规则范围内的值。
	scripted._answers[0]["choose"] = definition.min_crew
	assert_true(await ShipyardCapacityFlow.configure(ctx, 2000, false))
	assert_eq(scripted.number_initials, [definition.min_crew, 4] as Array[int], "预填当前船员舱与炮舱")
	var note: TextRef = scripted.texts[0]
	assert_eq(note.id, &"ui:shipyard.guns_removed", "拆炮说明单独一框")
	assert_eq(note.args, [4])
	assert_eq(desc.cannons, 0, "规则照原版截掉多出的炮")


func test_capacity_without_removed_guns_keeps_original_question() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "input_number:ui:shipyard.crew_capacity", "choose": 0},
			{"expect": "input_number:ui:shipyard.gun_capacity", "choose": 0},
			{"expect": "confirm:ui:shipyard.confirm", "cancelled": true},
			{"expect": "input_number:ui:shipyard.crew_capacity", "cancelled": true}
		]
	)
	var ship: Ship = ctx.state.ship(2000)
	var definition: ShipTypeDef = ctx.data.ship_type(ship.type_id)
	ctx.services.fleet.descriptor(2000).cannons = 0
	var scripted: ScriptedInteraction = ctx.ui._interaction as ScriptedInteraction
	scripted._answers[0]["choose"] = definition.min_crew
	assert_false(await ShipyardCapacityFlow.configure(ctx, 2000, false))
	assert_eq(scripted.remaining(), 0)


## RC-228（DEC-CANNON-REPLACE-HINT）：换型时数量框和确认都写明原炮全部替换，确认默认选否；规则仍是替换。
func test_equip_other_type_warns_replacement_before_paying() -> void:
	var ctx: FlowContext = _equip_context(2, 70, "ui:fleet.cannon_note", "ui:fleet.cannon_note")
	var scripted: ScriptedInteraction = ctx.ui._interaction as ScriptedInteraction
	await EquipFlow.new().run(ctx, ctx.services.fleet, 2000, {1: 360, 2: 500})
	var desc: FleetShip = ctx.services.fleet.descriptor(2000)
	assert_eq([desc.cannon_type, desc.cannons], [1, 1], "规则照原版：换型替换")
	assert_eq(scripted.number_limits[0], Vector2i(0, 70))
	var prompt: TextRef = scripted.number_prompts[0]
	var note: TextRef = prompt.args[0]
	assert_eq(note.id, &"ui:fleet.cannon_replace")
	assert_eq(_arg_count(note), 70)
	assert_eq(scripted.number_statuses[0].id, &"ui:fleet.cannon_have")
	var after: TextRef = scripted.number_results[0].call(1)
	assert_eq(after.id, &"ui:fleet.cannon_after")
	assert_eq(_arg_count(after), 1)
	# A3 船-14：问句由工匠在对白框说（紧凑卡），换型替换作红字警示行交给数量卡。
	assert_eq(scripted.appended[0].id, EquipFlow.ASK, "原版“装多少门炮？”")
	var warn: Array = scripted.number_rows[0][0]
	var warn_text: TextRef = warn[1]
	assert_eq(warn_text.id, &"ui:fleet.cannon_replace")
	var red: bool = warn[2]
	assert_true(red, "第三项 true 为红字警示行")
	var card: ConfirmCardSpec = scripted.confirm_cards[0]
	assert_eq(card.kicker.id, &"ui:fleet.cannon_replace")
	assert_true(card.default_no, "换型不可逆，默认选否")
	var title: TextRef = card.title_text
	assert_eq(_arg_count(title), 1)
	var question: TextRef = scripted.confirm_questions[0]
	assert_eq(_arg_id(question, 0), &"ui:fleet.cannon_replace")
	var rest: TextRef = question.args[1]
	assert_eq(_arg_id(rest, 0), &"ui:fleet.cannon_after")
	assert_eq(_arg_id(rest, 1), &"ui:fleet.cannon_price")


## RC-228：同型加买写现有门数和增加后的总门数，不写替换，确认默认选是。
func test_equip_same_type_shows_new_total() -> void:
	var ctx: FlowContext = _equip_context(1, 10, "ui:fleet.cannon_note", "ui:fleet.cannon_note")
	var scripted: ScriptedInteraction = ctx.ui._interaction as ScriptedInteraction
	await EquipFlow.new().run(ctx, ctx.services.fleet, 2000, {1: 360})
	assert_eq(ctx.services.fleet.descriptor(2000).cannons, 11, "规则照原版：同型累加")
	assert_eq(scripted.number_limits[0], Vector2i(0, 60))
	var prompt: TextRef = scripted.number_prompts[0]
	assert_eq(_arg_id(prompt, 0), &"ui:fleet.cannon_have")
	var after: TextRef = scripted.number_results[0].call(1)
	assert_eq(_arg_count(after), 11)
	assert_true(scripted.number_rows[0].is_empty(), "同型加买没有警示行")
	var card: ConfirmCardSpec = scripted.confirm_cards[0]
	assert_null(card.kicker)
	assert_false(card.default_no)


## RC-228：没装炮时问句同原版，只有卡片写改装后的炮。
func test_equip_empty_ship_keeps_original_questions() -> void:
	var ctx: FlowContext = _equip_context(0, 0, "ui:fleet.cannon_count", "ui:fleet.cannon_price")
	var scripted: ScriptedInteraction = ctx.ui._interaction as ScriptedInteraction
	await EquipFlow.new().run(ctx, ctx.services.fleet, 2000, {1: 360})
	assert_eq(ctx.services.fleet.descriptor(2000).cannons, 1)
	assert_null(scripted.number_statuses[0])
	assert_null(scripted.confirm_cards[0].kicker)


## RC-271：炮名后分列写射程、威力（原版炮表）与现装比较的增减（多 ▲、少 ▼、相同空着），末列“现装”写门数、没装写“—”（A3 船-14）；没炮不比较。
func test_cannon_menu_compares_range_and_power_with_installed() -> void:
	var ctx: FlowContext = _equip_context(2, 70, "ui:fleet.cannon_note", "ui:fleet.cannon_note")
	var scripted: ScriptedInteraction = ctx.ui._interaction as ScriptedInteraction
	await EquipFlow.new().run(ctx, ctx.services.fleet, 2000, {1: 360, 2: 500, 4: 800})
	var first: MenuOption = scripted.menus[0].options[0]
	assert_eq(first.cells.size(), 7, "射程、标记、差值、威力、标记、差值、现装七列（用户 11-10：增减上下对齐）")
	var desc: FleetShip = FleetShip.new()
	desc.cannon_type = 2
	desc.cannons = 70
	# 原版炮表：1 型 射程 3 威力 20；2 型 2、14；4 型 5、10。
	assert_eq(
		_cells(EquipFlow.stats_cells(desc, 1)),
		["3", "mark_up", "up1", "20", "mark_up", "up6", "none"]
	)
	assert_eq(
		_cells(EquipFlow.stats_cells(desc, 4)),
		["5", "mark_up", "up3", "10", "mark_down", "down4", "none"]
	)
	assert_eq(
		_cells(EquipFlow.stats_cells(desc, 2)), ["2", "same", "same", "14", "same", "same", "70"]
	)
	desc.cannons = 0
	assert_eq(
		_cells(EquipFlow.stats_cells(desc, 4)), ["5", "same", "same", "10", "same", "same", "none"]
	)


## 单元格摘要：数值格写数，增减格写 up/down 加差值，其余写键尾。
func _cells(cells: Array[TextRef]) -> Array[String]:
	var result: Array[String] = []
	for cell: TextRef in cells:
		var tail: String = String(cell.id).trim_prefix("ui:fleet.cannon_")
		var amount: String = str(cell.args[0]) if not cell.args.is_empty() else ""
		result.append(amount if tail == "value" else tail + amount)
	return result


func _arg_id(ref: TextRef, index: int) -> StringName:
	var inner: TextRef = ref.args[index]
	return inner.id


func _arg_count(ref: TextRef) -> int:
	var count: int = ref.args[1]
	return count


## 船上装 count 门 cannon_type 型炮、炮舱 70，买 1 门 1 型炮后退出。
func _equip_context(cannon_type: int, count: int, prompt: String, question: String) -> FlowContext:
	var ctx: FlowContext = context(
		[
			{"expect": "fleet.cannon", "choose": 0},
			{"expect": "input_number:" + prompt, "choose": 1},
			{"expect": "confirm:" + question, "choose": 1},
			{"expect": "fleet.cannon", "cancelled": true}
		]
	)
	ctx.state.ship(2000).cannon_capacity = 70
	var desc: FleetShip = ctx.services.fleet.descriptor(2000)
	desc.cannon_type = cannon_type
	desc.cannons = count
	return ctx


## ACC-M07-SHIPS-C14、ACC-M06-SHIPYARD-C14
func test_flagship_sale_cancels_at_replacement_without_early_captain_change() -> void:
	var ctx: FlowContext = context(
		[
			# A3 船-11（用户 11-21 批）：旗舰先选新旗舰，再出一张清单确认卡。
			{"expect": "shipyard.sell.ship", "choose": 2000},
			{"expect": "shipyard.sell.flagship", "cancelled": true},
			{"expect": "shipyard.sell.ship", "cancelled": true}
		]
	)
	ctx.services.fleet.acquire_ship(0, &"test")
	var before: Dictionary = ctx.state.to_dict()
	await ShipyardSellFlow.run(ctx, 0)
	assert_eq(ctx.state.to_dict(), before)
	var scripted: ScriptedInteraction = ctx.ui._interaction as ScriptedInteraction
	assert_eq(scripted.remaining(), 0)


## ACC-M06-SHIPYARD-C04
func test_low_offer_refusal_and_expulsion_have_distinct_results_and_entry_gate() -> void:
	# DOS319AE..319D5：seed0的R5=0赶客，seed1的R5=3普通拒绝；329C6入口249。
	for seed_value: int in [0, 1]:
		var answers: Array[Dictionary] = [
			{"expect": "confirm:ui:shipyard.confirm", "choose": 0},
			{"expect": "input_number:ui:shipyard.message", "choose": 0},
			{"expect": "show_text:ui:shipyard.message"}
		]
		if seed_value == 0:
			answers.append({"expect": "show_text:ui:shipyard.message"})
		var ctx: FlowContext = context(answers)
		ctx.state.person(0).charm = 0
		ctx.state.daily.action_condition_2 = false
		ctx.rng.main.seed_state = seed_value
		ctx.rng.main.set_trace(true)
		var result: FlowResult = await ShipyardUi.negotiate(ctx, 1000)
		var expelled: bool = result.data.shipyard_expelled
		assert_eq(result.kind, FlowResult.Kind.CANCELLED)
		assert_eq(expelled, seed_value == 0)
		assert_eq(ctx.services.economy.can_enter_shipyard(), seed_value != 0)
		assert_eq(ctx.rng.main.trace().size(), 1)
		assert_eq(ctx.rng.main.trace()[0].bound, 5)
		var ui: ScriptedInteraction = ctx.ui._interaction
		var message: int = ui.texts[0].args[0]
		assert_eq(message, 197 if expelled else 198)
		if expelled:
			result = await EconomyCommands.run(ctx, &"shipyard", &"new", 0)
			assert_eq(result.kind, FlowResult.Kind.CANCELLED)
			var denied: int = ui.texts[1].args[0]
			assert_eq(denied, 249)
			assert_eq(ui.menus.size(), 0)
		assert_eq(ctx.state.player.money, 10000)
		assert_eq(ui.remaining(), 0)


## ACC-M07-SHIPS-C14、ACC-M06-SHIPYARD-C14
func test_sale_half_credit_cash_cap_and_instance_release() -> void:
	# b1002,m2,mean50：估值10010，半价5005。不是以被测函数构造期望值。
	for cash: int in [10000, 599999998]:
		var ctx: FlowContext = context(
			[
				# A3 船-11：201 与 213 并成一张清单确认卡（不是旗舰、没货没水手时只有标题与收购价）。
				{"expect": "shipyard.sell.ship", "choose": 2000},
				{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
				{"expect": "show_text:ui:shipyard.message"}
			]
		)
		ctx.services.fleet.acquire_ship(0, &"test")
		ctx.state.inventories[0].captain_id = 1
		ctx.services.fleet.descriptor(2000).crew = 0
		ctx.state.ship(2000).material = 2
		ctx.data.rows_for_test(&"ship_types")[0]["base_price_units"] = 1002
		ctx.state.port(0).market_rates.fill(50)
		ctx.state.player.money = cash
		await ShipyardSellFlow.run(ctx, 0)
		assert_eq(ctx.state.player.money, 15005 if cash == 10000 else 600000000)
		assert_null(ctx.state.ship(2000))
		assert_null(ctx.services.fleet.descriptor(2000))
		var ui: ScriptedInteraction = ctx.ui._interaction
		assert_eq(ui.remaining(), 0)


## ACC-M06-TRADE-C40
func test_industry_investment_commits_support_and_cancel_or_unavailable_does_not_write() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "input_number:ui:market.invest_prompt", "choose": 1000},
			{"expect": "show_text:ui:market.invest_done"},
			{"expect": "input_number:ui:market.invest_prompt", "cancelled": true},
			{"expect": "show_text:ui:shipyard.message"},
			{"expect": "input_number:ui:market.invest_prompt", "choose": 0},
			{"expect": "show_text:ui:shipyard.message"},
			{"expect": "show_text:dos-zh:MESSAGE.DAT:byte:00000822"},
			{"expect": "show_text:dos-zh:MESSAGE.DAT:byte:0000086F"}
		]
	)
	for nation: NationState in ctx.state.nations:
		nation.capital_port_id = 1
	ctx.state.person(0).nation_id = 0
	ctx.state.port(0).industry = 100
	ctx.state.port(0).industry_investment = 0
	ctx.state.port(0).support.assign([0, 1, 10, 89, 0, 0])
	await ShipyardInvestFlow.run(ctx, 0)
	assert_eq(ctx.state.player.money, 9000)
	assert_eq(ctx.state.port(0).industry_investment, 1000)
	assert_eq(ctx.state.port(0).support, [10, 0, 5, 85, 0, 0])
	var before: Dictionary = ctx.state.to_dict()
	await ShipyardInvestFlow.run(ctx, 0)
	assert_eq(ctx.state.to_dict(), before)
	# 中文31AD0：无钱仍提示MESSAGE8并只能输入0；首都MESSAGE2；已满MESSAGE7。
	ctx.state.player.money = 0
	before = ctx.state.to_dict()
	await ShipyardInvestFlow.run(ctx, 0)
	assert_eq(ctx.state.to_dict(), before)
	ctx.state.nations[0].capital_port_id = 0
	before = ctx.state.to_dict()
	await ShipyardInvestFlow.run(ctx, 0)
	assert_eq(ctx.state.to_dict(), before)
	ctx.state.nations[0].capital_port_id = 1
	ctx.state.port(0).industry_investment = 50000
	before = ctx.state.to_dict()
	await ShipyardInvestFlow.run(ctx, 0)
	assert_eq(ctx.state.to_dict(), before)
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.remaining(), 0)


## ACC-M07-CONDITION-C20、ACC-M06-SHIPYARD-C17、ACC-X-STAGED-CANCEL-C19
func test_remodel_figurehead_guns_and_name_commit_across_menu_exit() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "shipyard.remodel", "choose": 0},
			{"expect": "shipyard.remodel.ship", "choose": 2000},
			{"expect": "shipyard.figurehead", "choose": 1},
			{"expect": "confirm:ui:shipyard.figurehead_price", "choose": 1},
			{"expect": "shipyard.figurehead", "cancelled": true},
			{"expect": "shipyard.remodel.ship", "cancelled": true},
			{"expect": "shipyard.remodel", "choose": 1},
			{"expect": "shipyard.remodel.ship", "choose": 2000},
			{"expect": "fleet.cannon", "choose": 0},
			{"expect": "input_number:ui:fleet.cannon_count", "choose": 2},
			{"expect": "confirm:ui:fleet.cannon_price", "choose": 1},
			{"expect": "fleet.cannon", "cancelled": true},
			{"expect": "shipyard.remodel.ship", "cancelled": true},
			{"expect": "shipyard.remodel", "choose": 3},
			{"expect": "shipyard.remodel.ship", "choose": 2000},
			{"expect": "input_name:ui:fleet.ship_name", "text": "新名"},
			{"expect": "shipyard.remodel.ship", "cancelled": true},
			{"expect": "shipyard.remodel", "cancelled": true}
		]
	)
	ctx.state.ship(2000).cannon_capacity = 10
	ctx.services.fleet.descriptor(2000).cannons = 0
	ctx.state.port(0).industry = 100
	ctx.state.port(0).commerce = 100
	ctx.state.ship(2000).custom_name = "旧名"
	await ShipyardRemodelFlow.run(ctx, 0)
	assert_eq(ctx.state.player.money, 8780)
	assert_eq(ShipRules.inventory(ctx.state, 2000).figurehead, 1)
	assert_eq(ctx.services.fleet.descriptor(2000).cannon_type, 1)
	assert_eq(ctx.services.fleet.descriptor(2000).cannons, 2)
	assert_eq(ctx.state.ship(2000).custom_name, "新名")
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.remaining(), 0)
	# DEC-SHIP-NAME-DEFAULT：改造改名预填当前船名。
	assert_eq(ui.name_initials.size(), 1)
	assert_eq(ui.name_initials[0].id, &"ui:name.value")
	assert_eq(ui.name_initials[0].args, ["旧名"])
	# FLEET-14：选项文字是原版中文名（MAIN 0x3D665 船首像、0x3D535 起炮名）。
	# 只看第一次的船首像列表：买下第 1 款后再回列表，它按 RC-110 标成“已装备”。
	var figurehead_seen: bool = false
	for spec: MenuSpec in ui.menus:
		if spec.id == &"shipyard.figurehead" and not figurehead_seen:
			figurehead_seen = true
			assert_eq(spec.options[0].label.id, &"dos-zh:MAIN.EXE:byte:0003D665")
		elif spec.id == &"fleet.cannon":
			assert_eq(spec.options[0].label.id, &"dos-zh:MAIN.EXE:byte:0003D535")


## RC-110 / DEC-FIGUREHEAD-OWNED：船上已装的那一款行尾写“已装备”、灰显，选它不进确认也不扣钱；
## 其他款照常可买，价格仍是 k×k×500，扣款金额不变。
func test_installed_figurehead_is_marked_and_cannot_be_bought_again() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "shipyard.remodel", "choose": 0},
			{"expect": "shipyard.remodel.ship", "choose": 2000},
			{"expect": "shipyard.figurehead", "choose": 1},
			{"expect": "shipyard.figurehead", "choose": 2},
			{"expect": "confirm:ui:shipyard.figurehead_price", "choose": 1},
			{"expect": "shipyard.figurehead", "cancelled": true},
			{"expect": "shipyard.remodel.ship", "cancelled": true},
			{"expect": "shipyard.remodel", "cancelled": true}
		]
	)
	ctx.state.port(0).industry = 100
	ctx.state.port(0).commerce = 100
	ShipRules.inventory(ctx.state, 2000).figurehead = 1
	var before: int = ctx.state.player.money
	await ShipyardRemodelFlow.run(ctx, 0)
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.remaining(), 0, "选已装款不进确认，直接回到列表")
	assert_eq(ctx.state.player.money, before - 2000, "只扣第 2 款的 2×2×500")
	assert_eq(ShipRules.inventory(ctx.state, 2000).figurehead, 2)
	var asks: Array[StringName] = []
	for ref: TextRef in ui.appended:
		asks.append(ref.id)
	assert_eq(asks.count(&"ui:shipyard.figurehead.ask"), 3, "每次开名单工匠都问“装哪个船首像？”")
	assert_eq(ui.confirm_cards.size(), 1)
	if ui.confirm_cards.size() == 1:
		var card: ConfirmCardSpec = ui.confirm_cards[0]
		var head: TextRef = card.title_text
		assert_eq(head.id, &"ui:shipyard.figurehead.confirm", "购买确认卡标题（定稿帧 26）")
		assert_eq(card.amount, 2000)
		assert_eq(card.money_after, before - 2000)
	var menus: Array[MenuSpec] = []
	for spec: MenuSpec in ui.menus:
		if spec.id == &"shipyard.figurehead":
			menus.append(spec)
	assert_eq(menus.size(), 3)
	if menus.size() < 3:
		return
	var first: MenuOption = menus[0].options[0]
	assert_false(first.enabled, "已装的第 1 款灰显")
	assert_eq(first.label.id, &"dos-zh:MAIN.EXE:byte:0003D665", "行名仍是原版船首像名")
	# A3 船-13（定稿帧 25）：“已装备”写在行尾、淡墨，第 2 款行尾是价格。
	var list: PickListSpec = menus[0] as PickListSpec
	assert_not_null(list, "船首像走名单＋详情卡")
	if list == null:
		return
	var owned: TextRef = list.row(0)["value"]
	assert_eq(owned.id, &"ui:shipyard.figurehead.installed")
	var muted: bool = list.row(0)["muted"]
	assert_true(muted)
	var price: TextRef = list.row(1)["value"]
	assert_eq(price.args, [2000])
	var picture: int = list.row(1)["figurehead"]
	assert_eq(picture, 1, "图序号＝种类 − 1")
	assert_true(menus[0].options[1].enabled, "未装的第 2 款照常可选")
	# 买下第 2 款后回到列表：第 2 款变成已装，第 1 款恢复可买。
	assert_true(menus[2].options[0].enabled)
	assert_false(menus[2].options[1].enabled)


## DEC-SHIP-NAME-DEFAULT：有预填时空提交（value 3）即采用预填名，只问一次、不写船名；
## 无预填的命名点空提交照原版重问。
func test_prefilled_empty_submit_accepts_default_name() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "input_name:ui:fleet.ship_name", "choose": 3},
			{"expect": "input_name:ui:fleet.ship_name", "choose": 3},
			{"expect": "input_name:ui:fleet.ship_name", "text": "手填"},
		]
	)
	ctx.state.ship(2000).custom_name = ""
	var result: FlowResult = await RenameShipFlow.new().run(
		ctx, ctx.services.fleet, 2000, TextRef.of(StringName(ctx.state.ship(2000).name_text_id))
	)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.ship(2000).custom_name, "")
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.remaining(), 2)
	result = await RenameShipFlow.new().run(ctx, ctx.services.fleet, 2000)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.ship(2000).custom_name, "手填")
	assert_eq(ui.remaining(), 0)
