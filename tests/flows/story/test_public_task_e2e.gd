# 需求：REQ-M09-TASKS   验收：ACC-M09-TASKS
# RC-317（审计 STORY-25）：12 种公共委托从接下到回报的端到端链（需 NEWKOUKAI2_DATA，真实转换的 SNR0）。
# 每种委托只用一个状态从头走到尾，中途存档读档一次；随机用真实随机流，目的港、货物、数量都从接下后的变量读。
# 商会类（1～5）从商会挑委托开始；王宫类（6～12）从商会给出王宫委托种类（flag_16、v30）开始，经王宫谒见接旨。
# 秘宝搜索（11）要真实埋宝数据，整条链（谒见→商会线索→买图→取水换宝→交宝）在 test_treasure_chain.gd。分支级细节见 test_story_task_modes.gd。
extends GutTest

const HOME: int = 7
const GUILD: int = 5
const DEBT_PORT: int = 13
const CAPITAL: int = 20
const RANK: int = 3

var ui: FacilityInteraction
var _service: StoryService
var _data: GameData


func before_all() -> void:
	var root: String = OS.get_environment("NEWKOUKAI2_DATA")
	if not root.is_empty():
		_service = StoryCatalog.load_from(root, GameData.load_from(root))


func after_all() -> void:
	_service = null
	_data = null


func _ready_service() -> bool:
	if _service == null:
		pending("本机转换内容未配置")
		return false
	return true


func _ctx(state: GameState = null) -> FlowContext:
	var fresh: bool = state == null
	if fresh:
		_data = GameData.load_from(SyntheticData.write_package())
		state = GameState.from_dict(_data.initial_state())
	var events: EventBus = EventBus.new()
	ui = FacilityInteraction.new()
	var ctx: FlowContext = FlowContext.new(
		state, _data, ui, events, Services.for_state(state, _data, events, _service)
	)
	_service.bind_state(state)
	if not fresh:
		return ctx
	# 个人 bank 关闭，只跑公共委托脚本。
	state.settings.enabled_option_6 = false
	state.calendar.year_offset = 1
	state.calendar.month = 1
	state.calendar.day = 1
	state.player.money = 100000
	state.player_fleet().home_port_id = HOME
	for port: PortState in state.ports:
		port.trade_region_id = 0
	var hero: Person = state.person(0)
	hero.nation_id = 0
	hero.luck = 100
	var fame: HeroFame = state.hero_fame[0]
	fame.trade = 1234
	fame.piracy = 2345
	fame.adventure = 3456
	fame.rank = RANK
	_cargo(ctx, [-1, -1, -1, -1, -1], [0, 0, 0, 0, 0])
	return ctx


## 存档读档一次，后半程在读回的状态上继续。
func _reload(ctx: FlowContext) -> FlowContext:
	var restored: GameState = GameState.from_dict(ctx.state.to_dict())
	assert_not_null(restored, "委托进行中存档能读回")
	return _ctx(restored)


func _cargo(ctx: FlowContext, goods: Array[int], amounts: Array[int]) -> void:
	var inventory: ShipInventory = ctx.state.inventories[0]
	inventory.cargo_goods_ids = goods.duplicate()
	inventory.cargo_amounts = amounts.duplicate()


func _value(ctx: FlowContext, slot: int) -> int:
	return ctx.state.story.public_values[slot]


func _flag(ctx: FlowContext, index: int) -> bool:
	return StoryVars.new(ctx.state.story, "public").flag("flag_%d" % index)


func _port(ctx: FlowContext, raw: int) -> int:
	var port: int = TaskNativeFlow.original(ctx, "port", raw)
	assert_true(port >= 0, "原版港号 %d 换得到港口" % raw)
	return port


func _town(ctx: FlowContext, port: int, selector: int, answers: Array[int] = []) -> FlowResult:
	for answer: int in answers:
		ui.choices.append(Choice.answer(answer))
	ctx.state.world.current_port_id = port
	var result: FlowResult = await _service.run_building_hooks(ctx, port, selector)
	assert_eq(result.kind, FlowResult.Kind.OK, str(Diagnostics.history().slice(-3)))
	ui.choices.clear()
	return result


## 临时摆一支敌舰队（提督 1 号）做战前、战后钩子；读档前撤掉，提督身份照原样还回去。
func _enemy(ctx: FlowContext, slot: int) -> Dictionary:
	var enemy: Fleet = Fleet.new()
	enemy.uid = 5000
	enemy.slot = slot
	enemy.admiral_id = 1
	ctx.state.fleets.append(enemy)
	var admiral: Person = ctx.state.person(1)
	return {"fleet": enemy, "link": admiral.fleet_link, "uid": admiral.fleet_uid}


