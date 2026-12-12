# 需求：REQ-M09-TASKS   验收：ACC-M09-TASKS
# M3-F：用真实转换的 SNR0 逐模式执行 47 条既有有序分支（需 NEWKOUKAI2_DATA）。
# 分支节点取自 tests/oracles/story/tasks.json（来源 dos-v1/families/tasks/contracts.json、
# ordered-branches.json）；奖惩期望按 tasks/arithmetic.json 的整数式独立手算。
extends GutTest

const TODAY: int = 391  # (1*12+1)*30+1：year_offset=1、month=1、day=1。
const HOME: int = 7
const TRADE: int = 1234
const PIRACY: int = 2345
const ADVENTURE: int = 3456
const RANK: int = 3

var _service: StoryService
var _branches: Dictionary = {}


func before_all() -> void:
	var root: String = OS.get_environment("NEWKOUKAI2_DATA")
	if not root.is_empty():
		_service = StoryCatalog.load_from(root, GameData.load_from(root))
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/story/tasks.json")
	)
	for mode: Dictionary in oracle["modes"]:
		for branch: Dictionary in mode["branches"]:
			_branches[branch["id"]] = branch["nodes"]


func after_all() -> void:
	_service = null


## arithmetic.json penalty80/90 与王宫拒绝 all3/2 的独立整数式。
static func percent(old: int, factor: int) -> int:
	return ((old / 10) * factor / 10) * 10


func _ready_service() -> bool:
	if _service == null:
		pending("本机转换内容未配置")
		return false
	return true


func _package(price: int) -> String:
	var directory: String = SyntheticData.write_package()
	if price <= 0:
		return directory
	var relative: String = "tables/trade_regions.json"
	var path: String = directory.path_join(relative)
	var document: Dictionary = JSON.parse_string(PackFiles.read_text(path))
	for row: Dictionary in document["entries"]:
		for sale: Dictionary in row["sell_prices"]:
			sale["price"] = price
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(document))
	file.close()
	var manifest_path: String = directory.path_join("manifest.json")
	var manifest: Dictionary = JSON.parse_string(PackFiles.read_text(manifest_path))
	for entry: Dictionary in manifest["files"]:
		if entry["path"] == relative:
			entry["sha256"] = PackFiles.sha256(path)
	file = FileAccess.open(manifest_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest))
	file.close()
	return directory


func _ctx(
	phase: int,
	values: Dictionary,
	flags: Array[int] = [],
	confirms: Array[int] = [],
	rolls: Array[int] = [],
	price: int = 0
) -> FlowContext:
	var data: GameData = GameData.load_from(_package(price))
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var ui: FacilityInteraction = FacilityInteraction.new()
	for answer: int in confirms:
		ui.choices.append(Choice.answer(answer))
	var ctx: FlowContext = FlowContext.new(
		state, data, ui, events, Services.for_state(state, data, events, _service)
	)
	_service.bind_state(state)
	# 个人 bank 关闭，隔离公共任务脚本；E28 bit40 只拒绝个人入口。
	state.settings.enabled_option_6 = false
	state.calendar.year_offset = 1
	state.calendar.month = 1
	state.calendar.day = 1
	state.player.money = 100000
	state.player_fleet().home_port_id = HOME
	for port: PortState in state.ports:
		port.trade_region_id = 0
	state.person(0).nation_id = 0
	var fame: HeroFame = state.hero_fame[0]
	fame.trade = TRADE
	fame.piracy = PIRACY
	fame.adventure = ADVENTURE
	fame.rank = RANK
	state.story.public_phase = phase
	for slot: int in values:
		state.story.public_values[slot] = values[slot]
	var bank: StoryVars = StoryVars.new(state.story, "public")
	for index: int in flags:
		bank.set_flag("flag_%d" % index, true)
	if not rolls.is_empty():
		ctx.rng.story = TestSequenceRng.new(rolls)
	_cargo(ctx, [-1, -1, -1, -1, -1], [0, 0, 0, 0, 0])
	return ctx


func _cargo(ctx: FlowContext, goods: Array[int], amounts: Array[int]) -> void:
	var inventory: ShipInventory = ctx.state.inventories[0]
	inventory.cargo_goods_ids = goods.duplicate()
	inventory.cargo_amounts = amounts.duplicate()


## 跨事件保留的名称引用（SH-PUB-OWNER）：复用接受分支 0x71C 的真实 D0 视图写入 V32。
func _port_name(ctx: FlowContext, port: int) -> void:
	var nodes: Dictionary = _service.scripts[0]["script"]["nodes"]
	var node: Dictionary = nodes["dos-zh:SNR0.DAT:instruction:0000071C"]
	var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
	var fields: StoryProjection = StoryProjection.new(ctx, bank)
	var view: Dictionary = node["args"]["view"]
	bank.write("v32", fields.bind({"kind": "port", "_id": port}, view))


func _town(ctx: FlowContext, port: int, selector: int) -> FlowResult:
	var result: FlowResult = await TaskDispatch.run(ctx, _service, port, selector, "public")
	var matched: bool = result.data.get("matched", false)
	assert_true(matched, "未匹配任务入口")
	return result


