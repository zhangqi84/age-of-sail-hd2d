# 需求：REQ-M01-IDENTITY   验收：ACC-M01-IDENTITY、ACC-X-CONTENT
# #42：合成内容包、存档迁移与随机隔离。
extends GutTest


func before_each() -> void:
	Diagnostics.clear()


func test_pack_reference_visibility_and_transitive_dependencies() -> void:
	var data: GameData = GameData.load_from(PackFixture.write_package(), ["ext_demo"])
	assert_not_null(data)
	if data == null:
		return
	var headers: Dictionary = {
		"ext_demo": {"requires": {"original": "1.0"}},
		"middle": {"requires": {"ext_demo": "1.0"}},
		"leaf": {"requires": {"middle": "1.0"}}
	}
	var visible: PackedStringArray = ContentPackLoader._visible("leaf", headers)
	assert_true(visible.has("ext_demo"))
	var ref: Dictionary = {"kind": "person", "_id": 1000.0}
	assert_false(ContentPackLoader._references_visible(ref, data, ["original", "leaf"], {}))
	assert_true(ContentPackLoader._references_visible(ref, data, visible, {}))
	assert_false(
		ContentPackLoader._references_visible(
			{"text_id": "ext_demo:greeting"}, data, ["original", "leaf"], {"ext_demo": {}}
		)
	)


func test_economic_port_without_location_is_rejected() -> void:
	var state: Dictionary = SyntheticData.state_dict()
	var ports: Array = state["ports"]
	var first: Dictionary = ports[0]
	var orphan: Dictionary = first.duplicate(true)
	orphan["id"] = 1000
	ports.append(orphan)
	assert_false(StateReferences.validate(state))


func test_saved_pack_comparison_and_append_only_migration() -> void:
	var saved: Array = [
		{"id": "a", "version": "1.0", "sha256": "0".repeat(64)},
		{"id": "missing", "version": "1.0", "sha256": "0".repeat(64)}
	]
	var installed: Array = [
		{"id": "a", "version": "2.0", "sha256": "1".repeat(64)},
		{"id": "new", "version": "1.0", "sha256": "1".repeat(64)}
	]
	var compared: Dictionary = ContentPackPolicy.compare(saved, installed)
	var missing: Array = compared.get("missing", [])
	assert_eq(missing, ["missing"])
	var major_mismatch: Array = compared.get("major_mismatch", [])
	assert_eq(major_mismatch, ["a"])
	var added: Array = compared.get("added", [])
	assert_eq(added, [installed[1]])
	var state: Dictionary = {"persons": [{"id": 1, "name": "旧"}], "meta": {"old": 1}}
	var result: Dictionary = ContentPackPolicy.merge_initial(
		state, {"persons": [{"id": 1000, "name": "新"}], "meta": {"new": 2}}
	)
	var people: Array = result.get("persons", [])
	assert_eq(people.size(), 2)
	var old_people: Array = state["persons"]
	assert_eq(old_people.size(), 1)
	var metadata: Dictionary = result.get("meta", {})
	assert_eq(metadata, {"old": 1, "new": 2})
	assert_true(
		ContentPackPolicy.merge_initial(state, {"persons": [{"id": 1, "name": "旧"}]}).is_empty()
	)
	assert_true(ContentPackPolicy.merge_initial(state, {"meta": {"old": 1}}).is_empty())
	assert_true(
		ContentPackPolicy.merge_initial(state, {"persons": [{"id": 1.0, "name": "旧"}]}).is_empty()
	)


func test_original_ids_pools_and_keys() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	assert_not_null(data)
	if data == null:
		return
	assert_eq(data.count(&"persons"), 120)
	assert_eq(data.ids(&"persons"), data.pool(&"persons", &"original"))
	assert_eq(data.key_of(&"persons", 12), &"original:person:12")
	assert_eq(data.id_of(&"original:person:12"), 12)
	assert_eq(data.id_of(&"missing:person:12"), -1)


func test_ext_rng_saved_and_old_state_shape_preserved() -> void:
	var old: Dictionary = SyntheticData.state_dict()
	var restored: GameState = GameState.from_dict(old)
	assert_eq(restored.to_dict(), old)
	var fresh: GameState = GameState.new_game(GameData.load_from(SyntheticData.write_package()), 0)
	var before: int = fresh.rng.main.seed_state
	assert_eq(fresh.rng.ext.seed_state, before ^ 0x5A5A5A5A)
	fresh.rng.ext.roll(100, &"ext.demo")
	assert_eq(fresh.rng.main.seed_state, before)
	var roundtrip: GameState = GameState.from_dict(fresh.to_dict())
	assert_eq(roundtrip.rng.ext.seed_state, fresh.rng.ext.seed_state)
	var saved_meta: Dictionary = fresh.to_dict()["meta"]
	assert_true(saved_meta.has("content_packs"))


