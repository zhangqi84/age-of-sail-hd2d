# 需求：REQ-M09-TASKS、REQ-M08-EXPLORE   验收：ACC-M09-TASKS、ACC-M08-EXPLORE
# 藏宝图调查缺口 3（docs/research/treasure-maps.md）：用真实转换的 SNR0、SNR5 把寻宝链从头走到尾（需 NEWKOUKAI2_DATA）。
# 王宫秘宝搜索：谒见接委托 → 商会线索两次 → 酒馆买图 → 女侍认图 → 登陆取水换宝 → 王宫交宝。
# 皮耶特第 1 章：酒馆买藏金图 87 → 登陆取水换 97。
extends GutTest

const ROYAL_ACCEPT: String = "dos-zh:SNR0.DAT:instruction:000025A0"
const ROYAL_REPORT: String = "dos-zh:SNR0.DAT:instruction:000026F0"
const PIETRO_GOLD_MAP: String = "dos-zh:SNR5.DAT:instruction:00000515"
const PIETRO: int = 4

var ui: FacilityInteraction
var _data: GameData
var _service: StoryService


func before_all() -> void:
	var root: String = OS.get_environment("NEWKOUKAI2_DATA")
	if not root.is_empty():
		_data = GameData.load_from(root)
		_service = StoryCatalog.load_from(root, _data)


func after_all() -> void:
	_data = null
	_service = null


func _context(hero: int) -> FlowContext:
	var state: GameState = GameState.from_dict(_data.initial_state())
	state.player.hero_id = hero
	var events: EventBus = EventBus.new()
	ui = FacilityInteraction.new()
	var ctx: FlowContext = FlowContext.new(
		state, _data, ui, events, Services.for_state(state, _data, events, _service)
	)
	var world: WorldService = ctx.services.world as WorldService
	assert_true(ExplorationInit.run(ctx, world), "新游戏埋宝")
	state.party.item_ids.fill(-1)
	return ctx


func _entry(script: String, start: String) -> Dictionary:
	for descriptor: Dictionary in _service.scripts:
		var body: Dictionary = descriptor["script"]
		if body["script"] != script:
			continue
		for entry: Dictionary in body["entries"]:
			if entry["start"] == start:
				return entry
	return {}


func _run(ctx: FlowContext, script: String, start: String, port: int) -> FlowResult:
	var body: Dictionary = {}
	for descriptor: Dictionary in _service.scripts:
		var candidate: Dictionary = descriptor["script"]
		if candidate["script"] == script:
			body = candidate
	_service.runner.current_port = port
	return await _service.runner.run(ctx, body, _entry(script, start))


func _site_with(ctx: FlowContext, content: int) -> DiscoveryState:
	for site: DiscoveryState in ctx.state.discoveries:
		if site.content == content:
			return site
	return null


func _fame(ctx: FlowContext) -> HeroFame:
	for fame: HeroFame in ctx.state.hero_fame:
		if fame.id == ctx.state.player.hero_id:
			return fame
	return null


func _item(ctx: FlowContext, ordinal: int) -> int:
	return TaskNativeFlow.original(ctx, "item", ordinal)


func _configured() -> bool:
	if _service == null:
		pending("本机转换内容未配置")
		return false
	return true


