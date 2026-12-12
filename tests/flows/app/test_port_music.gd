# 需求：REQ-M05-SEAMS   验收：ACC-M05-SEAMS
# APP-3：中文城市画面建立DE53在DF94调港口选择器205B6，开局、接受入港、读档回港都经此入口。
# 期望按205ED查表手算：普通港10+区域表，补给港0Fh。
extends GutTest

const SAVE_ENTRY_FIXTURES = preload("res://tests/flows/app/test_save_entry.gd")
const REGION_TRACKS: Array[int] = [10, 10, 10, 11, 12, 11, 11, 11, 11, 11, 12, 13, 14, 14]


func _session(port_id: int) -> GameSession:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	session.save_store = SaveStore.new(MemorySaveBackend.new())
	session.timestamp_clock = func() -> int: return 123
	session.ctx.state.world.current_port_id = port_id
	var city: SAVE_ENTRY_FIXTURES.EntryCity = SAVE_ENTRY_FIXTURES.EntryCity.new()
	city.store = session.save_store
	session.ctx.services.city = city
	return session


func _tracks(session: GameSession) -> Array[int]:
	var result: Array[int] = []
	for event: GameEvent in session.events.history():
		if event.type == &"audio.music":
			result.append(event.data["track"])
	return result


func test_entering_regular_port_requests_region_track_before_walk() -> void:
	var session: GameSession = _session(0)
	var region: int = session.ctx.state.port(0).trade_region_id
	await PortFlow.run(session)
	assert_eq(_tracks(session), [REGION_TRACKS[region]])


func test_entering_supply_port_requests_track_15() -> void:
	var supply: int = -1
	var session: GameSession = _session(0)
	for port: PortState in session.ctx.state.ports:
		if NationDomain.ordinal(session.ctx.data, port.id) >= NationDomain.REGULAR_PORTS:
			supply = port.id
			break
	if supply < 0:
		pending("合成数据没有补给港")
		return
	session.ctx.state.world.current_port_id = supply
	await PortFlow.run(session)
	assert_eq(_tracks(session), [15])


func test_not_in_port_requests_nothing() -> void:
	var session: GameSession = _session(-1)
	PortFlow.port_music(session.ctx)
	assert_eq(_tracks(session), [])


## 原创配乐轮换（用户 2026-11-22）：港口选曲事件多带 port_id 供表现层挑曲；选曲表、请求号不变，
## 不取规则随机数（三条 RNG 的状态与取用记录前后一致）。
func test_port_request_carries_port_id_and_draws_no_rng() -> void:
	var session: GameSession = _session(0)
	var region: int = session.ctx.state.port(0).trade_region_id
	var rng: RngSet = session.ctx.state.rng
	var before: Array = [rng.main.seed_state, rng.story.seed_state, rng.ext.seed_state]
	var traced: Array[int] = []
	for source: GameRng in [rng.main, rng.story, rng.ext]:
		source.set_trace(true)
		traced.append(source.trace().size())
	PortFlow.port_music(session.ctx)
	var music: Array[GameEvent] = []
	for event: GameEvent in session.events.history():
		if event.type == &"audio.music":
			music.append(event)
	assert_eq(music.size(), 1)
	if music.is_empty():
		return
	var track: int = music[0].data["track"]
	var port_id: int = music[0].data.get("port_id", -2)
	assert_eq(track, REGION_TRACKS[region], "请求号照原版选曲表")
	assert_eq(port_id, 0, "带当前港口")
	assert_eq([rng.main.seed_state, rng.story.seed_state, rng.ext.seed_state], before, "不取随机数")
	var sources: Array[GameRng] = [rng.main, rng.story, rng.ext]
	for index: int in sources.size():
		assert_eq(sources[index].trace().size(), traced[index], "没有新的取用记录")
		sources[index].set_trace(false)
