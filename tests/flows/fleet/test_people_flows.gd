# 需求：REQ-M07-PEOPLE   验收：ACC-M07-PEOPLE、ACC-X-STAGED-CANCEL
# 期望值按 exports/people-fleet/dos-v1/effective-contracts.json 的 MOD07-A 合同手算。
extends GutTest

var scripted: ScriptedInteraction


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.party.person_ids.fill(-1)
	state.party.wages_tens.fill(0)
	var events: EventBus = EventBus.new()
	scripted = ScriptedInteraction.new(answers, fail_test)
	return FlowContext.new(state, data, scripted, events, Services.for_state(state, data, events))


func _roundtrip(ctx: FlowContext) -> GameState:
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), ctx.data)
	assert_eq(store.save("slot_01", SaveData.capture(ctx.state, 0)), OK)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	return loaded.state


## ACC-M07-PEOPLE-C19
func test_job_menu_inner_cancel_writes_nothing_and_empty_roster_offers_no_person() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "fleet.post", "choose": Person.Post.FIRST_MATE},
			{"expect": "fleet.post.person", "cancelled": true},
			{"expect": "fleet.post", "cancelled": true}
		]
	)
	ctx.state.party.person_ids[2] = 1
	ctx.state.person(1).post = Person.Post.UNASSIGNED
	var before: Dictionary = ctx.state.to_dict()
	var result: FlowResult = await PostAssignFlow.new().run(ctx, ctx.services.fleet)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(scripted.remaining(), 0)
	# 23F47..23F63：名册为空时印E5h“没有同伴。”后返回，不进岗位菜单，也不写任何岗位。
	ctx = context([{"expect": "show_text:" + PostAssignFlow.MESSAGES[&"no_mates"]}])
	before = ctx.state.to_dict()
	result = await PostAssignFlow.new().run(ctx, ctx.services.fleet)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(scripted.remaining(), 0)


## FLEET-12 中文23E2B..23F2C：选中船长印E3h不任命；任命后印E4h，参数为首名与DS:081C岗位名。
func test_job_menu_prints_original_refusal_and_appointment_messages() -> void:
	var refused: String = PostAssignFlow.MESSAGES[&"is_captain"]
	var appointed: String = PostAssignFlow.MESSAGES[&"appointed"]
	var ctx: FlowContext = context(
		[
			{"expect": "fleet.post", "choose": Person.Post.FIRST_MATE},
			{"expect": "fleet.post.person", "choose": 1},
			{"expect": "show_text:" + refused},
			{"expect": "fleet.post", "choose": Person.Post.ACCOUNTANT},
			{"expect": "fleet.post.person", "choose": 2},
			{"expect": "show_text:" + appointed},
			{"expect": "fleet.post", "cancelled": true}
		]
	)
	ctx.state.party.person_ids[0] = 1
	ctx.state.party.person_ids[1] = 2
	ctx.state.person(1).post = Person.Post.CAPTAIN
	ctx.state.person(2).post = Person.Post.UNASSIGNED
	await PostAssignFlow.new().run(ctx, ctx.services.fleet)
	assert_eq(scripted.remaining(), 0)
	assert_eq(ctx.state.person(1).post, Person.Post.CAPTAIN)
	assert_eq(ctx.state.person(2).post, Person.Post.ACCOUNTANT)
	var refusal: TextRef = scripted.texts[0]
	var post: TextRef = refusal.args[1]
	assert_eq(String(post.id), "dos-zh:MAIN.EXE:byte:0003D577", "助手")
	var done: TextRef = scripted.texts[1]
	post = done.args[1]
	assert_eq(String(post.id), "dos-zh:MAIN.EXE:byte:0003D57C", "会计")
	var label: TextRef = scripted.menus[0].options[0].label
	assert_eq(String(label.id), "dos-zh:MAIN.EXE:byte:0003D577")


## ACC-M07-PEOPLE-C21
func test_captain_menu_exit_requires_hero_commanding_active_ship() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "fleet.captain.ship", "cancelled": true},
			{"expect": "show_text:" + PostAssignFlow.MESSAGES[&"hero_captain"]},
			{"expect": "fleet.captain.ship", "choose": 2000},
			{"expect": "fleet.captain.person", "cancelled": true},
			{"expect": "fleet.captain.ship", "choose": 2000},
			{"expect": "fleet.captain.person", "choose": 0},
			{"expect": "fleet.captain.ship", "cancelled": true}
		]
	)
	var hero: Person = ctx.state.person(0)
	hero.post = Person.Post.ADMIRAL
	ctx.state.party.person_ids[0] = 1
	ctx.state.person(1).post = Person.Post.CAPTAIN
	ShipRules.inventory(ctx.state, 2000).captain_id = 1
	var result: FlowResult = await PostAssignFlow.new().run_captains(ctx, ctx.services.fleet)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(ShipRules.inventory(ctx.state, 2000).captain_id, 0)
	assert_eq(hero.post, Person.Post.ADMIRAL, "主角duty1不被改成2")
	assert_eq(ctx.state.person(1).post, Person.Post.UNASSIGNED)
	assert_eq(scripted.remaining(), 0)


