# 需求：REQ-M10-RESULT   验收：ACC-M10-RESULT
extends GutTest


## ACC-M07-SHIPS-C16、ACC-M07-SHIPS-C20、ACC-X-STAGED-CANCEL-C21、ACC-M10-RESULT-C30、ACC-M10-RESULT-C31
func test_capture_commits_before_name_retries_and_preserves_source() -> void:
	var answers: Array[Dictionary] = []
	var session: BattleSession = CombatFixture.session(answers, fail_test)
	var source: BattleUnit = session.battle.sides[1].units[0]
	var source_ship: Ship = session.state.ship(source.ship_uid)
	source_ship.crew_capacity = 60
	session.state.person(2).post = Person.Post.UNASSIGNED
	session.state.party.person_ids.assign([0, 2])
	(
		answers
		. assign(
			[
				{"expect": "pick_on_map:combat.capture", "choose": source.id()},
				# 非空提交却是空名：rename_ship 拒收，照原版重问。
				{"expect": "input_name:dos-zh:MESSAGE.DAT:byte:00003E58", "text": ""},
				{"expect": "input_name:dos-zh:MESSAGE.DAT:byte:00003E58", "text": "俘获船"}
			]
		)
	)
	var ctx: FlowContext = FlowContext.new(
		session.state,
		session.ctx.data,
		ScriptedInteraction.new(answers, fail_test),
		session.ctx.events,
		session.services
	)
	session = BattleSession.new(ctx, session.battle)
	var before: Dictionary = source_ship.to_dict()
	await CaptureFlow.run(session, [source])
	assert_eq(source_ship.to_dict(), before)
	assert_eq(source.crew, 100)
	assert_eq(session.state.player_fleet().ships.size(), 2)
	var captured: FleetShip = ShipSlotRules.at_slot(session.state, 1)
	assert_eq(captured.crew, 10)
	assert_ne(captured.ship_uid, source.ship_uid)
	assert_eq(session.state.ship(captured.ship_uid).custom_name, "俘获船")
	var inventory: ShipInventory = ShipRules.inventory(session.state, captured.ship_uid)
	assert_eq(inventory.captain_id, 2)
	assert_eq(inventory.secondary_crew_percent, 25)
	assert_eq(inventory.sailing_crew_percent, 50)
	assert_eq(inventory.crew_health, 60)


## ACC-X-STAGED-CANCEL-C21、ACC-M10-RESULT-C32
func test_cancel_confirmation_leaves_all_entities_unchanged() -> void:
	var session: BattleSession = CombatFixture.session(
		[
			{"expect": "pick_on_map:combat.capture", "cancelled": true},
			{"expect": "confirm:ui:combat.spoils.capture_done", "choose": 1}
		],
		fail_test
	)
	session.state.person(2).post = Person.Post.UNASSIGNED
	session.state.party.person_ids.assign([0, 2])
	var before: Dictionary = session.state.to_dict()
	await CaptureFlow.run(session, session.battle.sides[1].units)
	assert_eq(session.state.to_dict(), before)


## ACC-M07-SHIPS-C16、ACC-M10-RESULT-C29
## 原版没人可当船长时静默跳过俘获（K=min(E,freecaptains,10-active)=0），285 是码头取船的提示。
func test_no_free_captain_does_not_open_picker_or_consume_rng() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	session.state.party.person_ids.assign([0])
	var before: Dictionary = session.state.to_dict()
	await CaptureFlow.run(session, session.battle.sides[1].units)
	assert_eq(session.state.to_dict(), before)


## 缺口 #5：原版自动候选口径，伙伴都有职位时首个大副、会计、航海长改任船长。
func test_first_mate_becomes_captain_when_no_unassigned_companion() -> void:
	var answers: Array[Dictionary] = []
	var session: BattleSession = CombatFixture.session(answers, fail_test)
	var source: BattleUnit = session.battle.sides[1].units[0]
	session.state.person(2).post = Person.Post.FIRST_MATE
	session.state.party.person_ids.assign([0, 2])
	assert_eq(RosterRules.auto_captain_candidates(session.state), [2] as Array[int])
	answers.assign(
		[
			{"expect": "pick_on_map:combat.capture", "choose": source.id()},
			{"expect": "input_name:dos-zh:MESSAGE.DAT:byte:00003E58", "text": "俘获船"}
		]
	)
	var ctx: FlowContext = FlowContext.new(
		session.state,
		session.ctx.data,
		ScriptedInteraction.new(answers, fail_test),
		session.ctx.events,
		session.services
	)
	session = BattleSession.new(ctx, session.battle)
	await CaptureFlow.run(session, [source])
	var captured: FleetShip = ShipSlotRules.at_slot(session.state, 1)
	assert_not_null(captured)
	if captured == null:
		return
	assert_eq(ShipRules.inventory(session.state, captured.ship_uid).captain_id, 2)
	assert_eq(session.state.person(2).post, Person.Post.CAPTAIN, "大副改任船长")


