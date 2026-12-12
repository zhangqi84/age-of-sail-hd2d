# 验收：无（A3 ④ 旅-03 名单加人物卡，定稿帧 05；界面新增，规则不变）
# 名单行带头像、全名、国籍／年龄／航海水平三签与“已在船队”纸签，卡内两钮“会面”“雇用”；
# 按卡内钮直接做那一项、不再弹子菜单；直接选行（经典皮肤）照旧问子菜单。
extends GutTest

var ui: FacilityInteraction


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	ui = FacilityInteraction.new()
	return FlowContext.new(state, data, ui, events, Services.for_state(state, data, events))


func _only(ctx: FlowContext, person_id: int) -> Person:
	for person: Person in ctx.state.persons:
		person.fleet_interaction_eligible = false
	var target: Person = ctx.state.person(person_id)
	target.fleet_interaction_eligible = true
	target.pub_visible = false
	target.port_id = 0
	target.fleet_link = Person.FleetLink.NONE
	return target


func test_roster_rows_carry_card_fields_and_actions() -> void:
	var ctx: FlowContext = context()
	var target: Person = _only(ctx, 1)
	target.age = 34
	target.nav_level = 12
	target.nation_id = 2
	var spec: PickListSpec = LodgeGossipFlow.roster(ctx, 0)
	assert_eq(spec.detail, &"person")
	assert_eq(spec.options.size(), 1)
	assert_eq(spec.options[0].value, 1)
	var row: Dictionary = spec.row(0)
	var shown: Person = row.get("person")
	assert_eq(shown, target, "行里带头像用的人物")
	var title: TextRef = row["title"]
	assert_eq(title.id, InformationText.person_name(target).id, "卡头写全名")
	var tags: Array = row["tags"]
	assert_eq(tags.size(), 3, "国籍、年龄、航海水平三签")
	var nation: TextRef = tags[0]
	assert_eq(nation.id, InformationProjection.nation_name(2).id)
	var age: TextRef = tags[1]
	assert_eq(age.args, [34])
	var level: TextRef = tags[2]
	assert_eq(level.id, &"ui:lodge.card.nav_level")
	assert_eq(level.args, [12])
	assert_false(row.has("tag"), "不在船队不挂纸签")
	assert_eq(spec.actions.size(), 2)
	assert_eq(spec.actions[0].label.id, &"ui:lodge.meet")
	assert_eq(spec.actions[1].label.id, &"ui:lodge.hire")


func test_in_fleet_row_has_tag() -> void:
	var ctx: FlowContext = context()
	var target: Person = _only(ctx, 1)
	target.fleet_link = Person.FleetLink.FLEET
	target.fleet_uid = ctx.state.player_fleet().uid
	var spec: PickListSpec = LodgeGossipFlow.roster(ctx, 0)
	var tag: TextRef = spec.row(0).get("tag")
	assert_not_null(tag, "已在船队行挂纸签")
	assert_eq(tag.id, &"ui:lodge.card.in_fleet")


func test_card_action_runs_without_submenu() -> void:
	var ctx: FlowContext = context()
	_only(ctx, 1)
	# 按人物卡上的“雇用”（动作 1）：直接谈雇用，不再出“会面／雇用”子菜单；之后名单取消离开。
	ui.choices = [PickListSpec.answer(1, 1), Choice.cancel()]
	await LodgeGossipFlow.run(ctx, 0)
	var ids: Array = ui.menus.map(func(menu: MenuSpec) -> StringName: return menu.id)
	assert_false(ids.has(&"lodge.person.action"), "卡内钮直接作答，不弹子菜单 %s" % [ids])
	var first: StringName = ids[0]
	assert_eq(first, &"lodge.person")


func test_plain_row_pick_still_asks_submenu() -> void:
	var ctx: FlowContext = context()
	_only(ctx, 1)
	ui.choices = [Choice.answer(1), Choice.cancel(), Choice.cancel()]
	await LodgeGossipFlow.run(ctx, 0)
	assert_eq(ui.menus.size(), 3)
	assert_eq(ui.menus[1].id, &"lodge.person.action", "直接选行照旧问会面或雇用")


## A3 旅-07：海港支持度卡。标题港名、旗为所属国；所属国一行；六国各一行（国旗、国名、支持度）；末行说明。
func test_port_support_card() -> void:
	var ctx: FlowContext = context()
	var support: Array = ctx.state.port(0).support
	for nation: int in support.size():
		support[nation] = 10 * (nation + 1)
	var spec: InfoCardSpec = LodgePortInfoFlow.card(ctx, 0)
	var world: WorldService = ctx.services.world
	var owner: int = world.get_port_owner(0)
	assert_eq(spec.crest, LodgePortInfoFlow.flag(owner), "标题旁是所属国旗")
	assert_eq(spec.placement, InfoCardSpec.PLACE_PANEL)
	var kinds: Array = spec.sections.map(func(part: Dictionary) -> StringName: return part["kind"])
	assert_eq(
		kinds, [InfoCardSpec.PAIRS, InfoCardSpec.RULE, InfoCardSpec.TABLE, InfoCardSpec.LINES]
	)
	var table: Array = spec.sections[2]["rows"]
	assert_eq(table.size(), mini(support.size(), 6), "六国各一行")
	var first: Dictionary = table[0]
	var icon: StringName = first["icon"]
	var value: int = first["value"]
	assert_eq(icon, &"flag.portugal")
	assert_eq(value, 10)
	var note: Array = spec.sections[3]["rows"]
	var line: TextRef = note[0]
	assert_eq(line.id, &"ui:lodge.support.note")


## A3 旅-06：雇用金额卡写每月工资合计“现在 → 雇后”，不写现有与付后现金（工资按月付）。
func test_wage_card_shows_monthly_total() -> void:
	var ctx: FlowContext = context()
	var now: int = WageRules.total(ctx.state.party)
	var card: ConfirmCardSpec = LodgeGossipFlow.wage_card(ctx, 87)
	assert_eq(card.amount, 87)
	assert_eq(card.money, -1, "不写现有与付后现金")
	assert_eq(card.footnote.id, &"ui:lodge.card.wage_total")
	assert_eq(card.footnote.args, [now, now + 80], "名册按十位存工资")
