# #146 中文10458根、FF9F..1039B七回调，MAIN SHA5854c3fc…；不提交行动。
class_name InformationFlow
extends RefCounted

const OFFSETS: Array[int] = [0x7f3, 0x7fa, 0x805, 0x810, 0x817, 0x822, 0x82d]


static func run(session: BattleSession, actor: BattleUnit = null) -> void:
	var service: CombatService = session.services.combat
	if service == null or session.services.fleet == null:
		session.warn_once(&"combat.information_service_unwired")
		return
	var current: BattleUnit = actor
	if current == null:
		for side: BattleSide in session.battle.sides:
			if side.is_player and not side.units.is_empty():
				current = side.units[0]
	var warned: Dictionary[StringName, bool] = {}
	var focus: int = -1
	while session.owns():
		var entries: Array[MenuOption] = []
		for index: int in OFFSETS.size():
			entries.append(
				MenuOption.make(
					index,
					InformationText.menu(OFFSETS[index]),
					service.is_information_enabled(index, -1 if current == null else current.id())
				)
			)
		var spec: MenuSpec = MenuSpec.make(&"combat.information", entries)
		spec.initial_focus = focus
		spec.title = InformationText.menu(OFFSETS[0])
		var answer: Choice = await session.ctx.ui.choose(spec)
		if not session.owns() or answer.cancelled:
			return
		if answer.value < 0 or answer.value >= entries.size() or not entries[answer.value].enabled:
			continue
		focus = answer.value
		await _dispatch(session, answer.value, warned)


static func _dispatch(
	session: BattleSession, selected: int, warned: Dictionary[StringName, bool]
) -> void:
	match selected:
		0:
			await _fleet_panel(session, session.state.player_fleet().uid, warned)
		1:
			await _people(session, warned)
		2:
			await _ships(session, warned)
		3, 4:
			await _enemy_fleets(session, selected == 4, warned)
		5:
			await _enemy_ship(session, warned)
		6:
			await _operations(session)


static func _people(session: BattleSession, warned: Dictionary[StringName, bool]) -> void:
	var focus: int = -1
	while session.owns():
		var entries: Array[MenuOption] = []
		for id: int in session.services.fleet.list_information_people():
			entries.append(
				MenuOption.make(id, InformationText.person_name(session.state.person(id)))
			)
		var answer: Choice = await session.choose(
			&"combat.information.people", entries, InformationText.menu(OFFSETS[1]), {}, focus
		)
		if not session.owns() or answer.cancelled:
			return
		if entries.any(func(entry: MenuOption) -> bool: return entry.value == answer.value):
			focus = answer.value
			var person: Person = session.state.person(answer.value)
			await _panel(
				session,
				&"combat.information.person",
				session.services.fleet.get_person_info(person.id, true),
				InformationText.person_name(person),
				warned
			)


static func _ships(session: BattleSession, warned: Dictionary[StringName, bool]) -> void:
	var focus: int = -1
	while session.owns():
		var entries: Array[MenuOption] = []
		# RC-080：选项值是单位身份 id()（舰队船槽），详情要按该单位的 ship_uid 查船。
		var ships: Dictionary[int, int] = {}
		for side: BattleSide in session.battle.sides:
			if side.is_player:
				for unit: BattleUnit in side.units:
					if (unit.orders & 0x40) == 0:
						entries.append(
							MenuOption.make(unit.id(), _ship_name(session, unit.ship_uid))
						)
						ships[unit.id()] = unit.ship_uid
		if entries.is_empty():
			return
		var answer: Choice = await session.choose(
			&"combat.information.ships",
			entries,
			InformationText.menu(OFFSETS[2]),
			{"ship_uids": ships},
			focus
		)
		if not session.owns() or answer.cancelled:
			return
		if ships.has(answer.value):
			focus = answer.value
			var ship_uid: int = ships[answer.value]
			await _panel(
				session,
				&"combat.information.ship",
				session.services.fleet.get_ship_info(ship_uid),
				_ship_name(session, ship_uid),
				warned
			)