## ACC-M07-PEOPLE-C30
func test_payroll_message_only_at_sea_without_anomaly_and_nonzero_total() -> void:
	var ctx: FlowContext = context(
		[{"expect": "show_text:ui:fleet.payroll"}, {"expect": "show_text:ui:fleet.payroll"}]
	)
	ctx.state.party.person_ids[0] = 1
	ctx.state.party.wages_tens[0] = 7
	ctx.state.world.current_port_id = -1
	ctx.state.voyage.anomaly = 0
	ctx.state.player.money = 70
	await ctx.services.fleet.pay_wages(ctx)
	assert_eq(ctx.state.player.money, 0)
	assert_eq(scripted.texts[0].args, [574, 70])
	await ctx.services.fleet.pay_wages(ctx)
	assert_eq(ctx.state.player.money, 0)
	assert_eq(scripted.texts[1].args, [572, 70])
	# 港内或异常低4位非零：照常结算但不提示。
	ctx.state.player.money = 1000
	ctx.state.world.current_port_id = 0
	await ctx.services.fleet.pay_wages(ctx)
	assert_eq(ctx.state.player.money, 930)
	ctx.state.world.current_port_id = -1
	ctx.state.voyage.anomaly = 2
	await ctx.services.fleet.pay_wages(ctx)
	assert_eq(ctx.state.player.money, 860)
	# 总额0不提示也不扣款。
	ctx.state.voyage.anomaly = 0
	ctx.state.party.wages_tens[0] = 0
	await ctx.services.fleet.pay_wages(ctx)
	assert_eq(ctx.state.player.money, 860)
	assert_eq(scripted.texts.size(), 2)
	assert_eq(scripted.remaining(), 0)


## ACC-M07-PEOPLE-C30
func test_payroll_without_economy_service_warns_once_and_writes_nothing() -> void:
	var ctx: FlowContext = context([])
	ctx.state.party.person_ids[0] = 1
	ctx.state.party.wages_tens[0] = 7
	ctx.state.world.current_port_id = -1
	ctx.services.economy = null
	var before: Dictionary = ctx.state.to_dict()
	Diagnostics.clear()
	await ctx.services.fleet.pay_wages(ctx)
	await ctx.services.fleet.pay_wages(ctx)
	assert_eq(ctx.state.to_dict(), before)
	var codes: Array = Diagnostics.history().map(func(d: Dictionary) -> StringName: return d.code)
	assert_eq(codes.count(&"fleet.payroll_economy_unwired"), 1)


## ACC-M07-PEOPLE-C32
func test_ordinary_pub_list_admission_excludes_hero_and_requires_flags_and_colocation() -> void:
	var ctx: FlowContext = context([])
	var player: Fleet = ctx.state.player_fleet()
	for id: int in range(1, 8):
		var person: Person = ctx.state.person(id)
		person.fleet_interaction_eligible = true
		person.pub_visible = true
		person.fleet_link = Person.FleetLink.NONE
		person.port_id = 0
	ctx.state.person(0).fleet_interaction_eligible = true
	ctx.state.person(0).pub_visible = true
	ctx.state.person(0).port_id = 0
	ctx.state.person(2).fleet_interaction_eligible = false
	ctx.state.person(3).pub_visible = false
	ctx.state.person(4).port_id = 1
	# 同玩家舰队：可列出（动作菜单另行拒绝）。
	ctx.state.person(5).port_id = 1
	ctx.state.person(5).fleet_link = Person.FleetLink.FLEET
	ctx.state.person(5).fleet_uid = player.uid
	# 另一舰队停靠本港坐标才同处。
	var docked: Fleet = Fleet.from_dict(player.to_dict())
	docked.uid = ctx.state.alloc_uid()
	docked.slot = 20
	docked.ships.clear()
	docked.status_condition_4 = true
	var port: PortDef = ctx.data.port(0)
	docked.world_x = port.world_x
	docked.world_y = port.world_y
	ctx.state.fleets.append(docked)
	ctx.state.person(6).port_id = 1
	ctx.state.person(6).fleet_link = Person.FleetLink.FLEET
	ctx.state.person(6).fleet_uid = docked.uid
	var away: Fleet = Fleet.from_dict(docked.to_dict())
	away.uid = ctx.state.alloc_uid()
	away.slot = 21
	away.status_condition_4 = false
	ctx.state.fleets.append(away)
	ctx.state.person(7).port_id = 1
	ctx.state.person(7).fleet_link = Person.FleetLink.FLEET
	ctx.state.person(7).fleet_uid = away.uid
	var before: Dictionary = ctx.state.to_dict()
	var listed: Array[int] = PubMeetFlow.candidates(ctx, 0)
	for id: int in [0, 2, 3, 4, 7]:
		assert_false(listed.has(id), "不应列出 %d" % id)
	for id: int in [1, 5, 6]:
		assert_true(listed.has(id), "应列出 %d" % id)
	assert_eq(ctx.state.to_dict(), before)


