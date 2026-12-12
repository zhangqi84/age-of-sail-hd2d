# #73 / 中文10AB1八命令；控制返回不等于是否发生写入（信号/作战退出均返0）。
class_name PlayerTurnFlow
extends RefCounted


static func run(session: BattleSession, unit: BattleUnit) -> void:
	while session.owns() and unit.can_act():
		var spec: BattleInputSpec = BattleInputSpec.new()
		spec.unit_uid = unit.id()
		spec.id = &"combat.command"
		spec.options = CommandRules.options(
			session.battle, unit, session.battle.viewport, _has_items(session.state)
		)
		var command: BattleCommand = await session.ctx.ui.battle_input(spec)
		if not session.owns():
			return
		var selected: int = CommandRules.ACTIONS.find(command.action)
		if command.cancelled or selected < 0 or not spec.options[selected].enabled:
			continue
		match selected:
			0:
				if await PlayerMoveFlow.run(session, unit):
					await attack(session, unit)
					return  # 移动后攻击取消也结束当前船。
			1:
				if await attack(session, unit):
					return
			2:
				await InformationFlow.run(session, unit)
			3:
				await PlayerOrderFlow.signals(session, unit)
			4:
				await PlayerOrderFlow.individual(session, unit)
			5, 7:
				var answer: Choice = await session.ctx.ui.confirm(
					CombatText.message(775 if selected == 5 else 776)
				)
				if not session.owns():
					return
				if answer.value != 0:
					if selected == 7:
						CommandRules.leave(session.battle, unit)
					return
			6:
				# 中文1091B固定返回0：用物品后回到本船命令，不消耗行动。
				if session.services.world is WorldService:
					var result: FlowResult = await (
						(session.services.world as WorldService).run_items(session.ctx)
					)
					if not session.owns():
						return
					if result.kind != FlowResult.Kind.OK:
						session.result = result
						return
				else:
					session.warn_once(&"combat.item_world_unwired")


static func attack(session: BattleSession, unit: BattleUnit) -> bool:
	var spec: MapPickSpec = MapPickSpec.new()
	spec.id = &"combat.attack"
	var targets: Array[BattleUnit] = []
	for target: BattleUnit in AiScores.opponents(session.battle, unit.side):
		if AiRules.can_attack(unit, target):
			targets.append(target)
			spec.options.append(
				MenuOption.make(target.id(), TextRef.ui("combat.ship", [target.ship_uid]))
			)
	if targets.is_empty():
		return false
	var answer: Choice = await session.ctx.ui.pick_on_map(spec)
	if not session.owns() or answer.cancelled:
		return false
	for target: BattleUnit in targets:
		if target.id() == answer.value and AiRules.can_attack(unit, target):
			return await AttackFlow.run(session, unit, target, true)
	return false


static func information(session: BattleSession) -> void:
	# 兼容既有调用；真实玩家命令分支传当前unit，保持bit40的后继边界。
	await InformationFlow.run(session)


static func _has_items(state: GameState) -> bool:
	for id: int in state.party.item_ids:
		if id != -1:
			return true
	return false
