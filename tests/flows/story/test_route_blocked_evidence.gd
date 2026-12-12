# 验收：ACC-M09-VM（#264 卡点仅认可本次尝试的诊断）
extends GutTest


class StoryAttemptDriver:
	extends RouteDriver

	func _execute(source: Dictionary) -> FlowResult:
		# 人工事件实际经过EventRunner；只核路径与新诊断，不替代执行结果。
		session.ctx.state.settings.enabled_option_6 = true
		session.ctx.services.story.scripts = [
			{
				"pack": "original",
				"hero_id": -1,
				"script":
				{
					"entries":
					[
						{
							"id": "probe",
							"scope": "public",
							"chapter": 0,
							"section": 0,
							"start": "probe.entry",
							"trigger": {"kind": "town_context", "params": {}}
						}
					],
					"nodes": {"probe.entry": {"op": "end", "successors": []}}
				}
			}
		]
		return await super._execute(source)


func test_route_fails_when_only_old_warning_survives() -> void:
	var directory: String = SyntheticData.write_package()
	var data: GameData = GameData.load_from(directory)
	var driver: RouteDriver = StoryAttemptDriver.new(
		{
			"hero": 0,
			"steps":
			[
				{
					"blocked":
					{
						"attempt": {"at": "town", "port": 0, "building": 1},
						"entry": "probe.entry",
						"diagnostic_warning": "story.fleet_order_dispatch_context_pending"
					}
				}
			]
		}
	)
	driver.session_ready = func(_session: GameSession) -> void:
		Diagnostics.warn(&"story.fleet_order_dispatch_context_pending")
	assert_eq(await driver.run(data, ""), 1)
	assert_eq(driver.status, "failed")
	assert_true(driver.problems[-1].contains("卡点证据不成立"), JSON.stringify(driver.problems))


func test_executable_attempt_rejects_unreached_declared_entry() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var driver: RouteDriver = StoryAttemptDriver.new(
		{
			"hero": 0,
			"steps":
			[
				{
					"blocked":
					{
						"attempt": {"at": "town", "port": 0, "building": 1},
						"entry": "unreached.entry"
					}
				}
			]
		}
	)
	assert_eq(await driver.run(data, ""), 1)
	var attempt_result: int = driver.blocked.get("attempt_result", -1)
	assert_eq(attempt_result, FlowResult.Kind.OK)
	assert_eq(driver.status, "failed")
	assert_true(driver.problems[-1].contains("未抵达"), JSON.stringify(driver.problems))


func test_blocked_attempt_requires_nonempty_entry() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	for entry: Variant in [null, "", "   "]:
		var declared: Dictionary = {"attempt": {"at": "construct"}}
		if entry != null:
			declared["entry"] = entry
		var driver: RouteDriver = RouteDriver.new({"hero": 0, "steps": [{"blocked": declared}]})
		assert_eq(await driver.run(data, ""), 1)
		assert_false(driver.problems.is_empty())
		if not driver.problems.is_empty():
			assert_true(driver.problems[-1].contains("entry"), JSON.stringify(driver.problems))
		assert_false(driver.blocked.has("attempt_result"), "缺entry不能先尝试后补证据")


func test_old_warning_cannot_prove_current_attempt() -> void:
	Diagnostics.clear()
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var driver: RouteDriver = RouteDriver.new({})
	driver.session = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new(), "", func() -> int: return 0
	)
	assert_true(driver.session.reset_title())
	Diagnostics.warn(&"story.fleet_order_dispatch_context_pending")
	var declared: Dictionary = {
		"diagnostic_warning": "story.fleet_order_dispatch_context_pending",
		"attempt": {"at": "construct"}
	}
	# 历史中已有同码，但本次无新增诊断；空操作不能证明仍卡住。
	var before: int = Diagnostics.history().size()
	var attempt: Dictionary = declared["attempt"]
	var result: FlowResult = await driver._execute(attempt)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var reason: String = await driver._blocked_evidence(declared, before)
	assert_false(reason.is_empty(), "旧警告不能充作本次 attempt 的证据")
	Diagnostics.warn(&"story.fleet_order_dispatch_context_pending")
	assert_eq(await driver._blocked_evidence(declared, before), "")


