# 验收：无（RC-357 P2，RCW-0213：恩斯特第 4 章第 4 节在长安点码头，人回门外、时间照走、没有任何提示）
# 原版 SNR4 事件 E53（长安·码头）只执行 f8 不进默认设施、不说话；本节剧情在名人宅（E4F）。
# 主导 11-23 定甲：剧情拦下又没出文字时补一张通用短讯 story.building_blocked，不改剧情与耗时。
# 需要真实内容：服务器 rgut 设 NEWKOUKAI2_DATA；没有时记待定。
extends GutTest

const CHANGAN: int = 97
const HARBOR: int = 3
## 第 4 章第 4 节（personal_phase 高字节章、低字节节）。
const PHASE_4_4: int = 0x404
## 营业时刻（各建筑都开门）。
const OPEN_TICK: int = 50


func _session(hero_index: int, answers: Array[Dictionary]) -> GameSession:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		return null
	var data: GameData = GameData.load_from(directory)
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new(answers, fail_test), EventBus.new()
	)
	session.content_directory = directory
	session.adopt(GameState.new_game(data, 0))
	var hero_id: int = data.id_of(StringName("original:person:%d" % hero_index))
	session.ctx.state.player.hero_id = hero_id
	session.ctx.state.meta.hero = hero_id
	NewGameFlow.commit(session)
	var ctx: FlowContext = session.ctx
	ctx.state.world.current_port_id = CHANGAN
	ctx.state.calendar.tick = OPEN_TICK
	ctx.services.city._walk = CityWalkState.new()
	ctx.services.city._walk.port_id = CHANGAN
	ctx.services.city._walk.relative = Vector2i(10, 10)
	return session


func _blocked(ctx: FlowContext) -> Array[Dictionary]:
	var seen: Array[Dictionary] = []
	ctx.events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type == &"story.building_blocked":
				seen.append(event.data)
	)
	return seen


## 恩斯特 4.4：长安码头被剧情拦下，不出码头菜单，补短讯；进门耗时照扣。
func test_ernst_4_4_changan_harbor_blocked_with_notice() -> void:
	var session: GameSession = _session(3, [])
	if session == null:
		pending("需要 NEWKOUKAI2_DATA 真实内容")
		return
	var ctx: FlowContext = session.ctx
	ctx.state.story.personal_phase = PHASE_4_4
	var seen: Array[Dictionary] = _blocked(ctx)
	var tick: int = ctx.state.calendar.tick
	var result: FlowResult = await PortFlow.visit(ctx, CHANGAN, HARBOR)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(seen.size(), 1, "补一张通用短讯")
	if seen.size() == 1:
		var port: int = seen[0]["port_id"]
		assert_eq(port, CHANGAN)
	var scripted: ScriptedInteraction = session.interaction as ScriptedInteraction
	assert_true(scripted.menus.is_empty(), "不出码头菜单")
	assert_true(scripted.texts.is_empty(), "原版 f8 不说话")
	assert_gt(ctx.state.calendar.tick, tick, "进门耗时照原版扣")


## 奥托在长安：没有这条剧情门，码头照常进菜单，不出短讯。
func test_otto_changan_harbor_opens_normally() -> void:
	var session: GameSession = _session(2, [{"expect": "facility.harbor", "cancelled": true}])
	if session == null:
		pending("需要 NEWKOUKAI2_DATA 真实内容")
		return
	var ctx: FlowContext = session.ctx
	var seen: Array[Dictionary] = _blocked(ctx)
	await PortFlow.visit(ctx, CHANGAN, HARBOR)
	assert_eq(seen.size(), 0, "不出短讯")
	var scripted: ScriptedInteraction = session.interaction as ScriptedInteraction
	assert_eq(scripted.remaining(), 0, "码头菜单照常出现")
