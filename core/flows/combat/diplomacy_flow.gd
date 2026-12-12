# #74：名望→外交，按中文绑定顺序取随机；状态只经K09/K10/K11提交。
class_name DiplomacyFlow
extends RefCounted


static func nation(state: GameState, id: int) -> NationState:
	for value: NationState in state.nations:
		if value.id == id:
			return value
	return null


static func reputation(state: GameState) -> HeroFame:
	for value: HeroFame in state.hero_fame:
		if value.id == state.player.hero_id:
			return value
	return null


static func opponent(session: BattleSession) -> BattleSide:
	return session.battle.sides[1 if session.battle.sides[0].is_player else 0]


static func target_nation(session: BattleSession) -> int:
	var person: Person = session.state.person(opponent(session).admiral_id)
	if person == null or person.fleet_link != Person.FleetLink.FLEET:
		return -1
	var fleet: Fleet = session.state.fleet(person.fleet_uid)
	return BattleFleetRoles.nation(fleet.slot) if fleet != null else -1


static func valid(session: BattleSession, home: int, target: int) -> bool:
	if not session.services.world is WorldService or session.services.fleet == null:
		session.warn_once(&"combat.diplomacy_service_unwired")
		return false
	var left: NationState = nation(session.state, home)
	var right: NationState = nation(session.state, target)
	var fame: HeroFame = reputation(session.state)
	if (
		home < 0
		or target < 0
		or left == null
		or right == null
		or fame == null
		or target >= left.relations.size()
		or target >= left.allied.size()
		or home >= right.relations.size()
		or home >= right.blockaded.size()
		or maxi(home, target) >= fame.relations.size()
	):
		# TODO(needs-research): 扩展国家与原版国家关系数组的映射未发布，拒绝整段。
		session.warn_once(&"combat.diplomacy_nation_unmapped")
		return false
	return true


static func category(session: BattleSession, home: int, target: int) -> int:
	var left: NationState = nation(session.state, home)
	var right: NationState = nation(session.state, target)
	var permit: int = session.ctx.data.id_of(StringName("original:item:%d" % (29 + home)))
	return DiplomacyRules.classify(
		permit >= 0 and session.state.party.item_ids.has(permit),
		left.relations[target],
		right.blockaded[home],
		left.target_nation == target,
		left.allied[target]
	)


static func award_fame(session: BattleSession, code: int) -> void:
	var hero: Person = session.state.person(session.state.player.hero_id)
	var target: int = target_nation(session)
	if hero == null or not valid(session, hero.nation_id, target):
		return
	var enemy: Person = session.state.person(opponent(session).admiral_id)
	var selected: int = category(session, hero.nation_id, target)
	var factor: int = 3 if hero.nation_id == 6 else (selected if selected in [2, 3, 4] else 1)
	var old: HeroFame = reputation(session.state)
	(session.services.world as WorldService).commit_battle_fame(
		{
			"piracy":
			DiplomacyRules.fame(old.piracy, enemy.battle_level, 1 if code == 2 else 3, factor)
		}
	)


static func run(session: BattleSession, code: int) -> void:
	if not session.owns() or code % 2 != 0:
		return
	var hero: Person = session.state.person(session.state.player.hero_id)
	var target: int = target_nation(session)
	if hero == null or not valid(session, hero.nation_id, target):
		return
	var home: int = hero.nation_id
	var old: int = (session.services.world as WorldService).get_relation(home, target)
	(session.services.world as WorldService).commit_battle_relation(
		home, target, maxi(0, old - (session.ctx.rng.main.roll(5, &"combat.diplomacy") + 3))
	)
	var selected: int = category(session, home, target)
	var fame: HeroFame = reputation(session.state)
	if target != 6:
		(session.services.world as WorldService).commit_battle_friendliness(
			target,
			DiplomacyRules.target_friendship(
				fame.relations[target], selected, session.ctx.rng.main.roll(5, &"combat.diplomacy")
			)
		)
	if home == 6:
		return
	var value: int = DiplomacyRules.home_friendship(
		fame.relations[home],
		selected,
		session.ctx.rng.main.roll(5, &"combat.diplomacy"),
		home == target
	)
	(session.services.world as WorldService).commit_battle_friendliness(home, value)
	if home != target or value > 70 or (value > 40 and fame.rank == 0):
		return
	(session.services.world as WorldService).commit_battle_fame({"rank": 0})
	if value <= 40:
		session.services.fleet.commit_battle_person(hero.id, {"nation_id": 6})
	if session.services.story != null:
		session.services.story.reset_battle_diplomacy_story(session.ctx)
	else:
		session.warn_once(&"combat.story_unwired")
	await session.message(CombatText.message(568 if value <= 40 else 569))
