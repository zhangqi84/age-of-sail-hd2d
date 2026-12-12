# 需求：REQ-M13-PRESENT   验收：无（RC-180 海上航行船一卡一卡）
# 原因：海上每走一步（约 0.8 秒），主线程要连续结算 80–100 毫秒，画面停 5–6 帧。大头是
#   GameData.table() 每次深拷贝整张表，瞭望流程逐个港口、发现物查原版池（ids/pool/_find 都经过它），
#   以及界面协调器每个游戏事件（每步 6 个）都整体重排 HUD。
# 改法只省重复工作、不改结果：ids/_find 直接读内部行（_find 只复制找到的那一行）；瞭望每步只取一次原版池；
# 顶栏、海上面板、目标条内容没变不重排；舰队栏头像按船长缓存。这里核对各处缓存不会留下旧值。
# 视图另把补间之间等结算的停顿补走（Hd2dSeaStepPace.carry），慢机器上也只掉帧、不停船。
extends GutTest


func _data() -> GameData:
	return GameData.load_from(SyntheticData.write_package())


func test_find_returns_independent_row_and_ids_sorted() -> void:
	var data: GameData = _data()
	var listed: PackedInt32Array = []
	for row: Dictionary in data.table(&"ports"):
		var identifier: int = row["id"]
		listed.append(identifier)
	listed.sort()
	assert_eq(data.ids(&"ports"), listed, "ids 与整表一致、升序")
	var identifier: int = listed[0]
	var row: Dictionary = data._find("ports", identifier)
	var world_x: int = row["world_x"]
	row["world_x"] = world_x + 77
	var again: Dictionary = data._find("ports", identifier)
	var stored: int = again["world_x"]
	assert_eq(stored, world_x, "改动查到的行不影响内部表")
	assert_eq(data.port(identifier).world_x, world_x)


func test_lookout_uses_pool_once_with_same_streams() -> void:
	var data: GameData = _data()
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var ctx: FlowContext = session.ctx
	var original: PackedInt32Array = data.pool(&"ports", &"original")
	for identifier: int in data.ids(&"ports"):
		var expected: GameRng = (
			ctx.rng.main if data.pool(&"ports", &"original").has(identifier) else ctx.rng.ext
		)
		assert_eq(LookoutFlow.rng_for(ctx, original, identifier), expected, "港 %d" % identifier)


func test_top_bar_skips_same_fields_but_follows_changes() -> void:
	var bar: HdTopBar = HdTopBar.new()
	add_child_autofree(bar)
	var fields: Array[String] = ["5月17日", "食物"]
	bar.set_fields("里斯本", fields, {1: Vector2i(30, 100)})
	bar.set_fields("里斯本", fields, {1: Vector2i(30, 100)})
	assert_eq(bar.right_labels[1].text, "食物")
	fields[0] = "5月18日"
	bar.set_fields("里斯本", fields, {1: Vector2i(20, 100)})
	assert_eq(bar.right_labels[0].text, "5月18日", "调用方改了同一个数组也要刷新")
	assert_almost_eq(bar.meters[1]._ratio, 0.2, 0.001, "进度条跟着变")
	bar.set_fields("塞维利亚", fields, {})
	assert_eq(bar.left_label.text, "塞维利亚")
	assert_false(bar.meters[1].visible, "没给值的进度条收起")


func test_sea_status_skips_same_fields_but_follows_changes() -> void:
	var hud: GameHud = GameHud.new()
	add_child_autofree(hud)
	hud.set_skin(Theme.new(), ArtResolver.new())
	hud.set_phase(GameFlow.Phase.SEA)
	var fields: Array[String] = ["5月17日", "100 金币", "食物 3"]
	hud.set_sea_status(fields, "无风 · 无海流")
	hud.set_sea_status(fields, "无风 · 无海流")
	assert_eq(hud.top_bar.right_labels[1].text, "食物 3")
	fields[2] = "食物 2"
	hud.set_sea_status(fields, "无风 · 无海流")
	assert_eq(hud.top_bar.right_labels[1].text, "食物 2", "调用方改了同一个数组也要刷新")
	assert_eq(hud.top_bar.left_label.text, "5月17日")


