# #73：中文12B5E..13DB8；普通攻击与CB5接受分支分开，主流兼容动画在规则中抽样。
class_name AttackFlow
extends RefCounted


static func run(
	session: BattleSession, unit: BattleUnit, target: BattleUnit, player_command: bool = false
) -> bool:
	if not session.owns() or not unit.can_act() or not AiRules.can_attack(unit, target):
		return false
	var stats: CombatStats = CombatStats.for_captain(session.state, unit.captain_id)
	var defending: CombatStats = CombatStats.for_captain(session.state, target.captain_id)
	if stats == null or defending == null or session.services.fleet == null:
		session.warn_once(&"combat.attack_reference_missing")
		session.result = FlowResult.make(FlowResult.Kind.CANCELLED)
		return false
	var distance: int = CombatGeometry.distance(unit.position, target.position)
	var rng: GameRng = session.ctx.rng.main
	var ship: Ship = session.state.ship(target.ship_uid)
	if ship == null or session.ctx.data.ship_type(ship.type_id) == null:
		session.result = FlowResult.make(FlowResult.Kind.CANCELLED)
		return false
	if distance == 1:
		if await DuelChallengeFlow.attempt(session, unit, target, player_command):
			return session.owns()
		if not session.owns():
			return false
		# 中文123EB/124F0/125D0：任一端可见时接舷动画3轮×8帧，24×wait(2)。
		if (
			session.battle.viewport.has_point(unit.position)
			or session.battle.viewport.has_point(target.position)
		):
			AudioCues.sfx(session.ctx, 1)
			await AudioCues.wait(session.ctx, 240)
			if not session.owns():
				return false
			AudioCues.sfx_clear(session.ctx)
		var losses: Vector2i = DamageRules.board(unit, target, stats, defending, rng)
		if not session.persist(target) or not session.persist(unit):
			return false
		session.ctx.events.emit(
			&"combat.boarded", {"attacker": unit.id(), "target": target.id(), "losses": losses}
		)
		# SUS-011：战报独立于动画裁剪，不增加对白等待，也不改变攻击者的清理规则。
		if target.crew == 0 and session.battle.sides[target.side].is_player and session.owns():
			var report: TextRef = TextRef.ui(
				"combat.boarding.disabled", [InformationText.listed_ship_name(session.state, ship)]
			)
			session.battle.log.append(report)
			session.ctx.events.emit(&"combat.log", {"text": report})
		# 原版仅清目标，不能对本次归零的攻击者追加对称清理。
		return await _finish(session, unit, target, false)
	# 中文11A53/11B0C：发炮动画任一端可见时先发炮声，命中另判目标。
	if (
		session.battle.viewport.has_point(unit.position)
		or session.battle.viewport.has_point(target.position)
	):
		AudioCues.sfx(session.ctx, 0)
		await AudioCues.combat_phase(
			session.ctx, &"cannon_flight", {"attacker": unit.id(), "target": target.id()}
		)
		if not session.owns():
			return false
	var damage: int = DamageRules.cannon_amount(unit, stats, distance, rng)
	DamageRules.apply_cannon(
		target, damage, session.ctx.data.ship_type(ship.type_id).base_durability, rng
	)
	if not session.persist(target):
		return false
	DamageRules.hit_animation(unit, target, session.battle.viewport, rng)
	# 中文11FCD/1205D：命中独立作可见判定，第二声替换发炮声。
	if session.battle.viewport.has_point(target.position):
		AudioCues.sfx(session.ctx, 0)
	session.ctx.events.emit(
		&"combat.shot", {"attacker": unit.id(), "target": target.id(), "damage": damage}
	)
	if not await _finish(session, unit, target, true):
		return false
	unit.ammunition = IntOps.u16(unit.ammunition - 1)
	return true


static func _finish(
	session: BattleSession, unit: BattleUnit, target: BattleUnit, cannon: bool
) -> bool:
	if not session.owns():
		return false
	var index: int = AiScores.index(target.position)
	if cannon and target.durability == 0:
		session.battle.map.tiles[index] &= 0x1f
		CommandRules.clear_target(session.battle, target.id())
		if not session.persist(target, 0):
			return false
		session.ctx.events.emit(&"combat.ship_sunk", {"id": target.id()})
		session.count_sunk(target)
		return await session.experience(unit, target.max_durability * 10)
	if target.crew == 0:
		session.battle.map.tiles[index] = (session.battle.map.tiles[index] & 0x1f) | 0x80
		CommandRules.clear_target(session.battle, target.id())
		return await session.experience(unit, target.max_durability * 10)
	return await session.experience(unit, 10)