func _fight(ctx: FlowContext, saved: Dictionary) -> void:
	var enemy: Fleet = saved["fleet"]
	var admiral: Person = ctx.state.person(1)
	admiral.fleet_link = Person.FleetLink.FLEET
	admiral.fleet_uid = enemy.uid
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = ctx.state.player_fleet().uid
	setup.defender_fleet_uid = enemy.uid
	assert_eq((await _service.run_pre_battle_hooks(ctx, setup)).kind, FlowResult.Kind.OK)
	assert_true(_flag(ctx, 3), "战前认出委托目标舰队")
	# 击溃：提督离舰（战后 raw_fleet_index 为 FF），胜负码 8。
	admiral.fleet_link = Person.FleetLink.NONE
	admiral.fleet_uid = -1
	ctx.state.story.public_values[60] = 1
	var won: FlowResult = await _service.run_post_battle_hooks(ctx, BattleOutcome.make(8))
	assert_eq(won.kind, FlowResult.Kind.OK)


func _clear_enemy(ctx: FlowContext, saved: Dictionary) -> void:
	var enemy: Fleet = saved["fleet"]
	ctx.state.fleets.erase(enemy)
	var admiral: Person = ctx.state.person(1)
	var link: Person.FleetLink = saved["link"]
	var uid: int = saved["uid"]
	admiral.fleet_link = link
	admiral.fleet_uid = uid


func _watch(ctx: FlowContext) -> Array[StringName]:
	var seen: Array[StringName] = []
	ctx.events.emitted.connect(func(event: GameEvent) -> void: seen.append(event.type))
	return seen


## 商会挑委托：三行都写成目标种类，选第 0 行，接下后 public_phase 是种类号（第 mode 章第 0 节）。
func _guild_accept(ctx: FlowContext, mode: int, answers: Array[int]) -> void:
	var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
	for row: int in 3:
		bank.write("v%d" % row, mode - 1)
		bank.write("v%d" % (row + 3), 77)
	bank.write("v23", 0)
	ui.choices.append(Choice.answer(0))
	for answer: int in answers:
		ui.choices.append(Choice.answer(answer))
	ctx.state.world.current_port_id = GUILD
	var result: FlowResult = await _service.run_task_accept(ctx, GUILD)
	ui.choices.clear()
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.story.public_phase, mode, "接下委托进第 %d 章第 0 节" % mode)
	assert_eq(_value(ctx, 6), mode)


## 王宫类：商会按名声给出王宫委托（flag_16），邀请到了（flag_17），回母港王宫谒见接旨。
func _palace_accept(ctx: FlowContext, mode: int) -> void:
	var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
	bank.set_flag("flag_16", true)
	bank.set_flag("flag_17", true)
	bank.write("v30", mode)
	NationDomain.location(ctx.state, HOME).nation_id = 0
	ctx.state.world.current_port_id = HOME
	ui.choices.append(Choice.answer(1))
	var result: FlowResult = await _service.run_palace_tasks(ctx, HOME)
	ui.choices.clear()
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.story.public_phase, mode | (2 << 8), "谒见接旨进第 2 节")


func _report_palace(ctx: FlowContext) -> void:
	var seen: Array[StringName] = _watch(ctx)
	ctx.state.world.current_port_id = HOME
	var result: FlowResult = await _service.run_palace_tasks(ctx, HOME)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.story.public_phase, 0, "交差后公共章复位")
	assert_eq(ctx.state.hero_fame[0].rank, RANK + 1, "王宫委托交差爵位 +1")
	assert_true(seen.has(&"story.task_completed"))


