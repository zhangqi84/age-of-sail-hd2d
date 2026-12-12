# 需求：REQ-M09-BINDING   验收：ACC-M09-BINDING、ACC-M09-VM
extends GutTest


## ACC-M09-BINDING-C06
## ACC-M09-BINDING-C09
func test_packed_discovery_write_preserves_static_category_but_rejects_category_change() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var ctx: FlowContext = FlowContext.new(state, data, null, EventBus.new(), Services.new())
	var bank: StoryVars = StoryVars.new(state.story, "public")
	var fields: StoryProjection = StoryProjection.new(ctx, bank)
	bank.write(
		"v1",
		fields.bind(
			{"kind": "discovery", "_id": 0},
			{
				"parts":
				[
					{"field": "DiscoveryDef.category", "width_bits": 8},
					{"field": "DiscoveryState.reported", "width_bits": 8}
				]
			}
		)
	)
	var expression: Dictionary = {
		"kind": "reference_value",
		"variable": "v1",
		"cases":
		[
			{
				"when_fields": ["DiscoveryDef.category", "DiscoveryState.reported"],
				"projection":
				{
					"kind": "field_update",
					"parts":
					[
						{
							"field": "DiscoveryDef.category",
							"encoding": "integer",
							"mask": 7,
							"shift": 0,
							"preserve_mask": 0
						},
						{
							"field": "DiscoveryState.reported",
							"encoding": "boolean",
							"mask": 16,
							"shift": 0,
							"preserve_mask": 0
						}
					]
				}
			}
		]
	}
	var category: int = data.discovery(0).category
	fields.write(expression, category | 16)
	assert_true(fields.valid)
	assert_true(state.discoveries[0].reported)
	fields.write(expression, (category ^ 1) | 16)
	assert_false(fields.valid)
	assert_eq(data.discovery(0).category, category)


func context() -> FlowContext:
	var state: GameState = GameState.new()
	state.story = StoryState.new()
	var person: Person = Person.new()
	person.id = 18
	person.loyalty = 75
	state.persons.append(person)
	return FlowContext.new(
		state, null, ScriptedInteraction.new([], fail_test), EventBus.new(), Services.new()
	)


func access(name: String, projection: Dictionary) -> Dictionary:
	return {
		"kind": "reference_value",
		"variable": name,
		"cases": [{"when_fields": ["Person.loyalty"], "projection": projection}],
		"on_unmatched": "diagnostic_error"
	}


## ACC-M09-BINDING-C04、ACC-M09-BINDING-C06、ACC-M03-LIFETIME-C08
func test_capture_owner_and_read_byte_zero_extend() -> void:
	var ctx: FlowContext = context()
	var vars: StoryVars = StoryVars.new(ctx.state.story, "public")
	var fields: StoryProjection = StoryProjection.new(ctx, vars)
	vars.write("v0", 274)
	var view: Dictionary = {
		"owner_policy": "capture_entity", "parts": [{"field": "Person.loyalty", "width_bits": 8}]
	}
	vars.write(
		"v1",
		fields.bind({"kind": "person", "capture_id": {"name": "v0", "truncate_bits": 8}}, view)
	)
	vars.write("v0", 42)
	var expr: Dictionary = access(
		"v1",
		{
			"kind": "field_bits",
			"parts": [{"field": "Person.loyalty", "encoding": "integer", "mask": 255, "shift": 0}],
			"mask": 255,
			"width_bits": 8
		}
	)
	var number: int = fields.evaluate(expr)
	assert_eq(number, 75)
	var update: Dictionary = access(
		"v1",
		{
			"kind": "field_update",
			"parts":
			[
				{
					"field": "Person.loyalty",
					"encoding": "integer",
					"mask": 255,
					"shift": 0,
					"preserve_mask": 0
				}
			],
			"width_bits": 8
		}
	)
	fields.write(update, 91)
	assert_eq(ctx.state.persons[0].loyalty, 91)
	assert_true(fields.valid)


