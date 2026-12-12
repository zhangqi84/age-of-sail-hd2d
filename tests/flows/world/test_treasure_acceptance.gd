# 需求：REQ-M08-EXPLORE   验收：ACC-M08-EXPLORE
# 宝图定位（MOD08:DOS:EXPLORE:RULE:locate，中文32D6D..32EAE）的验收矩阵；
# 期望值按合同与 docs/parallel/dos-finite-message-producer-closeout.md 的坐标换算手算，不取自实现。
extends GutTest


class RecordingInteraction:
	extends ScriptedInteraction
	var ctx: FlowContext
	var draws_at_confirm: int = -1

	func confirm(question: TextRef) -> Choice:
		var sequence: TestSequenceRng = ctx.rng.main as TestSequenceRng
		draws_at_confirm = sequence.bounds.size()
		return await super.confirm(question)


class ReplacingInteraction:
	extends ScriptedInteraction
	var ctx: FlowContext
	## 0=确认等待中读档；1=首条坐标文本等待中读档。
	var replace_at: int = 0
	var shown: int = 0

	func confirm(_question: TextRef) -> Choice:
		if replace_at == 0:
			ctx.state = GameState.from_dict(SyntheticData.state_dict())
		return Choice.answer(1)

	func show_text(ref: TextRef) -> Choice:
		texts.append(ref)
		shown += 1
		if replace_at == 1 and shown == 1:
			ctx.state = GameState.from_dict(SyntheticData.state_dict())
		return Choice.new()


func context(
	answers: Array[Dictionary], money: int, interaction: Interaction = null
) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	# 地点0：x=1000→经度余数821（东，128），y=1080→纬度640−1080=−440（南，127）。
	data.rows_for_test(&"discoveries")[0]["world_x"] = 1000
	data.rows_for_test(&"discoveries")[0]["world_y"] = 1080
	var state: GameState = GameState.from_dict(data.initial_state())
	state.party.item_ids.fill(-1)
	state.party.item_ids[0] = 89
	state.items[89].rating_or_discovery = 0
	state.player.money = money
	var events: EventBus = EventBus.new()
	var ui: Interaction = interaction
	if ui == null:
		ui = ScriptedInteraction.new(answers, fail_test)
	var ctx: FlowContext = FlowContext.new(
		state, data, ui, events, Services.for_state(state, data, events)
	)
	ctx.rng.main = TestSequenceRng.new([1, 0])
	return ctx


func sequence(ctx: FlowContext) -> TestSequenceRng:
	return ctx.rng.main as TestSequenceRng


func message_ids(ctx: FlowContext) -> Array[int]:
	var ui: ScriptedInteraction = ctx.ui._interaction
	var result: Array[int] = []
	for ref: TextRef in ui.texts:
		var message: int = ref.args[0]
		result.append(message)
	return result


func accepted_answers(paid: bool) -> Array[Dictionary]:
	var answers: Array[Dictionary] = [{"expect": "confirm:ui:world.confirm", "choose": 1}]
	# 中文32E6A..32EA3：付款后786一框，783、纬度、经度、784接成一框。
	for index: int in 2 if paid else 1:
		answers.append({"expect": "show_text:ui:world.message"})
	return answers


## ACC-M08-EXPLORE-C01
func test_first_original_map_80_to_89_in_bag_order_skips_empty_other_and_extension() -> void:
	var ctx: FlowContext = context([], 0)
	ctx.state.party.item_ids.fill(-1)
	assert_null(TreasureMapFlow.first_map(ctx), "空袋无地图")
	# 79与90是相邻非地图物品，不得被选中。
	ctx.state.party.item_ids[0] = 79
	ctx.state.party.item_ids[1] = 90
	assert_null(TreasureMapFlow.first_map(ctx), "仅非宝图物品")
	for ordinal: int in range(80, 90):
		ctx.state.party.item_ids[2] = ordinal
		assert_eq(TreasureMapFlow.first_map(ctx).id, ordinal, "80..89含端点")
	# 扩展包同号物品不属原版80..89域。
	ctx.data._owners["items:85"] = &"extra"
	ctx.state.party.item_ids[2] = 85
	assert_null(TreasureMapFlow.first_map(ctx), "扩展同号物品")
	# 槽序优先：第3槽89先于第5槽80，不按物品号排序。
	ctx.state.party.item_ids[3] = 89
	ctx.state.party.item_ids[4] = 80
	assert_eq(TreasureMapFlow.first_map(ctx).id, 89)
	ctx.state.party.item_ids[19] = 81
	assert_eq(TreasureMapFlow.first_map(ctx).id, 89, "末槽不改变首个命中")


