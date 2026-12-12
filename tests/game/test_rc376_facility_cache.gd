# 需求：REQ-M13-PRESENT   验收：无（RC-376 长时间运行内存增长）
# 设施背景每张约 8 MB，原来看过的一直留在界面解析器里；离港（换舞台）后放掉，再进港重新载入。
extends UiWalkTest


func test_leaving_port_drops_facility_backgrounds() -> void:
	if not ready_to_walk():
		return
	var economy: EconomyService = session.ctx.services.economy
	session.ctx.state.world.current_port_id = 0
	main.presentation.present_facility(economy.begin_facility(&"market", 0))
	assert_gt(_held(), 0, "进设施时背景在缓存里")
	economy.end_facility()
	main.presentation.present_facility(null)
	assert_gt(_held(), 0, "还在港内，留着，再进同一处不重读")
	var port: PortDef = data.port(0)
	var fleet: Fleet = session.ctx.state.player_fleet()
	fleet.world_x = port.world_x
	fleet.world_y = port.world_y
	session.ctx.state.world.current_port_id = -1
	main.switch_stage(GameFlow.Phase.SEA)
	assert_eq(_held(), 0, "离港后放掉")
	session.ctx.state.world.current_port_id = 0
	main.presentation.present_facility(economy.begin_facility(&"market", 0))
	assert_gt(_held(), 0, "再进重新载入")
	economy.end_facility()


func _held() -> int:
	var count: int = 0
	for key: String in main.presentation.resolver._cache:
		if key.contains("/facilities/"):
			count += 1
	return count