func _flag(ctx: FlowContext, index: int) -> bool:
	return StoryVars.new(ctx.state.story, "public").flag("flag_%d" % index)


func _value(ctx: FlowContext, slot: int) -> int:
	return ctx.state.story.public_values[slot]


func _fame(ctx: FlowContext) -> HeroFame:
	return ctx.state.hero_fame[0]


func _path(result: FlowResult) -> Array:
	var path: Array = result.data.get("path", [])
	assert_eq(
		result.kind, FlowResult.Kind.OK, str(path.slice(-3)) + str(Diagnostics.history().slice(-3))
	)
	return path


func _covers(paths: Array, prefix: String) -> void:
	var seen: Dictionary = {}
	for path: Array in paths:
		for node: String in path:
			seen[node] = true
	var count: int = 0
	for identifier: String in _branches:
		if not identifier.begins_with(prefix):
			continue
		count += 1
		for node: String in _branches[identifier]:
			assert_true(seen.has(node), "%s 缺节点 %s" % [identifier, node])
	assert_gt(count, 0)


func _enemy(ctx: FlowContext, slot: int, admiral_in_fleet: bool) -> BattleSetup:
	var enemy: Fleet = Fleet.new()
	enemy.uid = 5000
	enemy.slot = slot
	enemy.admiral_id = 1
	ctx.state.fleets.append(enemy)
	var admiral: Person = ctx.state.person(1)
	admiral.fleet_link = Person.FleetLink.FLEET if admiral_in_fleet else Person.FleetLink.NONE
	admiral.fleet_uid = 5000 if admiral_in_fleet else -1
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = ctx.state.player_fleet().uid
	setup.defender_fleet_uid = 5000
	return setup


## ACC-M09-TASKS-C06
## ACC-M09-TASKS-C29
func test_mode01_transport_offer_origin_destination_branches() -> void:
	if not _ready_service():
		return
	var paths: Array = []
	var base: Dictionary = {16: 5, 17: 9, 23: 0}
	# 报价接受：五货槽已满他货，E2插入0仍F0推进（原版失败不回滚）。
	var ctx: FlowContext = _ctx(1, base, [], [1], [0, 3])
	_cargo(ctx, [7, 8, 9, 10, 11], [1, 1, 1, 1, 1])
	paths.append(_path(await _town(ctx, 5, 0)))
	assert_eq(ctx.state.story.public_phase, 0x0101)
	assert_eq(ctx.state.inventories[0].cargo_goods_ids, [7, 8, 9, 10, 11] as Array[int])
	assert_eq(ctx.state.inventories[0].cargo_amounts, [1, 1, 1, 1, 1] as Array[int])
	assert_between(_value(ctx, 19), 1, 80)
	assert_eq(_value(ctx, 24), (12 + 1 + 1) * 30 + 1)
	# 报价拒绝：F1，公共章节归零。
	ctx = _ctx(1, base, [], [0], [0, 3])
	paths.append(_path(await _town(ctx, 5, 0)))
	assert_eq(ctx.state.story.public_phase, 0)
	# 起点已交付：现金+V21，贸易名声 u16 回绕后封顶 50000。
	ctx = _ctx(0x0101, {16: 5, 17: 9, 21: 1000, 22: 200}, [0])
	_fame(ctx).trade = 49900
	var cash: int = ctx.state.player.money
	paths.append(_path(await _town(ctx, 5, 0)))
	assert_eq(_fame(ctx).trade, 50000)
	assert_eq(ctx.state.player.money, cash + 1000)
	assert_eq(ctx.state.story.public_phase, 0)
	# 起点未交付：期限内放弃确认 90%；逾期直接结束不罚。
	ctx = _ctx(0x0101, {16: 5, 17: 9, 24: TODAY}, [], [1])
	paths.append(_path(await _town(ctx, 5, 0)))
	assert_eq(_fame(ctx).trade, percent(TRADE, 9))
	ctx = _ctx(0x0101, {16: 5, 17: 9, 24: TODAY - 1})
	paths.append(_path(await _town(ctx, 5, 0)))
	assert_eq(_fame(ctx).trade, TRADE)
	assert_eq(ctx.state.story.public_phase, 0)
	# 目的地：全量交付置B0；部分交付扣减V19；零库存放弃 90%；逾期 80%。
	var deliver: Dictionary = {16: 5, 17: 9, 18: 3, 19: 80, 24: TODAY}
	ctx = _ctx(0x0101, deliver)
	_cargo(ctx, [3, -1, -1, -1, -1], [100, 0, 0, 0, 0])
	paths.append(_path(await _town(ctx, 9, 0)))
	assert_true(_flag(ctx, 0))
	assert_eq(_value(ctx, 10), 100, "首次 E3 为零请求查询")
	assert_eq(ctx.state.inventories[0].cargo_amounts[0], 20)
	assert_eq(ctx.state.story.public_phase, 0x0101)
	ctx = _ctx(0x0101, deliver)
	_cargo(ctx, [3, -1, -1, -1, -1], [30, 0, 0, 0, 0])
	paths.append(_path(await _town(ctx, 9, 0)))
	assert_eq(_value(ctx, 19), 50)
	assert_false(_flag(ctx, 0))
	ctx = _ctx(0x0101, deliver, [], [1])
	paths.append(_path(await _town(ctx, 9, 0)))
	assert_eq(_fame(ctx).trade, percent(TRADE, 9))
	assert_eq(ctx.state.story.public_phase, 0)
	deliver[24] = TODAY - 1
	ctx = _ctx(0x0101, deliver)
	paths.append(_path(await _town(ctx, 9, 0)))
	assert_eq(_fame(ctx).trade, percent(TRADE, 8))
	_covers(paths, "CT-PUB-M01/")


