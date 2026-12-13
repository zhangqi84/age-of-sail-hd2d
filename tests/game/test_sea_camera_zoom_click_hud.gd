# 需求：REQ-M13-PRESENT   验收：无（航海体验整体改进与独立测试回归用例）
# 镜头居中解耦 scroll_range、滚轮缩放 0.7×–2.2× 与复位、全屏远距点击与跨段标、远港名牌与舰队栏紧缩折叠。
extends GutTest


func before_each() -> void:
	Hd2dSeaZoom.reset_remembered()
	HdFleetBar.reset_collapsed()


func after_each() -> void:
	Hd2dSeaZoom.reset_remembered()
	HdFleetBar.reset_collapsed()


func test_sea_camera_stays_centered_on_flagship_regardless_of_origin_offset() -> void:
	var follow: Hd2dSeaCameraFollow = Hd2dSeaCameraFollow.new()
	assert_true(follow.centered, "默认启用旗舰持续居中")
	follow.aim(Vector2i(100, 100), Vector2i(111, 118), 1.0)
	assert_eq(follow.goal, Vector3.ZERO, "即使逻辑视窗偏 7 格，表现镜头偏移仍为零")
	assert_eq(follow.offset, Vector3.ZERO)
	assert_false(follow.step(0.016, 0.2, 1.0))


func test_sea_zoom_clamps_smooths_and_links_render_subsystems() -> void:
	var view: Hd2dSeaView = Hd2dSeaView.new()
	add_child_autofree(view)
	await get_tree().process_frame
	var base_cells: float = view.zoom.base_view_cells
	var base_dist: float = view.stage.rig.distance
	view.zoom.zoom_by(10.0)
	assert_almost_eq(view.zoom.target, Hd2dSeaZoom.MAX_SCALE, 0.001, "拉远封顶 2.2×")
	view.zoom.step(view, 0.0)
	assert_almost_eq(view._view_cells, base_cells * Hd2dSeaZoom.MAX_SCALE, 0.01)
	assert_gt(view.stage.rig.distance, base_dist * 2.0, "拉远同步增加镜头距离")
	assert_gt(view.stage.sun.directional_shadow_max_distance, view.stage.rig.distance, "阳光阴影距离同步拉长")
	view.zoom.zoom_by(0.1)
	assert_almost_eq(view.zoom.target, Hd2dSeaZoom.MIN_SCALE, 0.001, "拉近封底 0.7×")
	view.zoom.step(view, 0.0)
	assert_almost_eq(view._view_cells, base_cells * Hd2dSeaZoom.MIN_SCALE, 0.01)
	assert_lt(view.stage.rig.distance, base_dist, "拉近同步缩短镜头距离")
	view.zoom.reset(true)
	view.zoom.apply(view)
	assert_almost_eq(view.zoom.scale, Hd2dSeaZoom.DEFAULT_SCALE, 0.001, "一键复位 1.0×")


func test_map_pick_spec_world_cell_roundtrip_and_pick_bounds_expand_with_zoom() -> void:
	var choice: Choice = Choice.answer(0)
	choice.text = MapPickSpec.encode_world_cell(Vector2i(512, 304))
	assert_eq(MapPickSpec.world_cell(choice), Vector2i(512, 304))
	assert_eq(MapPickSpec.world_cell(Choice.answer(0)), Vector2i(-1, -1))
	var view: Hd2dSeaView = Hd2dSeaView.new()
	add_child_autofree(view)
	await get_tree().process_frame
	view._position = Vector2i(300, 200)
	view.origin = Vector2i(289, 189)
	var default_bounds: Rect2i = Hd2dSeaClick.pick_bounds(view)
	view.zoom.set_scale(Hd2dSeaZoom.MAX_SCALE, true)
	view.zoom.apply(view)
	var zoomed_bounds: Rect2i = Hd2dSeaClick.pick_bounds(view)
	assert_gt(zoomed_bounds.size.x, default_bounds.size.x, "拉远后拾取包围盒随之扩大")
	assert_true(zoomed_bounds.has_point(Vector2i(335, 225)), "覆盖 23×23 选框外远点")


func test_current_destination_includes_cross_seam_target() -> void:
	var view: Hd2dSeaView = Hd2dSeaView.new()
	add_child_autofree(view)
	await get_tree().process_frame
	view._position = Vector2i(718, 300)
	view.seam.target = Vector2i(730, 300)
	assert_eq(Hd2dSeaClick.current_destination(view), Vector2i(730, 300), "跨段点击显示目的地标")