## ACC-M08-EXPLORE-C02
func test_no_map_missing_target_or_economy_rejects_without_draw_ui_or_write() -> void:
	for branch: int in 3:
		var ctx: FlowContext = context([], 50000)
		match branch:
			0:
				ctx.state.party.item_ids.fill(-1)
			1:
				ctx.state.items[89].rating_or_discovery = 250
			2:
				ctx.services.economy = null
		var before: Dictionary = ctx.state.to_dict()
		var world: WorldService = ctx.services.world
		var result: FlowResult = await TreasureMapFlow.run(ctx, world)
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_eq(ctx.state.to_dict(), before)
		assert_eq(sequence(ctx).bounds.size(), 0, "早退分支不取随机")
		var ui: ScriptedInteraction = ctx.ui._interaction
		assert_eq(ui.texts.size(), 0)
		assert_eq(ui.remaining(), 0)


## ACC-M08-EXPLORE-C03
func test_longitude_r2_then_latitude_r2_happen_before_confirmation() -> void:
	for accepted: int in [0, 1]:
		var answers: Array[Dictionary] = accepted_answers(true)
		if accepted == 0:
			answers = [{"expect": "confirm:ui:world.confirm", "choose": 0}]
		var interaction: RecordingInteraction = RecordingInteraction.new(answers, fail_test)
		var ctx: FlowContext = context([], 20001, interaction)
		interaction.ctx = ctx
		var world: WorldService = ctx.services.world
		await TreasureMapFlow.run(ctx, world)
		interaction.ctx = null
		assert_eq(interaction.draws_at_confirm, 2, "确认出现时两次R2已取")
		assert_eq(sequence(ctx).bounds, [2, 2] as Array[int])
		assert_eq(
			sequence(ctx).tags, [&"world.map.longitude", &"world.map.latitude"] as Array[StringName]
		)


## ACC-M08-EXPLORE-C04
func test_cancel_and_balance_boundaries_signed_strict_gate_and_map_kept() -> void:
	var paid_messages: Array[int] = [786, 783]
	var refused: Array[int] = [239]
	var none: Array[int] = []
	# 余额、是否确认、期望余额与期望消息序列逐列对应。
	var balances: Array[int] = [50000, 0, 19999, 20000, 0x80000000, 20001, 600000000]
	var accepts: Array[bool] = [false, true, true, true, true, true, true]
	var finals: Array[int] = [50000, 0, 19999, 20000, 0x80000000, 1, 599980000]
	var messages: Array[Array] = [
		none, refused, refused, refused, refused, paid_messages, paid_messages
	]
	for index: int in balances.size():
		var money: int = balances[index]
		var expected: Array[int] = []
		expected.assign(messages[index])
		var paid: bool = expected.size() == 2
		var answers: Array[Dictionary] = accepted_answers(paid)
		if not accepts[index]:
			answers = [{"expect": "confirm:ui:world.confirm", "choose": 0}]
		var ctx: FlowContext = context(answers, money)
		var world: WorldService = ctx.services.world
		var result: FlowResult = await TreasureMapFlow.run(ctx, world)
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_eq(ctx.state.player.money, finals[index], "余额%d" % money)
		assert_eq(message_ids(ctx), expected)
		assert_eq(ctx.state.party.item_ids[0], 89, "地图不消耗")
		assert_eq(ctx.state.items[89].rating_or_discovery, 0, "地图目标不改")
		assert_eq(sequence(ctx).bounds.size(), 2)


## ACC-M08-EXPLORE-C05
func test_locate_quadrants_reflection_and_five_degree_truncation_vectors() -> void:
	# 每行：x、y、经R2、纬R2、经度、纬度、经消息、纬消息；手算见文件头说明。
	var cases: Array[PackedInt32Array] = [
		PackedInt32Array([179, 640, 0, 0, 0, 0, 128, 126]),
		PackedInt32Array([179, 640, 1, 1, 5, 5, 128, 126]),
		PackedInt32Array([0, 0, 0, 0, 25, 85, 129, 126]),
		PackedInt32Array([0, 0, 1, 1, 30, 90, 129, 126]),
		PackedInt32Array([1000, 1080, 1, 0, 140, 60, 128, 127]),
		PackedInt32Array([1259, 641, 0, 0, 180, 0, 128, 127]),
		PackedInt32Array([1260, 641, 0, 1, 175, 5, 129, 127]),
		PackedInt32Array([208, 640, 0, 0, 0, 0, 128, 126]),
		PackedInt32Array([209, 640, 0, 0, 5, 0, 128, 126])
	]
	for row: PackedInt32Array in cases:
		var draws: Array[int] = [row[2], row[3]]
		var rng: TestSequenceRng = TestSequenceRng.new(draws)
		var result: Dictionary = ExploreRules.locate(Vector2i(row[0], row[1]), rng)
		var expected: Dictionary = {
			"longitude": row[4],
			"latitude": row[5],
			"longitude_message": row[6],
			"latitude_message": row[7]
		}
		assert_eq(result, expected, "坐标%s" % [row])
		assert_eq(rng.bounds, [2, 2] as Array[int])