## RC-197（RCW-0153）：商品输送在起点交易所领奖走建筑钩子（PortFlow.visit → run_building_hooks），
## 不经商会的 TaskDispatch；领奖后也要发 story.task_completed，委托完成卡才会入队。
func test_rc197_building_report_emits_task_completed() -> void:
	if not _ready_service():
		return
	var ctx: FlowContext = _ctx(0x0101, {16: 5, 17: 9, 21: 1000, 22: 200}, [0])
	var seen: Array[GameEvent] = []
	ctx.events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type == &"story.task_completed":
				seen.append(event)
	)
	await _service.run_building_hooks(ctx, 5, 0)
	assert_eq(ctx.state.story.public_phase, 0, "起点交付后公共章节归零")
	assert_eq(seen.size(), 1, "建筑里领奖也发委托完成事件")
	if seen.size() == 1:
		var data: Dictionary = seen[0].data
		var task: int = data.get("task", 0)
		var reward: int = data.get("reward", 0)
		var port: int = data.get("port", -1)
		var snapshot: Dictionary = data.get("snapshot", {})
		assert_eq(task, 0x01, "交差前的委托种类")
		assert_eq(reward, 1000, "报酬按交差前后现金差")
		assert_eq(port, 5)
		assert_false(snapshot.is_empty(), "带交差前快照，完成卡读得到目的港与期限")


## RC-197：委托还没完成（目的港部分交付）时，进建筑不发完成事件。
func test_rc197_building_visit_without_completion_emits_nothing() -> void:
	if not _ready_service():
		return
	var ctx: FlowContext = _ctx(0x0101, {16: 5, 17: 9, 18: 3, 19: 80, 24: TODAY})
	_cargo(ctx, [3, -1, -1, -1, -1], [30, 0, 0, 0, 0])
	var seen: Array[StringName] = []
	ctx.events.emitted.connect(func(event: GameEvent) -> void: seen.append(event.type))
	await _service.run_building_hooks(ctx, 9, 0)
	assert_eq(ctx.state.story.public_phase, 0x0101, "部分交付，委托仍在进行")
	assert_false(seen.has(&"story.task_completed"))


## ACC-M09-TASKS-C07
func test_mode02_purchase_offer_expired_delivery_and_refund_branches() -> void:
	if not _ready_service():
		return
	var paths: Array = []
	# 报价：v23=2 时 20000/50=400≥251，V19 封 250 再按百元取整；接受先付预付款再 F0。
	var ctx: FlowContext = _ctx(2, {16: 5, 23: 2}, [], [1], [4], 50)
	ctx.state.ports[5].trade_region_id = 0
	var cash: int = ctx.state.player.money
	paths.append(_path(await _town(ctx, 5, 0)))
	assert_eq(_value(ctx, 19), 250)
	assert_eq(ctx.state.player.money, cash + _value(ctx, 27))
	assert_eq(ctx.state.story.public_phase, 0x0102)
	# 逾期 80%。
	ctx = _ctx(0x0102, {16: 5, 24: TODAY - 1, 27: 3000})
	paths.append(_path(await _town(ctx, 5, 0)))
	assert_eq(_fame(ctx).trade, percent(TRADE, 8))
	# 全量交付：现金与名声；部分交付：扣减剩余。
	var deliver: Dictionary = {16: 5, 18: 3, 19: 80, 21: 5000, 22: 700, 24: TODAY, 27: 3000}
	ctx = _ctx(0x0102, deliver)
	_cargo(ctx, [3, -1, -1, -1, -1], [100, 0, 0, 0, 0])
	cash = ctx.state.player.money
	paths.append(_path(await _town(ctx, 5, 0)))
	assert_eq(ctx.state.player.money, cash + 5000)
	assert_eq(_fame(ctx).trade, TRADE + 700)
	assert_eq(ctx.state.story.public_phase, 0)
	ctx = _ctx(0x0102, deliver)
	_cargo(ctx, [3, -1, -1, -1, -1], [30, 0, 0, 0, 0])
	paths.append(_path(await _town(ctx, 5, 0)))
	assert_eq(_value(ctx, 19), 50)
	assert_eq(ctx.state.story.public_phase, 0x0102)
	# 零库存放弃：90% 并 E7 退还预付款。
	ctx = _ctx(0x0102, deliver, [], [1])
	cash = ctx.state.player.money
	paths.append(_path(await _town(ctx, 5, 0)))
	assert_eq(_fame(ctx).trade, percent(TRADE, 9))
	assert_eq(ctx.state.player.money, cash - 3000)
	_covers(paths, "CT-PUB-M02/")


