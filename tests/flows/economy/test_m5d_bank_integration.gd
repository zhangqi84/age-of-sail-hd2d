# 需求：REQ-M06-BANK   验收：ACC-M06-BANK
# #221 T3：银行业务与王宫业务在同一局状态上的整合验收（合成夹具）。
extends GutTest

var _input: ScriptedInteraction


func _context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.persons[0].nation_id = 0
	state.port_locations[0].nation_id = 0
	state.party.item_ids = [-1, 0, -1, 1, -1]
	state.hero_fame[0].trade = 1000
	state.hero_fame[0].piracy = 1000
	state.hero_fame[0].adventure = 1000
	var events: EventBus = EventBus.new()
	_input = ScriptedInteraction.new(answers, fail_test)
	return FlowContext.new(state, data, _input, events, Services.for_state(state, data, events))


func _message(offset: String) -> Dictionary:
	return {"expect": "show_text:dos-zh:MESSAGE.DAT:byte:" + offset}


func _seeds(ctx: FlowContext) -> Array[int]:
	return [ctx.rng.main.seed_state, ctx.rng.story.seed_state, ctx.rng.ext.seed_state]


## ACC-M06-BANK-C31
## 同一局内先做银行存款、再进王宫势力窗口（选择势力后返回、再取消离开）：
## 现金与银行编码只由存款改变，王宫查看不动现金、银行、持有物、日历与三随机源；
## 存款经 EconomyCommands，势力窗口经 PalaceGrantFlow，两条入口互不串写。
func test_bank_command_then_palace_power_window_only_changes_bank_fields() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "show_text:ui:bank.message"},
			{"expect": "input_number:ui:facility.say.bank.deposit_ask", "choose": 3000},
			{"expect": "show_text:ui:facility.say.bank.deposited"},
			_message("0000315B"),
			{"expect": "palace.grant", "choose": 0},
			{"expect": "palace.power", "choose": 3},
			{"expect": "show_text:ui:world.join2"},
			{"expect": "palace.power", "cancelled": true},
			{"expect": "show_text:dos-zh:MESSAGE.DAT:byte:00003183"},
			{"expect": "palace.grant", "cancelled": true},
		]
	)
	for port: PortState in ctx.state.ports:
		port.geography_id = 7
	var player: PlayerState = ctx.state.player
	player.money = 5000
	player.bank_hundreds = 0
	player.bank_remainder = 0
	var calendar: Dictionary = ctx.state.calendar.to_dict()
	var bag: Array[int] = ctx.state.party.item_ids.duplicate()
	var seeds: Array[int] = _seeds(ctx)
	var deposit: FlowResult = await EconomyCommands.run(ctx, &"bank", &"deposit", 0)
	assert_ne(deposit.kind, FlowResult.Kind.CANCELLED)
	assert_eq(player.money, 2000)
	assert_eq(player.bank_hundreds, 30)
	assert_eq(player.bank_remainder, 0)
	assert_eq(_seeds(ctx), seeds, "银行命令不抽随机")
	var after_bank: Dictionary = player.to_dict()
	await PalaceGrantFlow.run(ctx, 0)
	assert_eq(player.to_dict(), after_bank, "王宫势力窗口不改现金与银行字段")
	assert_eq(ctx.state.party.item_ids, bag)
	assert_eq(ctx.state.calendar.to_dict(), calendar, "两条入口都不推进日历")
	assert_eq(_seeds(ctx), seeds, "零等待单位下三随机源不变")
	assert_eq(_input.remaining(), 0)
