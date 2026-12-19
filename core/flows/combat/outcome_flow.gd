# #74 中文15DDF..15FDE：结果8只旁路终局，5/7只剩弹后终止；不可整体回滚。
class_name OutcomeFlow
extends RefCounted


static func defeat_reason(battle: BattleState, code: int) -> StringName:
	if code == 7:
		return &"battle_duel"
	for side: BattleSide in battle.sides:
		if side.is_player and not side.units.is_empty() and side.units[0].durability == 0:
			return &"battle_sunk"
	return &"battle_crew"


static func run(session: BattleSession, outcome: BattleOutcome) -> BattleOutcome:
	var code: int = outcome.result_code
	if not session.owns():
		outcome.flow_result = session.result
		return outcome
	BattleCleanupFlow.ammo(session)
	if code in [5, 7]:
		# RC-449：判负不出消息、直接转结局，结局画面会当帧盖住还没放完的最后一击（接舷、炮击、沉船、单挑）。
		# 先经演出钩子把海战、单挑视图排空（只放已排队的演出，不出声、不加画面、不等额外帧）；无头没接钩子时跳过。
		await AudioCues.combat_phase(session.ctx, &"outcome_drain", {"frame_count": 0})
		if not session.owns():
			outcome.flow_result = session.result
			return outcome
		# 中文15B1B/15B1D：5/7终局消息前请求14h。
		session.ctx.events.emit(&"audio.music", {"track": 0x14})
		session.result = FlowResult.make(FlowResult.Kind.GAME_OVER, 0x1a)
		session.result.data["defeat_reason"] = defeat_reason(session.battle, code)
		outcome.flow_result = session.result
		return outcome
	await BattleCleanupFlow.ships_and_experience(session, code, outcome.pre_result)
	if session.owns():
		await terminal(session, code)
	# 当前K13终止/读档均由FlowResult及上下文替换传入；此契约下owns等价原G退出门。
	# 若后续新增独立G状态，必须在此接入，不能只靠UI表现层退出。
	if session.owns():
		await DiplomacyFlow.run(session, code)
	if session.owns():
		BattleCleanupFlow.recompute_and_disband(session, code)
	if session.owns():
		if session.services.story != null:
			session.result = await session.services.story.run_post_battle_hooks(
				session.ctx, outcome
			)
		else:
			session.warn_once(&"combat.story_unwired")
	if session.owns() and code in [2, 4, 6]:
		var public: Variant = StoryVars.new(session.state.story, "public").read("v63")
		var personal: Variant = StoryVars.new(session.state.story, "personal").read("v63")
		if public == 0 and personal == 0:
			await tail(session, code)
	outcome.flow_result = session.result
	return outcome


static func terminal(session: BattleSession, code: int) -> void:
	if code == 8:
		return
	var log_result: int = 0
	match code:
		1:
			log_result = 1
			_persist_log(session, 1)
			if not await session.message(CombatText.message(563)):
				return
		3, 9:
			log_result = 2
			# 中文15A47..15A97：结果9先返港（15A64），再写日志（15A79），最后才显示564/566。
			if code == 9 and session.services.world is WorldService:
				var enemy: Fleet = session.state.fleet(DiplomacyFlow.opponent(session).fleet_uid)
				# 中文15A47/15A51/15A57：结果9、world40清且非7，15A64才调用返港。
				if enemy != null and not enemy.status_condition_6 and enemy.objective != 7:
					if not (session.services.world as WorldService).send_battle_fleet_home(
						enemy.uid
					):
						session.warn_once(&"combat.send_home_failed")
			_persist_log(session, 2)
			if not await session.message(CombatText.message(566 if code == 9 else 564)):
				return
			await BattleReleaseFlow.low_loyalty(session)
		2:
			_persist_log(session, 0)
			if not await session.message(CombatText.message(565)):
				return
			DiplomacyFlow.award_fame(session, code)
		0, 4, 6:
			_persist_log(session, 0)
			# 中文158FC..15905：消息833前15h并关闭结束重启。
			session.ctx.events.emit(&"audio.music", {"track": 0x15, "restart_off": true})
			if not await session.message(CombatText.message(833, victory_args(session))):
				return
			# 中文15960/15962，消息返回并保有owner后恢复11h。
			session.ctx.events.emit(&"audio.music", {"track": 0x11})
			DiplomacyFlow.award_fame(session, code)
			await LootFlow.run(session)
	if not session.owns():
		return
	# 临时战斗日志保存刚显示的终局消息；1017是人生终局七参数模板，不能当海战日志。
	var messages: Dictionary = {0: 833, 1: 563, 2: 565, 3: 564, 4: 833, 6: 833, 9: 566}
	var message_id: int = messages[code]
	var ref: TextRef = CombatText.message(
		message_id, victory_args(session) if message_id == 833 else []
	)
	session.battle.log.append(ref)
	session.ctx.events.emit(
		&"combat.log",
		{
			"type": 2,
			"outcome": log_result,
			"opponent_admiral_id": DiplomacyFlow.opponent(session).admiral_id,
			"text": ref
		}
	)


## RC-364 中文 MAIN 158FC..15953：833 的六个参数依次是主角首名、姓（人物记录 +0、+0D），
## 国名（对手提督舰队槽 ÷10 查国名表），年、月、日。国名表只有七项，越界读作“敌”。
static func victory_args(session: BattleSession) -> Array:
	var hero: Person = session.state.person(session.state.player.hero_id)
	var first: Variant = ""
	var last: Variant = ""
	if hero == null:
		session.warn_once(&"combat.hero_missing")
	else:
		first = InformationText.person_first(hero)
		last = (
			hero.custom_last_name
			if not hero.custom_last_name.is_empty()
			else TextRef.of(StringName(hero.last_name_text_id))
		)
	var admiral: Person = session.state.person(DiplomacyFlow.opponent(session).admiral_id)
	var nation: int = -1 if admiral == null else IntOps.div_trunc(admiral.raw_fleet_index, 10)
	var date: GameDate = GameDate.from_calendar(session.state.calendar)
	return [first, last, CombatText.fleet_nation(nation), date.year, date.month, date.day]


## #321 中文158D4/15A11/15A69：type2，+4=对手舰队槽（人物+2C），+6=0胜/1/2；
## 写在终局消息之前，不随等待取消回滚。
static func _persist_log(session: BattleSession, result: int) -> void:
	if not session.services.world is WorldService:
		session.warn_once(&"combat.voyage_log_world_missing")
		return
	var admiral: Person = session.state.person(DiplomacyFlow.opponent(session).admiral_id)
	if admiral == null:
		session.warn_once(&"combat.voyage_log_admiral_missing")
		return
	(session.services.world as WorldService).append_voyage_log(
		VoyageLogRules.KIND_BATTLE, admiral.raw_fleet_index, result
	)


static func tail(session: BattleSession, code: int) -> void:
	var fleet: Fleet = session.state.fleet(DiplomacyFlow.opponent(session).fleet_uid)
	if fleet == null:
		return
	var id: int = 831
	if BattleFleetRoles.pirate(fleet.slot):
		id = 830
	elif BattleFleetRoles.merchant(fleet.slot):
		id = 832
	if code == 2:
		id += 4
	await session.message(CombatText.message(id))