## ACC-M09-BINDING-C08
func test_mismatched_reference_fails_without_mutation() -> void:
	var ctx: FlowContext = context()
	var vars: StoryVars = StoryVars.new(ctx.state.story, "public")
	var fields: StoryProjection = StoryProjection.new(ctx, vars)
	vars.write("v1", 4)
	fields.write(access("v1", {"kind": "field_update", "parts": []}), 99)
	assert_false(fields.valid)
	assert_eq(ctx.state.persons[0].loyalty, 75)


## ACC-M09-BINDING-C08、ACC-M03-LIFETIME-C08
func test_projection_cannot_change_captured_entity_kind() -> void:
	var ctx: FlowContext = context()
	var fields: StoryProjection = StoryProjection.new(ctx, StoryVars.new(ctx.state.story, "public"))
	var reference: Dictionary = fields.bind(
		{"kind": "nation", "_id": 18},
		{"owner_policy": "capture_entity", "parts": [{"field": "NationState.relations[0]"}]}
	)
	fields.set_field(reference, "Person.loyalty", 100)
	assert_false(fields.valid)
	assert_eq(ctx.state.persons[0].loyalty, 75)


## ACC-M09-BINDING-C07
func test_boolean_mask_is_not_integer_one() -> void:
	var ctx: FlowContext = context()
	ctx.state.persons[0].rival_gift_eligible = true
	var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
	var fields: StoryProjection = StoryProjection.new(ctx, bank)
	bank.write(
		"v0",
		fields.bind(
			{"kind": "person", "_id": 18}, {"parts": [{"field": "Person.rival_gift_eligible"}]}
		)
	)
	var expr: Dictionary = {
		"kind": "reference_value",
		"variable": "v0",
		"cases":
		[
			{
				"when_fields": ["Person.rival_gift_eligible"],
				"projection":
				{
					"kind": "field_bits",
					"mask": 128,
					"parts":
					[
						{
							"field": "Person.rival_gift_eligible",
							"encoding": "boolean",
							"mask": 128,
							"shift": 0
						}
					]
				}
			}
		]
	}
	var actual: int = fields.evaluate(expr)
	assert_eq(actual, 128)


## ACC-M09-BINDING-C10
func test_named_cursor_end_comparison_and_dereference_boundary() -> void:
	var ctx: FlowContext = context()
	ctx.state.party = PartyState.new()
	ctx.state.party.item_ids = [-1, 25, -1]
	var fields: StoryProjection = StoryProjection.new(ctx, StoryVars.new(ctx.state.story, "public"))
	var first: Dictionary = fields.bind(
		{"kind": "party", "_id": 0}, {"parts": [{"field": "PartyState.item_ids[0]"}]}
	)
	var end: Dictionary = fields.bind(
		{"kind": "party", "_id": 0}, {"parts": [{"field": "PartyState.item_ids[length]"}]}
	)
	assert_true(fields.compare_references(first, end, "less_or_equal"))
	assert_false(fields.compare_references(first, 255, "equal"))
	assert_true(fields.valid)
	fields.field(end, "PartyState.item_ids[length]")
	assert_false(fields.valid)


## ACC-M09-BINDING-C11、ACC-M03-LIFETIME-C10
func test_name_cell_requires_load_before_string_use() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var ctx: FlowContext = context()
	ctx.data = data
	var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
	var fields: StoryProjection = StoryProjection.new(ctx, bank)
	var cell: Dictionary = fields.bind(
		{"kind": "goods", "_id": 1},
		{
			"owner_policy": "goods_name_reference_cell",
			"parts": [{"field": "GoodsDef.name_text_id", "value_kind": "text_reference"}]
		}
	)
	bank.write("v0", cell)
	var loaded: Variant = fields.evaluate(
		{
			"kind": "reference_value",
			"variable": "v0",
			"cases":
			[
				{
					"when_fields": ["GoodsDef.name_text_id"],
					"projection":
					{
						"kind": "field_text",
						"parts":
						[{"field": "GoodsDef.name_text_id", "value_kind": "text_reference"}]
					}
				}
			]
		}
	)
	assert_true(loaded is Dictionary)
	if loaded is Dictionary:
		var reference: Dictionary = loaded
		var policy: String = reference["view"]["owner_policy"]
		assert_ne(policy, "goods_name_reference_cell")
		assert_eq(fields.string_id(reference), String(data.goods(1).name.id))


