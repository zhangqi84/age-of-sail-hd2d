# 需求：REQ-M13-PRESENT   验收：无（RC-369 进海冻结）
# 首次进海搭舞台要冻结约半秒：切舞台之前先挂现有的“读取中”底板，旗舰处区块载好、管线编完再收。
extends UiWalkTest


func test_sea_entry_shows_loading_before_stage_then_hides() -> void:
	if not ready_to_walk():
		return
	main._curtain.hide()
	main.presentation.loading.hide()
	var port: PortDef = data.port(0)
	var fleet: Fleet = session.ctx.state.player_fleet()
	fleet.world_x = port.world_x
	fleet.world_y = port.world_y
	session.ctx.state.world.current_port_id = -1
	session.ctx.events.emit(&"app.phase_changed", {"phase": GameFlow.Phase.SEA})
	assert_true(main._curtain.visible, "进海当帧底板已挂上")
	assert_true(main.presentation.loading.visible)
	assert_eq(
		main.presentation.loading.text, main.ui.label(TextRef.ui("startup.loading")), "样式用现有的"
	)
	var view: Hd2dSeaView = main.interaction.sea_view as Hd2dSeaView
	assert_not_null(view)
	for frame: int in GameMain.LOADING_FRAME_CAP:
		await get_tree().process_frame
		if not main.presentation.loading.visible:
			break
	assert_false(main._curtain.visible, "舞台就绪后收起")
	assert_false(main.presentation.loading.visible)
	assert_false(view.is_building(), "收起时海面载入遮罩已揭")


func test_is_building_follows_cover() -> void:
	var view: Hd2dSeaView = Hd2dSeaView.new()
	autofree(view)
	assert_false(view.is_building(), "没进海不算")
	view.cover = Hd2dSeaLoadingCover.new()
	view._active = true
	assert_false(view.is_building())
	view.cover.visible = true
	assert_true(view.is_building())
	view._covered = true
	assert_false(view.is_building(), "叠层整屏盖着时不算")
	view.cover.free()
	view.cover = null


func test_curtain_fills_its_parent() -> void:
	var host: Control = Control.new()
	host.size = Vector2(1280, 720)
	add_child_autofree(host)
	var curtain: LoadingCurtain = LoadingCurtain.new()
	host.add_child(curtain)
	assert_false(curtain.visible)
	curtain.cover()
	assert_true(curtain.visible)
	assert_eq(curtain.size, Vector2(1280, 720), "底板铺满，当帧提交的矩形就是整屏")
	assert_eq(curtain.color.a, 1.0)


## 当帧提交只换画面内容，不动排版；下一帧控件照常重画。
func test_loading_card_shows_immediately() -> void:
	var card: LoadingCard = LoadingCard.new()
	add_child_autofree(card)
	card.text = "正在载入……"
	card.set_art(ArtResolver.new())
	card.place(Rect2(0, 0, 1280, 720))
	card.hide()
	var before: Rect2 = card.get_rect()
	card.show_now()
	assert_true(card.visible)
	assert_eq(card.get_rect(), before)
	await wait_process_frames(2)
	assert_eq(card.get_rect(), before)


## 进海挂底板不等帧：事件发出后视图当场就位，海上时间与停靠状态一步没动。
func test_sea_entry_keeps_timing() -> void:
	if not ready_to_walk():
		return
	var port: PortDef = data.port(0)
	var fleet: Fleet = session.ctx.state.player_fleet()
	fleet.world_x = port.world_x
	fleet.world_y = port.world_y
	session.ctx.state.world.current_port_id = -1
	var before: Dictionary = session.ctx.state.calendar.to_dict()
	var frame: int = Engine.get_process_frames()
	session.ctx.events.emit(&"app.phase_changed", {"phase": GameFlow.Phase.SEA})
	assert_eq(Engine.get_process_frames(), frame, "没有多等一帧")
	assert_not_null(main.interaction.sea_view, "视图当场就位")
	for step: int in 10:
		await get_tree().process_frame
	assert_eq(session.ctx.state.calendar.to_dict(), before, "挂底板期间海上时间不推进")


## 冻结期间补画：底板挂着且隔够间隔才画，画完 3D 开关还原，不挂底板时什么也不做。
func test_pulse_turns_needle_only_while_active() -> void:
	var card: LoadingCard = LoadingCard.new()
	add_child_autofree(card)
	LoadingPulse.stop()
	var none: int = LoadingPulse.frames
	LoadingPulse.beat()
	assert_eq(LoadingPulse.frames, none, "没挂底板不画")
	LoadingPulse.start(card)
	assert_eq(LoadingPulse.frames, 1, "挂上当帧就画")
	LoadingPulse.beat()
	assert_eq(LoadingPulse.frames, 1, "没隔够不画")
	var before: float = card.needle.rotation
	OS.delay_msec(LoadingPulse.INTERVAL_MS + 5)
	LoadingPulse.beat()
	assert_eq(LoadingPulse.frames, 2)
	assert_ne(card.needle.rotation, before, "指针转了")
	assert_false(card.get_viewport().disable_3d, "3D 开关还原")
	LoadingPulse.stop()
	assert_false(LoadingPulse.active())


func test_sea_entry_draws_several_frames_and_stops() -> void:
	if not ready_to_walk():
		return
	main._curtain.hide()
	main.presentation.loading.hide()
	var port: PortDef = data.port(0)
	var fleet: Fleet = session.ctx.state.player_fleet()
	fleet.world_x = port.world_x
	fleet.world_y = port.world_y
	session.ctx.state.world.current_port_id = -1
	session.ctx.events.emit(&"app.phase_changed", {"phase": GameFlow.Phase.SEA})
	assert_gt(LoadingPulse.frames, 2, "搭舞台期间补画了几帧")
	assert_false(LoadingPulse.active(), "搭完就停")