## ACC-M07-PEOPLE-C10、ACC-M07-PEOPLE-C39
func test_yearly_roster_wages_and_arrears_survive_store_roundtrip_then_continue_once() -> void:
	var ctx: FlowContext = context([])
	ctx.state.party.person_ids[0] = 1
	ctx.state.party.person_ids[4] = 1
	ctx.state.party.wages_tens[0] = 3
	ctx.state.party.wages_tens[4] = 20
	ctx.state.person(1).wage_arrears = true
	ctx.state.person(1).loyalty = 40
	for person: Person in ctx.state.persons:
		person.age = 254
	await ctx.services.fleet.persons_yearly(ctx)
	var loaded: GameState = _roundtrip(ctx)
	for person: Person in loaded.persons:
		assert_eq(person.age, 255)
	assert_eq(loaded.party.person_ids[0], 1)
	assert_eq(loaded.party.person_ids[4], 1)
	assert_eq(loaded.party.wages_tens[4], 20)
	assert_true(loaded.person(1).wage_arrears)
	assert_eq(WageRules.total(loaded.party), 230)
	# 读档后继续：只按读回状态再递增一次，255回绕0。
	var events: EventBus = EventBus.new()
	var next: FlowContext = FlowContext.new(
		loaded, ctx.data, scripted, events, Services.for_state(loaded, ctx.data, events)
	)
	await next.services.fleet.persons_yearly(next)
	for person: Person in loaded.persons:
		assert_eq(person.age, 0)


## ACC-M07-PEOPLE-C40
func test_extension_person_growth_uses_ext_stream_and_keeps_main_sequence() -> void:
	var ctx: FlowContext = context([])
	var extra: Person = Person.new()
	extra.id = 901
	extra.nav_level = 1
	ctx.state.persons.append(extra)
	ctx.state.rng.main.set_trace(true)
	ctx.state.rng.ext.set_trace(true)
	ctx.services.fleet.add_experience(901, &"navigation", 30)
	assert_eq(extra.nav_level, 2)
	assert_eq(ctx.state.rng.main.trace().size(), 0)
	assert_eq(ctx.state.rng.ext.trace().size(), 7, "共同4项+航海3项")
	assert_true(ctx.state.rng.persist_ext)
	# 原版人物仍用main流。
	ctx.state.person(1).nav_level = 1
	ctx.state.person(1).nav_exp = 0
	ctx.services.fleet.add_experience(1, &"navigation", 30)
	assert_eq(ctx.state.rng.main.trace().size(), 7)
	assert_eq(ctx.state.rng.ext.trace().size(), 7)


## ACC-M07-PEOPLE-C28
func test_battle_low_loyalty_captain_leaves_all_roster_slots_and_relocates() -> void:
	var text: TextRef = CombatText.message(791)
	var session: BattleSession = CombatFixture.session(
		[{"expect": "show_text:" + String(text.id)}], fail_test
	)
	var state: GameState = session.state
	var fleet: FleetService = session.services.fleet
	var uid: int = fleet.acquire_ship(0, &"test")
	fleet.descriptor(uid).activity = 1
	var captain: Person = state.person(2)
	captain.post = Person.Post.CAPTAIN
	captain.loyalty = 39
	captain.fleet_link = Person.FleetLink.FLEET
	captain.fleet_uid = state.player_fleet().uid
	ShipRules.inventory(state, uid).captain_id = 2
	state.party.person_ids.fill(-1)
	state.party.person_ids[3] = 2
	state.party.person_ids[7] = 2
	state.party.wages_tens[3] = 5
	state.party.wages_tens[7] = 6
	session.ctx.rng.main = TestSequenceRng.new([10])
	await BattleReleaseFlow.low_loyalty(session)
	var ui: ScriptedInteraction = session.ctx.ui._interaction
	assert_eq(ui.remaining(), 0)
	assert_eq(state.party.person_ids[3], -1, "移除全部匹配槽")
	assert_eq(state.party.person_ids[7], -1)
	assert_eq(state.party.wages_tens[3], 5, "工资字节不清")
	assert_eq(state.party.wages_tens[7], 6)
	assert_eq(captain.post, Person.Post.UNEMPLOYED)
	assert_eq(captain.fleet_link, Person.FleetLink.NONE)
	assert_eq(captain.fleet_uid, -1)
	assert_eq(captain.port_id, session.ctx.data.id_of(&"original:port:13"), "港口=R54+3")
	# 船只经共同移除：实例失效但记录保留，船长字段FF。
	assert_eq(fleet.descriptor(uid).activity, 0)
	assert_eq(state.ship(uid).type_id, -1)
	assert_eq(ShipRules.inventory(state, uid).captain_id, -1)
	# 主角船不受影响。
	assert_eq(ShipRules.inventory(state, 2000).captain_id, state.player.hero_id)