## ACC-M09-BINDING-C12、ACC-M03-LIFETIME-C09
func test_colony_reload_updates_old_references_and_load_does_not_restore_scratch() -> void:
	var ctx: FlowContext = context()
	var bank: StoryVars = StoryVars.new(ctx.state.story, "public")
	var fields: StoryProjection = StoryProjection.new(ctx, bank)
	fields.text_context.colony_names = {0: "test:first", 1: "test:second"}
	var view: Dictionary = {
		"owner_policy": "shared_loaded_colony",
		"parts": [{"field": "StoryTextContext.colony_name_text_id", "value_kind": "text"}]
	}
	var old: Dictionary = fields.bind({"kind": "colony", "_id": 0}, view)
	assert_eq(fields.string_id(old), "test:first")
	fields.bind({"kind": "colony", "_id": 1}, view)
	assert_eq(fields.string_id(old), "test:second")
	var restored: StoryProjection = StoryProjection.new(ctx, bank)
	assert_eq(restored.string_id(old), "")
	assert_false(restored.valid)


## ACC-M09-BINDING-C13
func test_person_fleet_byte_write_updates_named_link_and_uid() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = Fleet.new()
	fleet.uid = 444
	fleet.slot = 4
	ctx.state.fleets.append(fleet)
	var fields: StoryProjection = StoryProjection.new(ctx, StoryVars.new(ctx.state.story, "public"))
	var reference: Dictionary = fields.bind(
		{"kind": "person", "_id": 18}, {"parts": [{"field": "Person.raw_fleet_index"}]}
	)
	fields.set_field(reference, "Person.raw_fleet_index", 4)
	assert_eq(ctx.state.person(18).fleet_uid, 444)
	assert_eq(ctx.state.person(18).fleet_link, Person.FleetLink.FLEET)
	fields.set_field(reference, "Person.raw_fleet_index", 254)
	assert_eq(ctx.state.person(18).fleet_uid, -1)
	assert_eq(ctx.state.person(18).fleet_link, Person.FleetLink.RESERVED_FE)
	fields.set_field(reference, "Person.raw_fleet_index", 255)
	assert_eq(ctx.state.person(18).fleet_link, Person.FleetLink.NONE)
	fields.set_field(reference, "Person.raw_fleet_index", 99)
	assert_eq(ctx.state.person(18).fleet_link, Person.FleetLink.DANGLING)
	assert_eq(ctx.state.person(18).raw_fleet_index, 99)


class BalanceService:
	extends Services

	func get_duel_balance(_ctx: FlowContext) -> int:
		return 137


## ACC-M09-VM-C19
func test_duel_projection_uses_service_query_and_unwired_is_safe() -> void:
	var ctx: FlowContext = context()
	var fields: StoryProjection = StoryProjection.new(ctx, StoryVars.new(ctx.state.story, "public"))
	Diagnostics.clear()
	var balance: int = fields.evaluate({"kind": "state", "name": "duel_balance"})
	assert_eq(balance, 0)
	var code: StringName = Diagnostics.history()[-1].code
	assert_eq(code, &"story.duel_unwired")
	ctx.services.combat = RefCounted.new()
	balance = fields.evaluate({"kind": "state", "name": "duel_balance"})
	assert_eq(balance, 0)
	code = Diagnostics.history()[-1].code
	assert_eq(code, &"story.duel_unwired")
	# 用应用层查询替身验证规则不识别任何具体战斗实现。
	ctx.services = BalanceService.new()
	Diagnostics.clear()
	balance = fields.evaluate({"kind": "state", "name": "duel_balance"})
	assert_eq(balance, 137)
	assert_eq(Diagnostics.history().size(), 0)
