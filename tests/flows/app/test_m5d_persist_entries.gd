# 需求：REQ-M11-PERSIST   验收：ACC-M11-PERSIST
# #221 T3：开始菜单 Load、Options Save、Options Load 三个入口的父链验收映射。
# 全部用脚本化交互驱动真实 TitleFlow / SeaOptionsFlow / SaveEntryFlow，内存存档后端。
extends GutTest


func _session(answers: Array[Dictionary]) -> GameSession:
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()),
		ScriptedInteraction.new(answers, fail_test),
		EventBus.new()
	)
	assert_true(session.reset_title())
	session.timestamp_clock = func() -> int: return 100
	session.save_store = SaveStore.new(MemorySaveBackend.new())
	return session


## 写入一个与当前状态不同的手动档（金钱、日期、随机种子均改动）。
func _put_slot(session: GameSession, slot: String) -> GameState:
	var saved: GameState = session.ctx.state.duplicate_state()
	saved.player.money = 4321
	saved.calendar.year_offset = 3
	saved.calendar.month = 5
	saved.calendar.day = 9
	saved.rng.main.seed_state = 777
	assert_eq(session.save_store.save(slot, SaveData.capture(saved, 1, &"manual", &"sea")), OK)
	return saved


func _json(state: GameState) -> String:
	return JSON.stringify(state.to_dict(), "", true)


func _script(session: GameSession) -> ScriptedInteraction:
	return session.interaction as ScriptedInteraction


## ACC-M11-PERSIST-C01
## 开始菜单 Load 经 TitleFlow 父链：空槽失败提示后留在列表，选有效档后否认确认
## 回列表，取消回标题菜单，再选有效档并确认才采用；读档在标题阶段无需海上保存点。
func test_title_load_failure_decline_cancel_then_confirmed_adopt() -> void:
	var session: GameSession = _session(
		[
			{"expect": "app.title", "choose": 0},
			{"expect": "app.load", "choose": 0},
			{"expect": "show_text:ui:save.load_failed"},
			{"expect": "app.load", "choose": 1},
			{"expect": "confirm:ui:save.load_confirm", "choose": 0},
			{"expect": "app.load", "cancelled": true},
			{"expect": "app.title", "choose": 0},
			{"expect": "app.load", "choose": 1},
			{"expect": "confirm:ui:save.load_confirm", "choose": 1},
		]
	)
	_put_slot(session, "slot_02")
	assert_eq(session.phase, GameFlow.Phase.TITLE)
	var old: GameState = session.ctx.state
	var before: String = _json(old)
	var result: FlowResult = await TitleFlow.run(session, SaveEntryFlow.run)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(_json(old), before, "失败、否认与取消不改旧状态对象")
	assert_ne(session.ctx.state, old)
	assert_eq(session.ctx.state.player.money, 4321)
	assert_eq(session.ctx.rng.main.seed_state, 777)
	assert_eq(session.resume_point, &"sea")
	assert_eq(_script(session).remaining(), 0)
	assert_eq(_script(session).mismatches.size(), 0)


## ACC-M11-PERSIST-C01
## 开始菜单 Load 的失败分类：损坏档提示损坏文案、未接存储后端直接返回标题而不崩溃；
## 菜单取消回标题且不读档。
func test_title_load_corrupt_cancel_and_unwired_backend_return_to_title() -> void:
	var session: GameSession = _session(
		[
			{"expect": "app.title", "choose": 0},
			{"expect": "app.load", "choose": 0},
			{"expect": "show_text:ui:save.load_corrupt"},
			{"expect": "app.load", "cancelled": true},
			{"expect": "app.title", "choose": 1},
		]
	)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["slot_01"] = "broken".to_utf8_buffer()
	session.save_store = SaveStore.new(backend)
	var owner: GameState = session.ctx.state
	var before: String = _json(owner)
	var result: FlowResult = await TitleFlow.run(session, SaveEntryFlow.run)
	assert_eq(str(result.data.get("phase", "")), "new_game", "取消 Load 后仍回标题菜单继续选择")
	assert_same(session.ctx.state, owner)
	assert_eq(_json(owner), before)
	assert_eq(_script(session).remaining(), 0)
	var bare: GameSession = _session(
		[{"expect": "app.title", "choose": 0}, {"expect": "app.title", "choose": 1}]
	)
	bare.save_store = null
	var bare_result: FlowResult = await TitleFlow.run(bare, SaveEntryFlow.run)
	assert_eq(str(bare_result.data.get("phase", "")), "new_game")
	assert_eq(_script(bare).remaining(), 0)


