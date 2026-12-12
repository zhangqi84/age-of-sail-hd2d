# 验收：无（RC-167 读档列表地点：城内存档标成“海上”）
# 存档所在港口取世界状态的当前港口；主角人物记录的 port_id 随舰队一直是 -1，不能拿来判断在不在港。
extends GutTest


func _listed(resume_point: StringName, current_port: int, hero_port: int) -> SaveSlotInfo:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.world.current_port_id = current_port
	state.person(state.player.hero_id).port_id = hero_port
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new())
	var city: Dictionary = {}
	if resume_point == &"city":
		# 与 RCW-0092 存档同形：城内落点。
		city = {
			"port_id": current_port,
			"camera_x": 0,
			"camera_y": 42,
			"relative_x": 17,
			"relative_y": 16,
			"direction": 0,
			"fraction_x": 30,
			"fraction_y": 30,
		}
	var saved: SaveData = SaveData.capture(state, 100, &"manual", resume_point, {}, city)
	assert_eq(store.save("slot_10", saved), OK)
	return store.list()[0]


func test_city_save_lists_current_port() -> void:
	assert_eq(_listed(&"city", 1, -1).port_id, 1, "城内存档：主角人物记录 -1 也按当前港口标")


func test_port_menu_save_lists_current_port() -> void:
	assert_eq(_listed(&"port", 1, -1).port_id, 1)


func test_sea_save_stays_at_sea() -> void:
	assert_eq(_listed(&"sea", 1, -1).port_id, -1, "海上存档仍标海上")


func test_old_save_without_current_port_falls_back_to_hero() -> void:
	assert_eq(_listed(&"port", -1, 3).port_id, 3)
