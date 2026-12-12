# 验收：ACC-M09-VM（#264 本次尝试的卡点证据，不接受旧诊断）
extends RefCounted


static func check(session: GameSession, declared: Dictionary, diagnostic_start: int) -> String:
	var state: GameState = session.ctx.state
	# 无实际尝试时不接受历史诊断；同码历史不能证明本次仍然受阻。
	var fresh: Array[Dictionary] = []
	if declared.has("attempt") and diagnostic_start >= 0:
		fresh.assign(Diagnostics.history().slice(diagnostic_start))
	if declared.has("unwired_native"):
		var command: String = declared["unwired_native"]
		var found: bool = false
		for issue: Dictionary in fresh:
			var data: Dictionary = issue["data"]
			found = (
				found
				or (issue["code"] == &"story.native_unwired" and data.get("command") == command)
			)
		if not found:
			return "未见原生命令 %s 未接线的诊断" % command
	for field: String in ["diagnostic_error", "diagnostic_warning"]:
		if not declared.has(field):
			continue
		var expected: String = declared[field]
		var level: StringName = &"error" if field == "diagnostic_error" else &"warning"
		var seen: bool = false
		for issue: Dictionary in fresh:
			var code: StringName = issue["code"]
			seen = seen or (issue["level"] == level and String(code) == expected)
		if not seen:
			return "未见诊断 %s：%s" % [level, expected]
	if declared.has("fleet_without_ships"):
		var slot: int = declared["fleet_without_ships"]
		for fleet: Fleet in state.fleets:
			if fleet.slot == slot and not fleet.ships.is_empty():
				return "舰队 %d 已有船" % slot
	if declared.has("hero_rank"):
		var fame: HeroFame = _hero_fame(state)
		var rank: int = declared["hero_rank"]
		if fame == null or fame.rank != rank:
			return "主角爵位已不是 %d" % rank
	if declared.has("flags_missing"):
		for index: int in declared["flags_missing"]:
			if state.story.personal_flags[index]:
				return "个人旗标 %d 已被写入" % index
	return ""


static func _hero_fame(state: GameState) -> HeroFame:
	for fame: HeroFame in state.hero_fame:
		if fame.id == state.player.hero_id:
			return fame
	return null
