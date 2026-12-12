# 需求：REQ-M06-TRADE   验收：无（A2 城市 14 现代化交互：动作预先置灰写原因，无对应 ACC 条目）
# 随身物动作菜单的预判与选中后的拒绝同源（ItemUseRules.equip_refusal / use_refusal）：
# 预判可用的选了不会被拒；预判禁用的原因就是硬选时流程给出的那条拒绝文本。
extends GutTest


## 不按脚本、只记录：头一次挑第 0 格，动作菜单硬选 forced（灰的也选），确认一律答“否”，其余取消。
class Recorder:
	extends ScriptedInteraction
	var forced: int = 0
	var action: MenuSpec
	var picks: int = 0

	func choose(menu: MenuSpec) -> Choice:
		menus.append(menu)
		if menu.id == &"item.pick":
			picks += 1
			return Choice.answer(0) if picks == 1 else Choice.cancel()
		if menu.id == &"item.action":
			action = menu
			return Choice.answer(forced)
		return Choice.cancel()

	func confirm(question: TextRef) -> Choice:
		confirm_questions.append(question)
		return Choice.answer(0)

	func show_text(ref: TextRef) -> Choice:
		texts.append(ref)
		return Choice.answer()

	func wait_continue(page: Array[TextRef]) -> Choice:
		texts.append_array(page)
		return Choice.answer()


func test_precheck_matches_refusal_for_every_category() -> void:
	for category: int in 13:
		for in_port: bool in [true, false]:
			for value: int in [0, 1]:
				await _check(category, in_port, value)


func _check(category: int, in_port: bool, value: int) -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var ui: Recorder = Recorder.new([], fail_test)
	ui.forced = value
	var ctx: FlowContext = FlowContext.new(
		state, data, ui, events, Services.for_state(state, data, events)
	)
	var row: Dictionary = data.rows_for_test(&"items")[0]
	row["category"] = category
	state.party.item_ids.assign([0])
	state.world.current_port_id = 0 if in_port else -1
	var world: WorldService = ctx.services.world
	await world.run_items(ctx)
	var where: String = "类别 %d、%s、动作 %d" % [category, "港内" if in_port else "海上", value]
	assert_not_null(ui.action, where)
	if ui.action == null:
		return
	var option: MenuOption = ui.action.options[value]
	var refusal: TextRef = (
		ItemUseRules.equip_refusal(category)
		if value == 0
		else ItemUseRules.use_refusal(category, data.key_of(&"items", 0), in_port)
	)
	assert_eq(option.enabled, refusal == null, where + "：置灰与否与规则同源")
	var first: StringName = ui.texts[0].id if not ui.texts.is_empty() else &""
	if option.enabled and ItemUseRules.action(category) == &"emergency" and value == 1:
		# 原版 C13：认不出效果的急救物出拒绝文本后照样扣除，不算被拒，所以不置灰。
		assert_eq(state.party.item_ids, [-1], where + "：选了照样扣除")
	elif option.enabled:
		for refused: TextRef in _all_refusals(category):
			assert_ne(first, refused.id, where + "：预判可用的选了不会被拒")
	else:
		assert_eq(option.hint.size(), 1, where)
		if option.hint.size() == 1:
			assert_eq(option.hint[0].id, refusal.id, where + "：原因就是那条拒绝文本")
			assert_eq(first, refusal.id, where + "：硬选时流程出同一条拒绝")


func _all_refusals(category: int) -> Array[TextRef]:
	return [
		ItemUseRules.main_text(0x4846e),
		ItemUseRules.refusal(category),
		TextRef.of(ItemUseRules.MEASURE_IN_PORT)
	]