## ACC-M09-TASKS-C08
func test_mode03_letter_accept_report_late_undelivered_and_deliver_branches() -> void:
	if not _ready_service():
		return
	var paths: Array = []
	# 公会第3节接受：EC 以 V8 播种，再按港口区间选目的地；确认后 V6=3。
	var ctx: FlowContext = _ctx(0x0300, {8: 77, 23: 0}, [], [1], [0, 0, 0, 4])
	paths.append(_path(await _town(ctx, 10, 6)))
	assert_eq(_value(ctx, 6), 3)
	assert_eq(_value(ctx, 16), 10)
	assert_eq(_value(ctx, 17), 15)
	assert_eq([_value(ctx, 20), _value(ctx, 21), _value(ctx, 22)], [1, 700, 50])
	# 回报：按期 B1 全额+名声；迟交 B2 半额无名声。
	var report: Dictionary = {16: 5, 17: 9, 21: 700, 22: 50}
	ctx = _ctx(3, report, [1])
	var cash: int = ctx.state.player.money
	paths.append(_path(await _town(ctx, 5, 6)))
	assert_eq(ctx.state.player.money, cash + 700)
	assert_eq(_fame(ctx).trade, TRADE + 50)
	ctx = _ctx(3, report, [2])
	cash = ctx.state.player.money
	paths.append(_path(await _town(ctx, 5, 6)))
	assert_eq(ctx.state.player.money, cash + 350)
	assert_eq(_fame(ctx).trade, TRADE)
	# 未送达：期限内放弃 90%，逾期 80%。
	report[24] = TODAY
	ctx = _ctx(3, report, [], [1])
	_port_name(ctx, 9)
	paths.append(_path(await _town(ctx, 5, 6)))
	assert_eq(_fame(ctx).trade, percent(TRADE, 9))
	report[24] = TODAY - 1
	ctx = _ctx(3, report)
	paths.append(_path(await _town(ctx, 5, 6)))
	assert_eq(_fame(ctx).trade, percent(TRADE, 8))
	# 送达目的地：首次送达时判期（含当日），之后回程不再重判。
	report[24] = TODAY
	ctx = _ctx(3, report)
	paths.append(_path(await _town(ctx, 9, 6)))
	assert_true(_flag(ctx, 1))
	assert_false(_flag(ctx, 2))
	report[24] = TODAY - 1
	ctx = _ctx(3, report)
	paths.append(_path(await _town(ctx, 9, 6)))
	assert_false(_flag(ctx, 1))
	assert_true(_flag(ctx, 2))
	assert_eq(ctx.state.story.public_phase, 3)
	_covers(paths, "CT-PUB-M03/")


## ACC-M09-TASKS-C09
func test_mode04_escort_accept_battle_flags_complete_and_incomplete_branches() -> void:
	if not _ready_service():
		return
	var paths: Array = []
	# 公会第4节接受：V18=6、V19=V23+1、三档报酬。
	var rewards: Array = [[10000, 300], [20000, 700], [30000, 1500]]
	for level: int in 3:
		var ctx: FlowContext = _ctx(0x0400, {8: 1, 23: level}, [3], [1], [0, 0, 0, 4])
		paths.append(_path(await _town(ctx, 10, 6)))
		assert_eq([_value(ctx, 6), _value(ctx, 18), _value(ctx, 19)], [4, 6, level + 1])
		var reward: Array = rewards[level]
		assert_eq([_value(ctx, 21), _value(ctx, 22)], reward)
		assert_false(_flag(ctx, 3))
	# 战前A1：对手舰队槽/10 等于 V18 才置 B3；槽 70 为边界外。
	for slot: int in [61, 70]:
		var ctx: FlowContext = _ctx(4, {18: 6})
		var result: FlowResult = await _service.run_pre_battle_hooks(ctx, _enemy(ctx, slot, true))
		paths.append(_path(result))
		assert_eq(_flag(ctx, 3), slot == 61)
	# 战后A2：消费 B3，船长 FF 时计数减一；最后一次计入按期限清/置 B2。
	for late: bool in [false, true]:
		var ctx: FlowContext = _ctx(4, {18: 6, 19: 2, 24: TODAY - 1 if late else TODAY}, [3])
		_enemy(ctx, 61, false)
		ctx.state.story.public_values[60] = 1
		var result: FlowResult = await _service.run_post_battle_hooks(ctx, BattleOutcome.make(8))
		paths.append(_path(result))
		assert_eq(_value(ctx, 19), 1)
		assert_false(_flag(ctx, 3))
		assert_eq(_flag(ctx, 2), late)
	# 完成：全额现金+海盗名声；B2 迟交只得半额现金。
	for late: bool in [false, true]:
		var flags: Array[int] = []
		if late:
			flags.append(2)
		var ctx: FlowContext = _ctx(4, {16: 5, 19: 0, 21: 10000, 22: 300}, flags)
		var cash: int = ctx.state.player.money
		paths.append(_path(await _town(ctx, 5, 6)))
		assert_eq(ctx.state.player.money, cash + (5000 if late else 10000))
		assert_eq(_fame(ctx).piracy, PIRACY if late else PIRACY + 300)
		assert_eq(ctx.state.story.public_phase, 0)
	# 未完成：期限内放弃 90%，逾期 80%（海盗名声）。
	for late: bool in [false, true]:
		var answers: Array[int] = []
		if not late:
			answers.append(1)
		var ctx: FlowContext = _ctx(
			4, {16: 5, 19: 1, 24: TODAY - 1 if late else TODAY}, [], answers
		)
		paths.append(_path(await _town(ctx, 5, 6)))
		assert_eq(_fame(ctx).piracy, percent(PIRACY, 8 if late else 9))
	_covers(paths, "CT-PUB-M04/")


