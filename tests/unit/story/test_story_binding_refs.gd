# 需求：REQ-M09-BINDING   验收：ACC-M09-BINDING
# M3-F：共享槽边界、引用字段迁移、数组游标、哨兵比较与可复用实体身份。
# 依据 dos-v1/families/binding/opcode-contracts.json 与 story-ops.md“事件数据格式与执行边界”。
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


func v(name: String) -> Dictionary:
	return {"kind": "variable", "name": name}


func run(ctx: FlowContext, nodes: Dictionary) -> FlowResult:
	return await EventRunner.new().run(
		ctx, {"nodes": nodes}, {"id": "bind", "scope": "public", "start": "a"}
	)


func view(field: String) -> Dictionary:
	return {"owner_policy": "capture_entity", "parts": [{"field": field}]}


## ACC-M09-BINDING-C03
func test_bank_slot_boundaries_v0_v63_and_named_v64_isolated_by_scope() -> void:
	var ctx: FlowContext = context()
	var public: StoryVars = StoryVars.new(ctx.state.story, "public")
	var personal: StoryVars = StoryVars.new(ctx.state.story, "personal")
	public.write("v0", 70000)
	public.write("v63", -1)
	public.write("v64", 5)
	assert_eq(ctx.state.story.public_values[0], 4464, "70000 按 u16 回绕")
	assert_eq(ctx.state.story.public_values[63], 65535)
	assert_eq(ctx.state.story.public_values.size(), 64, "v64 不是原 bank 槽")
	var named: int = public.read("v64")
	assert_eq(named, 5)
	var other: int = personal.read("v0")
	assert_eq(other, 0, "公共与个人 bank 各自 64 槽")
	personal.write("v0", 1)
	assert_eq(ctx.state.story.public_values[0], 4464)
	var restored: GameState = GameState.from_dict(ctx.state.to_dict())
	var reloaded: int = StoryVars.new(restored.story, "public").read("v64")
	assert_eq(reloaded, 5)


## ACC-M09-BINDING-C16
func test_reference_arithmetic_moves_between_named_fields_and_unmatched_fails_without_write(
) -> void:
	var ctx: FlowContext = context()
	ctx.state.hero_fame[0].trade = 111
	ctx.state.hero_fame[0].piracy = 222
	var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
	var fields: StoryProjection = StoryProjection.new(ctx, bank)
	bank.write("v12", fields.bind({"kind": "hero", "_id": 0}, view("HeroFame.trade")))
	var shift: Dictionary = {
		"op": "arithmetic",
		"operator": "add",
		"target": v("v12"),
		"value": {"kind": "literal", "value": 2},
		"reference_cases":
		[
			{
				"when_fields": ["HeroFame.trade"],
				"operand": 2,
				"select_view":
				{"owner_policy": "capture_entity", "parts": [{"field": "HeroFame.piracy"}]}
			}
		],
		"successors": []
	}
	var result: FlowResult = await run(ctx, {"a": shift})
	assert_eq(result.kind, FlowResult.Kind.OK)
	var moved: Dictionary = bank.read("v12")
	var moved_field: String = moved["view"]["parts"][0]["field"]
	assert_eq(moved_field, "HeroFame.piracy")
	var value: int = fields.field(moved, "HeroFame.piracy")
	assert_eq(value, 222)
	var entity: Dictionary = moved["entity"]
	var owner_id: int = entity["id"]
	assert_eq(owner_id, 0, "迁移保留捕获所有者")
	# 不在离线证明表中的位移：诊断失败，不改槽、不按地址运算。
	shift["value"] = {"kind": "literal", "value": 4}
	Diagnostics.clear()
	var rejected: FlowResult = await run(ctx, {"a": shift})
	assert_eq(rejected.kind, FlowResult.Kind.CANCELLED)
	var kept: Dictionary = bank.read("v12")
	assert_eq(kept, moved)
	var code: StringName = Diagnostics.history()[-1].code
	assert_eq(code, &"story.reference_shift_unmatched")


