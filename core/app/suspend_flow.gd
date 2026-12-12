# DEC-PLATFORM-SUSPEND：已批准的现代平台差异，不对应原版存档入口。
class_name SuspendFlow
extends RefCounted


static func write_protect(session: GameSession, resume_point: StringName) -> Error:
	var allowed: bool = (
		(
			session.step_input_kind == &"city"
			and session.phase == GameFlow.Phase.PORT
			and resume_point == &"port"
		)
		or (
			session.step_input_kind == &"sea"
			and session.phase == GameFlow.Phase.SEA
			and resume_point == &"sea"
		)
	)
	# DEC-CITY-SAVE：港内功能菜单（含存读档列表）停着时状态与漫步时相同，同样可写保护档并记站位。
	# RC-142：海上功能菜单同理，状态与航行逐步输入时相同。
	if not allowed and session.manual_save_open and session.ctx != null:
		var manual: StringName = SaveEntryFlow.save_resume(session)
		allowed = (
			(session.phase == GameFlow.Phase.PORT and resume_point == &"port" and manual == &"city")
			or (session.phase == GameFlow.Phase.SEA and resume_point == &"sea" and manual == &"sea")
		)
	if not allowed or session.ctx == null:
		return ERR_UNAVAILABLE
	# DEC-CITY-SAVE：城市漫步挂起同样记录站位，恢复后回到原处（组合根仍传 port）。
	var resume: StringName = resume_point
	if resume == &"port" and SaveEntryFlow.save_resume(session) == &"city":
		resume = &"city"
	var error: Error = SaveEntryFlow.write(session, "suspend", &"suspend", resume)
	if error == OK:
		session.suspend_written = true
	else:
		Diagnostics.warn(&"app.suspend_write_failed", {"error": error})
	return error


## RC-142：当前无法写保护档时，退出会回到的最近一次有效自动档的游戏日期；没有自动档返回 null。
static func rollback_date(session: GameSession) -> GameDate:
	if session.save_store == null:
		return null
	var latest: SaveSlotStatus = SaveStore.latest_auto_of(session.save_store.list_status())
	return latest.info.date if latest != null and latest.info != null else null


static func clear(session: GameSession) -> void:
	if session.save_store != null:
		var error: Error = session.save_store.delete("suspend")
		if error not in [OK, ERR_FILE_NOT_FOUND]:
			Diagnostics.warn(&"app.suspend_delete_failed", {"error": error})
	session.suspend_written = false


static func on_resume(session: GameSession) -> void:
	if session.suspend_written:
		clear(session)


static func offer(session: GameSession) -> FlowResult:
	if session.suspend_checked:
		return FlowResult.make()
	session.suspend_checked = true
	if session.save_store == null:
		return FlowResult.make()
	var suspended: SaveSlotStatus
	# C9：同一轮槽状态同时得出保护档与最新自动槽。
	var statuses: Array[SaveSlotStatus] = session.save_store.list_status()
	var automatic: SaveSlotStatus = SaveStore.latest_auto_of(statuses)
	for status: SaveSlotStatus in statuses:
		if status.slot == "suspend":
			suspended = status
	if suspended == null or not suspended.exists:
		return FlowResult.make()
	if not suspended.valid:
		_discard(session, suspended.reason)
		await session.ctx.ui.show_text(SaveEntryFlow.load_failure(suspended.reason))
		return FlowResult.make()
	if (
		automatic != null
		and automatic.valid
		and suspended.info.saved_at_unix < automatic.info.saved_at_unix
	):
		_discard(session, &"older_than_auto")
		# RC-091（P3）：不再静默丢弃，告诉玩家为什么没有“继续上次的游戏”。
		await session.ctx.ui.show_text(TextRef.ui("save.suspend_older_discarded"))
		return FlowResult.make()
	var ctx: FlowContext = session.ctx
	var owner: GameState = ctx.state
	var answer: Choice = await ctx.ui.confirm(TextRef.ui("save.suspend_continue"))
	if ctx.state != owner:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	if answer.value == 0:
		clear(session)
		return FlowResult.make()
	var loaded: SaveLoadResult = session.save_store.load("suspend")
	if loaded.error != OK or not SaveEntryFlow.adopt_loaded(session, loaded):
		_discard(session, loaded.reason if loaded.error != OK else &"adopt")
		await ctx.ui.show_text(SaveEntryFlow.load_failure(loaded.reason))
		return FlowResult.make()
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED, 1)


static func _discard(session: GameSession, reason: StringName) -> void:
	clear(session)
	Diagnostics.warn(&"app.suspend_discarded", {"reason": reason})
