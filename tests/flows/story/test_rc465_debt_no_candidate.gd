# 验收：无（RC-465 DEC-DEFECTS 登记：原版 SNR0 114E..1180 讨债欠债人候选为空时无限重抽卡死，现在不进事件、本次取消）
# 13 号港银行接讨债（模式 5 第 0 节，选择器 8）：79..119 号人物没有一人在 v23 指定半区的港口时，
# 不进抽人循环、不取随机、不改委托变量与章节，银行照常；有候选时仍照原版 R(41) 重抽（见 test_story_task_modes 模式 5）。
extends GutTest

const DEBT_PORT: int = 13
const BANK: int = 8

var _service: StoryService


func before_all() -> void:
	var root: String = OS.get_environment("NEWKOUKAI2_DATA")
	if not root.is_empty():
		_service = StoryCatalog.load_from(root, GameData.load_from(root))


func after_all() -> void:
	_service = null


func _ctx(half: int, low_port: int, high_port: int) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		FacilityInteraction.new(),
		events,
		Services.for_state(state, data, events, _service)
	)
	_service.bind_state(state)
	state.settings.enabled_option_6 = false
	state.story.public_phase = 5
	state.story.public_values[17] = 7
	state.story.public_values[23] = half
	for raw: int in range(79, 120):
		var person: Person = state.person(raw)
		if person != null:
			person.port_id = -1
	# 只在另一半区放一个人：原版对 v23 指定的半区仍是“候选为空”。
	state.person(79).port_id = low_port
	state.person(80).port_id = high_port
	ctx.rng.story = TestSequenceRng.new([])
	return ctx


func _assert_skipped(ctx: FlowContext, label: String) -> void:
	Diagnostics.clear()
	var result: FlowResult = await TaskDispatch.run(ctx, _service, DEBT_PORT, BANK, "public")
	var rng: TestSequenceRng = ctx.rng.story
	assert_eq(result.kind, FlowResult.Kind.OK, label + "：不失败、银行照常")
	var normal_return: bool = result.data.get("normal_return", false)
	var path: Array = result.data.get("path", [])
	assert_true(normal_return, label + "：照常回到银行菜单")
	assert_eq(path.size(), 0, label + "：不进事件节点")
	assert_eq(rng.bounds, [] as Array[int], label + "：不取 R(41)")
	assert_eq(ctx.state.story.public_phase, 5, label + "：章节不推进，下次进银行再抽")
	assert_eq(ctx.state.story.public_values[17], 7, label + "：v17 不写")
	var codes: Array = Diagnostics.history().map(
		func(row: Dictionary) -> String: return str(row.get("code", ""))
	)
	assert_has(codes, "story.debt_debtor_no_candidate", label + "：写诊断")
	assert_does_not_have(codes, "story.execution_limit", label + "：不撞执行上限")


func test_low_half_without_candidate_skips_debt_event() -> void:
	if _service == null:
		pending("本机转换内容未配置")
		return
	await _assert_skipped(_ctx(0, -1, 50), "v23=0 只有高半区有人")


func test_high_half_without_candidate_skips_debt_event() -> void:
	if _service == null:
		pending("本机转换内容未配置")
		return
	await _assert_skipped(_ctx(1, 3, -1), "v23=1 只有低半区有人")
