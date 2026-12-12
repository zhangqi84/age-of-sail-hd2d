# 需求：REQ-M06-TRADE   验收：ACC-M06-TRADE、ACC-X-STAGED-CANCEL、ACC-X-WIDTH
extends GutTest


class ReplaceOwnerInput:
	extends ScriptedInteraction
	var ctx: FlowContext
	var stage: String

	func swap_owner() -> void:
		var replacement: GameState = GameState.from_dict(ctx.data.initial_state())
		replacement.player.money = 77777
		ctx.state = replacement
		ctx.services = Services.for_state(replacement, ctx.data, ctx.events)

	func input_number(_prompt: TextRef, _minimum: int, _maximum: int) -> Choice:
		if stage == "input":
			swap_owner()
		return Choice.answer(1000)

	func show_text(_ref: TextRef) -> Choice:
		if stage == "message":
			swap_owner()
		return Choice.answer(0)


class RejectInvestmentWorld:
	extends WorldService
	var rejected: int = 0
	var request: Vector2i = Vector2i(-1, -1)

	func commit_investment(port_id: int, controller: int) -> bool:
		rejected += 1
		request = Vector2i(port_id, controller)
		return false


var _input: ScriptedInteraction


func _context(answers: Array[Dictionary] = []) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	for nation: NationState in state.nations:
		nation.capital_port_id = nation.id + 1
	state.persons[0].nation_id = 0
	state.ports[0].commerce = 100
	state.ports[0].industry = 300
	state.ports[0].support = [70, 30, 0, 0, 0, 0]
	state.ports[0].specialty_goods_id = -1
	state.port_locations[0].nation_id = 1
	state.port_locations[0].known = true
	state.hero_fame[0].trade = 49950
	state.hero_fame[0].relations = [198, 3, 100, 100, 100, 100]
	state.rng.main.set_trace(true)
	_input = ScriptedInteraction.new(answers, fail_test)
	var events: EventBus = EventBus.new()
	var services: Services = Services.for_state(state, data, events)
	# RC-151：补给定价港在存档里，夹具当作已进港 0。
	services.economy.begin_harbor_supply(0)
	return FlowContext.new(state, data, _input, events, services)


## ACC-M06-TRADE-C35
func test_commerce_investment_limit_and_no_partial_rejection() -> void:
	var ctx: FlowContext = _context()
	var economy: EconomyService = ctx.services.economy
	assert_eq(_limit(economy), 10000)
	ctx.state.ports[0].commerce_investment = 49950
	assert_eq(_limit(economy), 50)
	assert_false(_invest(economy, 51))
	assert_eq(ctx.state.player.money, 10000)
	assert_eq(ctx.state.ports[0].commerce_investment, 49950)
	ctx.state.nations[0].capital_port_id = 0
	assert_eq(_limit(economy), 0)
	assert_false(_invest(economy, 1))
	ctx.state.nations[0].capital_port_id = 1
	ctx.state.ports[0].commerce_investment = 0
	ctx.state.player.money = 0
	assert_eq(_limit(economy), 0)


## ACC-M06-TRADE-C36
func test_investment_commits_control_reward_relations_and_order() -> void:
	for industrial: bool in [false, true]:
		var ctx: FlowContext = _context()
		var balances: Array[int] = []
		var record: Callable = func(event: GameEvent) -> void:
			if event.type == &"world.port_owner_changed":
				balances.append(ctx.state.player.money)
		ctx.events.emitted.connect(record)
		var accepted: bool
		if industrial:
			accepted = ctx.services.economy.invest_industry(0, 3000)
		else:
			accepted = ctx.services.economy.call("invest_commerce", 0, 1000)
		assert_true(accepted)
		assert_eq(ctx.state.port_locations[0].nation_id, 0)
		assert_true(ctx.state.port_locations[0].known)
		assert_eq(ctx.state.hero_fame[0].trade, 50000)
		assert_eq(ctx.state.hero_fame[0].relations.slice(0, 2), [200, 0])
		assert_eq(balances, [10000] if industrial else [9000])
		assert_eq(ctx.state.rng.main.trace().size(), 0)
		ctx.events.emitted.disconnect(record)


