# 验收：ACC-M09-VM（#264 只经真实玩家动作接近并挑战敌旗舰）
extends RefCounted

var _owner: WeakRef
var _controlled_ship: int = -1
var _steps: Array[int] = []


func _init(session: GameSession) -> void:
	_owner = weakref(session)


func input(spec: BattleInputSpec) -> BattleCommand:
	var session: GameSession = _owner.get_ref()
	var combat: CombatService = session.ctx.services.combat as CombatService
	var battle: BattleState = combat.get_battle_state()
	var unit: BattleUnit = combat.get_battle_unit(spec.unit_uid)
	var command: BattleCommand = BattleCommand.new()
	command.action = &"wait"
	if battle == null or unit == null:
		return command
	_controlled_ship = unit.id()
	var opposing: BattleSide = battle.sides[1 - unit.side % 2]
	if opposing.units.is_empty():
		return command
	var target: BattleUnit = opposing.units[0]
	if not target.can_act():
		return command
	match spec.id:
		&"combat.command":
			if CombatGeometry.distance(unit.position, target.position) == 1:
				if spec.options.size() > 1 and spec.options[1].enabled:
					command.action = &"attack"
				return command
			var stats: CombatStats = CombatStats.for_captain(session.ctx.state, unit.captain_id)
			var plan: MovePlan = MovePlan.new(
				unit, battle.map, battle.wind_strength, battle.wind_direction, stats
			)
			_steps = []
			while CombatGeometry.distance(plan.point, target.position) > 1:
				var best: int = -1
				var gap: int = 65535
				for offset: int in [0, 5, 1]:
					var heading: int = (plan.direction + offset) % 6
					if not plan.append(heading):
						continue
					var next_gap: int = CombatGeometry.distance(plan.point, target.position)
					plan.undo()
					if next_gap < gap:
						gap = next_gap
						best = heading
				if best < 0 or not plan.append(best):
					break
				_steps.append(best)
			if not _steps.is_empty():
				command.action = &"move"
		&"combat.move":
			command.action = &"commit" if _steps.is_empty() else &"step"
			if not _steps.is_empty():
				command.value = _steps.pop_front()
		&"combat.turn":
			var gap: int = 65535
			for option: MenuOption in spec.options:
				var point: Vector2i = CombatGeometry.neighbor(unit.position, option.value)
				var next_gap: int = CombatGeometry.distance(point, target.position)
				if option.enabled and next_gap < gap:
					gap = next_gap
					command.value = option.value
	return command


func pick(spec: MapPickSpec) -> Choice:
	if spec.id != &"combat.attack":
		return Choice.cancel()
	var session: GameSession = _owner.get_ref()
	var combat: CombatService = session.ctx.services.combat as CombatService
	var battle: BattleState = combat.get_battle_state()
	var unit: BattleUnit = combat.get_battle_unit(_controlled_ship)
	if battle == null or unit == null:
		return Choice.cancel()
	var opposing: BattleSide = battle.sides[1 - unit.side % 2]
	if opposing.units.is_empty():
		return Choice.cancel()
	return target_choice(unit, opposing.units[0], spec)


## 单挑只选真实相邻、可行动且正常选择器列出的敌旗舰；最终挑战门仍由AttackFlow核对。
static func target_choice(unit: BattleUnit, target: BattleUnit, spec: MapPickSpec) -> Choice:
	if (
		spec.id != &"combat.attack"
		or not target.can_act()
		or CombatGeometry.distance(unit.position, target.position) != 1
	):
		return Choice.cancel()
	for option: MenuOption in spec.options:
		if option.enabled and option.value == target.id():
			return Choice.answer(option.value)
	return Choice.cancel()
