# 需求：REQ-M09-VM   验收：ACC-M09-VM、ACC-X-STORY-STATIC
# #75 / MOD10:EFFECTIVE:R05：各银行独立selector与顺序，不套建筑公共拦截。
extends GutTest


func _context() -> FlowContext:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.settings.enabled_option_6 = true
	var enemy: Fleet = Fleet.new()
	enemy.uid = 5000
	enemy.admiral_id = 1
	state.fleets.append(enemy)
	return FlowContext.new(
		state, null, ScriptedInteraction.new([], fail_test), EventBus.new(), Services.new()
	)


func _script(scope: String, kind: String, selector: int, nodes: Dictionary) -> Dictionary:
	return {
		"pack": "original",
		"hero_id": -1 if scope == "public" else 0,
		"script":
		{
			"entries":
			[
				{
					"id": scope + kind,
					"scope": scope,
					"chapter": 0,
					"section": 0,
					"trigger": {"kind": kind, "params": {"opponent_context": selector}},
					"start": "start"
				}
			],
			"nodes": nodes
		}
	}


func _setup(ctx: FlowContext) -> BattleSetup:
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = ctx.state.player_fleet().uid
	setup.defender_fleet_uid = 5000
	return setup


func _entries(ctx: FlowContext) -> Array[String]:
	var result: Array[String] = []
	for event: GameEvent in ctx.events.history():
		if event.type == &"story.event_started":
			result.append(event.data.entry)
	return result


## ACC-M09-VM-C06
func test_pre_personal_then_public_interception_does_not_block_second_bank() -> void:
	var ctx: FlowContext = _context()
	var service: StoryService = StoryService.new()
	var nodes: Dictionary = {
		"start":
		{
			"op": "assign",
			"target": {"kind": "variable", "name": "v63"},
			"value": {"kind": "literal", "value": 1},
			"successors": []
		}
	}
	service.scripts = [
		_script("public", "battle_before", 1, nodes), _script("personal", "battle_before", 1, nodes)
	]
	var result: FlowResult = await service.run_pre_battle_hooks(ctx, _setup(ctx))
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(_entries(ctx), ["personalbattle_before", "publicbattle_before"])
	var skip: bool = result.data.get("skip_dialogue", false)
	assert_true(skip)
	assert_eq(ctx.state.story.personal_values[60], 1)
	assert_eq(ctx.state.story.public_values[60], 1)


## ACC-M09-VM-C06
func test_personal_f8_skips_public_and_returns_local_cancellation() -> void:
	var ctx: FlowContext = _context()
	var service: StoryService = StoryService.new()
	service.scripts = [
		_script(
			"personal",
			"battle_before",
			1,
			{"start": {"op": "native", "command": "f8", "args": {}, "successors": []}}
		),
		_script("public", "battle_before", 1, {"start": {"op": "end", "successors": []}})
	]
	var result: FlowResult = await service.run_pre_battle_hooks(ctx, _setup(ctx))
	assert_eq(result.kind, FlowResult.Kind.OK)
	var normal: bool = result.data.get("normal_return", true)
	assert_false(normal)
	assert_eq(_entries(ctx), ["personalbattle_before"])


## ACC-M09-VM-C07
func test_post_uses_each_modified_v60_and_never_public_v63_building_gate() -> void:
	var ctx: FlowContext = _context()
	ctx.state.story.public_values[60] = 8
	ctx.state.story.personal_values[60] = 9
	var service: StoryService = StoryService.new()
	var nodes: Dictionary = {
		"start":
		{
			"op": "assign",
			"target": {"kind": "variable", "name": "v63"},
			"value": {"kind": "literal", "value": 1},
			"successors": []
		}
	}
	service.scripts = [
		_script("public", "battle_after", 8, nodes), _script("personal", "battle_after", 9, nodes)
	]
	var result: FlowResult = await service.run_post_battle_hooks(ctx, BattleOutcome.make(8))
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(_entries(ctx), ["publicbattle_after", "personalbattle_after"])
