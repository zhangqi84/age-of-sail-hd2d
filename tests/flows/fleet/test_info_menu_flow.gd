# 需求：REQ-M07-SUMMARY、REQ-M13-INPUT   验收：ACC-M07-SUMMARY、ACC-X-STAGED-CANCEL、ACC-X-RNG-BOUND
extends GutTest


## ACC-M07-SUMMARY-C20
## ACC-M07-SUMMARY-C10
func test_person_panel_returns_to_list_then_menu_without_writing_state() -> void:
	var path: String = "res://core/flows/fleet/info_menu_flow.gd"
	assert_true(ResourceLoader.exists(path))
	if not ResourceLoader.exists(path):
		return
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.world.current_port_id = -1
	state.party.person_ids.fill(-1)
	var ui: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "fleet.information", "choose": 2},
			{"expect": "fleet.information.people", "choose": 0},
			{"expect": "fleet.information.person", "choose": 0, "wait_units": 8},
			{"expect": "fleet.information.people", "cancelled": true},
			{"expect": "fleet.information", "cancelled": true}
		],
		fail_test
	)
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, ui, events, Services.for_state(state, data, events)
	)
	var before: Dictionary = state.to_dict()
	var script: GDScript = load(path)
	var result: FlowResult = await script.call("run", ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ui.remaining(), 0)
	# 人物窗 1fea:C999 不自带等待，看完回到列表 D79B→5BD0：等 8 单位取 8 次 R100，其余状态不写。
	var after: Dictionary = state.to_dict()
	var seeds: Dictionary = before["rng"]
	var seed: int = seeds["main"]
	var reference: GameRng = GameRng.create_main(seed)
	reference.idle_draws(8)
	var now: Dictionary = after["rng"]
	var main: int = now["main"]
	assert_eq(main, reference.seed_state)
	after.erase("rng")
	before.erase("rng")
	assert_eq(after, before)
	assert_eq(ui.menus.size(), 5)


## ACC-M07-SUMMARY-C21
## ACC-M07-SUMMARY-C09
func test_unwired_entries_return_to_menu_without_child_wait() -> void:
	var path: String = "res://core/flows/fleet/info_menu_flow.gd"
	assert_true(ResourceLoader.exists(path))
	if not ResourceLoader.exists(path):
		return
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.world.current_port_id = -1
	var answers: Array[Dictionary] = []
	for index: int in range(6, 10):
		answers.append({"expect": "fleet.information", "choose": index})
	answers.append({"expect": "fleet.information", "cancelled": true})
	var ui: ScriptedInteraction = ScriptedInteraction.new(answers, fail_test)
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, ui, events, Services.for_state(state, data, events)
	)
	var before: Dictionary = state.to_dict()
	var script: GDScript = load(path)
	await script.call("run", ctx)
	assert_eq(ui.remaining(), 0)
	assert_eq(ui.menus.size(), 5)
	assert_eq(state.to_dict(), before)