func test_mode01_transport_guild_to_origin_to_destination_and_back() -> void:
	if not _ready_service():
		return
	var ctx: FlowContext = _ctx()
	await _guild_accept(ctx, 1, [1])
	var origin: int = _port(ctx, _value(ctx, 16))
	var target: int = _port(ctx, _value(ctx, 17))
	# 合成数据只有 0 号交易区有行情：报价的商品与数量抽签照分支用例固定成 [0, 3]，之后换回真实随机流。
	var story_rng: GameRng = ctx.rng.story
	ctx.rng.story = TestSequenceRng.new([0, 3])
	await _town(ctx, origin, 0, [1])
	ctx.rng.story = story_rng
	assert_eq(ctx.state.story.public_phase, 0x0101, "起点交易所装货后进第 1 节")
	var goods: int = _value(ctx, 18)
	var amount: int = _value(ctx, 19)
	assert_true(ctx.state.inventories[0].cargo_goods_ids.has(goods), "装上委托货物")
	ctx = _reload(ctx)
	await _town(ctx, target, 0)
	assert_true(_flag(ctx, 0), "目的港交齐 %d 份" % amount)
	var cash: int = ctx.state.player.money
	var seen: Array[StringName] = _watch(ctx)
	await _town(ctx, origin, 0)
	assert_eq(ctx.state.player.money, cash + _value(ctx, 21))
	assert_eq(ctx.state.story.public_phase, 0)
	assert_true(seen.has(&"story.task_completed"))


func test_mode02_purchase_guild_to_order_buy_and_deliver() -> void:
	if not _ready_service():
		return
	var ctx: FlowContext = _ctx()
	await _guild_accept(ctx, 2, [1])
	var market: int = _port(ctx, _value(ctx, 16))
	await _town(ctx, market, 0, [1])
	assert_eq(ctx.state.story.public_phase, 0x0102, "交易所接单进第 1 节")
	ctx = _reload(ctx)
	_cargo(ctx, [_value(ctx, 18), -1, -1, -1, -1], [_value(ctx, 19), 0, 0, 0, 0])
	var cash: int = ctx.state.player.money
	var reward: int = _value(ctx, 21)
	var seen: Array[StringName] = _watch(ctx)
	await _town(ctx, market, 0)
	assert_eq(ctx.state.player.money, cash + reward)
	assert_eq(ctx.state.story.public_phase, 0)
	assert_true(seen.has(&"story.task_completed"))


func test_mode03_letter_guild_to_destination_and_back() -> void:
	if not _ready_service():
		return
	var ctx: FlowContext = _ctx()
	await _guild_accept(ctx, 3, [1])
	var home: int = _port(ctx, _value(ctx, 16))
	var target: int = _port(ctx, _value(ctx, 17))
	assert_eq(home, GUILD, "送信从接委托港出发")
	await _town(ctx, target, 6)
	assert_true(_flag(ctx, 1), "期限内送达")
	ctx = _reload(ctx)
	var cash: int = ctx.state.player.money
	var trade: int = ctx.state.hero_fame[0].trade
	var seen: Array[StringName] = _watch(ctx)
	await _town(ctx, home, 6)
	assert_eq(ctx.state.player.money, cash + _value(ctx, 21))
	assert_eq(ctx.state.hero_fame[0].trade, trade + _value(ctx, 22))
	assert_eq(ctx.state.story.public_phase, 0)
	assert_true(seen.has(&"story.task_completed"))


func test_mode04_pirates_guild_to_battles_and_back() -> void:
	if not _ready_service():
		return
	var ctx: FlowContext = _ctx()
	await _guild_accept(ctx, 4, [1])
	var pirates: int = _value(ctx, 19)
	assert_gt(pirates, 0)
	var saved: Dictionary = _enemy(ctx, _value(ctx, 18) * 10 + 1)
	for fight: int in pirates:
		await _fight(ctx, saved)
	_clear_enemy(ctx, saved)
	assert_eq(_value(ctx, 19), 0, "海盗都打完")
	ctx = _reload(ctx)
	var cash: int = ctx.state.player.money
	var piracy: int = ctx.state.hero_fame[0].piracy
	await _town(ctx, _port(ctx, _value(ctx, 16)), 6)
	assert_eq(ctx.state.player.money, cash + _value(ctx, 21))
	assert_eq(ctx.state.hero_fame[0].piracy, piracy + _value(ctx, 22))
	assert_eq(ctx.state.story.public_phase, 0)


