# K13 AP-2：唯一阶段切换者；中文88回标题与80退出分离。
class_name GameFlow
extends RefCounted
enum Phase { TITLE, NEW_GAME, PORT, SEA, ENDING, QUIT }


static func run(session: GameSession) -> FlowResult:
	if session.ctx == null and not session.reset_title():
		Diagnostics.error(&"app.title_reset_failed")
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	# 中文1C3B0/1C3B2开始菜单请求；不会由结局视图猜选曲。
	session.ctx.events.emit(&"audio.music", {"track": 3})
	change(session, Phase.TITLE)
	var ending_result: FlowResult
	while session.phase != Phase.QUIT:
		var result: FlowResult
		match session.phase:
			Phase.TITLE:
				result = await SuspendFlow.offer(session)
				if session.phase == Phase.QUIT:
					return FlowResult.make(FlowResult.Kind.OK, 0x80)
				if result.kind != FlowResult.Kind.LOAD_REQUESTED:
					result = await TitleFlow.run(session, SaveEntryFlow.run)
			Phase.NEW_GAME:
				SuspendFlow.clear(session)
				result = await NewGameFlow.run(session)
			Phase.PORT:
				result = await PortFlow.run(session)
			Phase.SEA:
				result = await SeaPhaseFlow.run(session)
			Phase.ENDING:
				result = await EndingFlow.run(session, ending_result)
			_:
				if not _recover_title(session, &"app.phase_invalid", {"phase": session.phase}):
					return FlowResult.make(FlowResult.Kind.CANCELLED)
				continue
		# 平台关闭仅展开旧等待链；不得采用旧返回值重启阶段或清除保护档。
		if session.phase == Phase.QUIT:
			return FlowResult.make(FlowResult.Kind.OK, 0x80)
		if result == null:
			if not _recover_title(session, &"app.phase_missing_result", {"phase": session.phase}):
				return FlowResult.make(FlowResult.Kind.CANCELLED)
			continue
		if result.kind == FlowResult.Kind.LOAD_REQUESTED:
			# C1：退休存档是年结中途快照，读回只重放生涯画面再回标题，不继续游戏。
			var replay: FlowResult = EndingFlow.replay_trigger(session.ending_resume)
			session.ending_resume = {}
			if replay != null:
				ending_result = replay
				change(session, Phase.ENDING)
			else:
				change(session, Phase.SEA if session.resume_point == &"sea" else Phase.PORT)
		elif result.kind == FlowResult.Kind.RETURN_TO_TITLE:
			if not session.reset_title():
				Diagnostics.error(&"app.title_reset_failed")
				return FlowResult.make(FlowResult.Kind.CANCELLED)
			session.ctx.events.emit(&"audio.music", {"track": 3})
			change(session, Phase.TITLE)
		elif result.kind == FlowResult.Kind.GAME_OVER:
			ending_result = result
			change(session, Phase.ENDING)
		elif session.phase == Phase.NEW_GAME and result.kind == FlowResult.Kind.OK:
			if result.value != 0:
				session.events.emit(&"app.game_started", {"hero": session.ctx.state.player.hero_id})
				change(session, Phase.PORT)
			else:
				change(session, Phase.TITLE)
		elif result.data.has("phase"):
			match result.data["phase"]:
				"new_game":
					change(session, Phase.NEW_GAME)
				"quit":
					change(session, Phase.QUIT)
				"port":
					change(session, Phase.PORT)
				"sea":
					change(session, Phase.SEA)
				_:
					if not _recover_title(
						session,
						&"app.phase_unknown_target",
						{"phase": session.phase, "target": result.data["phase"]}
					):
						return FlowResult.make(FlowResult.Kind.CANCELLED)
		else:
			# 不重跑可能立即失败或已部分结算的阶段，也不静默结束主循环。
			if not _recover_title(
				session,
				&"app.phase_unhandled_result",
				{"phase": session.phase, "kind": result.kind, "value": result.value}
			):
				return FlowResult.make(FlowResult.Kind.CANCELLED)
	return FlowResult.make(FlowResult.Kind.OK, 0x80)


static func _recover_title(session: GameSession, code: StringName, detail: Dictionary) -> bool:
	Diagnostics.error(code, detail)
	if not session.reset_title():
		Diagnostics.error(&"app.title_reset_failed")
		return false
	session.ctx.events.emit(&"audio.music", {"track": 3})
	change(session, Phase.TITLE)
	return true


static func change(session: GameSession, phase: Phase) -> void:
	session.phase = phase
	session.set_step_input(&"")
	session.events.emit(&"app.phase_changed", {"phase": phase})