func test_port_labels_show_hovered_distant_port_only() -> void:
	var ports: Array[Dictionary] = [
		{"id": 1, "cell": Vector2i(100, 100)},
		{"id": 2, "cell": Vector2i(130, 100)},
	]
	var normal: Array[int] = Hd2dSeaPortLabels.choose(
		ports, Vector2i(90, 90), 24, Vector2i(101, 100), 2160, -1, false, 4, 8.0, 9.5, {}, false, -1
	)
	assert_eq(normal, [1] as Array[int], "默认只显示 8 格内近港")
	var hovered: Array[int] = Hd2dSeaPortLabels.choose(
		ports, Vector2i(90, 90), 24, Vector2i(101, 100), 2160, -1, false, 4, 8.0, 9.5, {}, false, 2
	)
	assert_true(hovered.has(2), "悬停远处港口徽标时临时浮现该港名牌")


func test_fleet_bar_compact_size_and_collapse_toggle() -> void:
	var saved_size: Vector2i = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	var bar: HdFleetBar = HdFleetBar.new()
	add_child_autofree(bar)
	bar.fit(1.0)
	bar.position = Vector2(20, 20)
	bar.size = bar.design_size()
	bar.show_ship(null, "圣克鲁斯号", [Vector2i(80, 80), Vector2i(60, 80)], ["耐久", "水手"])
	await wait_process_frames(2)
	var expanded_area: float = HdFleetBar.WIDTH * HdFleetBar.HEIGHT
	assert_lt(expanded_area, 636.0 * 236.0 * 0.55, "紧缩版面积缩小超过 45%")
	assert_false(bar.collapsed)
	var events: Array[bool] = []
	bar.collapse_changed.connect(func(c: bool) -> void: events.append(c))
	await RealInput.press(self, bar.toggle_button)
	assert_true(bar.collapsed, "点击折叠钮收起为极简条")
	assert_eq(events, [true] as Array[bool])
	assert_eq(bar.design_size(), Vector2(HdFleetBar.MINI_WIDTH, HdFleetBar.MINI_HEIGHT))
	bar.size = bar.design_size()
	await wait_process_frames(2)
	assert_true(bar.chart_button.is_visible_in_tree(), "折叠态保留海图钮")
	await RealInput.press(self, bar.toggle_button)
	assert_false(bar.collapsed, "再点展开恢复紧缩版")
	assert_eq(bar.design_size(), Vector2(HdFleetBar.WIDTH, HdFleetBar.HEIGHT))
	get_tree().root.size = saved_size


func test_collapsed_mini_summary_never_truncates_across_nine_scales() -> void:
	var saved_size: Vector2i = get_window().size
	var sizes: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]
	var art: ArtResolver = ArtResolver.new()
	for window: Vector2i in sizes:
		get_window().size = window
		await get_tree().process_frame
		var viewport: Vector2 = get_viewport().get_visible_rect().size
		for percent: int in [100, 125, 150]:
			UiScale.configure(1.0, percent, viewport)
			HdFleetBar.reset_collapsed()
			var hud: GameHud = GameHud.new()
			add_child_autofree(hud)
			hud.set_skin(Theme.new(), art)
			hud.set_labels(["情报", "人事", "指令", "航海"] as Array[String], true)
			hud.set_phase(GameFlow.Phase.SEA)
			hud.fleet_bar.set_chart_caption("海图")
			hud.fleet_bar.set_collapsed(true)
			for pair: Vector2i in [Vector2i(100, 100), Vector2i(1000, 1000)]:
				hud.show_fleet(
					null, "圣克鲁斯号", [pair, pair] as Array[Vector2i], ["耐久", "水手"] as Array[String]
				)
				await wait_process_frames(2)
				assert_false(
					TextFit.overflows(hud.fleet_bar._mini_summary),
					"%dx%d %d%% %s 折叠摘要不截尾" % [window.x, window.y, percent, pair]
				)
			hud.queue_free()
			await get_tree().process_frame
	get_window().size = saved_size
	UiScale.configure(1.0, 100, Vector2(saved_size))


