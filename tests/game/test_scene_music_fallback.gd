# 需求：REQ-M13-AUDIO   验收：ACC-M13-AUDIO、ACC-X-AUDIO-GATE
extends GutTest


func test_scene_table_rows_and_unbound_scenes() -> void:
	var battle: Dictionary = SceneMusicFallback.row(&"battle")
	var request: int = battle["request"]
	assert_eq(request, 16)
	var row: int = battle["dos_resource_row"]
	assert_eq(row, 13)
	for phase: StringName in [&"duel", &"title"]:
		assert_eq(SceneMusicFallback.request_for(phase, 0), -1)
	var keep: bool = SceneMusicFallback.row(&"duel").get("keep_current", false)
	assert_true(keep, "原版单挑不另选曲")
	# 851F：请求=主角编号+4；E870表把4..9映射D2行1、2、3、6、5、4。
	for hero: int in 6:
		assert_eq(SceneMusicFallback.request_for(&"sea", hero), hero + 4)
	for hero: int in [-1, 6, 20]:
		assert_eq(SceneMusicFallback.request_for(&"sea", hero), -1, "未知主角保持静默")


func test_real_request_in_same_frame_cancels_pending_fallback() -> void:
	var player: MusicPlayer = MusicPlayer.new()
	player.data_root = "user://fallback_missing_assets"
	add_child_autofree(player)
	player.protocol.enabled = true
	player.request_scene_fallback(&"battle")
	var event: GameEvent = GameEvent.new()
	event.type = &"audio.music"
	event.data = {"track": 7}
	player.on_event(event)
	await get_tree().process_frame
	assert_eq(player.protocol.current, 7)
	player.request_scene_fallback(&"battle")
	await get_tree().process_frame
	assert_eq(player.protocol.current, 7)


func test_later_real_request_overrides_fallback_and_cannot_be_taken_back() -> void:
	var player: MusicPlayer = MusicPlayer.new()
	player.data_root = "user://fallback_missing_assets"
	add_child_autofree(player)
	player.protocol.enabled = true
	player.request_scene_fallback(&"battle")
	await get_tree().process_frame
	# APP-13：海战曲是 DOS 实证的请求 16，经协议写 current，不再是临时曲。
	assert_eq(player.fallback_request, -1)
	assert_eq(player.protocol.current, 16)
	var event: GameEvent = GameEvent.new()
	event.type = &"audio.music"
	event.data = {"track": 3}
	player.on_event(event)
	assert_eq(player.fallback_request, -1)
	player.request_scene_fallback(&"battle")
	await get_tree().process_frame
	assert_eq(player.protocol.current, 3)
	assert_eq(player.fallback_request, -1)


func test_second_battle_after_port_request_has_fresh_fallback_context() -> void:
	var player: MusicPlayer = MusicPlayer.new()
	player.data_root = "user://fallback_missing_assets"
	add_child_autofree(player)
	player.protocol.enabled = true
	player.request_scene_fallback(&"battle")
	await get_tree().process_frame
	assert_eq(player.protocol.current, 16)
	var ended: GameEvent = GameEvent.new()
	ended.type = &"combat.ended"
	player.on_event(ended)
	var port: GameEvent = GameEvent.new()
	port.type = &"audio.music"
	port.data = {"track": 11}
	player.on_event(port)
	await get_tree().process_frame
	player.request_scene_fallback(&"battle")
	await get_tree().process_frame
	assert_eq(player.protocol.current, 16, "第二场海战重新发请求 16")


func test_verified_stop_cancels_pending_temporary_selection() -> void:
	var player: MusicPlayer = MusicPlayer.new()
	player.data_root = "user://fallback_missing_assets"
	add_child_autofree(player)
	player.protocol.enabled = true
	player.protocol.current = 3
	player.request_scene_fallback(&"battle")
	var event: GameEvent = GameEvent.new()
	event.type = &"audio.stop"
	event.data = {"fade_count": 20}
	player.on_event(event)
	await get_tree().process_frame
	assert_eq(player.protocol.current, 3)
	assert_false(player.protocol.active)