func test_mode05_debt_guild_to_bank_debtor_and_back() -> void:
	if not _ready_service():
		return
	var ctx: FlowContext = _ctx()
	# 合成数据的 79..119 号人物默认不在港，原版银行抽欠债人会一直重抽；两个半区各放一半。
	for raw: int in range(79, 120):
		ctx.state.person(raw).port_id = 3 if raw % 2 == 0 else 50
	await _guild_accept(ctx, 5, [1])
	var bank_port: int = _port(ctx, DEBT_PORT)
	await _town(ctx, bank_port, 8, [1])
	assert_eq(ctx.state.story.public_phase, 0x0105, "13 号港银行接手进第 1 节")
	var debtor: int = TaskNativeFlow.original(ctx, "person", _value(ctx, 17))
	assert_true(TaskNativeFlow.matches(ctx, debtor), "欠债人就是 v17")
	ctx = _reload(ctx)
	var collected: FlowResult = await TaskNativeFlow.action(ctx, debtor)
	assert_eq(collected.kind, FlowResult.Kind.OK)
	assert_eq(_value(ctx, 18), 0, "运气 100 不会跑掉，收回欠款")
	var cash: int = ctx.state.player.money
	var seen: Array[StringName] = _watch(ctx)
	await _town(ctx, bank_port, 8)
	assert_eq(ctx.state.story.public_phase, 0)
	assert_lt(ctx.state.player.money, cash, "交回本金后再领报酬，现金净减")
	assert_true(seen.has(&"story.task_completed"))


func test_mode06_royal_goods_audience_to_delivery() -> void:
	if not _ready_service():
		return
	var ctx: FlowContext = _ctx()
	await _palace_accept(ctx, 6)
	ctx = _reload(ctx)
	_cargo(ctx, [_value(ctx, 18), -1, -1, -1, -1], [_value(ctx, 19), 0, 0, 0, 0])
	await _report_palace(ctx)


func test_mode07_letter_audience_to_capital_and_back() -> void:
	if not _ready_service():
		return
	await _diplomacy(7)


func test_mode08_treaty_audience_to_capital_and_back() -> void:
	if not _ready_service():
		return
	await _diplomacy(8)


func _diplomacy(mode: int) -> void:
	var ctx: FlowContext = _ctx()
	for nation: NationState in ctx.state.nations:
		if nation.id != 0:
			nation.capital_port_id = CAPITAL
	await _palace_accept(ctx, mode)
	var capital: int = ctx.state.nations[_value(ctx, 18)].capital_port_id
	ctx.state.world.current_port_id = capital
	assert_eq((await _service.run_palace_tasks(ctx, capital)).kind, FlowResult.Kind.OK)
	assert_true(_flag(ctx, 1), "到对方首都王宫递交")
	ctx = _reload(ctx)
	await _report_palace(ctx)


func test_mode09_alliance_audience_to_investments_and_report() -> void:
	if not _ready_service():
		return
	var ctx: FlowContext = _ctx()
	# 接旨时本国港 3 个、他国港够多：目标 v19 = 3 + 2（v23 = 0）。
	for location: PortLocation in ctx.state.port_locations:
		location.nation_id = 0 if location.id < 3 else 1
	await _palace_accept(ctx, 9)
	var target: int = _value(ctx, 19)
	assert_gt(target, 0)
	ctx = _reload(ctx)
	# 投资把港口拉成本国同盟港：交差时数 0～99 号港里国籍等于主角国籍的港。
	for location: PortLocation in ctx.state.port_locations:
		if location.id < target:
			location.nation_id = 0
	await _report_palace(ctx)


func test_mode10_discoveries_audience_to_reports() -> void:
	if not _ready_service():
		return
	var ctx: FlowContext = _ctx()
	await _palace_accept(ctx, 10)
	assert_gt(_value(ctx, 19), 0)
	ctx = _reload(ctx)
	# 发现并逐个报告：每回一次王宫报告第一个已发现未报告的地点，按难度扣减 v19，够数才交差。
	for row: Dictionary in ctx.data.rows_for_test(&"discoveries"):
		row["difficulty"] = 20
	for site: DiscoveryState in ctx.state.discoveries:
		site.discovered = true
		site.reported = false
		site.excluded = false
	var visits: int = 0
	while _value(ctx, 19) > 20 and visits < ctx.state.discoveries.size():
		ctx.state.world.current_port_id = HOME
		assert_eq((await _service.run_palace_tasks(ctx, HOME)).kind, FlowResult.Kind.OK)
		visits += 1
	assert_gt(visits, 0, "点数要分几次报告")
	await _report_palace(ctx)


func test_mode12_enemy_fleet_audience_to_battle_and_report() -> void:
	if not _ready_service():
		return
	var ctx: FlowContext = _ctx()
	ctx.state.nations[0].target_nation = 2
	await _palace_accept(ctx, 12)
	assert_eq(_value(ctx, 18), 2)
	var saved: Dictionary = _enemy(ctx, 25)
	await _fight(ctx, saved)
	_clear_enemy(ctx, saved)
	assert_true(_flag(ctx, 2), "击溃敌国舰队")
	ctx = _reload(ctx)
	await _report_palace(ctx)
