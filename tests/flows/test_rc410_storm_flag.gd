# 验收：无（RC-410：造船厂详情“不耐暴风雨”签由规则层按船型数据填，不写死船型 ID）
# 船型 template_navigation_condition_64 为假（暴风雨伤害 ×5）的，ShipDetailSpec.storm_prone 为真；新造与二手同一判定。
extends GutTest


class DetailRecorder:
	extends ScriptedInteraction
	var details: Array[ShipDetailSpec] = []

	func choose(menu: MenuSpec) -> Choice:
		if menu is ShipDetailSpec:
			details.append(menu as ShipDetailSpec)
			return Choice.cancel()
		return await super.choose(menu)


func _ctx(recorder: DetailRecorder) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(state, data, recorder, events, Services.for_state(state, data, events))


func test_storm_flag_follows_ship_type_data_for_new_and_used() -> void:
	var recorder: DetailRecorder = DetailRecorder.new([], fail_test)
	var ctx: FlowContext = _ctx(recorder)
	var rows: Array = ctx.data.rows_for_test(&"ship_types")
	rows[0]["template_navigation_condition_64"] = false
	rows[1]["template_navigation_condition_64"] = true
	var types: Array[int] = [0, 1]
	for new_ship: bool in [true, false]:
		recorder.details.clear()
		var stock: Array[int] = [0, 0]
		if not new_ship:
			stock = [1, 2]
		await ShipyardUi.browse(ctx, types, stock, 0, new_ship)
		assert_eq(recorder.details.size(), 1, "取消前问了第一页")
		var first: ShipDetailSpec = recorder.details[0]
		assert_true(first.storm_prone, "无保护船型带签（%s）" % ("新造" if new_ship else "二手"))
	recorder.details.clear()
	var protected: Array[int] = [1]
	await ShipyardUi.browse(ctx, protected, [0] as Array[int], 0, true)
	var page: ShipDetailSpec = recorder.details[0]
	assert_false(page.storm_prone, "有保护的不带")