func test_sparse_pack_entities_price_and_initial_state() -> void:
	var directory: String = PackFixture.write_package()
	var original: GameData = GameData.load_from(directory)
	var extended: GameData = GameData.load_from(directory, ["ext_demo"])
	assert_not_null(extended)
	if extended == null:
		fail_test(str(Diagnostics.history()))
		return
	assert_eq(original.count(&"goods"), 46)
	assert_eq(extended.count(&"goods"), 47)
	assert_eq(extended.pool(&"goods", &"original"), original.ids(&"goods"))
	assert_eq(extended.pool(&"goods", &"ext_demo"), PackedInt32Array([1000]))
	assert_eq(extended.id_of(&"ext_demo:person:sample"), 1000)
	var state: GameState = GameState.new_game(extended, 0)
	assert_eq(state.persons.size(), 121)
	assert_eq(state.persons[-1].id, 1000)
	assert_eq(state.items.size(), 101)
	assert_eq(state.meta.content_packs.size(), 1)
	var region: TradeRegionDef = TradeRegionDef.new(extended.table(&"trade_regions")[0])
	assert_eq(region.sell_price(1000), 125)
	var economy: EconomyService = EconomyService.new(state, extended, EventBus.new())
	assert_eq(economy.load_cargo(1000, 1), 1)
	assert_eq(economy.list_cargo()[0].goods_id, 1000)
	assert_eq(economy.load_cargo(999, 1), 0)
	assert_null(GameData.load_from(directory, ["ext_demo", "ext_demo"]))
	assert_null(GameData.load_from(directory, ["absent"]))


func test_extension_draws_leave_original_trade_and_story_traces_identical() -> void:
	var directory: String = PackFixture.write_package()
	var baseline: Dictionary = await _trade_trace(GameData.load_from(directory), false)
	var enabled: Dictionary = await _trade_trace(GameData.load_from(directory, ["ext_demo"]), true)
	assert_eq(enabled, baseline)


func _trade_trace(data: GameData, draw_extension: bool) -> Dictionary:
	var state: GameState = GameState.new_game(data, 0)
	state.ports[0].specialty_goods_id = -1
	state.rng.main.set_trace(true)
	state.rng.story.set_trace(true)
	if draw_extension:
		for index: int in 17:
			state.rng.ext.roll(100, &"ext.demo")
	var answers: Array[Dictionary] = [
		{"expect": "show_text:ui:market.greeting"},
		{"expect": "show_text:ui:market.specialty"},
		{"expect": "market.buy.goods", "choose": 0, "wait_units": 2},
		{"expect": "show_text:ui:market.assessment"},
		{"expect": "confirm:ui:market.price", "choose": 1, "wait_units": 1},
		{"expect": "market.buy.ship", "choose": 2000},
		{"expect": "show_text:ui:market.quantity_prelude"},
		{"expect": "input_number:ui:market.quantity", "choose": 10},
		{"expect": "show_text:ui:market.specialty"},
		{"expect": "market.buy.goods", "cancelled": true}
	]
	var interaction: ScriptedInteraction = ScriptedInteraction.new(answers, fail_test)
	var events: EventBus = EventBus.new()
	var services: Services = Services.new()
	services.economy = EconomyService.new(state, data, events)
	var context: FlowContext = FlowContext.new(state, data, interaction, events, services)
	await BuyFlow.run(context, 0)
	for bound: int in [0, 1, 7, 100]:
		state.rng.story.roll(bound, &"story.synthetic")
	var trace: Array = []
	for rng: GameRng in [state.rng.main, state.rng.story]:
		for entry: RngTraceEntry in rng.trace():
			trace.append(
				[
					entry.source,
					entry.tag,
					entry.bound,
					entry.before_state,
					entry.after_state,
					entry.value
				]
			)
	assert_eq(interaction.remaining(), 0)
	return {
		"trace": trace,
		"money": state.player.money,
		"cargo": state.inventories[0].to_dict(),
		"rates": state.ports[0].market_rates
	}


func test_system_pack_id_is_reserved_even_when_not_enabled() -> void:
	var directory: String = PackFixture.write_package()
	var path: String = directory.path_join("packs/registry.json")
	var registry: Dictionary = GameData._read_object(path)
	registry["system"] = {"persons": [2000, 2099]}
	PackFixture._write(path, registry)
	var manifest: Dictionary = GameData._read_object(directory.path_join("manifest.json"))
	for entry: Dictionary in manifest.files:
		if entry.path == "packs/registry.json":
			entry.sha256 = PackFiles.sha256(path)
	PackFixture._write(directory.path_join("manifest.json"), manifest)
	assert_null(GameData.load_from(directory, ["system"]))
	assert_null(GameData.load_from(directory, ["ext_demo"]))
