# #74：中文15238/15385，先复制并提交再命名；源船不移除，配额后取消不回滚。
# 船长口径同原版自动候选（M10-B-CAPTURE-CANDIDATES K=min(E,freecaptains,10-active)、
# “first free captain”）：未指挥船的主角，或大副、会计、航海长、无职伙伴，取首个改任船长。
class_name CaptureFlow
extends RefCounted


static func captain(state: GameState) -> Person:
	for id: int in RosterRules.auto_captain_candidates(state):
		var person: Person = state.person(id)
		if person != null:
			return person
	return null


static func free_slot(state: GameState) -> int:
	for slot: int in ShipRules.ACTIVE_CAPACITY:
		var row: FleetShip = ShipSlotRules.at_slot(state, slot)
		if row == null or row.activity not in [1, 2]:
			return slot
	return -1


static func run(session: BattleSession, candidates: Array[BattleUnit]) -> void:
	if session.services.fleet == null:
		session.warn_once(&"combat.capture_fleet_unwired")
		return
	var remaining: Array[BattleUnit] = candidates.duplicate()
	while session.owns() and not remaining.is_empty():
		var sailor: Person = captain(session.state)
		var slot: int = free_slot(session.state)
		if sailor == null or slot < 0:
			return
		if ShipRules.free_instance(session.state) < 0:
			session.warn_once(&"combat.capture_instance_full")
			return
		var spec: MapPickSpec = MapPickSpec.new()
		spec.id = &"combat.capture"
		for unit: BattleUnit in remaining:
			spec.options.append(
				MenuOption.make(unit.id(), TextRef.ui("combat.ship", [unit.ship_uid]))
			)
		var choice: Choice = await session.ctx.ui.pick_on_map(spec)
		if not session.owns():
			return
		if choice.cancelled:
			# RC-262（DEC-ORIGINAL-TEXT-FIX 补充）：原版 559“可以了么？”不说结束后放弃什么，改写明。
			if await session.confirm_ref(TextRef.ui("combat.spoils.capture_done")):
				return
			continue
		var picked: BattleUnit = null
		for unit: BattleUnit in remaining:
			if unit.id() == choice.value:
				picked = unit
		if picked == null:
			continue
		remaining.erase(picked)
		if not await take(session, picked):
			return


## 俘获一艘：改任首个空闲船长、占首个空船位，复制并提交后命名。false 表示中止俘获阶段。
static func take(session: BattleSession, picked: BattleUnit) -> bool:
	var sailor: Person = captain(session.state)
	var slot: int = free_slot(session.state)
	if sailor == null or slot < 0:
		return false
	var ship: Ship = session.state.ship(picked.ship_uid)
	if ship == null:
		session.warn_once(&"combat.capture_source_missing")
		return false
	var crew: int = mini(
		IntOps.div_trunc(IntOps.s16(picked.crew), 10), IntOps.s16(ship.crew_capacity)
	)
	var old_post: Person.Post = sailor.post
	var uid: int = session.services.fleet.capture_battle_ship(
		picked.ship_uid,
		slot,
		sailor.id,
		{
			"crew": crew,
			"durability": picked.durability,
			"max_durability": picked.max_durability,
			"rudder": picked.rudder,
			"sails": picked.sails,
			"activity": 1
		},
		{
			"water": 0,
			"food": 0,
			"materials": 0,
			"ammunition": 0,
			"secondary_crew_percent": 25,
			"sailing_crew_percent": 50,
			"crew_health": 60
		},
		picked.fleet_ship_uid
	)
	if uid < 0:
		session.warn_once(&"combat.capture_rejected")
		return false
	session.captured += 1
	# UX-048：船名到显示时再解析，沿用命名结果。只有实际入编、岗位已变更才提示。
	var captured: FleetShip = ShipRules.descriptor(session.state, uid)
	var ship_name: TextRef = TextRef.ui("combat.ship", [uid])
	if captured != null and captured.crew == 0:
		session.capture_notes.append(TextRef.ui("combat.loot.no_crew", [ship_name]))
	if (
		old_post in [Person.Post.FIRST_MATE, Person.Post.ACCOUNTANT, Person.Post.CHIEF_NAVIGATOR]
		and sailor.post == Person.Post.CAPTAIN
	):
		session.capture_notes.append(
			TextRef.ui(
				"combat.loot.reassigned",
				[
					InformationText.person_name(sailor),
					TextRef.ui("fleet.post", [old_post]),
					ship_name
				]
			)
		)
	# RC-305（DEC-SHIP-NAME-DEFAULT）：俘获船命名框预填敌船原名；没改就确认（空提交）或“返回”即沿用原名，
	# custom_name 不写。
	var initial: TextRef = RenameShipFlow.current_name(
		session.ctx.state.ship(uid), session.ctx.data
	)
	while session.owns():
		var name: Choice = await session.ctx.ui.input_name(
			CombatText.message(557), ShipRules.NAME_CELLS, initial
		)
		if not session.owns():
			return false
		# 用户 11-13 定方案 B（DEC-MODERNIZE，并入 DEC-SHIP-NAME-DEFAULT）：有预填名时“返回”也沿用预填名、
		# 进入下一步，不再问；没改就确认（空提交）同样沿用。没有预填名时照中文 557 强制命名重问。
		if (
			initial != null
			and (
				name.cancelled
				or (name.value == RenameShipFlow.EMPTY_SUBMIT and name.text.is_empty())
			)
		):
			break
		if name.cancelled:
			continue
		if session.services.fleet.rename_ship(uid, name.text):
			break
	return session.owns()
