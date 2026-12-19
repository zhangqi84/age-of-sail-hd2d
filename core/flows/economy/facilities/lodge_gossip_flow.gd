# 中文2DE03：相反pub性格名单→Meet/Hire两项；无Duel。Meet服务未接则不取随机。
# 名单FF回设施；子FF回名单；Hire成功回名单、拒绝留子菜单；已招募不回滚。
class_name LodgeGossipFlow
extends RefCounted

## MESSAGE69..71：「船長，平地就是比海上穩當呀」「今天好好休息吧」「幾時出航？」
const CREW_REPLIES: Array[StringName] = [
	&"dos-zh:MESSAGE.DAT:byte:00000F4D",
	&"dos-zh:MESSAGE.DAT:byte:00000F6A",
	&"dos-zh:MESSAGE.DAT:byte:00000F81",
]


static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var d: FacilityDialog = FacilityDialog.new(ctx)
	if candidates(ctx, port_id).is_empty():
		# DEC-LODGE-EMPTY-NOTICE（RC-159）：原版 2DE38..2DE42 名单为 0 人直接回根菜单、一言不发；
		# 现代补一句提示并等确认再回去。项照旧不灰显，不取随机。
		await ctx.ui.show_text(TextRef.ui("lodge.nobody"))
		return d.result()
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while d.valid():
		var spec: PickListSpec = roster(ctx, port_id)
		if spec.options.is_empty():
			return d.result()
		var choice: Choice = await cursor.choose(ctx, spec)
		if not d.valid():
			choice.cancelled = true
		if choice.cancelled:
			return d.result(true)
		if not candidates(ctx, port_id).has(choice.value):
			continue
		var person: Person = ctx.state.person(choice.value)
		# 契约 29（portrait-callsites.md 2DE26）：选人后对方画在右下，子菜单返回后 2DE33 关窗。
		DialogPortrait.show_person(ctx, choice.value)
		if (
			person.fleet_link == Person.FleetLink.FLEET
			and person.fleet_uid == ctx.state.player_fleet().uid
		):
			# 中文2DCC9..2DCEA：已在我方舰队的人不开子菜单，主随机R3选69..71一句后回名单。
			var line: int = ctx.rng.main.roll(CREW_REPLIES.size(), &"lodge.crew_reply")
			await ctx.ui.show_text(TextRef.of(CREW_REPLIES[line]))
		else:
			# A3 旅-03：人物卡上的“会面／雇用”钮直接作答；经典皮肤或直接选行时照旧问子菜单。
			var action: int = PickListSpec.action_of(choice)
			if action < 0:
				await person_menu(d, choice.value, port_id)
			else:
				await person_action(d, choice.value, port_id, action)
		DialogPortrait.close(ctx)
	return d.result()


## A3 旅-03（定稿帧 05）：名单加人物卡。行值是人物 id；每行带头像与“已在船队”纸签，
## 人物卡要的全名、国籍、年龄、航海水平放进行字段（title、tags），卡内两个动作钮“会面”“雇用”。
static func roster(ctx: FlowContext, port_id: int) -> PickListSpec:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	for identifier: int in candidates(ctx, port_id):
		var person: Person = ctx.state.person(identifier)
		var option: MenuOption = MenuOption.make(identifier, person.first_name)
		option.note = note(ctx, identifier)
		options.append(option)
		var row: Dictionary = person_row(person)
		if option.note != null:
			row["tag"] = TextRef.ui("lodge.card.in_fleet")
		rows.append(row)
	var spec: PickListSpec = PickListSpec.make_pick(&"lodge.person", options, &"person")
	spec.rows = rows
	spec.actions = [
		MenuOption.make(0, TextRef.ui("lodge.meet")), MenuOption.make(1, TextRef.ui("lodge.hire"))
	]
	return spec


## DEC-MODERNIZE（RC-068）：已在我方舰队的人名后附注“（已在船队）”；选中后的行为不变（说一句后回名单）。
static func note(ctx: FlowContext, person_id: int) -> TextRef:
	var person: Person = ctx.state.person(person_id)
	if (
		person.fleet_link == Person.FleetLink.FLEET
		and person.fleet_uid == ctx.state.player_fleet().uid
	):
		return TextRef.ui("lodge.in_fleet")
	return null