## ACC-M09-TASKS-C10
func test_mode05_debt_bank_offer_collection_and_abandon_branches() -> void:
	if not _ready_service():
		return
	var paths: Array = []
	# 银行港13/selector8：R41 选债务人，港口FF或半区不符则重抽。
	var ctx: FlowContext = _ctx(5, {23: 0}, [], [1], [0, 1])
	ctx.state.person(79).port_id = -1
	ctx.state.person(80).port_id = 3
	paths.append(_path(await _town(ctx, 13, 8)))
	var rng: TestSequenceRng = ctx.rng.story
	assert_eq(rng.bounds, [41, 41] as Array[int])
	assert_eq(
		[_value(ctx, 17), _value(ctx, 19), _value(ctx, 21), _value(ctx, 22)], [80, 1, 5000, 150]
	)
	assert_eq(_value(ctx, 18), 255)
	assert_eq(ctx.state.story.public_phase, 0x0105)
	ctx = _ctx(5, {23: 1}, [], [1], [2])
	ctx.state.person(81).port_id = 50
	paths.append(_path(await _town(ctx, 13, 8)))
	assert_eq(
		[_value(ctx, 17), _value(ctx, 19), _value(ctx, 21), _value(ctx, 22)], [81, 2, 20000, 500]
	)
	ctx = _ctx(5, {23: 0}, [], [0], [0])
	ctx.state.person(79).port_id = 3
	paths.append(_path(await _town(ctx, 13, 8)))
	assert_eq(ctx.state.story.public_phase, 0)
	# 已收回：五次 E7 扣本金后按期全额+两名声；迟交半额；现金不足贸易 50%。
	var report: Dictionary = {18: 0, 19: 1, 21: 5000, 22: 150, 24: TODAY}
	ctx = _ctx(0x0105, report)
	ctx.state.player.money = 60000
	paths.append(_path(await _town(ctx, 13, 8)))
	assert_eq(ctx.state.player.money, 15000)
	assert_eq([_fame(ctx).trade, _fame(ctx).piracy], [TRADE + 150, PIRACY + 150])
	report[24] = TODAY - 1
	ctx = _ctx(0x0105, report)
	ctx.state.player.money = 60000
	paths.append(_path(await _town(ctx, 13, 8)))
	assert_eq(ctx.state.player.money, 12500)
	ctx = _ctx(0x0105, report)
	ctx.state.player.money = 49999
	paths.append(_path(await _town(ctx, 13, 8)))
	assert_eq(ctx.state.player.money, 49999)
	assert_eq(_fame(ctx).trade, percent(TRADE, 5))
	# 未收回：继续不推进；放弃两名声 90%；逾期 80%。
	var pending_debt: Dictionary = {18: 255, 19: 1, 24: TODAY}
	ctx = _ctx(0x0105, pending_debt, [], [0])
	paths.append(_path(await _town(ctx, 13, 8)))
	assert_eq(ctx.state.story.public_phase, 0x0105)
	assert_eq(_fame(ctx).trade, TRADE)
	ctx = _ctx(0x0105, pending_debt, [], [1])
	paths.append(_path(await _town(ctx, 13, 8)))
	assert_eq([_fame(ctx).trade, _fame(ctx).piracy], [percent(TRADE, 9), percent(PIRACY, 9)])
	pending_debt[24] = TODAY - 1
	ctx = _ctx(0x0105, pending_debt)
	paths.append(_path(await _town(ctx, 13, 8)))
	assert_eq([_fame(ctx).trade, _fame(ctx).piracy], [percent(TRADE, 8), percent(PIRACY, 8)])
	_covers(paths, "CT-PUB-M05/")


func _halved(ctx: FlowContext) -> void:
	var fame: HeroFame = _fame(ctx)
	assert_eq([fame.trade, fame.piracy, fame.adventure], [TRADE / 2, PIRACY / 2, ADVENTURE / 2])
	assert_eq(ctx.state.story.public_phase, 0)