## ACC-M06-TRADE-C37
func test_market_invest_cancel_zero_and_positive_message() -> void:
	for amount: int in [0, 499, 500, 10000]:
		var code: String = (
			"dos-zh:MESSAGE.DAT:byte:00000907" if amount == 0 else "ui:market.invest_done"
		)
		var answers: Array[Dictionary] = [
			{"expect": "input_number:ui:market.invest_prompt", "choose": amount},
			{"expect": "show_text:" + code},
		]
		if amount >= 500:
			# 夹具支持度 70，商业 100：投 500 起本国过 75，B3 追加同盟港提示。
			answers.append({"expect": "show_text:ui:market.invest_ally"})
		var ctx: FlowContext = _context(answers)
		var result: FlowResult = await ctx.services.economy.run_facility_command(
			ctx, &"market", &"invest", 0
		)
		assert_eq(result.kind, FlowResult.Kind.CANCELLED if amount == 0 else FlowResult.Kind.OK)
		assert_eq(ctx.state.player.money, 10000 - amount)
		assert_eq(ctx.state.ports[0].commerce_investment, amount)
		assert_eq(_input.remaining(), 0)
		assert_eq(ctx.state.rng.main.trace().size(), 0)
		# A3 船-15：原版问句由店主在对白框说（紧凑卡），卡上细线下“本港累计投资”进度行。
		assert_eq(_input.appended[0].id, MarketInvestFlow.PROMPT)
		var progress: Array = _input.number_rows[0][0]
		var total: TextRef = progress[1]
		assert_eq(total.id, &"ui:market.invest_total")
		var pair: Vector2i = progress[2]
		assert_eq(pair, Vector2i(0, EconomyService.INVEST_LIMIT), "进度行带（已投, 上限）")


## RC-223：问句写单位与本港现状；回话下写这次投资和累计，原版回话按金额分档不变。
func test_invest_prompt_and_result_text() -> void:
	var text: TextService = TextService.load_from("res://content/text")
	var asked: String = text.format(MarketInvestFlow.prompt("industry", 770)).text
	assert_true(_plain(asked).ends_with("\n本港工业 770，金额单位：金币"), asked)
	var reply: TextRef = TextRef.ui("common.yes")
	var shown: String = text.format(MarketInvestFlow.done(reply, 1, 1001)).text
	assert_true(_plain(shown).ends_with("\n已投资 1 金币，本港累计 1,001 / 50,000。"), shown)


func _plain(value: String) -> String:
	return value.replace(String.chr(0x2060), "").replace(String.chr(0xA0), " ")


## ACC-M06-TRADE-C43
func test_market_rate_lists_unsold_goods_without_writing_state() -> void:
	var ctx: FlowContext = _context()
	var before: Dictionary = ctx.state.to_dict()
	var rows: Array = ctx.services.economy.call("market_rate_rows", 0, 0)
	assert_eq(rows.size(), 46)
	assert_eq(_price(rows, 0, "asking"), 120)
	assert_eq(_price(rows, 0, "paying"), 100)
	assert_eq(_price(rows, 1, "asking"), -1)
	assert_eq(_price(rows, 1, "paying"), 100)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(ctx.state.rng.main.trace().size(), 0)


func _limit(economy: EconomyService) -> int:
	var result: int = economy.call("commerce_invest_limit", 0)
	return result


func _invest(economy: EconomyService, amount: int) -> bool:
	var result: bool = economy.call("invest_commerce", 0, amount)
	return result


func _price(rows: Array, index: int, field: String) -> int:
	var row: Dictionary = rows[index]
	var result: int = row[field]
	return result