func test_goal_strip_follows_changes() -> void:
	var hud: GameHud = GameHud.new()
	add_child_autofree(hud)
	hud.set_skin(Theme.new(), ArtResolver.new())
	var label: Callable = func(ref: TextRef) -> String: return String(ref.id)
	hud.set_goal(label, TextRef.ui("goal.a"))
	hud.set_goal(label, TextRef.ui("goal.a"))
	assert_eq(hud.goal_strip.text.text, "ui:goal.a")
	hud.set_goal(label, TextRef.ui("goal.b"))
	assert_eq(hud.goal_strip.text.text, "ui:goal.b", "目标换了要刷新")
	hud.set_goal(label, TextRef.ui("goal.b"), true)
	assert_eq(hud.goal_strip.more.text, "ui:goal.map_hint", "目标在地图上时第二行提示看地图")
	hud.set_goal(label, TextRef.ui("goal.b"))
	assert_eq(hud.goal_strip.more.text, "ui:goal.more")
	hud.set_goal(label, null)
	assert_false(hud.goal_strip.visible, "没有目标时收起")
	# 原来每个事件都顺带重排、把别处清掉的按钮文字补回；跳过重排后这条自愈要保留。
	hud.set_labels(["情报", "人事", "指令", "航海"] as Array[String], true)
	hud.set_goal(label, null)
	hud.command_buttons[0].text = ""
	hud.set_goal(label, null)
	assert_eq(hud.command_buttons[0].text, "情报", "按钮文字被清掉时照常重排补回")


func test_fleet_face_cache_follows_captain() -> void:
	var data: GameData = _data()
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var state: GameState = session.ctx.state
	var uid: int = session.ctx.services.fleet.acquire_ship(0, &"test")
	var people: Array[int] = []
	for person: Person in state.persons:
		if people.size() < 2:
			people.append(person.id)
	ShipRules.inventory(state, uid).captain_id = people[0]
	var bar: HdFleetBar = HdFleetBar.new()
	add_child_autofree(bar)
	var art: ArtResolver = ArtResolver.new()
	bar.face_for(art, state, uid)
	var first: String = bar._face_key
	assert_string_starts_with(first, "%d:" % people[0])
	bar.face_for(art, state, uid)
	assert_eq(bar._face_key, first, "船长没换不重新取图")
	ShipRules.inventory(state, uid).captain_id = people[1]
	bar.face_for(art, state, uid)
	assert_string_starts_with(bar._face_key, "%d:" % people[1], "换了船长重新取图")


## 补走：下一段补间接得上上一段终点时，把等结算的停顿补走；有意的无输入等待、接不上、停顿太长都不补。
func test_step_pace_carries_settlement_gap() -> void:
	var pace: Hd2dSeaStepPace = Hd2dSeaStepPace.new()
	var end: Vector3 = Vector3(10, 0, 20)
	pace.finished(end, 1_000_000)
	assert_almost_eq(pace.carry(end, 0.15, 0.0, 1_030_000), 0.03, 1e-6, "停了 30 毫秒补 30 毫秒")
	assert_eq(pace.carry(end, 0.15, 0.0, 1_040_000), 0.0, "每段只补一次")
	pace.finished(end, 2_000_000)
	assert_almost_eq(pace.carry(end, 0.15, 0.3, 2_330_000), 0.03, 1e-6, "海上速度的等待照停，只补结算")
	pace.finished(end, 3_000_000)
	assert_eq(pace.carry(Vector3(11, 0, 20), 0.15, 0.0, 3_030_000), 0.0, "起点接不上（截断、落位）不补")
	pace.finished(end, 4_000_000)
	assert_eq(pace.carry(end, 0.15, 0.0, 4_500_000), 0.0, "菜单、对话等长停顿不补")
	pace.finished(end, 5_000_000)
	assert_almost_eq(pace.carry(end, 0.15, 0.0, 5_150_000), 0.075, 1e-6, "最多补这一段的一半")
	pace.finished(end, 6_000_000)
	pace.reset()
	assert_eq(pace.carry(end, 0.15, 0.0, 6_030_000), 0.0, "重置后不补")
