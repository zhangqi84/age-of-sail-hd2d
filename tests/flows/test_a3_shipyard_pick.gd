# 验收：无（A3 ⑧ 造船厂选船改名单＋船况卡，定稿帧 13；只换菜单种类与展示字段，作答与规则不变）
extends GutTest

const UID: int = 2000

var scripted: ScriptedInteraction


func context(answers: Array[Dictionary] = []) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	scripted = ScriptedInteraction.new(answers, fail_test)
	return FlowContext.new(state, data, scripted, events, Services.for_state(state, data, events))


func _row(spec: PickListSpec, uid: int) -> Dictionary:
	for index: int in spec.options.size():
		if spec.options[index].value == uid:
			return spec.row(index)
	return {}


func test_repair_pick_is_ship_list_with_cost_and_bar() -> void:
	var cancel: Array[Dictionary] = [{"expect": "shipyard.repair.ship", "cancelled": true}]
	var ctx: FlowContext = context(cancel)
	var desc: FleetShip = ctx.services.fleet.descriptor(UID)
	desc.max_durability = 10
	desc.durability = 7
	desc.rudder = 0
	desc.sails = 0
	ctx.state.ship(UID).custom_name = ""
	await ShipyardRepairFlow.run(ctx, 0)
	var asked: Array[MenuSpec] = scripted.menus
	assert_eq(asked.size(), 1)
	var spec: PickListSpec = asked[0] as PickListSpec
	assert_not_null(spec, "修理选船是名单＋详情卡")
	if spec == null:
		return
	assert_eq(spec.detail, &"ship")
	assert_eq(spec.hint_pick.id, &"ui:facility.shipyard.repair", "提示条写“修理”")
	var row: Dictionary = _row(spec, UID)
	var bar: Vector2i = row.get("bar", Vector2i.ZERO)
	assert_eq(bar, Vector2i(7, 10), "行内耐久条")
	var definition: ShipTypeDef = ctx.data.ship_type(ctx.state.ship(UID).type_id)
	var value: TextRef = row.get("value")
	assert_eq(value.id, &"ui:trade.coins", "行尾修理费")
	assert_eq(value.args, [ShipyardRules.repair_cost(desc, definition)])
	var muted: bool = row.get("muted", false)
	assert_false(muted)
	assert_false(row.has("sub"), "没取名的船名字就是船型，次行不重复")
	var type_id: int = row.get("ship_type", -1)
	assert_eq(type_id, ctx.state.ship(UID).type_id, "船况卡用的船型")
	var capacity: int = row.get("cargo_capacity", -1)
	assert_eq(capacity, ctx.state.ship(UID).cargo_capacity)


func test_intact_ship_reads_intact_but_zero_price_does_not() -> void:
	var answers: Array[Dictionary] = [
		{"expect": "shipyard.repair.ship", "cancelled": true},
		{"expect": "shipyard.sell.ship", "cancelled": true},
	]
	var ctx: FlowContext = context(answers)
	await ShipyardUi.pick_ship(ctx, &"shipyard.repair.ship", -1, {UID: 0})
	await ShipyardUi.pick_ship(ctx, &"shipyard.sell.ship", -1, {UID: 0})
	var asked: Array[MenuSpec] = scripted.menus
	var repair: Dictionary = _row(asked[0] as PickListSpec, UID)
	var intact: TextRef = repair.get("value")
	assert_eq(intact.id, &"ui:shipyard.repair.intact", "修理费 0 写“完好”")
	var muted: bool = repair.get("muted", false)
	assert_true(muted, "“完好”淡墨")
	var sell: Dictionary = _row(asked[1] as PickListSpec, UID)
	var price: TextRef = sell.get("value")
	# A3 船-11（定稿帧 21）：卖船行尾写“收购 ×× 金币”，收购价 0 也照写，不写“完好”。
	assert_eq(price.id, &"ui:shipyard.sell.offer", "收购价 0 仍写金币")


## 主导 11-19：酒馆招募分配、解雇的选船也用名单＋船况卡（A3 酒-06）；没登记的选船仍是文字菜单。
func test_other_ship_menus_stay_plain() -> void:
	var cancel: Array[Dictionary] = [
		{"expect": "pub.crew.ship", "cancelled": true},
		{"expect": "city.sidebar.scrap.ship", "cancelled": true},
	]
	var ctx: FlowContext = context(cancel)
	await ShipyardUi.pick_ship(ctx, &"pub.crew.ship")
	await ShipyardUi.pick_ship(ctx, &"city.sidebar.scrap.ship")
	var asked: Array[MenuSpec] = scripted.menus
	assert_true(asked[0] is PickListSpec, "酒馆分水手是名单＋船况卡")
	assert_false(asked[1] is PickListSpec, "没登记的选船仍是文字菜单")


func test_named_ship_shows_type_under_name() -> void:
	var cancel: Array[Dictionary] = [{"expect": "shipyard.repair.ship", "cancelled": true}]
	var ctx: FlowContext = context(cancel)
	ctx.state.ship(UID).custom_name = "圣若昂号"
	await ShipyardUi.pick_ship(ctx, &"shipyard.repair.ship")
	var row: Dictionary = _row(scripted.menus[0] as PickListSpec, UID)
	assert_true(row.has("sub"), "取了名的船次行写船型")


## RC-239 RC13 复测（RCW-0196）：点满耐久的船弹“这船没有毛病”，回选船时停在刚点的船，名单选后留着看。
func test_repair_intact_reopens_on_clicked_ship() -> void:
	var answers: Array[Dictionary] = [
		{"expect": "shipyard.repair.ship", "choose": UID},
		{"expect": "show_text:ui:shipyard.message"},
		{"expect": "shipyard.repair.ship", "cancelled": true},
	]
	var ctx: FlowContext = context(answers)
	var desc: FleetShip = ctx.services.fleet.descriptor(UID)
	desc.durability = desc.max_durability
	await ShipyardRepairFlow.run(ctx, 0)
	var asked: Array[MenuSpec] = scripted.menus
	assert_eq(asked.size(), 2)
	var first: PickListSpec = asked[0] as PickListSpec
	var again: PickListSpec = asked[1] as PickListSpec
	assert_eq(first.focus_value, -1, "第一次落在第一条")
	assert_true(first.hold_after_pick, "修理选船后名单留着")
	assert_eq(again.focus_value, UID, "回选船停在刚点的船")
	# A3 船-11（定稿帧 22）：卖船名单也留着，清单卡出来时名单在卡后面；改造选船照旧作答即收起。
	var sell: Array[Dictionary] = [{"expect": "shipyard.sell.ship", "cancelled": true}]
	ctx = context(sell)
	await ShipyardUi.pick_ship(ctx, &"shipyard.sell.ship")
	var selling: PickListSpec = scripted.menus[0] as PickListSpec
	assert_true(selling.hold_after_pick, "卖船名单留在清单卡后面")
	var remodel: Array[Dictionary] = [{"expect": "shipyard.remodel.ship", "cancelled": true}]
	ctx = context(remodel)
	await ShipyardUi.pick_ship(ctx, &"shipyard.remodel.ship")
	var other: PickListSpec = scripted.menus[0] as PickListSpec
	assert_false(other.hold_after_pick, "别的选船菜单照旧作答即收起")