## ACC-M06-TRADE-C38
func test_cancelled_investment_and_refusal_never_commit() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "input_number:ui:market.invest_prompt", "choose": 1000, "cancelled": true},
			{"expect": "show_text:dos-zh:MESSAGE.DAT:byte:00000907"},
		]
	)
	var before: Dictionary = ctx.state.to_dict()
	await ctx.services.economy.run_facility_command(ctx, &"market", &"invest", 0)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(_input.remaining(), 0)
	# 中文2A2B6：首都MESSAGE2，已投资满50000 MESSAGE7，都不进输入。
	ctx = _context([{"expect": "show_text:dos-zh:MESSAGE.DAT:byte:00000822"}])
	ctx.state.nations[0].capital_port_id = 0
	before = ctx.state.to_dict()
	await ctx.services.economy.run_facility_command(ctx, &"market", &"invest", 0)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(_input.remaining(), 0)
	ctx = _context([{"expect": "show_text:dos-zh:MESSAGE.DAT:byte:0000086F"}])
	ctx.state.ports[0].commerce_investment = 50000
	before = ctx.state.to_dict()
	await ctx.services.economy.run_facility_command(ctx, &"market", &"invest", 0)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(_input.remaining(), 0)
	# 无钱仍提示MESSAGE8，上限0只能输入0，回MESSAGE13。
	ctx = _context(
		[
			{"expect": "input_number:ui:market.invest_prompt", "choose": 0},
			{"expect": "show_text:dos-zh:MESSAGE.DAT:byte:00000907"},
		]
	)
	ctx.state.player.money = 0
	before = ctx.state.to_dict()
	await ctx.services.economy.run_facility_command(ctx, &"market", &"invest", 0)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(_input.remaining(), 0)


## ACC-M06-TRADE-C43
func test_market_rate_draws_eight_per_screen_then_returns_to_category_without_extra_wait() -> void:
	# 合成46项同类：原版一屏两栏 4 行画完整类；扩展数目超过 8 种按屏分页，不被截断。
	# RC-208：末屏追加到对话区（C8 不等键），回类别列表时留着显示；菜单标题固定为“查看商品行情”。
	var answers: Array[Dictionary] = [{"expect": "market.rate", "choose": 0}]
	for page: int in 5:
		answers.append({"expect": "show_text:ui:market.rate.table"})
	answers.append({"expect": "market.rate", "cancelled": true})
	var ctx: FlowContext = _context(answers)
	var before: Dictionary = ctx.state.to_dict()
	var result: FlowResult = await ctx.services.economy.run_facility_command(
		ctx, &"market", &"rate", 0
	)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(_input.menus.size(), 2)
	assert_eq(_input.menus[0].options.size(), 10)
	assert_eq(_input.menus[1].title.id, &"ui:menu.market.rate", "菜单标题不再承载行情表")
	assert_eq(_input.appended.size(), 1, "末屏追加到对话区")
	assert_eq(_input.appended[0].id, &"ui:market.rate.table")
	var label: TextRef = _input.menus[0].options[0].label
	assert_eq(label.id, &"ui:market.category_name", "类别列表只列类别名")
	var said: TextRef = _input.appended[0].args[0]
	assert_eq(said.id, MarketRateFlow.MESSAGE_151)
	assert_eq(_input.remaining(), 0)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(ctx.state.rng.main.trace().size(), 0)


## ACC-M06-TRADE-C36
func test_existing_home_control_gives_no_second_capture_reward() -> void:
	var ctx: FlowContext = _context()
	ctx.state.port_locations[0].nation_id = 0
	ctx.services.economy.call("invest_commerce", 0, 1000)
	assert_eq(ctx.state.hero_fame[0].trade, 49950)
	assert_eq(ctx.state.hero_fame[0].relations.slice(0, 2), [198, 3])