static func _enemy_fleets(
	session: BattleSession, people: bool, warned: Dictionary[StringName, bool]
) -> void:
	var combat: CombatService = session.services.combat
	# RC-270：敌舰队在前；友军援军另列在后，名字前标“友军”。
	var enemies: Array[BattleSide] = combat.list_information_fleets()
	var fleets: Array[BattleSide] = enemies + combat.list_ally_fleets()
	if fleets.is_empty():
		return
	var focus: int = -1
	while session.owns():
		var selected: BattleSide = fleets[0]
		if fleets.size() > 1:
			var entries: Array[MenuOption] = []
			for side: BattleSide in fleets:
				var admiral: Person = session.state.person(side.admiral_id)
				if admiral != null:
					var caption: TextRef = InformationText.person_name(admiral)
					if not side in enemies:
						caption = TextRef.ui("battle.info.ally_fleet", [caption])
					entries.append(MenuOption.make(side.index, caption))
			var answer: Choice = await session.choose(
				&"combat.information.fleets",
				entries,
				InformationText.menu(OFFSETS[4 if people else 3]),
				{},
				focus
			)
			if not session.owns() or answer.cancelled:
				return
			focus = answer.value
			selected = null
			for side: BattleSide in fleets:
				if side.index == answer.value:
					selected = side
			if selected == null:
				continue
		if people:
			var admiral: Person = session.state.person(selected.admiral_id)
			if admiral != null:
				# 1000:AEBC：只有一支敌舰队时人物窗后调 47AB（不取随机）；多支时看完回到选舰队列表轮询。
				await _panel(
					session,
					(
						&"combat.information.admiral"
						if fleets.size() == 1
						else &"combat.information.person"
					),
					session.services.fleet.get_person_info(admiral.id, false),
					InformationText.person_name(admiral),
					warned
				)
		else:
			await _fleet_panel(session, selected.fleet_uid, warned)
		if fleets.size() == 1:
			return


static func _fleet_panel(
	session: BattleSession, uid: int, warned: Dictionary[StringName, bool]
) -> void:
	var fleet: Fleet = session.state.fleet(uid)
	var admiral: Person = null if fleet == null else session.state.person(fleet.admiral_id)
	if admiral != null:
		await _panel(
			session,
			&"combat.information.fleet",
			session.services.fleet.get_fleet_info(uid),
			InformationText.person_name(admiral),
			warned
		)


static func _enemy_ship(session: BattleSession, warned: Dictionary[StringName, bool]) -> void:
	while session.owns():
		var spec: MapPickSpec = MapPickSpec.new()
		spec.id = &"combat.information.enemy_ship"
		var combat: CombatService = session.services.combat
		var candidates: Array[BattleUnit] = combat.list_information_targets()
		for unit: BattleUnit in candidates:
			spec.options.append(MenuOption.make(unit.id(), _ship_name(session, unit.ship_uid)))
		if candidates.is_empty():
			return
		var answer: Choice = await session.ctx.ui.pick_on_map(spec)
		if not session.owns() or answer.cancelled:
			return
		for unit: BattleUnit in candidates:
			if unit.id() == answer.value:
				var admiral_id: int = session.battle.sides[unit.side].admiral_id
				var info: Dictionary = InformationPanelRules.enemy_ship(
					session.state, session.ctx.data, unit, admiral_id
				)
				await _panel(
					session,
					&"combat.information.enemy_ship_panel",
					info,
					_ship_name(session, unit.ship_uid),
					warned
				)


static func _operations(session: BattleSession) -> void:
	var spec: TableMenuSpec = TableMenuSpec.new()
	spec.id = &"combat.information.operations"
	spec.title = InformationText.menu(OFFSETS[6])
	spec.selectable = false
	var combat: CombatService = session.services.combat
	for row: Dictionary in combat.list_operation_rows():
		var unit: BattleUnit = row["unit"]
		var ship: Ship = session.state.ship(unit.ship_uid)
		if ship == null:
			continue
		var serial: int = row["serial"]
		var cells: Array = [
			InformationText.main(0x46079, [serial, InformationText.ship_name(ship)])
		]
		cells.append_array(InformationPanelRules.status(row))
		spec.options.append(MenuOption.make(unit.id(), _ship_name(session, unit.ship_uid), false))
		spec.cells.append(cells)
	await session.ctx.ui.choose(spec)


static func _panel(
	session: BattleSession,
	kind: StringName,
	info: Dictionary,
	fallback: TextRef,
	warned: Dictionary[StringName, bool]
) -> void:
	var spec: InfoPanelSpec = session.services.fleet.build_information_panel(kind, info)
	if spec == null:
		if not warned.has(kind):
			Diagnostics.warn(&"combat.information_panel_unresearched", {"kind": kind})
			warned[kind] = true
		spec = InfoPanelSpec.new()
		spec.id = kind
		spec.title = fallback
		spec.fields = [InformationText.row(&"name", fallback)]
	await session.ctx.ui.choose(spec)


static func _ship_name(session: BattleSession, uid: int) -> TextRef:
	var ship: Ship = session.state.ship(uid)
	return (
		InformationText.message(0x374, [InformationText.listed_ship_name(session.state, ship)])
		if ship != null
		else InformationText.menu(OFFSETS[2])
	)
