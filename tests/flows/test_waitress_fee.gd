# 需求：REQ-M06-SERVICE   验收：ACC-M06-SERVICE
# RC-173 现代化改动（DEC-MODERNIZE）：女侍每次进门收 10 金币照原版；入口标价，扣钱后说明花了多少。
# A3 酒-10（主导 11-18）：花了多少改走左下短讯（economy.fee_paid），菜单下对白框是女侍的问候。
# 主导 11-21：进门先说原版 146（92h），再收钱；原版有现成台词就不用现代句替换。
extends GutTest

var ui: FacilityInteraction


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	ui = FacilityInteraction.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, ui, events, Services.for_state(state, data, events)
	)
	var npc: PubNpc = state.pub_npcs[0]
	npc.eligible = true
	npc.excluded = false
	npc.port_id = 0
	ctx.services.economy.begin_pub(0)
	return ctx


func test_entry_fee_is_labelled_and_said_after_paying_every_visit() -> void:
	var ctx: FlowContext = context()
	assert_not_null(ctx.services.economy.pub_session(0).waitress, "夹具：本港有女侍")
	ctx.state.player.money = 25
	var fees: Array[Dictionary] = []
	ctx.events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type == &"economy.fee_paid":
				fees.append(event.data)
	)
	assert_eq((await PubWaitressFlow.run(ctx, 0)).kind, FlowResult.Kind.CANCELLED)
	assert_eq((await PubWaitressFlow.run(ctx, 0)).kind, FlowResult.Kind.CANCELLED)
	assert_eq(ctx.state.player.money, 5, "照原版：进门就收，只看看就返回也收")
	# 每次进门先说原版 146（带女侍名），收费本身不进对白，其后是追加的女侍问候。
	var intro: StringName = PubText.message(146).id
	var said_ids: Array[StringName] = []
	for text: TextRef in ui.texts:
		said_ids.append(text.id)
	var greet: StringName = &"ui:facility.say.pub.waitress_greet"
	assert_eq(said_ids, [intro, greet, intro, greet], "146 在前、问候在后，收费不进对白")
	var first: TextRef = ui.texts[0]
	assert_eq(first.args.size(), 1, "146 带女侍名")
	assert_eq(fees, [{"what": "waitress", "money": 10}, {"what": "waitress", "money": 10}])
	assert_eq(ui.appended.size(), 2)
	for said: TextRef in ui.appended:
		assert_eq(said.id, &"ui:facility.say.pub.waitress_greet")
	assert_eq(ui.menus.size(), 2)
	assert_eq((await PubWaitressFlow.run(ctx, 0)).kind, FlowResult.Kind.CANCELLED)
	assert_eq(ctx.state.player.money, 5, "不够 10 金币不收，照原版说“金币不够了”")
	var refused: TextRef = ui.texts[-1]
	assert_eq(refused.id, PubText.message(147).id)
	var before: TextRef = ui.texts[-2]
	assert_eq(before.id, PubText.message(146).id, "钱不够也先说 146，照原版")


func test_pub_menu_notes_waitress_fee() -> void:
	var ctx: FlowContext = context()
	ctx.services.economy.end_pub()
	await FacilityMenuFlow.run(ctx, &"pub", 0)
	var menu: MenuSpec = ui.menus[0]
	var commands: Array = FacilityMenuFlow.COMMANDS[&"pub"]
	var waitress: MenuOption = menu.options[commands.find(&"waitress")]
	assert_eq(waitress.note.id, &"ui:pub.waitress_price")
	assert_eq(waitress.note.args, [PubWaitressFlow.ENTRY_FEE])
	for option: MenuOption in menu.options:
		if option != waitress:
			assert_null(option.note, "只有女侍入口标价")
