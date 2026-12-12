# gdlint: disable=max-returns
# M3-A本机只读导出验收；仅把导出状态快照写入专用user://目录。
extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(1)
		return
	var data: GameData = GameData.load_from(args[0])
	if data == null:
		quit(1)
		return
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/city/selection_doors.json")
	)
	var cities: int = 0
	var doors: int = 0
	for row: Dictionary in oracle["cities"]:
		var port_id: int = row["id"]
		var map: CityMapDef = data.city_map(port_id)
		if map == null or map.map_id != row["map_id"] or map.tileset_id != row["tileset_id"]:
			_fail("城市选择", port_id)
			return
		cities += 1
		for door: Dictionary in oracle["doors"]:
			if door["port_id"] != port_id:
				continue
			var index: int = door["building"]
			if map.doors[index]["x"] != door["x"] or map.doors[index]["y"] != door["y"]:
				_fail("门布局", port_id)
				return
			doors += 1
	# 模板仅用于序列化验收，不宣称K13新游戏正常初始化。
	var state: GameState = GameState.from_dict(data.initial_state())
	if state == null:
		_fail("状态模板", 0)
		return
	var backend: UserDirSaveBackend = UserDirSaveBackend.new("user://m3_a_full_content_save_test")
	var store: SaveStore = SaveStore.new(backend, data)
	var saved: SaveData = SaveData.capture(state, 1792080000)
	if store.save("slot_01", saved) != OK:
		_fail("完整模板写入", 0)
		return
	var loaded: SaveLoadResult = store.load("slot_01")
	if loaded.error != OK:
		_fail("完整模板读回", loaded.error)
		return
	var before: Dictionary = state.to_dict()
	var after: Dictionary = loaded.state.to_dict()
	# 新格式显式添加空包清单，其他所有状态/随机/日期必须一致。
	before["meta"]["content_packs"] = []
	if before != after:
		_fail("完整状态往返", 0)
		return
	print("M3领域验收：城市=", cities, "，门=", doors, "，完整状态user://往返一致；data_version=", data.data_version())
	quit(0)


func _fail(stage: String, value: int) -> void:
	printerr(stage, "失败：", value)
	quit(1)
