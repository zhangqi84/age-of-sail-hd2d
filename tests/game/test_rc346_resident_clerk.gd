# 验收：无（RC-346：里斯本学者宅的居民本人就是执事麦克，店员立绘与像章取他的专用图，前后同一张脸；RC-396：没有专用图的居民开口时像章用通用店员的脸）
extends GutTest


func test_table_maps_resident_portrait_to_dedicated_clerk() -> void:
	var desc: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var table: Dictionary = desc.read("resident_clerks.json")
	assert_eq(Hd2dDescSchema.check_resident_clerks(table), [] as Array[String], "表结构合法")
	assert_eq(desc.resident_clerk("original:portrait:6"), &"modern:clerk:scholar:0:lisbon")
	assert_eq(desc.resident_clerk("original:portrait:7"), &"", "没登记的居民照旧用通用店员图")
	assert_eq(desc.resident_clerk(""), &"")


func test_schema_rejects_wrong_keys() -> void:
	var bad: Dictionary = {"schema": 1, "residents": {"modern:clerk:x": "original:portrait:1"}}
	assert_false(Hd2dDescSchema.check_resident_clerks(bad).is_empty())
	assert_false(Hd2dDescSchema.check_resident_clerks({"schema": 1}).is_empty())


func test_resident_portrait_is_this_ports_notable() -> void:
	var state: GameState = GameState.new()
	var resident: Notable = Notable.new()
	resident.id = 0
	resident.port_id = 0
	resident.portrait_id = 6
	state.notables.append(resident)
	assert_eq(PortraitIds.resident_portrait(state, 0), &"original:portrait:6")
	assert_eq(PortraitIds.resident_portrait(state, 5), &"", "这一港没有居民")


func test_without_dedicated_art_clerk_stays_generic() -> void:
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	var art: ArtResolver = ArtResolver.new()
	view.resident_portrait = &"original:portrait:7"
	view.open_facility(art, &"scholar", 0, "里斯本", "学者", "", 0, &"lisbon")
	var generic: StringName = view.clerk_id
	assert_eq(view.medallion_portrait(), generic, "没登记：像章仍取通用店员的脸")
	view.resident_portrait = &"original:portrait:6"
	view.open_facility(art, &"scholar", 0, "里斯本", "学者", "", 0, &"lisbon")
	if FacilityView.indexed(art, &"modern:clerk:scholar:0:lisbon"):
		assert_eq(view.clerk_id, &"modern:clerk:scholar:0:lisbon", "专用图入库：立绘换成居民本人")
		assert_eq(view.medallion_portrait(), &"original:portrait:6", "进门像章也是他的脸")
		# 专用图是 512 方胸像：下沿压出屏幕底边，对白框下的缝里不露截断边。
		var bottom: float = view.get_viewport_rect().size.y
		var lowest: float = bottom - view.clerk.size.y * (1.0 - FacilityView.BUST_BLEED)
		assert_gte(view.clerk.position.y, lowest - 0.5, "胸像下沿压出屏幕底边")
	else:
		assert_eq(view.clerk_id, generic, "专用图没入库：照旧用通用店员图")


## RC-396：威尼斯制图师韦拉扎诺没有专用店员图，开口时像章也用通用店员的脸（与大立绘一致），
## 对白结束退回店员时不换脸；登记在 keep_own_face 的墨卡托照旧用本人脸。
func test_rc396_resident_without_art_speaks_with_clerk_face() -> void:
	var desc: Hd2dSceneDesc = Hd2dSceneDesc.new()
	assert_true(desc.resident_keeps_face("original:portrait:15"), "墨卡托登记为保留本人脸")
	assert_false(desc.resident_keeps_face("original:portrait:11"))
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	var art: ArtResolver = ArtResolver.new()
	view.resident_portrait = &"original:portrait:11"
	view.open_facility(art, &"scholar", 0, "威尼斯", "学者", "", 0, &"venezia")
	var generic: StringName = view.clerk_id
	assert_ne(generic, &"", "通用学者店员图")
	view.set_dialog_speaker(true, "韦拉扎诺", &"original:portrait:11")
	assert_eq(view.medallion_portrait(), generic, "他开口时像章是通用店员的脸")
	view.set_dialog_speaker(false, "")
	assert_eq(view.medallion_portrait(), generic, "对白结束前后同一张脸")
	view.set_dialog_speaker(true, "主角", &"original:portrait:1")
	assert_eq(view.medallion_portrait(), &"original:portrait:1", "别人开口照旧用各自的脸")
	view.resident_portrait = &"original:portrait:15"
	view.open_facility(art, &"scholar", 0, "阿姆斯特丹", "学者", "", 0, &"amsterdam")
	view.set_dialog_speaker(true, "墨卡托", &"original:portrait:15")
	assert_eq(view.medallion_portrait(), &"original:portrait:15", "墨卡托照旧用本人脸")


func test_rc396_schema_checks_keep_list() -> void:
	var good: Dictionary = {"schema": 1, "residents": {}, "keep_own_face": ["original:portrait:15"]}
	assert_eq(Hd2dDescSchema.check_resident_clerks(good), [] as Array[String])
	var bad: Dictionary = {"schema": 1, "residents": {}, "keep_own_face": ["modern:clerk:x"]}
	assert_false(Hd2dDescSchema.check_resident_clerks(bad).is_empty())