## ACC-M11-PERSIST-C02
## Options Save：只在海上功能菜单许可的保存点出现；选档前取消不写档；空档位直接写入（A2 城市 16）；
## 覆盖旧档先问，否认回槽位列表；写入后回功能菜单，已提交状态与采用前逐字段一致。
func test_options_save_cancel_decline_then_confirmed_write_keeps_state() -> void:
	var session: GameSession = _session(
		[
			{"expect": "app.sea_options", "choose": 1},
			{"expect": "app.save", "cancelled": true},
			{"expect": "app.sea_options", "choose": 1},
			{"expect": "app.save", "choose": 2},
			{"expect": "app.sea_options", "choose": 1},
			{"expect": "app.save", "choose": 2},
			{"expect": "confirm:ui:save.write_confirm", "choose": 0},
			{"expect": "app.save", "cancelled": true},
			{"expect": "app.sea_options", "cancelled": true},
		]
	)
	session.phase = GameFlow.Phase.SEA
	session.ctx.state.world.current_port_id = -1
	var before: String = _json(session.ctx.state)
	var result: FlowResult = await SeaOptionsFlow.run(session)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_false(session.manual_save_open, "离开功能菜单即关闭保存点")
	assert_eq(session.save_store.list().size(), 1, "取消与否认覆盖不写档，只写空档位那一次")
	assert_eq(session.save_store.list()[0].slot, "slot_03")
	assert_eq(_json(session.ctx.state), before, "保存不改活动状态")
	var reread: SaveLoadResult = session.save_store.load("slot_03")
	assert_eq(reread.error, OK)
	assert_eq(_json(reread.state), before)
	assert_eq(_script(session).remaining(), 0)


## ACC-M11-PERSIST-C02
## DEC-SAVE-POINT 现代准入限制与原合同分列：港内、非功能菜单、非海上阶段都拒绝并告警，
## 不消费任何应答也不写档；写入失败显示一次失败提示并留在槽位列表。
func test_options_save_rejects_outside_save_point_and_reports_write_failure() -> void:
	var rejected: GameSession = _session([])
	for invalid: Dictionary in [
		{"phase": GameFlow.Phase.PORT, "port": -1, "open": true},
		{"phase": GameFlow.Phase.SEA, "port": 0, "open": true},
		{"phase": GameFlow.Phase.SEA, "port": -1, "open": false},
	]:
		rejected.phase = invalid.phase
		rejected.ctx.state.world.current_port_id = invalid.port
		rejected.manual_save_open = invalid.open
		assert_eq((await SaveEntryFlow.run(rejected, false)).kind, FlowResult.Kind.CANCELLED)
	assert_eq(rejected.save_store.list().size(), 0)
	assert_eq(_script(rejected).menus.size(), 0)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var failing: GameSession = _session(
		[
			{"expect": "app.sea_options", "choose": 1},
			{"expect": "app.save", "choose": 0},
			{"expect": "show_text:ui:save.write_failed"},
			{"expect": "app.save", "cancelled": true},
			{"expect": "app.sea_options", "cancelled": true},
		]
	)
	failing.save_store = SaveStore.new(backend)
	failing.phase = GameFlow.Phase.SEA
	failing.ctx.state.world.current_port_id = -1
	backend.fail_write = true
	var before: String = _json(failing.ctx.state)
	var result: FlowResult = await SeaOptionsFlow.run(failing)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(failing.save_store.list().size(), 0)
	assert_eq(_json(failing.ctx.state), before)
	assert_eq(_script(failing).remaining(), 0)


## ACC-M11-PERSIST-C03
## Options Load：空槽失败保留当前状态并回功能菜单；否认确认保留；采用后日期、
## 金钱与三随机源由存档恢复，保存点关闭，旧状态对象不被改写。
func test_options_load_failure_decline_then_adopt_restores_date_and_resources() -> void:
	var session: GameSession = _session(
		[
			{"expect": "app.sea_options", "choose": 2},
			{"expect": "app.load", "choose": 0},
			{"expect": "show_text:ui:save.load_failed"},
			{"expect": "app.load", "cancelled": true},
			{"expect": "app.sea_options", "choose": 2},
			{"expect": "app.load", "choose": 1},
			{"expect": "confirm:ui:save.load_confirm", "choose": 0},
			{"expect": "app.load", "cancelled": true},
			{"expect": "app.sea_options", "choose": 2},
			{"expect": "app.load", "choose": 1},
			{"expect": "confirm:ui:save.load_confirm", "choose": 1},
		]
	)
	var saved: GameState = _put_slot(session, "slot_02")
	session.phase = GameFlow.Phase.SEA
	session.ctx.state.world.current_port_id = -1
	var old: GameState = session.ctx.state
	var before: String = _json(old)
	var result: FlowResult = await SeaOptionsFlow.run(session)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(_json(old), before, "失败与否认期间旧状态对象不变")
	assert_ne(session.ctx.state, old)
	var live: GameState = session.ctx.state
	assert_eq(live.player.money, saved.player.money)
	assert_eq(live.calendar.year_offset, 3)
	assert_eq(live.calendar.month, 5)
	assert_eq(live.calendar.day, 9)
	assert_eq(live.rng.main.seed_state, 777)
	assert_eq(live.rng.story.seed_state, saved.rng.story.seed_state)
	assert_eq(live.rng.ext.seed_state, saved.rng.ext.seed_state)
	assert_false(session.manual_save_open)
	assert_eq(_script(session).remaining(), 0)
