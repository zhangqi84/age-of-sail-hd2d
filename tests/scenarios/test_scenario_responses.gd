# 需求：REQ-M10-COMMAND、REQ-M13-INPUT   验收：无（T8入口与应答协议自检；独立运行）
extends GutTest
const RUNNER: GDScript = preload("res://tests/scenarios/scenario_runner.gd")
var failures: Array[String] = []


func record_failure(message: String) -> void:
	failures.append(message)


func entry_error(definition: Dictionary) -> String:
	return RUNNER.call("constructed_start_error", definition)


func test_constructed_entry_requires_title_and_slot_one_load() -> void:
	var valid: Dictionary = {
		"origin": "constructed_save",
		"setup": [],
		"answers": [{"expect": "app.title", "choose": 0}, {"expect": "app.load", "choose": 0}]
	}
	assert_eq(entry_error(valid), "")
	var second: Dictionary = valid.duplicate(true)
	second["constructed_audit_mode"] = "secondduel_only"
	assert_eq(entry_error(second), "")
	second["constructed_audit_mode"] = "unknown"
	assert_false(entry_error(second).is_empty())
	for index: int in 2:
		var wrong: Dictionary = valid.duplicate(true)
		wrong["answers"][index]["choose"] = 1
		assert_false(entry_error(wrong).is_empty())
	var bypass: Dictionary = valid.duplicate(true)
	bypass["answers"][0]["expect"] = "battle_input:combat.command"
	assert_false(entry_error(bypass).is_empty())
	assert_eq(entry_error({"origin": "legacy"}), "")


func test_battle_duel_and_map_answers_keep_existing_protocol() -> void:
	var adapter: ScenarioInteraction = ScenarioInteraction.new(
		[
			{"expect": "battle_input:combat.command", "action": "info", "choose": 7},
			{"expect": "duel_input:duel.command", "action": "attack", "wait_units": 2},
			{"expect": "pick_on_map:combat.target", "choose": 42},
			{"expect": "battle_input:combat.command", "cancelled": true}
		],
		record_failure,
		get_tree()
	)
	var battle: BattleInputSpec = BattleInputSpec.new()
	battle.id = &"combat.command"
	var command: BattleCommand = await adapter.battle_input(battle)
	assert_eq(command.action, &"info")
	assert_eq(command.value, 7)
	var duel: DuelInputSpec = DuelInputSpec.new()
	duel.id = &"duel.command"
	var duel_command: DuelCommand = await adapter.duel_input(duel)
	assert_eq(duel_command.action, &"attack")
	assert_eq(duel_command.wait_units, 2)
	var target: MapPickSpec = MapPickSpec.new()
	target.id = &"combat.target"
	var choice: Choice = await adapter.pick_on_map(target)
	assert_eq(choice.value, 42)
	var cancelled: BattleCommand = await adapter.battle_input(battle)
	assert_true(cancelled.cancelled)
	assert_eq(adapter.answer_index, 4)
	assert_eq(adapter.remaining(), 0)
	assert_true(failures.is_empty())


func test_battle_mismatch_stops_at_actual_answer() -> void:
	var adapter: ScenarioInteraction = ScenarioInteraction.new(
		[{"expect": "duel_input:duel.command"}, {"expect": "next"}], record_failure, get_tree()
	)
	var battle: BattleInputSpec = BattleInputSpec.new()
	battle.id = &"combat.command"
	var command: BattleCommand = await adapter.battle_input(battle)
	assert_true(command.cancelled)
	assert_eq(adapter.remaining(), 1)
	assert_eq(failures.size(), 1)
	assert_string_contains(failures[0], "duel_input:duel.command")
	assert_string_contains(failures[0], "battle_input:combat.command")


func audit_session() -> GameSession:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var adapter: ScriptedInteraction = ScriptedInteraction.new([], record_failure)
	var events: EventBus = EventBus.new()
	var active: GameSession = GameSession.new(null, adapter, events)
	active.ctx = FlowContext.new(state, null, adapter, events, Services.new())
	return active


func test_audit_rejects_duel_end_after_battle_end() -> void:
	var active: GameSession = audit_session()
	var audit: ConstructedRunAudit = ConstructedRunAudit.new()
	audit.attach(active)
	active.events.emit(&"combat.started")
	active.events.emit(&"combat.duel_started", {"naval": true})
	active.events.emit(&"combat.ended")
	active.events.emit(&"combat.duel_ended")
	assert_false(audit.errors(false, false, true).is_empty())
	assert_false(audit.naval_duel_ended)


func test_audit_accepts_ordered_duel_without_writing_live_state() -> void:
	var active: GameSession = audit_session()
	var owner: GameState = active.ctx.state
	var before: String = JSON.stringify(owner.to_dict(), "", true)
	var audit: ConstructedRunAudit = ConstructedRunAudit.new()
	audit.attach(active)
	active.events.emit(&"combat.started")
	active.events.emit(&"combat.duel_started", {"naval": true})
	active.events.emit(&"combat.duel_ended")
	active.events.emit(&"combat.ended")
	assert_true(audit.errors(false, false, true).is_empty())
	assert_true(audit.naval_duel_ended)
	# 第二清单单挑完成不能使主清单缺失的港auto/海存读回链通过。
	assert_false(audit.errors(false, false, false).is_empty())
	assert_same(active.ctx.state, owner)
	assert_eq(JSON.stringify(active.ctx.state.to_dict(), "", true), before)