## ACC-M09-BINDING-C17
func test_array_capture_keeps_first_index_and_select_wraps_modulus_then_checks_bounds() -> void:
	var ctx: FlowContext = context()
	var items: Array[int] = []
	for index: int in 20:
		items.append(index + 50)
	ctx.state.party.item_ids = items
	var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
	var fields: StoryProjection = StoryProjection.new(ctx, bank)
	var base: Dictionary = fields.bind(
		{"kind": "party", "_id": 0},
		{"owner_policy": "singleton", "parts": [{"field": "PartyState.item_ids[0]"}]}
	)
	var pair: Dictionary = {
		"a":
		{
			"op": "capture_array_index",
			"array": "PartyState.item_ids",
			"capture_key": "k",
			"index": v("v18"),
			"index_modulus": 32768,
			"initial_index": 0,
			"paired": true,
			"target": v("v12"),
			"successors": ["b"]
		},
		"b":
		{
			"op": "assign",
			"target": v("v18"),
			"value": {"kind": "literal", "value": 9},
			"successors": ["c"]
		},
		"c":
		{
			"op": "select_array_element",
			"array": "PartyState.item_ids",
			"capture_key": "k",
			"index": v("v18"),
			"index_modulus": 32768,
			"initial_index": 0,
			"paired": true,
			"target": v("v12"),
			"successors": []
		}
	}
	# [原始下标, 模数, 期望下标或-1失败]；WORD 下标按 32768、BYTE 按 65536 取模。
	var rows: Array = [[3, 32768, 3], [32770, 32768, 2], [65538, 65536, 2], [20, 65536, 20]]
	rows.append([21, 65536, -1])
	for row: Array in rows:
		bank.write("v12", base)
		bank.write("v18", row[0])
		pair["a"]["index_modulus"] = row[1]
		pair["c"]["index_modulus"] = row[1]
		var result: FlowResult = await run(ctx, pair)
		var expected: int = row[2]
		if expected < 0:
			assert_eq(result.kind, FlowResult.Kind.CANCELLED, str(row))
			continue
		assert_eq(result.kind, FlowResult.Kind.OK, str(row))
		var selected: Dictionary = bank.read("v12")
		var index: int = selected["selected_index"]
		assert_eq(index, expected, "改写 v18=9 不影响已捕获下标")
		var probe: StoryProjection = StoryProjection.new(ctx, bank)
		var value: Variant = probe.field(selected, "PartyState.item_ids[selected_index]")
		if expected < 20:
			var item: int = value
			assert_eq(item, expected + 50)
			assert_true(probe.valid)
		else:
			assert_false(probe.valid, "末后一位只可比较，解引用失败")
	# 配对选择缺少捕获：不重读已变化的下标。
	bank.write("v12", base)
	var lonely: Dictionary = {"a": pair["c"]}
	var missing: FlowResult = await run(ctx, lonely)
	assert_eq(missing.kind, FlowResult.Kind.CANCELLED)


## ACC-M09-BINDING-C18
func test_reference_sentinel_comparison_and_unproven_order_fail() -> void:
	var ctx: FlowContext = context()
	var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
	var fields: StoryProjection = StoryProjection.new(ctx, bank)
	var trade: Dictionary = fields.bind({"kind": "hero", "_id": 0}, view("HeroFame.trade"))
	var again: Dictionary = fields.bind({"kind": "hero", "_id": 0}, view("HeroFame.trade"))
	var piracy: Dictionary = fields.bind({"kind": "hero", "_id": 0}, view("HeroFame.piracy"))
	assert_true(fields.compare_references(trade, again, "equal"))
	assert_true(fields.compare_references(trade, piracy, "not_equal"))
	# 同槽引用与 FF/FFFF 哨兵比较：引用永不等于哨兵。
	assert_false(fields.compare_references(trade, 255, "equal"))
	assert_true(fields.compare_references(65535, trade, "not_equal"))
	assert_true(fields.valid)
	fields.compare_references(trade, 7, "equal")
	assert_false(fields.valid, "非哨兵数值与引用比较未证，诊断失败")
	var order: StoryProjection = StoryProjection.new(ctx, bank)
	order.compare_references(trade, piracy, "greater_or_equal")
	assert_false(order.valid, "非同一数组游标的大小顺序未证")


## ACC-M09-BINDING-C14
## ACC-M09-BINDING-C15
func test_reusable_ship_capture_keeps_uid_after_slot_reuse_and_missing_slot_fails() -> void:
	var ctx: FlowContext = context()
	var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
	var fields: StoryProjection = StoryProjection.new(ctx, bank)
	var captured: Dictionary = fields.bind({"kind": "ship", "_id": 0}, view("Ship.cargo_capacity"))
	var entity: Dictionary = captured["entity"]
	var uid: int = entity["id"]
	var identity: String = entity["identity"]
	assert_eq(uid, 2000)
	assert_eq(identity, "uid")
	var original: Ship = ctx.state.ships[0]
	original.slot = 3
	original.cargo_capacity = 77
	var newcomer: Ship = Ship.from_dict(original.to_dict())
	newcomer.uid = 2001
	newcomer.slot = 0
	newcomer.cargo_capacity = 5
	ctx.state.ships.append(newcomer)
	var value: int = fields.field(captured, "Ship.cargo_capacity")
	assert_eq(value, 77, "绑定只保存 UID，不追随槽号复用")
	assert_true(fields.valid)
	Diagnostics.clear()
	var missing: StoryProjection = StoryProjection.new(ctx, bank)
	missing.bind({"kind": "ship", "_id": 9}, view("Ship.cargo_capacity"))
	assert_false(missing.valid)
	var code: StringName = Diagnostics.history()[-1].code
	assert_eq(code, &"story.capture_missing_entity")
