# 需求：REQ-M09-BINDING   验收：ACC-M09-BINDING
# #322：引用算术无匹配分支时，按转换器登记的原 DS 地址表（中文MAIN 3710B）换成数值继续运算。
extends GutTest

const TABLE: Dictionary = {
	"fleet": {"base": 0x2E76, "stride": 0x85, "fields": {"Fleet.world_x": 0, "Fleet.world_y": 2}}
}


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)
	var fleet: Fleet = Fleet.from_dict(state.fleets[0].to_dict())
	fleet.uid = state.alloc_uid()
	fleet.slot = 10
	state.fleets.append(fleet)
	return ctx


func capture(ctx: FlowContext, field: String) -> Dictionary:
	var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
	var fields: StoryProjection = StoryProjection.new(ctx, bank)
	var reference: Dictionary = fields.bind(
		{"kind": "fleet", "_id": 10},
		{"owner_policy": "capture_entity", "parts": [{"field": field}]}
	)
	bank.write("v10", reference)
	return reference


func run_add(ctx: FlowContext, table: Dictionary) -> FlowResult:
	var script: Dictionary = {
		"nodes":
		{
			"a":
			{
				"op": "arithmetic",
				"operator": "add",
				"target": {"kind": "variable", "name": "v10"},
				"value": {"kind": "literal", "value": 1},
				"successors": []
			}
		}
	}
	if not table.is_empty():
		script["reference_addresses"] = table
	return await EventRunner.new().run(ctx, script, {"id": "ref", "scope": "public", "start": "a"})


## ACC-M09-BINDING-C28
func test_unmatched_reference_becomes_original_address_then_plain_number() -> void:
	var ctx: FlowContext = context()
	capture(ctx, "Fleet.world_y")
	var result: FlowResult = await run_add(ctx, TABLE)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var raw: Variant = StoryVars.new(ctx.state.story, "public").read("v10")
	assert_true(raw is int, "换算后是普通数值，不再是引用")
	var value: int = raw
	assert_eq(value, 0x33AB, "SNR6:158C：DS:2E76 + 0x85×10 + 2 = 0x33AA，再 +1")


## ACC-M09-BINDING-C28
func test_missing_table_still_fails_without_write() -> void:
	var ctx: FlowContext = context()
	var reference: Dictionary = capture(ctx, "Fleet.world_y")
	Diagnostics.clear()
	var result: FlowResult = await run_add(ctx, {})
	assert_eq(result.kind, FlowResult.Kind.CANCELLED, "旧数据没有地址表：仍按原诊断取消")
	var code: StringName = Diagnostics.history()[-1].code
	assert_eq(code, &"story.reference_shift_unmatched")
	var kept: Dictionary = StoryVars.new(ctx.state.story, "public").read("v10")
	assert_eq(kept, reference)


## ACC-M09-BINDING-C28
func test_unregistered_field_or_kind_fails_instead_of_zero() -> void:
	var ctx: FlowContext = context()
	var reference: Dictionary = capture(ctx, "Fleet.objective")
	Diagnostics.clear()
	var result: FlowResult = await run_add(ctx, TABLE)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED, "表里没有 objective，不回退成 0")
	var code: StringName = Diagnostics.history()[-1].code
	assert_eq(code, &"story.reference_shift_unmatched")
	var kept: Dictionary = StoryVars.new(ctx.state.story, "public").read("v10")
	assert_eq(kept, reference)
	var fields: StoryProjection = StoryProjection.new(ctx, StoryVars.new(ctx.state.story, "public"))
	fields.reference_addresses = TABLE
	var hero: Dictionary = fields.bind(
		{"kind": "hero", "_id": 0},
		{"owner_policy": "capture_entity", "parts": [{"field": "HeroFame.trade"}]}
	)
	var hero_address: int = fields.reference_address(hero)
	assert_eq(hero_address, -1, "未登记类别")
	var field_address: int = fields.reference_address(reference)
	assert_eq(field_address, -1, "未登记字段")
