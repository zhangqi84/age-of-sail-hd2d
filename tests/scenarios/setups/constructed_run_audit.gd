# #137：仅constructed_save入口使用；只读观察，不写活动状态或随机流。
class_name ConstructedRunAudit
extends RefCounted
var session: GameSession
var events: Array[Dictionary] = []
var battle_started: bool = false
var battle_ended: bool = false
var port_autosaved: bool = false
var sea_saved: bool = false
var sea_restored: bool = false
var arrived_after_restore: bool = false
var naval_duel: bool = false
var naval_duel_ended: bool = false
var saved_owner: GameState
var _naval_duel_active: bool = false


func attach(active: GameSession) -> void:
	session = active
	session.events.emitted.connect(observe)


func observe(event: GameEvent) -> void:
	if (
		event.type
		not in [
			&"combat.started",
			&"combat.ended",
			&"combat.duel_started",
			&"combat.duel_ended",
			&"persist.saved",
			&"app.autosaved",
			&"app.phase_changed",
			&"voyage.arrived"
		]
	):
		return
	var port: int = session.ctx.state.world.current_port_id
	events.append(
		{
			"type": event.type,
			"data": event.data.duplicate(true),
			"port": port,
			"phase": session.phase
		}
	)
	match event.type:
		&"combat.started":
			battle_started = true
		&"combat.ended":
			battle_ended = battle_started
		&"combat.duel_started":
			_naval_duel_active = (
				battle_started and not battle_ended and event.data.get("naval", false)
			)
			naval_duel = naval_duel or _naval_duel_active
		&"combat.duel_ended":
			# 海战已结束后的迟到单挑事件不能补齐第二清单的完成顺序。
			if _naval_duel_active and not battle_ended:
				naval_duel_ended = true
			_naval_duel_active = false
		&"app.autosaved":
			var slot: String = event.data.get("slot", "")
			if battle_ended and port >= 0 and SaveStore.AUTO_SLOTS.has(slot):
				port_autosaved = true
		&"persist.saved":
			if (
				port_autosaved
				and port < 0
				and session.phase == GameFlow.Phase.SEA
				and event.data.get("slot") == "slot_01"
			):
				sea_saved = true
				saved_owner = session.ctx.state
		&"app.phase_changed":
			if (
				sea_saved
				and port < 0
				and session.ctx.state != saved_owner
				and event.data.get("phase") == GameFlow.Phase.SEA
			):
				sea_restored = true
		&"voyage.arrived":
			if sea_restored and port >= 0:
				arrived_after_restore = true


func errors(
	restore_verified: bool, require_duel: bool = false, second_duel_only: bool = false
) -> Array[String]:
	var missing: Array[String] = []
	if not battle_ended:
		missing.append("未观察到正常combat.started→combat.ended")
	# #137第二构造清单只证明海战内完整单挑，不代替主清单的保存恢复链。
	if second_duel_only:
		if not naval_duel or not naval_duel_ended:
			missing.append("第二清单未完成海战→naval单挑started→ended→海战结束")
		return missing
	if not port_autosaved:
		missing.append("战斗结束后未观察到港内自动保存")
	if not sea_saved or not sea_restored or not restore_verified:
		missing.append("港内自动保存后未完成海上手存、读取及完整恢复校验")
	if not arrived_after_restore:
		missing.append("读取海上存档后未继续到达港口")
	if require_duel and (not naval_duel or not naval_duel_ended):
		missing.append("未观察到海战中的单挑started→ended完成链")
	return missing
