# #73：信号退出仍传播；单船锁定目标取消仅清本次80/目标，保留先前修改。
class_name PlayerOrderFlow
extends RefCounted


static func signals(session: BattleSession, unit: BattleUnit) -> void:
	# 中文104B5/1050F按当前位重绘；index0=08，1=04，2=01。
	var masks: Array[int] = [8, 4, 1]
	var enabled: Array[int] = [0x460a9, 0x460b7, 0x460c5]
	var disabled: Array[int] = [0x460b0, 0x460be, 0x460cc]
	while session.owns():
		var entries: Array[MenuOption] = []
		for index: int in 3:
			var offset: int = enabled[index] if unit.orders & masks[index] else disabled[index]
			entries.append(
				MenuOption.make(index, TextRef.of(StringName("dos-zh:MAIN.EXE:byte:%08X" % offset)))
			)
		var answer: Choice = await session.ctx.ui.choose(MenuSpec.make(&"combat.signal", entries))
		if not session.owns():
			return
		if answer.cancelled:
			CommandRules.propagate_signal(session.battle.sides[unit.side])
			return
		CommandRules.signal_toggle(unit, answer.value)


static func individual(session: BattleSession, head: BattleUnit) -> void:
	var pick: MapPickSpec = MapPickSpec.new()
	pick.id = &"combat.orders.ship"
	var candidates: Array[BattleUnit] = []
	for unit: BattleUnit in session.battle.sides[head.side].units.slice(1):
		if unit.can_act() and session.battle.viewport.has_point(unit.position):
			candidates.append(unit)
			pick.options.append(
				MenuOption.make(unit.id(), TextRef.ui("combat.ship", [unit.ship_uid]))
			)
	var choice: Choice = await session.ctx.ui.pick_on_map(pick)
	if not session.owns() or choice.cancelled:
		return
	var selected: BattleUnit = null
	for unit: BattleUnit in candidates:
		if unit.id() == choice.value and unit.can_act():
			selected = unit
	if selected == null:
		return
	while session.owns():
		var entries: Array[MenuOption] = order_entries(session.battle, selected)
		choice = await session.ctx.ui.choose(MenuSpec.make(&"combat.orders", entries))
		if not session.owns() or choice.cancelled:
			return
		CommandRules.order_toggle(selected, choice.value)
		if choice.value == 2 and (selected.orders & 0x80):
			await _target(session, selected)


## 中文 106A5..1076C 个别指令窗三行，每行“标签：”后接当前值（按位重绘）：
## 策略 bit02 攻击/退避；战术 bit10 炮击为主/肉搏为主；对象 bit80 有锁定目标时为
## 敌援军/敌军 + 目标编号（旗舰、１号舰……，DS:091C 表），否则为委任。
static func order_entries(battle: BattleState, unit: BattleUnit) -> Array[MenuOption]:
	var values: Array[TextRef] = [
		InformationText.main(0x460e4 if unit.orders & 2 else 0x460f1),
		InformationText.main(0x46105 if unit.orders & 0x10 else 0x46112),
		_object(battle, unit),
	]
	var labels: Array[int] = [0x460dd, 0x460fe, 0x4611f]
	var entries: Array[MenuOption] = []
	for index: int in 3:
		var caption: TextRef = TextRef.ui(
			"world.join2", [InformationText.main(labels[index]), values[index]]
		)
		entries.append(MenuOption.make(index, caption))
	return entries


static func _object(battle: BattleState, unit: BattleUnit) -> TextRef:
	var target: BattleUnit = null
	if unit.orders & 0x80:
		for side: BattleSide in battle.sides:
			for candidate: BattleUnit in side.units:
				if candidate.id() == unit.target_uid:
					target = candidate
	if (
		target == null
		or target.ordinal < 0
		or target.ordinal >= InformationPanelRules.SERIALS.size()
	):
		return InformationText.main(0x46137)
	# 目标 +0D 的 20 位即援军标记，BattleInitializer 投影为 role 高 80 位（同情报面板）。
	var serial: TextRef = InformationText.main(InformationPanelRules.SERIALS[target.ordinal])
	return (
		TextRef
		. ui(
			"world.join2",
			[
				InformationText.main(0x46126 if target.role & 0x80 else 0x4612d),
				InformationText.main(0x46134, [serial]),
			]
		)
	)


static func _target(session: BattleSession, unit: BattleUnit) -> void:
	var pick: MapPickSpec = MapPickSpec.new()
	pick.id = &"combat.orders.target"
	for enemy: BattleUnit in AiScores.opponents(session.battle, unit.side):
		# 40F900只查marker80，不新增可行动门。
		if session.battle.viewport.has_point(enemy.position):
			pick.options.append(
				MenuOption.make(enemy.id(), TextRef.ui("combat.ship", [enemy.ship_uid]))
			)
	var answer: Choice = await session.ctx.ui.pick_on_map(pick)
	if not session.owns():
		return
	unit.target_uid = -1
	if not answer.cancelled:
		for option: MenuOption in pick.options:
			if option.value == answer.value:
				unit.target_uid = answer.value
	if unit.target_uid < 0:
		unit.orders &= ~0x80