func test_repeated_real_failure_records_fresh_warning_with_slot() -> void:
	Diagnostics.clear()
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var world: WorldService = WorldService.new(state, data, EventBus.new())
	var fleet: Fleet = state.fleets[0]
	fleet.objective = 7
	fleet.status_condition_6 = false
	assert_false(world.retarget_story_fleet(fleet.slot))
	var before: int = Diagnostics.history().size()
	assert_false(world.retarget_story_fleet(fleet.slot))
	var fresh: Array[Dictionary] = []
	fresh.assign(Diagnostics.history().slice(before))
	assert_eq(fresh.size(), 1)
	var details: Dictionary = fresh[0]["data"]
	var slot: int = details.get("slot", -1)
	assert_eq(slot, fleet.slot)


func test_flagship_construct_uses_existing_captain_assignment() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var driver: RouteDriver = RouteDriver.new({})
	driver.session = GameSession.new(data, ScriptedInteraction.new([], fail_test), EventBus.new())
	assert_true(driver.session.reset_title())
	var state: GameState = driver.session.ctx.state
	var inventory: ShipInventory = state.inventories[0]
	# 人工夹具的另一船长；路线本身只能通过正式岗位服务交换。
	inventory.captain_id = 1
	state.person(1).post = Person.Post.CAPTAIN
	var seed: int = state.rng.main.seed_state
	assert_true(driver._construct({"field": "fleet.flagship", "value": 0, "reason": "岗位交换夹具"}))
	assert_eq(inventory.captain_id, state.player.hero_id)
	assert_eq(state.rng.main.seed_state, seed)
	assert_eq(driver.constructs.size(), 1)


func test_flagship_construct_rejects_non_active_and_out_of_range_slots() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var driver: RouteDriver = RouteDriver.new({})
	driver.session = GameSession.new(data, ScriptedInteraction.new([], fail_test), EventBus.new())
	assert_true(driver.session.reset_title())
	var state: GameState = driver.session.ctx.state
	var captain_before: int = state.inventories[0].captain_id
	assert_false(driver._construct({"field": "fleet.flagship", "value": 10}))
	state.player_fleet().ships[0].activity = 0
	assert_false(driver._construct({"field": "fleet.flagship", "value": 0}))
	assert_eq(state.inventories[0].captain_id, captain_before)
	assert_eq(driver.constructs.size(), 0)


func test_duel_target_requires_adjacent_live_target_in_real_selector() -> void:
	var unit: BattleUnit = BattleUnit.new()
	unit.position = Vector2i(10, 10)
	var target: BattleUnit = BattleUnit.new()
	target.ship_uid = 42
	target.crew = 10
	target.durability = 10
	target.position = Vector2i(20, 20)
	var spec: MapPickSpec = MapPickSpec.new()
	spec.id = &"combat.attack"
	spec.options = [MenuOption.make(42, TextRef.ui("test.target"))]
	assert_true(RouteDriver.DuelPolicy.target_choice(unit, target, spec).cancelled)
	target.position = CombatGeometry.neighbor(unit.position, 0)
	spec.options.clear()
	assert_true(RouteDriver.DuelPolicy.target_choice(unit, target, spec).cancelled)
	spec.options.append(MenuOption.make(42, TextRef.ui("test.target")))
	assert_false(RouteDriver.DuelPolicy.target_choice(unit, target, spec).cancelled)
	target.crew = 0
	assert_true(RouteDriver.DuelPolicy.target_choice(unit, target, spec).cancelled)
	target.crew = 10
	spec.id = &"combat.capture"
	assert_true(RouteDriver.DuelPolicy.target_choice(unit, target, spec).cancelled)


func test_dead_head_with_other_attackable_enemy_cannot_loop_attack_cancel() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var combat: CombatService = session.ctx.services.combat as CombatService
	var battle: BattleState = BattleState.new()
	battle.map = BattleMap.new()
	var unit: BattleUnit = BattleUnit.new()
	unit.ship_uid = 2000
	unit.side = 0
	unit.crew = 10
	unit.durability = 10
	unit.position = Vector2i(10, 10)
	var dead: BattleUnit = BattleUnit.new()
	dead.side = 1
	dead.position = CombatGeometry.neighbor(unit.position, 0)
	var other: BattleUnit = BattleUnit.new()
	other.side = 1
	other.crew = 10
	other.durability = 10
	other.position = CombatGeometry.neighbor(unit.position, 1)
	battle.sides[0].units = [unit]
	battle.sides[1].units = [dead, other]
	# 仅人工战斗夹具；生产路径仍由BattleInitializer装配。
	combat._battle = battle
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.command"
	spec.unit_uid = unit.id()
	spec.options = CommandRules.options(battle, unit, battle.viewport, false)
	assert_true(spec.options[1].enabled)
	var policy: RouteDriver.DuelPolicy = RouteDriver.DuelPolicy.new(session)
	assert_eq(policy.input(spec).action, &"wait")