func test_royal_treasure_search_from_audience_to_reward() -> void:
	if not _configured():
		return
	var ctx: FlowContext = _context(0)
	var state: GameState = ctx.state
	var bank: StoryVars = StoryVars.new(state.story, "public")
	var home: int = state.player_fleet().home_port_id
	# 商会已按冒险名声定下 mode 11（SNR0 0x208 v6=v30），国王委托进第 11 章第 1 节。
	state.story.public_phase = 11 | (1 << 8)
	bank.write("v6", 11)
	state.player.money = 5000
	var fame: HeroFame = _fame(ctx)
	fame.rank = 3
	# 1. 王宫谒见：国王从 0 号地点起取第一个只置排除位、content 在 90..96 的地点。
	var expected: DiscoveryState = null
	for site: DiscoveryState in state.discoveries:
		if (
			expected == null
			and site.excluded
			and not site.discovered
			and not site.reported
			and not site.rumor
			and site.content >= 90
			and site.content <= 96
		):
			expected = site
	assert_not_null(expected, "新游戏埋下的 90..96 至少有一件")
	ui.choices = [Choice.answer(1)]
	var accepted: FlowResult = await _run(ctx, "snr0", ROYAL_ACCEPT, home)
	assert_eq(accepted.kind, FlowResult.Kind.OK)
	var treasure: int = TaskRules.number(bank, 18)
	assert_eq(treasure, expected.content, "委托的秘宝就是那个地点的宝物")
	assert_eq(state.story.public_phase >> 8, 2, "接下委托推进到第 2 节")
	# 2. 商会线索：在别的港先给线索港，到了线索港再给线索水手。
	assert_eq((await TaskNativeFlow.guild_help(ctx, 99)).kind, FlowResult.Kind.OK)
	var clue_port: int = TaskNativeFlow.original(ctx, "port", TaskRules.number(bank, 16))
	assert_true(TaskRules.number(bank, 16) < TaskRules.ORIGINAL_LOW_PORT_COUNT, "线索港取 R(42)")
	assert_eq((await TaskNativeFlow.guild_help(ctx, clue_port)).kind, FlowResult.Kind.OK)
	var sailor_raw: int = TaskRules.number(bank, 17)
	assert_between(sailor_raw, 79, 119, "线索水手取自 79..119")
	var sailor: int = TaskNativeFlow.original(ctx, "person", sailor_raw)
	# 3. 酒馆：对线索水手“交谈”，花 1000 金币买图（宝物号 − 10），地点置“已发现”。
	assert_true(TaskNativeFlow.matches(ctx, sailor))
	ui.choices = [Choice.answer(1)]
	assert_eq((await TaskNativeFlow.action(ctx, sailor)).kind, FlowResult.Kind.OK)
	var map: int = _item(ctx, treasure - 10)
	assert_true(state.party.item_ids.has(map), "拿到地图")
	assert_eq(state.player.money, 4000)
	assert_true(expected.discovered)
	# 4. 女侍“任务消息”认出这张地图，单独说一句（缺口 2）。
	ui.texts.clear()
	await PubWaitressJobHintFlow.run(FacilityDialog.new(ctx), state.pub_npcs[0], clue_port)
	var said: TextRef = ui.texts[-1]
	assert_eq(said.id, PubText.message(1018).id)
	# 5. 登陆取水：图换成宝物，地点置报告位。
	var world: WorldService = ctx.services.world as WorldService
	await LandingSupplyFlow.water(LandingFlow.new(ctx, world, expected.id, 1))
	assert_false(state.party.item_ids.has(map))
	assert_true(state.party.item_ids.has(_item(ctx, treasure)), "宝物进背包")
	assert_true(expected.reported)
	# 6. 回王宫交宝：收走宝物，10 万金币，爵位 +1，已交件数 +1，公共章结束。
	var delivered: int = TaskRules.number(bank, 40)
	var reported: FlowResult = await _run(ctx, "snr0", ROYAL_REPORT, home)
	assert_eq(reported.kind, FlowResult.Kind.OK)
	assert_false(state.party.item_ids.has(_item(ctx, treasure)), "宝物交给国王")
	assert_eq(state.player.money, 104000)
	assert_eq(fame.rank, 4)
	assert_eq(TaskRules.number(bank, 40), delivered + 1)
	assert_eq(state.story.public_phase, 0, "委托结束，公共章复位")


func test_pietro_buys_gold_map_and_digs_up_treasure_97() -> void:
	if not _configured():
		return
	var ctx: FlowContext = _context(PIETRO)
	var state: GameState = ctx.state
	# 第 1 章第 0 节，在 42 号以后的港口进酒馆；现金至少 1 万（EA 读现金/10000），背包有空格。
	state.story.personal_phase = 1
	state.player.money = 20000
	var site: DiscoveryState = _site_with(ctx, 97)
	assert_not_null(site, "新游戏把黄金藏宝图埋在某个地点")
	assert_false(site.discovered)
	ui.choices = [Choice.answer(1)]
	var result: FlowResult = await _run(ctx, "snr5", PIETRO_GOLD_MAP, 42)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var map: int = _item(ctx, 87)
	assert_eq(state.party.item_ids[0], map, "藏金图放进第一个空格（0x67C 按 v4 写入）")
	assert_eq(state.player.money, 18000, "答应原价 2000 金币")
	assert_true(site.discovered, "脚本给 content 97 的地点置“已发现”")
	var world: WorldService = ctx.services.world as WorldService
	await LandingSupplyFlow.water(LandingFlow.new(ctx, world, site.id, 1))
	assert_eq(state.party.item_ids[0], _item(ctx, 97), "取水挖出黄金藏宝图")
	assert_true(site.reported)