## ACC-M07-SHIPS-C05、ACC-M10-RESULT-C34
func test_reused_empty_instance_gets_new_uid_and_roundtrips_without_aliases() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var state: GameState = session.state
	var old_uid: int = state.player_fleet().ships[0].ship_uid
	var reserve: FleetShip = FleetShip.from_dict(state.player_fleet().ships[0].to_dict())
	reserve.uid = state.alloc_uid()
	reserve.slot = 0
	reserve.activity = 0
	state.reserve_ships.append(reserve)
	assert_true(session.services.fleet.release_battle_ship(old_uid))
	assert_not_null(state.ship(old_uid))
	state.person(2).post = Person.Post.UNASSIGNED
	var source: Ship = state.ship(session.battle.sides[1].units[0].ship_uid)
	var new_uid: int = session.services.fleet.capture_battle_ship(
		source.uid, 0, 2, {"crew": 10, "activity": 1}, {"water": 0}
	)
	assert_gt(new_uid, old_uid)
	assert_null(state.ship(old_uid))
	assert_eq(state.ship(new_uid).slot, 0)
	assert_eq(reserve.ship_uid, -1)
	assert_eq(reserve.ship_link, "dangling")
	assert_eq(reserve.raw_ship_index, 0)
	var restored: GameState = GameState.from_dict(state.to_dict())
	assert_not_null(restored)
	if restored != null:
		assert_eq(restored.to_dict(), state.to_dict())


## RC-305（DEC-SHIP-NAME-DEFAULT）：俘获船命名框预填敌船原名；不改直接确认（空提交）即沿用原名。
func test_capture_name_prefills_enemy_name_and_empty_submit_keeps_it() -> void:
	var input: ScriptedInteraction = await _capture_answering(
		{
			"expect": "input_name:dos-zh:MESSAGE.DAT:byte:00003E58",
			"choose": RenameShipFlow.EMPTY_SUBMIT,
			"text": ""
		}
	)
	assert_eq(input.remaining(), 0, "空提交一次放行")


## RC-305 方案 B（用户 11-13）：命名页点“返回”即沿用预填默认名、进入下一步，不再问一次。
func test_capture_name_back_keeps_enemy_name_without_asking_again() -> void:
	var input: ScriptedInteraction = await _capture_answering(
		{"expect": "input_name:dos-zh:MESSAGE.DAT:byte:00003E58", "cancelled": true}
	)
	assert_eq(input.remaining(), 0, "返回一次即放行，不再问")


## 敌船叫“敌船原名”，选它俘获，命名框按 answer 作答；核对预填与沿用原名。
func _capture_answering(answer: Dictionary) -> ScriptedInteraction:
	var answers: Array[Dictionary] = []
	var session: BattleSession = CombatFixture.session(answers, fail_test)
	var source: BattleUnit = session.battle.sides[1].units[0]
	var source_ship: Ship = session.state.ship(source.ship_uid)
	source_ship.custom_name = "敌船原名"
	session.state.person(2).post = Person.Post.UNASSIGNED
	session.state.party.person_ids.assign([0, 2])
	answers.assign([{"expect": "pick_on_map:combat.capture", "choose": source.id()}, answer])
	var input: ScriptedInteraction = ScriptedInteraction.new(answers, fail_test)
	var ctx: FlowContext = FlowContext.new(
		session.state, session.ctx.data, input, session.ctx.events, session.services
	)
	session = BattleSession.new(ctx, session.battle)
	await CaptureFlow.run(session, [source])
	assert_eq(input.name_initials.size(), 1, "只问一次")
	for initial: TextRef in input.name_initials:
		assert_not_null(initial, "预填")
		if initial != null:
			assert_eq(initial.args, ["敌船原名"], "预填敌船原名")
	var captured: FleetShip = ShipSlotRules.at_slot(session.state, 1)
	assert_not_null(captured, "俘获成功")
	if captured != null:
		assert_eq(session.state.ship(captured.ship_uid).custom_name, "敌船原名", "沿用原名")
	return input


## RC-305：敌船没有自定义名时预填原版船名，再没有就用船型名；都取不到才不预填。
func test_current_name_falls_back_to_original_then_type_name() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var ship: Ship = session.state.ship(session.battle.sides[1].units[0].ship_uid)
	var data: GameData = session.ctx.data
	ship.custom_name = ""
	ship.name_text_id = "dos-zh:SHIP:name"
	assert_eq(String(RenameShipFlow.current_name(ship, data).id), "dos-zh:SHIP:name")
	ship.name_text_id = ""
	var definition: ShipTypeDef = data.ship_type(ship.type_id)
	var named: TextRef = RenameShipFlow.current_name(ship, data)
	if definition != null and not definition.template_name_text_id.is_empty():
		assert_eq(String(named.id), definition.template_name_text_id, "退回船型名")
	else:
		assert_null(named)
	assert_null(RenameShipFlow.current_name(null, data))