func test_expanded_fleet_bar_and_dual_tags_clear_info_panel_across_nine_scales() -> void:
	var saved_size: Vector2i = get_window().size
	var saved_layout: Array = [
		HdMenuLayout.art,
		HdMenuLayout.anchor,
		HdMenuLayout.bottom_align,
		HdMenuLayout.hide_back,
		HdMenuLayout.row_height,
	]
	var art: ArtResolver = ArtResolver.new()
	HdMenuLayout.art = art
	HdMenuLayout.anchor = Rect2(222, 176, 336, 652)
	HdMenuLayout.bottom_align = false
	HdMenuLayout.hide_back = true
	HdMenuLayout.row_height = 56.0
	var sizes: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]
	var text_service: TextService = TextService.load_from("res://content/text")
	for window: Vector2i in sizes:
		get_window().size = window
		await get_tree().process_frame
		var viewport: Vector2 = get_viewport().get_visible_rect().size
		for percent: int in [100, 125, 150]:
			UiScale.configure(1.0, percent, viewport)
			HdFleetBar.reset_collapsed()
			var hud: GameHud = GameHud.new()
			add_child_autofree(hud)
			hud.set_skin(Theme.new(), art)
			hud.set_labels(["情报", "人事", "指令", "航海"] as Array[String], true)
			hud.set_phase(GameFlow.Phase.SEA)
			hud.fleet_bar.set_chart_caption("海图")
			hud.show_fleet(
				null,
				"圣克鲁斯号",
				[Vector2i(80, 80), Vector2i(60, 80)] as Array[Vector2i],
				["耐久", "水手"] as Array[String]
			)
			hud.fleet_bar.set_tags([["暴风雨", true, &"paper_alert", "status.wind"], ["停船", false]])
			await wait_process_frames(2)
			var host: GameUi = GameUi.new()
			host.text_service = text_service
			add_child_autofree(host)
			var theme: Theme = Theme.new()
			theme.default_font = FontResolver.new().resolve(text_service.locale())
			theme.default_font_size = UiScale.font_size(24)
			UiSkin.apply(theme, art)
			host._root.theme = theme
			UiSkin.prepare_root(host._root)
			var options: Array[MenuOption] = []
			for i: int in 11:
				options.append(MenuOption.make(i, TextRef.ui("common.yes")))
			var waiter: Callable = func() -> void:
				await host.choose(MenuSpec.make(&"fleet.information", options))
			waiter.call()
			await wait_process_frames(4)
			var panel_rect: Rect2 = host._panel.get_global_rect()
			var bar_rect: Rect2 = hud.fleet_bar.get_global_rect()
			var tags_rect: Rect2 = hud.fleet_bar.tags.get_global_rect()
			var tag: String = "%dx%d %d%%" % [window.x, window.y, percent]
			assert_false(panel_rect.intersects(bar_rect), "%s：情报面板不压舰队栏" % tag)
			if hud.fleet_bar.tags.visible:
				assert_false(panel_rect.intersects(tags_rect), "%s：情报面板不压双状态纸签" % tag)
			host.release_for_quit()
			hud.queue_free()
			await wait_process_frames(2)
	HdMenuLayout.art = saved_layout[0]
	HdMenuLayout.anchor = saved_layout[1]
	HdMenuLayout.bottom_align = saved_layout[2]
	HdMenuLayout.hide_back = saved_layout[3]
	HdMenuLayout.row_height = saved_layout[4]
	get_window().size = saved_size
	UiScale.configure(1.0, 100, Vector2(saved_size))


func test_terrain_is_ready_at_requires_atlantic_seam_partner_at_max_zoom() -> void:
	var terrain: Hd2dSeaTerrain = Hd2dSeaTerrain.new()
	add_child_autofree(terrain)
	terrain.source = null
	terrain.view_half_width = 38.9
	var col0: Hd2dSeaChunk = Hd2dSeaChunk.new()
	col0.chunk = Vector2i(0, 2)
	col0.core = Rect2(0, 270, 240, 135)
	col0.rect = Rect2(0, 230, 280, 215)
	col0.visible = true
	terrain.add_child(col0)
	terrain._chunks[Vector2i(0, 2)] = {"state": "ready", "node": col0}
	terrain._cur = Vector2i(0, 2)
	for x: int in [24, 30, 35]:
		assert_false(terrain.is_ready_at(Vector2i(x, 330)), "2.2x 拉远在 x=%d 缺少第 8 列接缝伙伴时不能提前揭幕" % x)
	var col8: Hd2dSeaChunk = Hd2dSeaChunk.new()
	col8.chunk = Vector2i(8, 2)
	col8.core = Rect2(-240, 270, 240, 135)
	col8.rect = Rect2(-280, 230, 280, 215)
	col8.visible = true
	terrain.add_child(col8)
	terrain._chunks[Vector2i(8, 2)] = {"state": "ready", "node": col8}
	for x: int in [24, 30, 35]:
		assert_true(terrain.is_ready_at(Vector2i(x, 330)), "第 8 列接缝伙伴可见后 x=%d 正常放行揭幕" % x)


