# 验收：无（A3 ⑩ 人事一屏，定稿帧 16；只给选船、选职务、选人三问带上展示字段，作答与规则不变）
extends GutTest

const UID: int = 2000

var scripted: ScriptedInteraction


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.party.person_ids.fill(-1)
	state.party.wages_tens.fill(0)
	var events: EventBus = EventBus.new()
	scripted = ScriptedInteraction.new(answers, fail_test)
	var ctx: FlowContext = FlowContext.new(
		state, data, scripted, events, Services.for_state(state, data, events)
	)
	state.party.person_ids[0] = 1
	state.person(1).post = Person.Post.FIRST_MATE
	ShipRules.inventory(state, UID).captain_id = state.player.hero_id
	return ctx


func test_captain_change_carries_ship_and_people_rows() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "fleet.captain.ship", "choose": UID},
			{"expect": "fleet.captain.person", "cancelled": true},
			{"expect": "fleet.captain.ship", "cancelled": true},
		]
	)
	var side: MenuSpec = OrganizationMenuFlow.menu(ctx, &"city.sidebar.menu27")
	var before: Dictionary = ctx.state.to_dict()
	await PostAssignFlow.new().run_captains(ctx, ctx.services.fleet, side)
	assert_eq(ctx.state.to_dict(), before, "只看不改")
	assert_eq(scripted.remaining(), 0)
	var ships: RosterPickSpec = scripted.menus[0] as RosterPickSpec
	assert_not_null(ships, "选船是人事一屏")
	if ships == null:
		return
	assert_eq(ships.stage, RosterPickSpec.SHIP)
	assert_eq(ships.side, side, "左边留着人事子菜单")
	assert_eq(ships.side_value, 0, "子菜单金底在“船长变更”")
	var row: Dictionary = ships.row(0)
	var type_id: int = row.get("ship_type", -1)
	assert_eq(type_id, ctx.state.ship(UID).type_id, "船图用船型")
	var sub: TextRef = row.get("sub")
	assert_eq(sub.id, &"ui:fleet.captain.of", "次行写现任船长")
	var people: RosterPickSpec = scripted.menus[1] as RosterPickSpec
	assert_eq(people.stage, RosterPickSpec.PERSON)
	assert_eq(people.parent, ships, "选人时选船一栏留着")
	assert_eq(people.parent_value, UID)
	assert_eq(people.ask.id, &"ui:fleet.captain.ask", "问句写船名")
	assert_eq(people.options.size(), 2, "主角在前，伙伴在后（与原版同序）")
	var hero: Dictionary = people.row(0)
	var hero_tag: TextRef = hero.get("tag")
	assert_eq(hero_tag.id, &"ui:fleet.captain.tag", "主角挂“××号船长”")
	var mate: Dictionary = people.row(1)
	var mate_tag: TextRef = mate.get("tag")
	assert_eq(mate_tag.id, PostAssignFlow.post_name(Person.Post.FIRST_MATE).id, "伙伴挂职务名")
	var person: Person = mate.get("person")
	assert_eq(person.id, 1, "行里带人物，界面取头像")


func test_vacant_ship_reads_vacant() -> void:
	var ctx: FlowContext = context([{"expect": "fleet.captain.ship", "cancelled": true}])
	ShipRules.inventory(ctx.state, UID).captain_id = -1
	var options: Array[MenuOption] = [MenuOption.make(UID, TextRef.ui("fleet.ship", [UID]))]
	var spec: RosterPickSpec = PostAssignFlow.ship_board(ctx, options, null)
	var sub: TextRef = spec.row(0).get("sub")
	assert_eq(sub.id, &"ui:fleet.captain.vacant")


func test_post_change_shows_holders_and_keeps_answers() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "fleet.post", "choose": Person.Post.ACCOUNTANT},
			{"expect": "fleet.post.person", "cancelled": true},
			{"expect": "fleet.post", "cancelled": true},
		]
	)
	var result: FlowResult = await PostAssignFlow.new().run(ctx, ctx.services.fleet)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	var posts: RosterPickSpec = scripted.menus[0] as RosterPickSpec
	assert_eq(posts.stage, RosterPickSpec.POST)
	var first: TextRef = posts.row(0).get("sub")
	assert_eq(first.id, &"ui:fleet.post.holder", "大副有人")
	var second: TextRef = posts.row(1).get("sub")
	assert_eq(second.id, &"ui:fleet.post.vacant", "会计空缺")
	var people: RosterPickSpec = scripted.menus[1] as RosterPickSpec
	assert_eq(people.parent_value, Person.Post.ACCOUNTANT)
	assert_eq(people.ask.id, &"ui:fleet.post.ask")
	assert_eq(people.options.size(), 1, "人事变更不列主角")
