# 验收：无（L2 落点规则 B，用户 10-26 选定）
# 设施里数量输入时刚才的菜单留在原位（快照），数量面板紧贴其右侧、顶边对齐；换别的输入时快照撤掉。
extends GutTest

var _size: Vector2i


func before_each() -> void:
	_size = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)


func after_each() -> void:
	get_tree().root.size = _size


func test_number_panel_sits_right_of_menu_snapshot() -> void:
	var host: GameUi = GameUi.new()
	host.text_service = TextService.new()
	add_child_autofree(host)
	var ghost: TextureRect = TextureRect.new()
	ghost.name = HdNumberGhost.NAME
	ghost.position = Vector2(24, 192)
	ghost.size = Vector2(552, 480)
	host.facility_view.add_child(ghost)
	host._panel.size = Vector2(400, 300)
	var placed: Vector2 = HdNumberGhost.beside(host, Vector2(24, 192))
	assert_gt(placed.x, ghost.position.x + ghost.size.x, "贴在菜单快照右侧")
	assert_eq(placed.y, ghost.position.y, "顶边对齐")
	HdNumberGhost.keep_for(host, &"number")
	assert_not_null(host.facility_view.get_node_or_null(HdNumberGhost.NAME), "台词后接数量输入时留着")
	HdNumberGhost.keep_for(host, &"confirm")
	assert_not_null(host.facility_view.get_node_or_null(HdNumberGhost.NAME), "交易所价格确认期间留着")
	HdNumberGhost.capture(host)
	assert_not_null(host.facility_view.get_node_or_null(HdNumberGhost.NAME), "确认框作答不清掉快照")
	HdNumberGhost.keep_for(host, &"menu")
	await get_tree().process_frame
	assert_null(host.facility_view.get_node_or_null(HdNumberGhost.NAME), "换别的输入时撤掉快照")


func test_without_snapshot_position_unchanged() -> void:
	var host: GameUi = GameUi.new()
	host.text_service = TextService.new()
	add_child_autofree(host)
	assert_eq(HdNumberGhost.beside(host, Vector2(10, 20)), Vector2(10, 20))


func test_hiding_facility_drops_snapshot_without_engine_error() -> void:
	# RC-375：旅馆“小憩”在子菜单选时刻后直接离店，快照还在时设施收起；引擎正在发显隐通知，不能同步移子节点。
	var host: GameUi = GameUi.new()
	host.text_service = TextService.new()
	add_child_autofree(host)
	host.facility_view.show()
	for root_like: bool in [false, true]:
		host.facility_view.show()
		var ghost: TextureRect = TextureRect.new()
		ghost.name = HdNumberGhost.NAME
		ghost.set_meta(&"root_like", root_like)
		host.facility_view.add_child(ghost)
		HdNumberGhost._follow_facility(host, ghost)
		assert_true(ghost.is_visible_in_tree(), "前提：设施开着时快照可见")
		host.facility_view.hide()
		assert_null(host.facility_view.get_node_or_null(HdNumberGhost.NAME), "收起即撤掉")
		await get_tree().process_frame
		await get_tree().process_frame
		assert_false(is_instance_valid(ghost), "快照已释放")