func test_unmapped_scene_stops_backend_without_changing_original_option_or_identity() -> void:
	var player: MusicPlayer = MusicPlayer.new()
	player.data_root = "user://fallback_missing_assets"
	add_child_autofree(player)
	player.protocol.enabled = true
	player.protocol.current = 3
	player.protocol.active = true
	player.stream_player.stream = load("res://tests/fixtures/audio/sine_440.ogg") as AudioStream
	player.stream_player.play()
	assert_true(player.stream_player.playing)
	player.request_scene_fallback(&"title")
	await get_tree().process_frame
	assert_false(player.stream_player.playing)
	assert_true(player.protocol.enabled)
	assert_eq(player.protocol.current, 3)
	assert_false(player.protocol.dirty)


## 原版战后结果 1 不发音乐请求：海战曲继续，回到海上时由 851F 的海上请求接手（APP-13）。
func test_battle_track_continues_after_result_one_until_sea_request() -> void:
	var player: MusicPlayer = _player_with_assets("user://fallback_assets_stop")
	player.protocol.enabled = true
	player.request_scene_fallback(&"battle")
	await get_tree().process_frame
	assert_true(player.stream_player.playing)
	assert_eq(str(player._track.get("file", "")), "music/battle.ogg")
	assert_eq(player.protocol.current, 16)
	var ended: GameEvent = GameEvent.new()
	ended.type = &"combat.ended"
	ended.data = {"result_code": 1}
	player.on_event(ended)
	await wait_seconds(0.45)
	assert_true(player.stream_player.playing, "结果 1 没有原版请求，海战曲照放")
	var port: GameEvent = GameEvent.new()
	port.type = &"audio.music"
	port.data = {"track": 3}
	player.on_event(port)
	await wait_seconds(0.45)
	assert_eq(str(player._track.get("file", "")), "music/port.ogg", "之后的原版请求接手")


## 音乐关闭时打海战：请求 16 记入 current 并标 dirty，打开开关后补播海战曲（原版协议）。
func test_music_off_battle_then_enable_plays_battle_track() -> void:
	var player: MusicPlayer = _player_with_assets("user://fallback_assets_toggle")
	player.protocol.enabled = false
	player.execute(player.protocol.request(3))
	assert_eq(player.protocol.current, 3)
	player.request_scene_fallback(&"battle")
	await get_tree().process_frame
	assert_false(player.stream_player.playing)
	assert_eq(player.protocol.current, 16)
	assert_true(player.protocol.dirty)
	var toggle: GameEvent = GameEvent.new()
	toggle.type = &"audio.option_changed"
	toggle.data = {"music": true}
	player.on_event(toggle)
	assert_true(player.stream_player.playing)
	assert_eq(str(player._track.get("file", "")), "music/battle.ogg")
	assert_eq(player.protocol.current, 16)


## 人工440Hz半秒OGG复制为两条曲目；不是原版素材。
func _player_with_assets(root: String) -> MusicPlayer:
	DirAccess.make_dir_recursive_absolute(root.path_join("music"))
	var payload: PackedByteArray = PackFiles.read_bytes("res://tests/fixtures/audio/sine_440.ogg")
	var tracks: Array = []
	var files: Array = []
	for track_name: String in ["battle", "port"]:
		var relative: String = "music/%s.ogg" % track_name
		var file: FileAccess = FileAccess.open(root.path_join(relative), FileAccess.WRITE)
		file.store_buffer(payload)
		file.close()
		# 原生循环到人工OGG文件末尾；资源形状与正式交响版一致。
		tracks.append(
			{
				"file": "music/unavailable_fm.ogg",
				"remaster":
				{
					"file": relative,
					"frames": 24000,
					"loop_available": true,
					"loop_start_frame": 0,
					"loop_end_frame": 24000
				}
			}
		)
	_write(
		root.path_join("music/index.json"),
		{
			"requests":
			[{"request_id": 16, "resource_row": 0}, {"request_id": 3, "resource_row": 1}],
			"tracks": tracks
		}
	)
	for relative: String in ["music/index.json", "music/battle.ogg", "music/port.ogg"]:
		files.append({"path": relative, "sha256": PackFiles.sha256(root.path_join(relative))})
	_write(root.path_join("manifest.json"), {"files": files})
	var player: MusicPlayer = MusicPlayer.new()
	player.data_root = root
	add_child_autofree(player)
	return player


func _write(path: String, value: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()
