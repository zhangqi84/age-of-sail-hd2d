# 验收：ACC-M09-VM、ACC-M09-BINDING（#252 中文3815D..382C1 unsigned WORD）
extends GutTest


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)


func luck(fields: StoryProjection, id: int = 4) -> Dictionary:
	return fields.bind(
		{"kind": "person", "_id": id},
		{"owner_policy": "capture_entity", "parts": [{"field": "Person.luck"}]}
	)


func test_reference_word_is_identity_not_luck_and_comparison_keeps_direction() -> void:
	var ctx: FlowContext = context()
	var fields: StoryProjection = StoryProjection.new(
		ctx, StoryVars.new(ctx.state.story, "personal")
	)
	for value: int in [0, 100]:
		ctx.state.persons[4].luck = value
		var reference: Dictionary = luck(fields)
		assert_true(fields.compare_references(reference, 199, "greater_or_equal"))
		assert_true(fields.compare_references(reference, 0x13a1, "equal"))
		assert_true(fields.compare_references(0x13a1, reference, "less_or_equal"))
		assert_false(fields.compare_references(199, reference, "greater_or_equal"))
		assert_true(fields.compare_references(reference, -1, "less_or_equal"), "数字按u16比较")
	assert_true(fields.valid)


func test_unknown_reference_domain_stays_diagnostic() -> void:
	var ctx: FlowContext = context()
	var fields: StoryProjection = StoryProjection.new(
		ctx, StoryVars.new(ctx.state.story, "personal")
	)
	assert_false(fields.compare_references(luck(fields, 1000), 199, "greater_or_equal"))
	assert_false(fields.valid, "不对扩展人物伪造原版WORD身份")


func test_dynamic_binding_captures_person_once_and_keeps_existing_save_shape() -> void:
	var ctx: FlowContext = context()
	var bank: StoryVars = StoryVars.new(ctx.state.story, "personal")
	var fields: StoryProjection = StoryProjection.new(ctx, bank)
	bank.write("v9", 0x104)
	var reference: Dictionary = fields.bind(
		{"kind": "person", "capture_id": {"name": "v9"}},
		{"owner_policy": "capture_entity", "parts": [{"field": "Person.luck"}]}
	)
	bank.write("v9", 5)
	assert_true(fields.compare_references(reference, 0x13a1, "equal"))
	assert_true(fields.compare_references(luck(fields, 3), reference, "less_or_equal"))
	assert_eq(reference.keys().size(), 2, "身份由捕获实体和当前有名视图推导，不增地址存档字段")


func test_synthetic_reference_comparison_keeps_r200_then_conditional_r3_without_content() -> void:
	for blocked: bool in [false, true]:
		var ctx: FlowContext = context()
		var bank: StoryVars = StoryVars.new(ctx.state.story, "personal")
		bank.set_flag("flag_0", blocked)
		ctx.rng.story.set_trace(true)
		var nodes: Dictionary = {
			"bind":
			{
				"op": "native",
				"command": "d0",
				"args":
				{
					"target": {"kind": "variable", "name": "v1"},
					"entity": {"kind": "person", "_id": 4},
					"view": {"owner_policy": "capture_entity", "parts": [{"field": "Person.luck"}]}
				},
				"successors": ["r200"]
			},
			"r200":
			{
				"op": "native",
				"command": "eb",
				"args": {"destination": {"kind": "variable", "name": "v2"}, "upper_bound": 200},
				"successors": ["identity"]
			},
			"identity":
			{
				"op": "if",
				"condition":
				{
					"left": {"kind": "variable", "name": "v1"},
					"right": {"kind": "variable", "name": "v2"},
					"operator": "greater_or_equal"
				},
				"successors": ["flag", "end"]
			},
			"flag":
			{
				"op": "if",
				"condition":
				{
					"left": {"kind": "flag", "name": "flag_0"},
					"right": {"kind": "literal", "value": 0},
					"operator": "equal"
				},
				"successors": ["r3", "end"]
			},
			"r3":
			{
				"op": "native",
				"command": "eb",
				"args": {"destination": {"kind": "variable", "name": "v16"}, "upper_bound": 3},
				"successors": ["end"]
			},
			"end": {"op": "end", "successors": []}
		}
		var expected: GameRng = GameRng.create_story(ctx.rng.story.seed_state)
		var r200: int = expected.roll(200, &"test.r200")
		var r3: int = expected.roll(3, &"test.r3") if not blocked else 0
		var other_seeds: Array[int] = [ctx.rng.main.seed_state, ctx.rng.ext.seed_state]
		var result: FlowResult = await EventRunner.new().run(
			ctx, {"nodes": nodes}, {"id": "synthetic-word", "scope": "personal", "start": "bind"}
		)
		assert_eq(result.kind, FlowResult.Kind.OK)
		var actual_r200: int = bank.read("v2")
		var actual_r3: int = bank.read("v16")
		assert_eq(actual_r200, r200)
		assert_eq(actual_r3, r3)
		assert_eq(ctx.rng.story.seed_state, expected.seed_state)
		assert_eq([ctx.rng.main.seed_state, ctx.rng.ext.seed_state], other_seeds)
		var bounds: Array[int] = []
		for item: RngTraceEntry in ctx.rng.story.trace():
			bounds.append(item.bound)
			assert_eq(item.tag, &"story.event.random")
		assert_eq(bounds, [200] if blocked else [200, 3])
		var path: Array = result.data["path"]
		assert_eq(
			path,
			(
				["bind", "r200", "identity", "flag", "end"]
				if blocked
				else ["bind", "r200", "identity", "flag", "r3", "end"]
			)
		)


