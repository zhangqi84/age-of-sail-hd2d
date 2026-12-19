# 中文MENU27第0项船长变更23C39、第1项人事变更23F2D，见docs/research/personnel-messages.md。
class_name PostAssignFlow
extends RefCounted

## MESSAGE E2h..E5h（BE16目录226..229）。
const MESSAGES: Dictionary[StringName, String] = {
	&"hero_captain": "dos-zh:MESSAGE.DAT:byte:00001EBF",
	&"is_captain": "dos-zh:MESSAGE.DAT:byte:00001EDC",
	&"appointed": "dos-zh:MESSAGE.DAT:byte:00001EF5",
	&"no_mates": "dos-zh:MESSAGE.DAT:byte:00001F02",
}
## DS:081C岗位名表（按Person.Post 0..6），中文MAIN 3D56C..3D588。
const POST_NAMES: Array[int] = [0x3d56c, 0x3d56d, 0x3d572, 0x3d577, 0x3d57c, 0x3d581, 0x3d588]


static func message(key: StringName, args: Array = []) -> TextRef:
	return TextRef.of(StringName(MESSAGES[key]), args)


static func post_name(post: int) -> TextRef:
	return InformationText.main(POST_NAMES[post])


## MOD07-A:job-assignment/job-menu：内层取消返回岗位菜单，之前的任命保留。
## 23F47..23F63：名册无人印E5h后返回；选中船长印E3h不任命；任命后印E4h。
## side 为刚作答的人事子菜单（A3 ⑩ 一屏把它留在左边）；只用于展示。
func run(ctx: FlowContext, fleet: FleetService, side: MenuSpec = null) -> FlowResult:
	if _members(fleet, false).is_empty():
		await ctx.ui.show_text(message(&"no_mates"))
		return FlowResult.make()
	var posts: Array[MenuOption] = []
	for post: Person.Post in [
		Person.Post.FIRST_MATE, Person.Post.ACCOUNTANT, Person.Post.CHIEF_NAVIGATOR
	]:
		posts.append(MenuOption.make(post, post_name(post)))
	var candidates_cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while true:
		var post_spec: RosterPickSpec = post_board(fleet, posts, side)
		var selected: Choice = await cursor.choose(ctx, post_spec)
		if selected.cancelled:
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		if (
			selected.value
			not in [Person.Post.FIRST_MATE, Person.Post.ACCOUNTANT, Person.Post.CHIEF_NAVIGATOR]
		):
			continue
		var members: Array[MenuOption] = _members(fleet, false)
		if members.is_empty():
			return FlowResult.make()
		var people: RosterPickSpec = people_board(ctx, fleet, &"fleet.post.person", members)
		people.side = side
		people.side_value = 1
		people.parent = post_spec
		people.parent_value = selected.value
		people.ask = TextRef.ui("fleet.post.ask", [post_name(selected.value)])
		var candidate: Choice = await candidates_cursor.choose(ctx, people)
		if candidate.cancelled:
			continue
		var person: Person = ctx.state.person(candidate.value)
		if person == null:
			continue
		var post: Person.Post = selected.value as Person.Post
		# 23E82..23EA9：+2E为2（船长）时以E3h拒绝，参数为人物首名与所选岗位名。
		if person.post == Person.Post.CAPTAIN:
			await ctx.ui.show_text(
				message(&"is_captain", [InformationText.person_first(person), post_name(post)])
			)
			continue
		if fleet.assign_post(candidate.value, post):
			await ctx.ui.show_text(
				message(
					&"appointed", [InformationText.person_first(person), post_name(person.post)]
				)
			)
	return FlowResult.make()


## MOD07-A:captain-menu：退出时必须由主角指挥一艘活动船。
func run_captains(ctx: FlowContext, fleet: FleetService, side: MenuSpec = null) -> FlowResult:
	var player_fleet: Fleet = ctx.state.player_fleet()
	if player_fleet == null:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var candidates_cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while true:
		var ships: Array[MenuOption] = []
		for desc: FleetShip in player_fleet.ships:
			if desc.activity == 1:
				ships.append(
					MenuOption.make(desc.ship_uid, TextRef.ui("fleet.ship", [desc.ship_uid]))
				)
		if ships.is_empty():
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		var ship_spec: RosterPickSpec = ship_board(ctx, ships, side)
		var selected: Choice = await cursor.choose(ctx, ship_spec)
		if selected.cancelled:
			var can_exit: bool = false
			for desc: FleetShip in player_fleet.ships:
				var cargo: ShipInventory = ShipRules.inventory(ctx.state, desc.ship_uid)
				if (
					desc.activity == 1
					and cargo != null
					and cargo.captain_id == ctx.state.player.hero_id
				):
					can_exit = true
			if can_exit:
				return FlowResult.make(FlowResult.Kind.CANCELLED)
			# 23BD6..23C31：主角没有指挥活动船时印E2h，留在选船。
			await ctx.ui.show_text(message(&"hero_captain"))
			continue
		var people: RosterPickSpec = people_board(
			ctx, fleet, &"fleet.captain.person", _members(fleet, true)
		)
		people.side = side
		people.side_value = 0
		people.parent = ship_spec
		people.parent_value = selected.value
		var ship: Ship = ctx.state.ship(selected.value)
		if ship != null:
			people.ask = TextRef.ui(
				"fleet.captain.ask", [InformationText.listed_ship_name(ctx.state, ship)]
			)
		var candidate: Choice = await candidates_cursor.choose(ctx, people)
		if not candidate.cancelled:
			fleet.assign_post(candidate.value, Person.Post.CAPTAIN, selected.value)
	return FlowResult.make()


