# #74 中文14EF9：初始化已完成后A1→对话→低忠诚，三选取消默认交战。
class_name PreBattleFlow
extends RefCounted


static func run(session: BattleSession, setup: BattleSetup) -> int:
	var hooks: FlowResult = FlowResult.make()
	if session.services.story != null:
		hooks = await session.services.story.run_pre_battle_hooks(session.ctx, setup)
		if not session.owns():
			return 8
		if hooks.kind != FlowResult.Kind.OK:
			session.result = hooks
			return 8
		if not hooks.data.get("normal_return", true):
			return 8
	else:
		session.warn_once(&"combat.story_unwired")
	var code: int = 0
	if not hooks.data.get("skip_dialogue", false):
		var public_matched: bool = hooks.data.get("public_matched", false)
		# A2 海上 12：被袭时界面画遭遇卡与红圈（只影响表现）；我方开战不出。
		var enemy: Fleet = session.state.fleet(DiplomacyFlow.opponent(session).fleet_uid)
		if not session.battle.sides[0].is_player:
			SeaEncounterCue.show(session.ctx, enemy, &"column", true, false)
		code = await dialogue(session, public_matched)
		SeaEncounterCue.hide(session.ctx)
	if not session.owns() or code != 0:
		return code
	# 选定交战才切进海战画面；逃跑、投降、取消都在海上收尾，不闪海战画面（A2 海上 12，现代化改动）。
	# 只是事件时机，不取随机、不改状态；低忠诚离队放在切画面之后，让玩家在海战里看到船离队。
	session.ctx.events.emit(
		&"combat.started",
		{"attacker": setup.attacker_fleet_uid, "defender": setup.defender_fleet_uid}
	)
	if not session.owns():
		return 8
	var player_side: int = 0 if session.battle.sides[0].is_player else 1
	if session.strengths[player_side] + 20 <= session.strengths[1 - player_side]:
		await BattleReleaseFlow.low_loyalty(session, true)
	return 0


static func dialogue(session: BattleSession, public_matched: bool) -> int:
	var enemy_side: BattleSide = DiplomacyFlow.opponent(session)
	var enemy: Fleet = session.state.fleet(enemy_side.fleet_uid)
	var person: Person = session.state.person(enemy_side.admiral_id)
	if enemy == null or person == null:
		session.result = FlowResult.make(FlowResult.Kind.CANCELLED)
		return 8
	var pirate: bool = person.nation_id == 6
	if session.battle.sides[0].is_player:
		if pirate:
			if await session.message(
				CombatText.message(
					810 if public_matched else 811,
					[
						TextRef.of(StringName(person.first_name_text_id)),
						TextRef.of(StringName(person.last_name_text_id))
					]
				)
			):
				await session.message(CombatText.message(813))
			return 0
		if not await session.message(CombatText.message(812)):
			return 8
		if not BattleFleetRoles.merchant(enemy.slot):
			await session.message(CombatText.message(814))
		elif session.strengths.x > IntOps.div_trunc(3 * session.strengths.y, 2):
			return 2 if await session.confirm(815) else 0
		else:
			await session.message(CombatText.message(816))
		return 0
	var intro: int = 817 if pirate else (818 if enemy.objective == 3 else 819)
	var hero: Person = session.state.person(session.state.player.hero_id)
	if hero == null:
		session.warn_once(&"combat.hero_missing")
		session.result = FlowResult.make(FlowResult.Kind.CANCELLED)
		return 8
	var line: TextRef = CombatText.defender_intro(intro, hero, person)
	if not await session.message(line):
		return 8
	var prompt: int = (
		821 if IntOps.div_trunc(3 * session.strengths.y, 2) >= session.strengths.x else 820
	)
	var options: Array[MenuOption] = []
	var offsets: Array[int] = [0x884, 0x88b, 0x892]
	for index: int in 3:
		options.append(
			MenuOption.make(
				index, TextRef.of(StringName("dos-zh:MENU.DAT:byte:%08X" % offsets[index]))
			)
		)
	# 契约 29（portrait-callsites.md 14CFD）：参谋（副官优先）说 334h/335h，三选菜单结束后 14D40 关窗。
	# 敌方开场与投降原版都不画头像。
	DialogPortrait.show_advisor(session.ctx)
	# A2 海上 12：三选期间界面把敌方这句开场白和敌方提督头像重新画在底部（只是表现，规则不读）。
	var context: Dictionary = {"line": line, "speaker_id": person.id}
	var choice: Choice = await session.choose(
		&"combat.encounter", options, CombatText.message(prompt), context
	)
	DialogPortrait.close(session.ctx)
	if not session.owns():
		return 8
	if choice.cancelled:
		return 0
	if choice.value == 1:
		var roll: int = session.ctx.rng.main.roll(150, &"combat.pre_flee")
		var success: bool = hero.luck + hero.nav_level > roll
		# 契约 29（14D53）：逃跑结果由参谋说，14D97 关窗。
		DialogPortrait.show_advisor(session.ctx)
		await session.message(CombatText.message(822 if success else 824))
		DialogPortrait.close(session.ctx)
		return 3 if success else 0
	if choice.value == 2:
		await surrender(session, pirate)
		return 9
	return 0


static func surrender(session: BattleSession, pirate: bool) -> void:
	if session.services.economy == null or session.services.fleet == null:
		session.warn_once(&"combat.surrender_service_unwired")
		session.result = FlowResult.make(FlowResult.Kind.CANCELLED)
		return
	var old: int = session.services.economy.get_money()
	# RC-334（线 3 定稿）：原版 825 写“没收三分之二”，与原版实际结算（保留 2/3）相反，换成修正文案。
	var terms: TextRef = (
		CombatText.message(826) if pirate else TextRef.ui("combat.surrender.national_terms")
	)
	if not await session.message(terms):
		return
	if pirate:
		if not await session.message(
			CombatText.message(827 if old < 1000 else (828 if old < 10000 else 829))
		):
			return
	session.services.economy.add_money(
		PreBattleRules.surrender_money(old, pirate) - old, &"combat.surrender"
	)
	if not session.owns():
		return
	for row: FleetShip in SupplyRules.active(session.state):
		var cargo: ShipInventory = ShipRules.inventory(session.state, row.ship_uid)
		if cargo == null:
			continue
		var ids: Array[int] = cargo.cargo_goods_ids.duplicate()
		var amounts: Array[int] = cargo.cargo_amounts.duplicate()
		for index: int in 5:
			amounts[index] = PreBattleRules.surrender_goods(amounts[index], pirate)
			if amounts[index] == 0:
				ids[index] = -1
		session.services.fleet.commit_battle_goods(row.ship_uid, ids, amounts)