## ACC-M09-TASKS-C11
func test_mode06_royal_goods_refuse_consume_giveup_and_market_branches() -> void:
	if not _ready_service():
		return
	var paths: Array = []
	# 首次拒绝：三项名声各 /2。
	var ctx: FlowContext = _ctx(0x0106, {23: 0}, [], [0], [0])
	paths.append(_path(await _town(ctx, HOME, 21)))
	_halved(ctx)
	# 交货足量：爵位+1；零库存放弃：三项名声 /2。
	ctx = _ctx(0x0206, {18: 3, 19: 80})
	_cargo(ctx, [3, -1, -1, -1, -1], [100, 0, 0, 0, 0])
	paths.append(_path(await _town(ctx, HOME, 21)))
	assert_eq(_fame(ctx).rank, RANK + 1)
	assert_eq(ctx.state.inventories[0].cargo_amounts[0], 20)
	ctx = _ctx(0x0206, {18: 3, 19: 80}, [], [1])
	paths.append(_path(await _town(ctx, HOME, 21)))
	_halved(ctx)
	# 本港市场：只提示并设 V63，F8 保留阶段。
	ctx = _ctx(0x0206, {18: 3, 19: 80})
	paths.append(_path(await _town(ctx, HOME, 0)))
	assert_eq(_value(ctx, 63), 1)
	assert_eq(ctx.state.story.public_phase, 0x0206)
	_covers(paths, "CT-PUB-M06/")


func _diplomacy(chapter: int, step: int) -> void:
	var paths: Array = []
	# 访问目标首都：B1 置位，双方关系各 +step、上限 100；不是双边矩阵同步。
	var ctx: FlowContext = _ctx(0x0200 | chapter, {18: 2})
	ctx.state.nations[2].capital_port_id = 20
	ctx.state.nations[2].relations[0] = 98
	ctx.state.nations[0].relations[2] = 10
	paths.append(_path(await _town(ctx, 20, 21)))
	assert_true(_flag(ctx, 1))
	assert_eq(ctx.state.nations[2].relations[0], 100)
	assert_eq(ctx.state.nations[0].relations[2], 10 + step)
	# 已访问后回本港：爵位+1、F1。
	ctx = _ctx(0x0200 | chapter, {18: 2}, [1])
	ctx.state.nations[2].capital_port_id = 20
	paths.append(_path(await _town(ctx, HOME, 21)))
	assert_eq(_fame(ctx).rank, RANK + 1)
	assert_eq(ctx.state.story.public_phase, 0)
	_covers(paths, "CT-PUB-M%02d/" % chapter)


## ACC-M09-TASKS-C12
func test_mode07_and_mode08_diplomacy_visit_and_report_branches() -> void:
	if not _ready_service():
		return
	await _diplomacy(7, 5)
	await _diplomacy(8, 10)


## ACC-M09-TASKS-C13
func test_mode09_alliance_target_and_report_branches() -> void:
	if not _ready_service():
		return
	var paths: Array = []
	var ctx: FlowContext = _ctx(0x0109, {23: 0}, [], [1])
	for location: PortLocation in ctx.state.port_locations:
		location.nation_id = 0 if location.id < 3 else 1
	paths.append(_path(await _town(ctx, HOME, 21)))
	# V19 起始 2；他国港数≥2 时 V14=V19；目标=本国港数3+2。
	assert_eq(_value(ctx, 19), 5)
	assert_eq(_value(ctx, 14), 2)
	assert_eq(ctx.state.story.public_phase, 0x0209)
	ctx = _ctx(0x0209, {19: 3})
	for location: PortLocation in ctx.state.port_locations:
		location.nation_id = 0 if location.id < 3 else 1
	paths.append(_path(await _town(ctx, HOME, 21)))
	assert_eq(_fame(ctx).rank, RANK + 1)
	_covers(paths, "CT-PUB-M09/")


## ACC-M09-TASKS-C14
func test_mode10_discovery_report_marks_first_unreported_and_ranks_up() -> void:
	if not _ready_service():
		return
	var ctx: FlowContext = _ctx(0x020A, {19: 0})
	for state: DiscoveryState in ctx.state.discoveries:
		state.discovered = false
		state.reported = false
		state.excluded = false
	ctx.state.discoveries[3].discovered = true
	var result: FlowResult = await _town(ctx, HOME, 21)
	var paths: Array = [_path(result)]
	assert_true(ctx.state.discoveries[3].reported, "flags&B0==20 的首个发现物 |=10")
	assert_eq(_fame(ctx).rank, RANK + 1)
	assert_eq(ctx.state.story.public_phase, 0)
	_covers(paths, "CT-PUB-M10/")


## RC-200：0F 结局读回后继续游戏，交差的爵位 +1 不再超过公爵（9）。
func test_task_rank_up_stops_at_duke() -> void:
	if not _ready_service():
		return
	var ctx: FlowContext = _ctx(0x020A, {19: 0})
	for state: DiscoveryState in ctx.state.discoveries:
		state.discovered = false
		state.reported = false
		state.excluded = false
	ctx.state.discoveries[3].discovered = true
	_fame(ctx).rank = TaskRules.MAX_RANK
	await _town(ctx, HOME, 21)
	assert_true(ctx.state.discoveries[3].reported, "照常交差")
	assert_eq(ctx.state.story.public_phase, 0)
	assert_eq(_fame(ctx).rank, TaskRules.MAX_RANK, "卡在公爵")