func test_real_snr5_nodes_keep_r200_then_conditional_r3_order() -> void:
	var root: String = OS.get_environment("NEWKOUKAI2_DATA")
	if root.is_empty():
		pending("本机真实内容未配置")
		return
	var source: Dictionary = JSON.parse_string(
		PackFiles.read_text(root.path_join("events/snr5.json"))
	)
	var original: Dictionary = source["nodes"]
	var prefix: String = "dos-zh:SNR5.DAT:instruction:"
	for blocked: bool in [false, true]:
		var ctx: FlowContext = context()
		var bank: StoryVars = StoryVars.new(ctx.state.story, "personal")
		bank.set_flag("flag_0", blocked)
		# 取真实转换的连续逻辑节点；只裁去UI和本测试范围外的后继。
		var nodes: Dictionary = {}
		for offset: String in [
			"00000AA1", "00000AA6", "00000AA9", "00000AD1", "00000AD6", "00000ADA"
		]:
			var original_node: Dictionary = original[prefix + offset]
			nodes[prefix + offset] = original_node.duplicate(true)
		nodes[prefix + "00000AA9"]["successors"] = [prefix + "00000AD1"]
		nodes[prefix + "00000AD1"]["successors"][1] = "end"
		nodes[prefix + "00000AD6"]["successors"][1] = "end"
		nodes[prefix + "00000ADA"]["successors"] = ["end"]
		nodes["end"] = {"op": "end", "successors": []}
		var seed: int = ctx.rng.story.seed_state
		var expected: GameRng = GameRng.create_story(seed)
		var r200: int = expected.roll(200, &"test.r200")
		var r3: int = expected.roll(3, &"test.r3") if not blocked else 0
		var main_before: int = ctx.rng.main.seed_state
		var ext_before: int = ctx.rng.ext.seed_state
		var result: FlowResult = await EventRunner.new().run(
			ctx,
			{"nodes": nodes},
			{"id": "snr5-word", "scope": "personal", "start": prefix + "00000AA1"}
		)
		assert_eq(result.kind, FlowResult.Kind.OK)
		var actual_r200: int = bank.read("v2")
		var actual_r3: int = bank.read("v16")
		assert_eq(actual_r200, r200)
		assert_eq(actual_r3, r3)
		assert_eq(ctx.rng.story.seed_state, expected.seed_state)
		assert_eq(ctx.rng.main.seed_state, main_before)
		assert_eq(ctx.rng.ext.seed_state, ext_before)
		var reference: Dictionary = bank.read("v1")
		var fields: StoryProjection = StoryProjection.new(ctx, bank)
		assert_true(fields.compare_references(reference, 0x13a1, "equal"))
		# 无新增原地址存档字段；现有有名引用仍可真存读。
		var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), ctx.data)
		assert_eq(store.save("slot_01", SaveData.capture(ctx.state, 1)), OK)
		assert_eq(store.load("slot_01").error, OK)