## ACC-M08-EXPLORE-C06
func test_load_during_confirm_or_text_stops_old_owner_writes() -> void:
	for replace_at: int in [0, 1]:
		var interaction: ReplacingInteraction = ReplacingInteraction.new([], fail_test)
		interaction.replace_at = replace_at
		var ctx: FlowContext = context([], 20001, interaction)
		interaction.ctx = ctx
		var old: GameState = ctx.state
		var world: WorldService = ctx.services.world
		var result: FlowResult = await TreasureMapFlow.run(ctx, world)
		interaction.ctx = null
		assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
		# 确认中读档：旧档不扣款、不显示；扣款后首条文本中读档：已提交扣款保留且不再续显。
		assert_eq(old.player.money, 20001 if replace_at == 0 else 1)
		assert_eq(interaction.shown, replace_at)
		var fresh: Dictionary = SyntheticData.state_dict()
		var fresh_player: Dictionary = fresh.player
		var fresh_money: int = fresh_player.money
		assert_eq(ctx.state.player.money, fresh_money)
		assert_eq(old.party.item_ids[0], 89)


## ACC-M08-EXPLORE-C07
func test_host_waits_do_not_advance_simulation_clock_or_draw() -> void:
	var answers: Array[Dictionary] = [
		{"expect": "confirm:ui:world.confirm", "choose": 1, "wait_units": 9}
	]
	for index: int in 2:
		answers.append({"expect": "show_text:ui:world.message", "wait_units": 3})
	var ctx: FlowContext = context(answers, 20001)
	var calendar: Dictionary = ctx.state.calendar.to_dict()
	var world: WorldService = ctx.services.world
	await TreasureMapFlow.run(ctx, world)
	assert_eq(ctx.state.calendar.to_dict(), calendar, "模拟日历不前进")
	# 是/否框 1989C 的等待按单位取 R100（9 次），消息等待不取（docs/research/input-wait-rng.md）。
	assert_eq(sequence(ctx).bounds.size(), 11, "只有是/否等待追加随机")
	assert_eq(ctx.state.player.money, 1)


## ACC-M08-EXPLORE-C09
func test_save_after_payment_reloads_once_paid_map_and_target_then_continues() -> void:
	var ctx: FlowContext = context(accepted_answers(true), 20001)
	var world: WorldService = ctx.services.world
	await TreasureMapFlow.run(ctx, world)
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), ctx.data)
	assert_eq(store.save("slot_01", SaveData.capture(ctx.state, 0, &"manual", &"sea")), OK)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	if loaded.error != OK:
		return
	# 测试序列随机源与读档补写的meta.content_packs不属本族比较对象；其余玩法状态逐字段一致。
	var saved: Dictionary = ctx.state.to_dict()
	var restored: Dictionary = loaded.state.to_dict()
	for skipped: String in ["rng", "meta"]:
		saved.erase(skipped)
		restored.erase(skipped)
	for key: String in saved:
		var expected: String = JSON.stringify(saved[key])
		var actual: String = JSON.stringify(restored.get(key))
		assert_eq(actual, expected, "存档字段" + key)
	assert_eq(loaded.state.player.money, 1, "读档后不重复扣款")
	assert_eq(loaded.state.party.item_ids[0], 89)
	assert_eq(loaded.state.items[89].rating_or_discovery, 0)
	# 读档后继续：再次定位需重新确认；余额1不足，仅取两次R2后显示239。
	var events: EventBus = EventBus.new()
	var resumed: FlowContext = FlowContext.new(
		loaded.state,
		ctx.data,
		ScriptedInteraction.new(accepted_answers(false), fail_test),
		events,
		Services.for_state(loaded.state, ctx.data, events)
	)
	resumed.rng.main = TestSequenceRng.new([0, 0])
	var resumed_world: WorldService = resumed.services.world
	var result: FlowResult = await TreasureMapFlow.run(resumed, resumed_world)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(resumed.state.player.money, 1)
	assert_eq(message_ids(resumed), [239] as Array[int])
	assert_eq(sequence(resumed).bounds.size(), 2)