## ACC-M09-TASKS-C16
func test_mode12_strategy_accept_battle_flags_giveup_and_complete_branches() -> void:
	if not _ready_service():
		return
	var paths: Array = []
	# 接受：目标国可为 7（无对应文案仍正常询问），B2/B3 清零后 F0。
	var ctx: FlowContext = _ctx(0x010C, {}, [2, 3], [1])
	ctx.state.nations[0].target_nation = 7
	paths.append(_path(await _town(ctx, HOME, 21)))
	assert_eq(_value(ctx, 18), 7)
	assert_false(_flag(ctx, 2))
	assert_false(_flag(ctx, 3))
	assert_eq(ctx.state.story.public_phase, 0x020C)
	# 战前：对手舰队槽/10==V18 置 B3；战后：消费 B3，船长 FF 置 B2。
	ctx = _ctx(0x020C, {18: 7})
	paths.append(_path(await _service.run_pre_battle_hooks(ctx, _enemy(ctx, 75, true))))
	assert_true(_flag(ctx, 3))
	ctx = _ctx(0x020C, {18: 7}, [3])
	_enemy(ctx, 75, false)
	ctx.state.story.public_values[60] = 1
	paths.append(_path(await _service.run_post_battle_hooks(ctx, BattleOutcome.make(8))))
	assert_false(_flag(ctx, 3))
	assert_true(_flag(ctx, 2))
	assert_eq(_value(ctx, 28), 255)
	# 回本港：未得 B2 可放弃（三名声 /2）；已得 B2 爵位+1，无额外现金或名声。
	# 目标国 0..6 才有询问文案；7 时本事件无 C8，E9 沿用跨事件格式缓冲，见 TASKS-C33。
	ctx = _ctx(0x020C, {18: 3}, [], [1])
	paths.append(_path(await _town(ctx, HOME, 21)))
	_halved(ctx)
	ctx = _ctx(0x020C, {18: 7}, [2])
	var cash: int = ctx.state.player.money
	paths.append(_path(await _town(ctx, HOME, 21)))
	assert_eq(_fame(ctx).rank, RANK + 1)
	assert_eq(ctx.state.player.money, cash)
	assert_eq(_fame(ctx).trade, TRADE)
	_covers(paths, "CT-PUB-M12/")


## ACC-M09-TASKS-C02
func test_guild_entry_generates_candidates_and_flag16_invitation_gate() -> void:
	if not _ready_service():
		return
	# dispatch/contracts.json public-flag16-script-gate：rank≤8 且最大名声≥u16((rank+1)²×500)
	# 且国籍低3位≠6 才置 B16；否则生成三行候选。[rank, 最大名声, 国籍, 期望B16]
	var rows: Array = [
		[8, 40500, 0, true],
		[8, 40499, 0, false],
		[9, 50000, 0, false],
		[0, 500, 0, true],
		[0, 500, 6, false],
	]
	for row: Array in rows:
		var ctx: FlowContext = _ctx(0, {}, [], [], [1, 1, 1, 1, 1, 1, 1, 1])
		var fame: HeroFame = _fame(ctx)
		fame.rank = row[0]
		fame.trade = 0
		fame.piracy = 0
		fame.adventure = row[1]
		ctx.state.person(0).nation_id = row[2]
		var path: Array = _path(await _town(ctx, 5, 6))
		var expected: bool = row[3]
		assert_eq(_flag(ctx, 16), expected, str(row))
		assert_eq(path.has("dos-zh:SNR0.DAT:instruction:000000E1"), expected)
	# 未获邀请：本港 0..41 时三行 type 各抽 R5；42 起固定 2；档位 V23=min(rank,6)/3。
	for port: int in [5, 41, 42]:
		var ctx: FlowContext = _ctx(0, {}, [], [], [4, 3, 0, 0, 0])
		_fame(ctx).rank = 9
		await _town(ctx, port, 6)
		var types: Array[int] = [_value(ctx, 0), _value(ctx, 1), _value(ctx, 2)]
		assert_eq(types, [4, 3, 0] as Array[int] if port < 42 else [2, 2, 2] as Array[int])
		assert_eq(_value(ctx, 23), 2)


## ACC-M09-TASKS-C31
func test_task_progress_survives_save_round_trip_and_reports_after_load() -> void:
	if not _ready_service():
		return
	var ctx: FlowContext = _ctx(3, {16: 5, 17: 9, 21: 700, 22: 50, 24: TODAY})
	await _town(ctx, 9, 6)
	assert_true(_flag(ctx, 1))
	var restored: GameState = GameState.from_dict(ctx.state.to_dict())
	assert_not_null(restored)
	if restored == null:
		return
	var events: EventBus = EventBus.new()
	var loaded: FlowContext = FlowContext.new(
		restored,
		ctx.data,
		FacilityInteraction.new(),
		events,
		Services.for_state(restored, ctx.data, events, _service)
	)
	_service.bind_state(restored)
	var cash: int = restored.player.money
	var result: FlowResult = await _town(loaded, 5, 6)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(restored.player.money, cash + 700)
	assert_eq(restored.hero_fame[0].trade, TRADE + 50)
	assert_eq(restored.story.public_phase, 0)
	assert_eq(ctx.state.story.public_phase, 3, "读档后的推进不回写旧状态")