## ACC-M06-TRADE-C39
func test_industry_wait_owner_replacement_never_commits_stale_input() -> void:
	for stage: String in ["input", "message"]:
		var ctx: FlowContext = _context()
		var original: GameState = ctx.state
		var input: ReplaceOwnerInput = ReplaceOwnerInput.new([], fail_test)
		input.ctx = ctx
		input.stage = stage
		ctx.ui = UiPort.new(input, ctx.rng)
		var result: FlowResult = await ShipyardInvestFlow.run(ctx, 0)
		assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
		assert_eq(ctx.state.player.money, 77777)
		assert_eq(original.player.money, 10000 if stage == "input" else 9000)
		assert_eq(original.ports[0].industry_investment, 0 if stage == "input" else 1000)
		input.ctx = null


## ACC-M06-TRADE-C38
func test_rejected_world_investment_commit_is_diagnosed() -> void:
	var ctx: FlowContext = _context()
	ctx.state.ports[0].support = [0, 75, 25, 0, 0, 0]
	var world: RejectInvestmentWorld = RejectInvestmentWorld.new(ctx.state, ctx.data, ctx.events)
	ctx.services.world = world
	ctx.services.economy.bind_investment_writer(world)
	Diagnostics.clear()
	assert_true(ctx.services.economy.invest_commerce(0, 500))
	assert_eq(world.rejected, 1)
	assert_eq(world.request, Vector2i(0, 6))
	var diagnosed: bool = false
	for entry: Dictionary in Diagnostics.history():
		if entry["code"] == &"investment.world_commit_rejected":
			diagnosed = true
	assert_true(diagnosed)


## ACC-M06-TRADE-C39
func test_commerce_wait_owner_replacement_preserves_committed_state() -> void:
	for stage: String in ["input", "message"]:
		var ctx: FlowContext = _context()
		var original: GameState = ctx.state
		var input: ReplaceOwnerInput = ReplaceOwnerInput.new([], fail_test)
		input.ctx = ctx
		input.stage = stage
		ctx.ui = UiPort.new(input, ctx.rng)
		var result: FlowResult = await MarketInvestFlow.run(ctx, 0)
		assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
		assert_eq(ctx.state.player.money, 77777)
		assert_eq(original.player.money, 10000 if stage == "input" else 9000)
		assert_eq(original.ports[0].commerce_investment, 0 if stage == "input" else 1000)
		input.ctx = null


## B3 现代化改动（DEC-MODERNIZE）：投资让本港改由主角本国控制时，原版回话后追加“成了同盟港”。
func test_commerce_investment_that_wins_control_adds_ally_hint() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "input_number:ui:market.invest_prompt", "choose": 1000},
			{"expect": "show_text:ui:market.invest_done"},
			{"expect": "show_text:ui:market.invest_ally"}
		]
	)
	var result: FlowResult = await MarketInvestFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.port_locations[0].nation_id, 0, "支持度 80 过 75，改由本国控制")
	assert_eq(_input.remaining(), 0)
	var hint: TextRef = _input.texts[-1]
	var name: TextRef = hint.args[0]
	assert_eq(name.id, StringName(ctx.state.port_locations[0].name_text_id))


func test_investment_without_control_change_has_no_ally_hint() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "input_number:ui:market.invest_prompt", "choose": 100},
			{"expect": "show_text:ui:market.invest_done"}
		]
	)
	await MarketInvestFlow.run(ctx, 0)
	assert_ne(ctx.state.port_locations[0].nation_id, 0, "本国没过 75，不算同盟港")
	assert_eq(_input.remaining(), 0)
	ctx = _context(
		[
			{"expect": "input_number:ui:market.invest_prompt", "choose": 1000},
			{"expect": "show_text:ui:market.invest_done"}
		]
	)
	ctx.state.port_locations[0].nation_id = 0
	await MarketInvestFlow.run(ctx, 0)
	assert_eq(_input.remaining(), 0, "本来就是本国港，不再提示")