static func candidates(ctx: FlowContext, port_id: int) -> Array[int]:
	var result: Array[int] = []
	var definition: PortDef = ctx.data.port(port_id)
	for identifier: int in ctx.data.pool(&"persons", &"original"):
		var person: Person = ctx.state.person(identifier)
		if (
			person == null
			or identifier == ctx.state.player.hero_id
			or not person.fleet_interaction_eligible
			or person.pub_visible
		):
			continue
		var present: bool = person.port_id == port_id
		if person.fleet_link == Person.FleetLink.FLEET:
			var fleet: Fleet = ctx.state.fleet(person.fleet_uid)
			present = present or person.fleet_uid == ctx.state.player_fleet().uid
			if fleet != null and definition != null and fleet.status_condition_4:
				present = (
					present
					or (fleet.world_x == definition.world_x and fleet.world_y == definition.world_y)
				)
		if present:
			result.append(identifier)
	return result


static func person_menu(d: FacilityDialog, person_id: int, port_id: int) -> void:
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while d.valid():
		var options: Array[MenuOption] = [
			MenuOption.make(0, TextRef.ui("lodge.meet")),
			MenuOption.make(1, TextRef.ui("lodge.hire"))
		]
		var menu: MenuSpec = MenuSpec.make(&"lodge.person.action", options)
		menu.context["person_id"] = person_id
		var action: Choice = await cursor.choose(d.ctx, menu)
		if not d.valid() or action.cancelled:
			return
		if await person_action(d, person_id, port_id, action.value):
			return


## 会面（0）或雇用（1）做一次；返回真表示该回名单（会面不留子菜单、雇用成功）。
static func person_action(d: FacilityDialog, person_id: int, port_id: int, action: int) -> bool:
	if action == 0:
		var gossip: FlowResult = await PubGossipFlow.run(d.ctx, port_id, person_id)
		return gossip.kind != FlowResult.Kind.OK or not gossip.data.get("keep_menu", true)
	if action == 1:
		return await hire(d, person_id, port_id)
	return false


static func hire(d: FacilityDialog, person_id: int, port_id: int) -> bool:
	var ctx: FlowContext = d.ctx
	var failure: int = WageRules.precheck(ctx.state, person_id, false)
	if failure != 0:
		await d.show(failure)
		return false
	var person: Person = ctx.state.person(person_id)
	if not WageRules.qualifies(
		person, d.services.economy.hero(), d.services.economy.bargain_rank(port_id), ctx.rng.main
	):
		await d.show(145)
		return false
	var quote: int = WageRules.quote(WageRules.candidate_score(person), ctx.rng.main)
	if not await d.confirm(142, [quote], wage_card(ctx, quote)):
		if d.valid():
			await d.show(143)
		return false
	if d.services.fleet.recruit(person_id, IntOps.div_trunc(quote, 10)):
		await d.show(144)
		return true
	return false


## 名单人物卡（detail &"person"）一行的字段：头像、全名、国籍／年龄／航海水平三签。旅馆、占卜选伙伴共用，
## 酒馆名单也照这个给。
static func person_row(person: Person) -> Dictionary:
	var tags: Array[TextRef] = []
	var nation: TextRef = InformationProjection.nation_name(person.nation_id)
	if nation != null:
		tags.append(nation)
	tags.append(TextRef.ui("hero_select.age_value", [person.age]))
	tags.append(TextRef.ui("lodge.card.nav_level", [IntOps.s16(person.nav_level)]))
	return {"person": person, "title": InformationText.person_name(person), "tags": tags}


## A3 旅-06：雇用金额卡“聘请这位需要 N 金币”，下面一行“每月工资合计 A → B 金币”。工资按月付、
## 不是当场扣钱，所以不写现有与付后现金。名册按十位存工资（recruit 存 quote/10），合计照同一口径。
static func wage_card(ctx: FlowContext, quote: int) -> ConfirmCardSpec:
	var card: ConfirmCardSpec = ConfirmCardSpec.quote(ctx.services.economy, "wage", quote)
	var now: int = WageRules.total(ctx.state.party)
	card.money = -1
	card.footnote = TextRef.ui(
		"lodge.card.wage_total", [now, now + IntOps.div_trunc(quote, 10) * 10]
	)
	return card