## 同一状态内先跑接受事件（目标国 7，带 C8 并经 E9 接受），返回本港放弃事件无 C8/D4。
func _accept_target7(confirms: Array[int]) -> FlowContext:
	var ctx: FlowContext = _ctx(0x010C, {}, [2, 3], confirms)
	ctx.state.nations[0].target_nation = 7
	_path(await _town(ctx, HOME, 21))
	assert_eq(_value(ctx, 18), 7)
	assert_eq(ctx.state.story.public_phase, 0x020C)
	return ctx


func _same_text(left: TextRef, right: TextRef) -> bool:
	return (
		left != null
		and right != null
		and left.id == right.id
		and left.args == right.args
		and left.line == right.line
	)


func _confirm_unavailable() -> bool:
	for record: Dictionary in Diagnostics.history():
		if record["code"] == &"story.confirm_text_unavailable":
			return true
	return false


## ACC-M09-TASKS-C33
func test_mode12_target7_giveup_confirm_reuses_previous_event_format_buffer() -> void:
	if not _ready_service():
		return
	# interpreter-contract special_operations[21]/[13]、story-buffer-static-findings：
	# 4702C8 是共享 scratch，E9 不格式化；放弃事件本身无 C8/D4，询问沿用上一事件的格式结果。
	for answer: int in [1, 0]:
		Diagnostics.clear()
		var ctx: FlowContext = await _accept_target7([1, answer])
		var ui: FacilityInteraction = ctx.ui._interaction as FacilityInteraction
		var previous: TextRef = ui.texts.back()
		var shown: int = ui.texts.size()
		var path: Array = _path(await _town(ctx, HOME, 21))
		# E9 之前不显示文案；确认后才有 0x2B6F 的放弃回应 C8。
		assert_eq(ui.texts.size(), shown + (1 if answer != 0 else 0))
		if answer != 0:
			var reply: TextRef = ui.texts.back()
			assert_eq(reply.id, &"dos-zh:SNR0.MES:byte:00001F7C")
		assert_eq(ui.questions.size(), 2)
		assert_true(_same_text(ui.questions[1], previous), "E9 沿用上一事件最后的格式结果")
		assert_false(_confirm_unavailable())
		assert_true(path.has("dos-zh:SNR0.DAT:instruction:00002B65"))
		if answer != 0:
			_halved(ctx)
			_covers([path], "CT-PUB-M12/giveup")
		else:
			# E9 取消清 flag1，跳过放弃写入与 F1：任务仍在，名声不变。
			assert_false(_flag(ctx, 1))
			assert_eq(ctx.state.story.public_phase, 0x020C)
			var fame: HeroFame = _fame(ctx)
			assert_eq([fame.trade, fame.piracy, fame.adventure], [TRADE, PIRACY, ADVENTURE])


## ACC-M09-TASKS-C33、ACC-M09-TASKS-C35
func test_mode12_target7_giveup_without_session_format_result_asks_fallback() -> void:
	if not _ready_service():
		return
	# 现代化改动（RC-200，用户 11-03 选 B）：会话内从未格式化（本状态首个事件即放弃询问）时，
	# 补现代问句 ui:story.confirm_fallback；答“是”照原版放弃，答“否”任务仍在。
	for answer: int in [1, 0]:
		Diagnostics.clear()
		var fresh: FlowContext = _ctx(0x020C, {18: 7}, [], [answer])
		var result: FlowResult = await _town(fresh, HOME, 21)
		_assert_fallback(fresh, result, answer)
	# 读档后：缓冲不在存档主体，旧状态的格式结果不带入新状态，同样问兜底句。
	var ctx: FlowContext = await _accept_target7([1])
	var restored: GameState = GameState.from_dict(ctx.state.to_dict())
	assert_not_null(restored)
	if restored == null:
		return
	var events: EventBus = EventBus.new()
	var ui: FacilityInteraction = FacilityInteraction.new()
	ui.choices.append(Choice.answer(1))
	var loaded: FlowContext = FlowContext.new(
		restored, ctx.data, ui, events, Services.for_state(restored, ctx.data, events, _service)
	)
	_service.bind_state(restored)
	Diagnostics.clear()
	var reloaded: FlowResult = await _town(loaded, HOME, 21)
	_assert_fallback(loaded, reloaded, 1)


func _assert_fallback(ctx: FlowContext, result: FlowResult, answer: int) -> void:
	var ui: FacilityInteraction = ctx.ui._interaction as FacilityInteraction
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_false(_confirm_unavailable())
	assert_eq(ui.questions.size(), 1)
	var question: TextRef = ui.questions[0]
	assert_eq(question.id, &"ui:story.confirm_fallback")
	if answer != 0:
		var reply: TextRef = ui.texts.back()
		assert_eq(reply.id, &"dos-zh:SNR0.MES:byte:00001F7C", "照原版放弃回应")
		_halved(ctx)
		assert_eq(ctx.state.story.public_phase & 255, 0, "委托结束")
	else:
		assert_eq(ctx.state.story.public_phase, 0x020C, "任务仍在")
		var fame: HeroFame = _fame(ctx)
		assert_eq([fame.trade, fame.piracy, fame.adventure], [TRADE, PIRACY, ADVENTURE])