## A3 船长变更一屏（只读）：活动船各自的船长，候选人（与船长名单同序：主角在前）各自的岗位、所指挥的船；
## hero_commands 为假时退出会被 E2h 拦下。作答仍按选船、选人两步，不变。
static func captain_board(state: GameState, fleet: FleetService) -> Dictionary:
	var ships: Array[Dictionary] = []
	var commanded: Dictionary[int, int] = {}
	var hero_commands: bool = false
	var player_fleet: Fleet = state.player_fleet()
	if player_fleet != null:
		for desc: FleetShip in player_fleet.ships:
			if desc.activity != 1:
				continue
			var cargo: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
			var captain: int = cargo.captain_id if cargo != null else -1
			ships.append({"uid": desc.ship_uid, "captain_id": captain})
			if captain >= 0 and not commanded.has(captain):
				commanded[captain] = desc.ship_uid
			if captain == state.player.hero_id:
				hero_commands = true
	var ids: Array[int] = [state.player.hero_id]
	for person: Person in fleet.list_crew_members():
		ids.append(person.id)
	var candidates: Array[Dictionary] = []
	for identifier: int in ids:
		var person: Person = state.person(identifier)
		candidates.append(
			{
				"person_id": identifier,
				"post": person.post if person != null else -1,
				"ship_uid": commanded.get(identifier, -1)
			}
		)
	return {"ships": ships, "candidates": candidates, "hero_commands": hero_commands}


## A3 ⑩ 选船一栏（定稿帧 16）：船图、船名、“船长：××”。只读，作答仍是船 uid。
static func ship_board(
	ctx: FlowContext, ships: Array[MenuOption], side: MenuSpec
) -> RosterPickSpec:
	var rows: Array[Dictionary] = []
	for option: MenuOption in ships:
		var row: Dictionary = {}
		var ship: Ship = ctx.state.ship(option.value)
		if ship != null:
			# 船名就是选项名（ui:fleet.ship 带 uid，表现层换成船名），不另给 name。
			row["ship_type"] = ship.type_id
		var cargo: ShipInventory = ShipRules.inventory(ctx.state, option.value)
		var captain: Person = ctx.state.person(cargo.captain_id) if cargo != null else null
		row["sub"] = (
			TextRef.ui("fleet.captain.of", [InformationText.person_name(captain)])
			if captain != null
			else TextRef.ui("fleet.captain.vacant")
		)
		rows.append(row)
	var spec: RosterPickSpec = RosterPickSpec.make_roster(
		&"fleet.captain.ship", ships, RosterPickSpec.SHIP, rows
	)
	spec.side = side
	spec.side_value = 0
	spec.ask = TextRef.ui("fleet.captain.ask_ship")
	return spec


## A3 ⑩ 选职务一栏：职务名、“现任：××”或“未任命”。
static func post_board(
	fleet: FleetService, posts: Array[MenuOption], side: MenuSpec
) -> RosterPickSpec:
	var rows: Array[Dictionary] = []
	for option: MenuOption in posts:
		var holder: Person = null
		for person: Person in fleet.list_crew_members():
			if person.post == option.value:
				holder = person
				break
		rows.append(
			{
				"sub":
				(
					TextRef.ui("fleet.post.holder", [InformationText.person_name(holder)])
					if holder != null
					else TextRef.ui("fleet.post.vacant")
				)
			}
		)
	var spec: RosterPickSpec = RosterPickSpec.make_roster(
		&"fleet.post", posts, RosterPickSpec.POST, rows
	)
	spec.side = side
	spec.side_value = 1
	spec.ask = TextRef.ui("fleet.post.ask_post")
	return spec


## A3 ⑩ 选人一栏：头像、全名、右端纸签写现任（“白鸥号船长”“大副”）；没有职务不挂签。
static func people_board(
	ctx: FlowContext, fleet: FleetService, key: StringName, members: Array[MenuOption]
) -> RosterPickSpec:
	var board: Dictionary = captain_board(ctx.state, fleet)
	var commanded: Dictionary[int, int] = {}
	for item: Dictionary in board["ships"]:
		var captain: int = item["captain_id"]
		var uid: int = item["uid"]
		if captain >= 0 and not commanded.has(captain):
			commanded[captain] = uid
	var rows: Array[Dictionary] = []
	for option: MenuOption in members:
		var row: Dictionary = {}
		var person: Person = ctx.state.person(option.value)
		if person != null:
			row["person"] = person
			row["name"] = InformationText.person_name(person)
			var uid: int = commanded.get(option.value, -1)
			var ship: Ship = ctx.state.ship(uid)
			if ship != null:
				row["tag"] = TextRef.ui(
					"fleet.captain.tag", [InformationText.listed_ship_name(ctx.state, ship)]
				)
			elif (
				person.post
				in [Person.Post.FIRST_MATE, Person.Post.ACCOUNTANT, Person.Post.CHIEF_NAVIGATOR]
			):
				row["tag"] = post_name(person.post)
		rows.append(row)
	return RosterPickSpec.make_roster(key, members, RosterPickSpec.PERSON, rows)


func _members(fleet: FleetService, include_hero: bool) -> Array[MenuOption]:
	var result: Array[MenuOption] = []
	if include_hero:
		result.append(MenuOption.make(fleet.state.player.hero_id, TextRef.ui("fleet.hero")))
	for person: Person in fleet.list_crew_members():
		result.append(MenuOption.make(person.id, TextRef.of(StringName(person.first_name_text_id))))
	return result