func test_distant_port_hover_keeps_plate_corridor_and_clears_on_zoom_out() -> void:
	var saved_size: Vector2i = get_window().size
	get_window().size = Vector2i(1920, 1080)
	await get_tree().process_frame
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var ports: Array = data._tables["ports"]
	for row: Dictionary in ports:
		row["world_x"] = -1
		row["world_y"] = -1
	ports[0]["world_x"] = 120
	ports[0]["world_y"] = 358
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var player: Fleet = session.ctx.state.player_fleet()
	player.world_x = 140
	player.world_y = 358
	var world: WorldService = session.ctx.services.world
	world.sea_origin = Vector2i(129, 347)
	session.ctx.state.port_locations[0].known = true
	var stage: Node3D = preload("res://game/scenes/hd2d/sea.tscn").instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.resolver = ArtResolver.new()
	view.port_labels.resolver = view.resolver
	view.configure(session, null, 1000.0)
	view.idle_steps = false
	view.enter(session.ctx.state)
	view.port_labels.fade_seconds = 0.0
	view.zoom.set_scale(Hd2dSeaZoom.MAX_SCALE, true)
	view.zoom.apply(view)
	await wait_process_frames(2)
	var badge_world: Vector3 = Vector3(120.5, 0.4, 358.5) * view.cell_size
	var badge_pos: Vector2 = view.stage.camera().unproject_position(badge_world)
	assert_eq(Hd2dSeaClick.hovered_port_id(view, badge_pos), 0, "2.2x 悬停远港徽标命中该港")
	view.port_labels.hovered_port_id = 0
	view._update_port_labels()
	view.port_labels.place(view.stage.camera())
	var plate: Control = view.port_labels.plates[0]
	var plate_center: Vector2 = plate.position + plate.size * 0.5
	var plate_top: Vector2 = Vector2(plate_center.x, plate.position.y + 2.0)
	assert_gt(plate_top.distance_to(badge_pos), 36.0, "名牌上沿与徽标相距超过 36 px（复现前提）")
	assert_eq(Hd2dSeaClick.hovered_port_id(view, plate_center), 0, "鼠标移上远港名牌中心时保持悬停不消失")
	assert_eq(Hd2dSeaClick.hovered_port_id(view, plate_top), 0, "鼠标移上名牌上沿（超 36 px）仍保持悬停")
	view.zoom.set_scale(Hd2dSeaZoom.MIN_SCALE, true)
	view.zoom.apply(view)
	view.port_labels.place(view.stage.camera())
	assert_eq(Hd2dSeaClick.hovered_port_id(view, badge_pos), -1, "拉近到 0.7x 令远港离屏后清除悬停")
	var hover_changed: bool = view.port_labels.sync_hover(view)
	assert_true(hover_changed, "缩放变化后 sync_hover 立即重算而非沿用旧缓存")
	assert_eq(view.port_labels.hovered_port_id, -1, "sync_hover 同步清零离屏旧港号")
	view.leave()
	get_window().size = saved_size
	UiScale.configure(1.0, 100, Vector2(saved_size))


func test_quick_ring_same_frame_open_close_has_no_focus_error() -> void:
	var ring: HdQuickRing = HdQuickRing.new()
	add_child_autofree(ring)
	ring.open(
		1,
		Vector2(400, 300),
		[["侦察", ""], ["交涉", ""], ["战斗", ""]],
		ArtResolver.new(),
		1.0,
		Rect2(0, 0, 1280, 720)
	)
	ring.close()
	await wait_process_frames(2)
	assert_false(ring.visible, "同帧开关快捷环无焦点树外报错")
