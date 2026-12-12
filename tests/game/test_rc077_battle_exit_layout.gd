# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-077（RCW-0028，P0）：RC1 Windows 发布版海战中进程崩溃（0xc0000005，Control::get_global_rect 的 this 为空）。
# 崩溃转储还原：海战面板已被清掉（阶段切换时 CombatViewHost.clear 立即释放 battle_hud）而偏好齿轮仍记着“海战中”，
# 同帧 attach_view → _layout_preferences 去取海战面板顶栏的屏幕区域。调试版报“对 Nil 取 top_bar”，发布版不判空直接访问冲突。
# 这里按真实顺序走一遍：齿轮处在海战态 → 阶段切换清掉海战视图 → 切回海上排版，全程不得有脚本错误。
extends UiWalkTest


func test_layout_after_battle_hud_cleared_has_no_null_access() -> void:
	if not ready_to_walk():
		return
	var gear: PreferenceGear = main.presentation.preference_gear
	assert_not_null(gear, "HD 皮肤下有偏好齿轮")
	if gear == null:
		return
	gear.battle = true
	var changed: GameEvent = GameEvent.new()
	changed.type = &"app.phase_changed"
	changed.data = {"phase": GameFlow.Phase.SEA}
	main.combat_host.on_event(changed)
	assert_false(is_instance_valid(main.combat_host.battle_hud), "阶段切换已清掉海战面板")
	main.session.ctx.state.world.current_port_id = -1
	main.switch_stage(GameFlow.Phase.SEA)
	for frame: int in 4:
		await get_tree().process_frame
	assert_false(gear.battle, "下一帧跟上：齿轮退出海战态")
